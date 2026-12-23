import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif
import SpeaklyCore

/// A single actor shared by Settings and explicitly requested AI tasks.
/// Credentials are never part of AIState, backups, log fields or model output.
public actor PersonalAI: ManagedInviteClient, SampleVoiceClient {
    private let managed: ManagedTextChannel?
    private var managedGrant: ManagedGrant?
    private enum OperationMode { case personal, managedText, activate }
    private var activeMode = OperationMode.personal
    private let transport: any AIHTTPTransport
    private let clock: any AITime
    private let vault: (any AIKeyVault)?
    private let activation: (any AIActivationStore)?
    private let player: (any AIVoicePlayer)?
    private var loaded = false
    private var state = AIState()
    private var keys = [AIVendor: [AICredential]]()
    private var cursor = [AIVendor: Int]()
    private var cooldowns = AICooldowns()
    // Only the run identified by activeID may acquire or use a recording pin.
    private var recordingPins = [AIVendor: Int]()
    /// Samples heard in this run, oldest first. Replays cost no quota and nothing reaches the disk.
    private var samples = [(key: String, clip: Data)]()
    /// After a slow connection, use the device voice at once for a while instead of waiting again.
    private var samplePause: Date?
    private static let sampleBytes = 12 * 1024 * 1024
    private static let sampleWait: TimeInterval = 10
    private var activeID: UUID?
    private var cancelWork: (@Sendable () -> Void)?

    #if os(iOS)
    public init() {
        transport = DirectAITransport()
        managed = ManagedTextChannel(transport: DirectAITransport(managedOnly: true), vault: DeviceManagedTokenVault())
        vault = DeviceAIKeyVault()
        activation = DeviceAIActivation()
        player = DeviceVoicePlayer()
        clock = SystemAITime()
    }
    #endif

    init(transport: any AIHTTPTransport, clock: any AITime = SystemAITime(),
         vault: (any AIKeyVault)? = nil, player: (any AIVoicePlayer)? = nil,
         managed: ManagedTextChannel? = nil, activation: (any AIActivationStore)? = nil) {
        self.managed = managed
        self.activation = activation
        self.transport = transport
        self.vault = vault
        self.player = player
        self.clock = clock
    }

    public func snapshot() -> AIState {
        if state.managedReadFailed { restoreManaged() }
        loadOnce()
        expireManagedIfNeeded()
        return state
    }

    private func loadOnce() {
        guard !loaded else { return }
        loaded = true
        state.managedBuild = managed != nil
        restoreManaged()
        guard vault != nil else { return }
        for vendor in AIVendor.allCases { restore(vendor) }
        // Turn AI back on only for a provider whose saved keys opened; fallbacks stay off.
        if let saved = activation?.read(), saved.enabled, (state.keyCounts[saved.primary] ?? 0) > 0 {
            state.primary = saved.primary
            state.enabled = true
        }
    }

    private func restoreManaged() {
        guard let managed else { return }
        let bytes: Data?
        do { bytes = try managed.vault.read() }
        catch {
            // An unreadable route must never silently select a personal provider.
            state.managedReadFailed = true
            state.useManagedText = true
            return
        }
        if state.managedReadFailed {
            state.managedReadFailed = false
            state.useManagedText = false
            state.revision &+= 1
        }
        guard let bytes, bytes.count <= 4_096,
              let stored = try? JSONDecoder().decode(ManagedStoredGrant.self, from: bytes) else { return }
        state.useManagedText = stored.selected
        state.managedAllowGroq = stored.allowGroq
        guard let grant = stored.grant,
              (try? grant.validate(now: clock.now(), allowExpiredAccess: true)) != nil else { return }
        managedGrant = grant
        state.managedSessionAvailable = true
        state.managedEnrollmentPersistent = grant.isPersistent
    }

    private func expireManagedIfNeeded() {
        if let grant = managedGrant, !grant.canRenew(at: clock.now()) {
            invalidateManagedGrant()
        }
    }

    private func invalidateManagedGrant() {
        managedGrant = nil
        state.managedSessionAvailable = false
        state.managedEnrollmentPersistent = false
        state.revision &+= 1
        // Keep an expired selected route fail-closed, never silently send through BYOK.
    }

    private func saveManaged(_ stored: ManagedStoredGrant?) throws {
        guard let managed else { throw AIFailure(.settings) }
        do {
            try managed.vault.replace(try stored.map { try JSONEncoder().encode($0) })
        } catch {
            invalidateManagedGrant()
            throw AIFailure(.storage)
        }
    }

    public func activateManagedInvite(_ code: AISecret, allowGroq: Bool, revision: UInt64) async throws -> AIState {
        loadOnce()
        guard !state.managedReadFailed else { throw AIFailure(.storage) }
        guard managed != nil, ManagedInviteFile.valid(code.raw) else { throw AIFailure(.managedInvite) }
        return try await run(revision, mode: .activate) { id in
            try await self.acceptInvite(id, code: code, allowGroq: allowGroq)
        }
    }

    private func acceptInvite(_ id: UUID, code: AISecret, allowGroq: Bool) async throws -> AIState {
        try check(id)
        guard let managed else { throw AIFailure(.settings) }
        let grant = try await managed.exchange(code: code, now: clock.now())
        try check(id)
        try saveManaged(ManagedStoredGrant(grant: grant, selected: true, allowGroq: allowGroq))
        managedGrant = grant
        state.useManagedText = true
        state.managedSessionAvailable = true
        state.managedEnrollmentPersistent = grant.isPersistent
        state.managedAllowGroq = allowGroq
        state.revision &+= 1
        return state
    }

    private func restore(_ vendor: AIVendor) {
        do {
            var next = state
            next.locked.remove(vendor)
            if let data = try vault?.read(vendor) {
                let restored = try AIKeyRecord.open(data, for: vendor, state: &next)
                guard !restored.contains(where: { entry in
                    keys.values.joined().contains(where: { $0.secret.raw == entry.secret.raw })
                }), !keys.values.joined().contains(where: { next.compatibleModel.contains($0.secret.raw) })
                else { throw AIFailure(.storage) }
                keys[vendor] = restored
                next.keyCounts[vendor] = restored.count
                next.remembered.insert(vendor)
            }
            state = next
        } catch { state.locked.insert(vendor) }
    }

    // Only a user-requested change writes a record. An uncertain result
    // deactivates all providers and quarantines the affected one until retry.
    private func persist(_ pool: [AICredential], vendor: AIVendor, metadata: AIState) throws {
        guard let vault else { throw AIFailure(.storage) }
        let bytes: Data?
        if pool.isEmpty { bytes = nil }
        else { bytes = try AIKeyRecord.seal(pool, for: vendor, state: metadata) }
        do {
            if let bytes { try vault.store(bytes, for: vendor) }
            else { try vault.delete(vendor) }
        } catch {
            if let origin = keys[vendor]?.first?.origin {
                cooldowns.invalidateOrder(origin: origin, now: clock.now())
            }
            keys[vendor] = nil
            cursor[vendor] = nil
            state.keyCounts[vendor] = nil
            state.independent.remove(vendor)
            state.remembered.remove(vendor)
            state.locked.insert(vendor)
            state.enabled = false
            state.voice = nil
            state.textFallback = false
            state.recordingFallback = false
            if vendor == .compatible { state.compatibleBase = ""; state.compatibleModel = "" }
            if vendor == .gemini { state.available = nil }
            state.revision &+= 1
            throw AIFailure(.storage)
        }
    }

    public func cancel() {
        activeID = nil
        cancelWork?()
        cancelWork = nil
    }

    public func apply(_ change: AIChange, revision: UInt64) throws -> AIState {
        loadOnce()
        switch change {
        case .enabled(false), .recordingFallback(false), .textFallback(false), .voice(nil), .clearAll: break
        default: guard revision == state.revision else { throw AIFailure(.cancelled) }
        }
        cancel()
        samplePause = nil  // A changed key or service deserves a fresh try.
        var next = state
        switch change {
        case .enabled(let on):
            next.enabled = on
            if !on { next.textFallback = false; next.recordingFallback = false; next.voice = nil; samples = [] }
        case .useManagedText(let on):
            guard !state.managedReadFailed else { throw AIFailure(.storage) }
            guard let managedGrant, managedGrant.canRenew(at: clock.now()) else {
                if !on && managed != nil {
                    // An explicit switch away must also work if the grant expired
                    // while Settings was open, before its next snapshot.
                    try saveManaged(nil)
                    self.managedGrant = nil
                    next.managedSessionAvailable = false
                    next.managedEnrollmentPersistent = false
                    next.useManagedText = false
                    next.managedAllowGroq = false
                    break
                }
                throw AIFailure(.managedInvite)
            }
            try managedGrant.validate(now: clock.now(), allowExpiredAccess: true)
            try saveManaged(ManagedStoredGrant(grant: managedGrant, selected: on, allowGroq: state.managedAllowGroq))
            next.useManagedText = on
        case .managedGroq(let allow):
            guard let managedGrant, state.useManagedText else { throw AIFailure(.managedInvite) }
            try managedGrant.validate(now: clock.now(), allowExpiredAccess: true)
            try saveManaged(ManagedStoredGrant(grant: managedGrant, selected: true, allowGroq: allow))
            next.managedAllowGroq = allow
        case .forgetManaged:
            try saveManaged(nil)
            next.managedReadFailed = false
            managedGrant = nil
            next.managedSessionAvailable = false
            next.managedEnrollmentPersistent = false
            next.useManagedText = false
            next.managedAllowGroq = false
        case .remember(let vendor, let on):
            guard let pool = keys[vendor], !pool.isEmpty, !state.locked.contains(vendor) else {
                throw AIFailure(.settings)
            }
            try persist(on ? pool : [], vendor: vendor, metadata: state)
            if on { next.remembered.insert(vendor) } else { next.remembered.remove(vendor) }
        case .discardLocked(let vendor):
            guard state.locked.contains(vendor) else { throw AIFailure(.settings) }
            try persist([], vendor: vendor, metadata: state)
            next.locked.remove(vendor)
        case .reloadLocked(let vendor):
            guard state.locked.contains(vendor) else { throw AIFailure(.settings) }
            restore(vendor)
            guard !state.locked.contains(vendor) else { throw AIFailure(.storage) }
            next = state
            next.enabled = false
            next.voice = nil
            next.textFallback = false
            next.recordingFallback = false
        case .primary(let selected):
            next.primary = selected
            next.voice = nil
            next.textFallback = false
            next.recordingFallback = false
        case .geminiModel(let model):
            guard (state.available ?? AIContract.gemini).contains(model) else { throw AIFailure(.model) }
            next.geminiModel = model
            if state.remembered.contains(.gemini), let pool = keys[.gemini] {
                try persist(pool, vendor: .gemini, metadata: next)
            }
        case .add(let vendor, let secret, let confirmed, let base, let model):
            guard confirmed else { throw AIFailure(.permission) }
            guard !state.locked.contains(vendor) else { throw AIFailure(.storage) }
            let count = keys[vendor]?.count ?? 0
            guard count < ((vendor == .gemini || vendor == .groq) ? 100 : 1),
                  AIContract.accepts(secret.raw, vendor: vendor, base: base),
                  !keys.values.joined().contains(where: { $0.secret.raw == secret.raw }),
                  !state.compatibleModel.contains(secret.raw)
            else { throw AIFailure(.key) }
            if vendor == .compatible {
                guard let endpoint = AIContract.compatibleBase(base), AIContract.validModel(model),
                      !model.contains(secret.raw), !endpoint.contains(secret.raw),
                      !keys.values.joined().contains(where: { model.contains($0.secret.raw) })
                else { throw AIFailure(.settings) }
                next.compatibleBase = endpoint
                next.compatibleModel = model
            }
            let origin = try AITarget(vendor: vendor, state: next).origin
            let updated = (keys[vendor] ?? []) + [AICredential(origin: origin, secret: secret)]
            if state.remembered.contains(vendor) { try persist(updated, vendor: vendor, metadata: next) }
            keys[vendor] = updated
            reset(&next, vendor: vendor, origin: origin)
        case .remove(let vendor, let index):
            guard let entries = keys[vendor], entries.indices.contains(index) else { throw AIFailure(.settings) }
            var updated = entries
            updated.remove(at: index)
            if state.remembered.contains(vendor) {
                try persist(updated, vendor: vendor, metadata: state)
                if updated.isEmpty { next.remembered.remove(vendor) }
            }
            keys[vendor] = updated
            reset(&next, vendor: vendor, origin: entries[index].origin)
            if vendor == .compatible { next.compatibleBase = ""; next.compatibleModel = "" }
        case .independent(let vendor, let on):
            guard (vendor == .gemini || vendor == .groq), (state.keyCounts[vendor] ?? 0) > 1,
                  let origin = keys[vendor]?.first?.origin else { throw AIFailure(.settings) }
            cooldowns.invalidateOrder(origin: origin, now: clock.now())
            if on { next.independent.insert(vendor) } else { next.independent.remove(vendor) }
        case .textFallback(let on):
            guard !on || (state.enabled && state.canOfferBackup) else { throw AIFailure(.permission) }
            next.textFallback = on
        case .recordingFallback(let on):
            guard !on || (state.enabled && state.canOfferBackup) else { throw AIFailure(.permission) }
            next.recordingFallback = on
        case .voice(let voice):
            if let voice {
                guard state.ready, voice.vendor == state.primary, player != nil else { throw AIFailure(.permission) }
            }
            next.voice = voice
        case .clearAll:
            for credential in keys.values.joined() {
                cooldowns.invalidateOrder(origin: credential.origin, now: clock.now())
            }
            var unresolved = Set<AIVendor>()
            for vendor in state.remembered.union(state.locked) {
                do { try vault?.delete(vendor) }
                catch { unresolved.insert(vendor) }
            }
            keys.removeAll()
            cursor.removeAll()
            samples = []
            var managedDeleteFailed = false
            if let managed {
                do { try managed.vault.replace(nil) }
                catch { managedDeleteFailed = true }
                managedGrant = nil
            }
            next = AIState()
            next.managedBuild = managed != nil
            next.locked = unresolved
            // Keep Forget available for retry without re-enabling the old grant.
            next.useManagedText = managedDeleteFailed
            if managedDeleteFailed || !unresolved.isEmpty {
                next.revision = state.revision &+ 1
                state = next
                throw AIFailure(.storage)
            }
        }
        next.revision = state.revision &+ 1
        state = next
        switch change {
        case .enabled, .primary, .clearAll: activation?.write(enabled: state.enabled, primary: state.primary)
        default: if !state.enabled { activation?.write(enabled: false, primary: state.primary) }
        }
        return next
    }

    private func reset(_ next: inout AIState, vendor: AIVendor, origin: String) {
        cursor[vendor] = 0
        if next.voice?.vendor == vendor { next.voice = nil }
        cooldowns.invalidateOrder(origin: origin, now: clock.now())
        next.keyCounts[vendor] = keys[vendor]?.count ?? 0
        next.independent.remove(vendor)
        if vendor == .gemini { next.available = nil }
        if vendor == .gemini || vendor == .groq {
            next.textFallback = false
            next.recordingFallback = false
        }
    }

    public func probe(revision: UInt64) async throws {
        try await run(revision) { id in
            _ = try await self.send(id, vendor: nil, action: .probe, deadline: nil)
        }
    }

    public func listModels(revision: UInt64) async throws -> [String] {
        try await run(revision, listing: true) { id in try await self.fetchModels(id) }
    }

    public func generate(system: String, user: String, revision: UInt64) async throws -> AITextResult {
        guard !user.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              system.utf8.count <= 48_000, user.utf8.count <= 48_000 else { throw AIFailure(.schema) }
        loadOnce()
        expireManagedIfNeeded()
        let prompt = system + "\n\n" + user
        guard !keys.values.joined().contains(where: { prompt.contains($0.secret.raw) }) else { throw AIFailure(.key) }
        if state.useManagedText {
            return try await run(revision, mode: .managedText) { id in
                try await self.managedText(id, system: system, user: user)
            }
        }
        return try await run(revision) { id in
            try await self.generateText(id, prompt: prompt)
        }
    }

    private func managedText(_ id: UUID, system: String, user: String) async throws -> AITextResult {
        try check(id)
        guard let managed, var grant = managedGrant else { throw AIFailure(.managedInvite) }
        let allow = state.managedAllowGroq
        var renewed = false
        if grant.expiresAt <= Int64(clock.now().timeIntervalSince1970) + 30 {
            grant = try await renewManaged(id, managed, grant)
            renewed = true
        }
        try check(id)
        do {
            let result = try await managed.generate(system: system, user: user, allowGroq: allow, grant: grant)
            try check(id)
            return result
        } catch let f as AIFailure where f.status == 401 && !renewed {
            // The mobile API reserves 401 for rejected identity before provider dispatch.
            grant = try await renewManaged(id, managed, grant)
            try check(id)
            return try await managed.generate(system: system, user: user, allowGroq: allow, grant: grant)
        }
    }

    private func renewManaged(_ id: UUID, _ channel: ManagedTextChannel, _ grant: ManagedGrant) async throws -> ManagedGrant {
        try check(id)
        do {
            let updated = try await channel.renew(grant, now: clock.now())
            try check(id)
            // The original Keychain entry still authorizes renewal if a transient write fails.
            // Saving the short token prevents another refresh immediately after reopening.
            if let bytes = try? JSONEncoder().encode(ManagedStoredGrant(grant: updated, selected: state.useManagedText,
                                                                         allowGroq: state.managedAllowGroq)) {
                try? channel.vault.replace(bytes)
            }
            managedGrant = updated
            return updated
        } catch let failure as AIFailure {
            try check(id)
            if failure.status == 401 || failure.kind == .managedInvite {
                invalidateManagedGrant()
                // Never retry a rejected credential or silently switch destinations on relaunch.
                do { try saveManaged(ManagedStoredGrant(grant: nil, selected: state.useManagedText, allowGroq: false)) }
                catch { try? channel.vault.replace(nil) }
            }
            throw failure
        }
    }

    public func speak(text: String, revision: UInt64) async throws {
        guard let voice = state.voice, voice.vendor == state.primary, let player,
              voice.accepts(text), !keys.values.joined().contains(where: { text.contains($0.secret.raw) })
        else { throw AIFailure(.permission) }
        try await run(revision) { id in
            let output = try await self.send(id, vendor: voice.vendor, action: .speech(voice, text), deadline: nil)
            guard case .audio(let bytes) = output else { throw AIFailure(.audio) }
            try await self.check(id)
            try Task.checkCancellation()
            do { try await player.play(bytes) }
            catch is CancellationError { throw AIFailure(.cancelled) }
            catch { throw AIFailure(.audio) }
        }
    }

    /// A sample is not an AI task: it neither cancels a running review nor waits for one.
    public func sampleAudio(_ text: String) async throws -> Data {
        loadOnce()
        let voices = state.sampleVoices.filter { $0.accepts(text) }
        guard !voices.isEmpty else { throw AIFailure(.disabled) }
        guard !keys.values.joined().contains(where: { text.contains($0.secret.raw) }) else { throw AIFailure(.key) }
        // Any voice already heard beats another request, even if a preferred one failed last time.
        let heard = voices.lazy.compactMap { voice in
            self.samples.first { $0.key == voice.rawValue + "\n" + text }
        }.first
        if let heard { return heard.clip }
        if let samplePause, clock.now() < samplePause { throw AIFailure(.timeout) }
        // One limit for every provider together: the learner is waiting in silence.
        let deadline = clock.now().addingTimeInterval(Self.sampleWait)
        var failure = AIFailure(.unavailable)
        var waited = false
        for voice in voices {
            let key = voice.rawValue + "\n" + text
            do {
                let output = try await send(nil, vendor: voice.vendor, action: .speech(voice, text), deadline: deadline)
                guard case .audio(let clip) = output else { throw AIFailure(.audio) }
                samples.append((key, clip))
                while samples.reduce(0, { $0 + $1.clip.count }) > Self.sampleBytes { samples.removeFirst() }
                return clip
            } catch let issue as AIFailure {
                try check(nil)
                SupportLog.shared.record(issue)
                failure = issue
                if issue.kind == .timeout { waited = true }  // The next provider may fail for another reason.
            }
        }
        if waited { samplePause = clock.now().addingTimeInterval(180) }
        throw failure
    }

    private func run<T: Sendable>(_ revision: UInt64, listing: Bool = false, mode: OperationMode = .personal,
                                   _ operation: @escaping @Sendable (UUID) async throws -> T) async throws -> T {
        try Task.checkCancellation()
        guard revision == state.revision else { throw AIFailure(.cancelled) }
        switch mode {
        case .personal:
            guard state.enabled && (state.keyCounts[state.primary] ?? 0) > 0 else { throw AIFailure(.disabled) }
            guard (listing ? state.primary == .gemini : state.ready) else { throw AIFailure(.model) }
        case .managedText:
            guard state.useManagedText && state.managedSessionAvailable else { throw AIFailure(.managedInvite) }
        case .activate:
            guard managed != nil else { throw AIFailure(.settings) }
        }
        cancel()
        activeMode = mode
        let id = UUID()
        activeID = id
        recordingPins.removeAll()
        let task = Task { try await operation(id) }
        cancelWork = { task.cancel() }
        defer {
            if activeID == id { activeID = nil; cancelWork = nil }
        }
        do {
            let result = try await withTaskCancellationHandler {
                try await task.value
            } onCancel: { task.cancel() }
            try check(id)
            return result
        } catch is CancellationError {
            throw AIFailure(.cancelled)
        } catch let failure as AIFailure {
            guard activeID == id, !Task.isCancelled else { throw AIFailure(.cancelled) }
            SupportLog.shared.record(failure)  // Closed kind only; never a body or key.
            throw failure
        } catch {
            SupportLog.shared.record(AIFailure(.network))
            throw AIFailure(.network)
        }
    }

    /// `nil` is a lesson sample, which only needs AI to still be on.
    private func check(_ id: UUID?) throws {
        guard let id else {
            guard state.enabled, !Task.isCancelled else { throw AIFailure(.cancelled) }
            return
        }
        guard activeID == id, !Task.isCancelled else { throw AIFailure(.cancelled) }
        switch activeMode {
        case .personal: guard state.enabled else { throw AIFailure(.cancelled) }
        case .managedText: guard state.useManagedText && state.managedSessionAvailable else { throw AIFailure(.managedInvite) }
        case .activate: break
        }
    }

    private func fetchModels(_ id: UUID) async throws -> [String] {
        let deadline = clock.now().addingTimeInterval(15)
        var seen = Set<String>()
        var found = Set<String>()
        var token: String?
        repeat {
            try check(id)
            let response = try await send(id, vendor: .gemini, action: .list(token: token),
                                          deadline: deadline, pinned: 0)
            guard case .models(let models, let next) = response else { throw AIFailure(.schema) }
            found.formUnion(models)
            if let next {
                guard seen.insert(next).inserted && seen.count < 10 else { throw AIFailure(.schema) }
            }
            token = next
        } while token != nil
        try check(id)
        let allowed = AIContract.gemini.filter { found.contains($0) }
        state.available = allowed
        if let first = allowed.first, !allowed.contains(state.geminiModel) { state.geminiModel = first }
        state.revision &+= 1
        return allowed
    }

    private func generateText(_ id: UUID, prompt: String) async throws -> AITextResult {
        try check(id)
        let primary = state.primary
        var vendor = primary
        var model = state.model(for: primary)
        let deadline = clock.now().addingTimeInterval(45)
        var attempt = 0
        var sameSlot: Int?
        var backup = false
        while attempt < 3 {
            try check(id)
            if attempt > 0 && !backup {
                try await clock.sleep(milliseconds: 1_000)
                try check(id)
            }
            if vendor != primary {
                guard primary == .gemini, vendor == .groq, state.textFallback, state.canOfferBackup else {
                    throw AIFailure(.permission)
                }
            }
            let before = state.requests[vendor] ?? 0
            attempt += 1
            do {
                let reply = try await send(id, vendor: vendor, action: .generate(prompt), deadline: deadline,
                                           override: model, pinned: sameSlot)
                guard case .text(let text) = reply else { throw AIFailure(.schema) }
                return AITextResult(text: text, provider: vendor, model: model)
            } catch let failure as AIFailure {
                try check(id)
                guard attempt < 3, !backup else { throw failure }
                let throttle = failure.kind == .quota && failure.status == 429
                let outage = failure.kind == .unavailable && failure.status == 503
                let region = failure.kind == .region && [400, 403].contains(failure.status ?? 0)
                guard throttle || outage || region else { throw failure }
                let sent = (state.requests[vendor] ?? 0) > before
                if sent && attempt == 1 && throttle && failure.scope != .global &&
                    state.independent.contains(vendor) && (vendor == .gemini || vendor == .groq) {
                    continue
                }
                guard vendor == .gemini else { throw failure }
                if attempt == 1, failure.scope == .model, throttle || outage,
                   let alternate = (state.available ?? AIContract.gemini).first(where: { $0 != model }) {
                    model = alternate
                    if sent, let count = state.keyCounts[vendor], count > 0 {
                        sameSlot = ((cursor[vendor] ?? 0) + count - 1) % count
                    }
                    continue
                }
                guard state.textFallback && state.canOfferBackup else { throw failure }
                vendor = .groq
                model = AIContract.groq
                sameSlot = nil
                backup = true
            }
        }
        throw AIFailure(.unavailable)
    }

    private func send(_ id: UUID?, vendor requested: AIVendor?, action: AIWireAction,
                      deadline: Date?, override model: String? = nil, pinned: Int? = nil) async throws -> AIWireOutput {
        try check(id)
        let vendor = requested ?? state.primary
        let target = try AITarget(vendor: vendor, state: state, override: model, speech: action.voice, sample: id == nil)
        guard let pool = keys[vendor], !pool.isEmpty else { throw AIFailure(.key) }
        var pending: AIFailure?
        var chosen: Int?
        let start = cursor[vendor] ?? 0
        let indices = pinned.map { [$0] } ?? pool.indices.map { ($0 + start) % pool.count }
        for i in indices where pool.indices.contains(i) {
            if let wait = cooldowns.blocked(origin: target.origin, model: target.model, slot: i, now: clock.now()) {
                if (wait.retrySeconds ?? 0) < (pending?.retrySeconds ?? Int.max) { pending = wait }
            } else {
                chosen = i
                break
            }
        }
        guard let slot = chosen else { throw pending ?? AIFailure(.unavailable) }
        let seconds = deadline?.timeIntervalSince(clock.now()) ?? 45
        guard seconds > 0 else { throw AIFailure(.timeout) }
        let request = try pool[slot].request(target: target, action: action, seconds: min(seconds, action.timeLimit))
        try check(id)
        cursor[vendor] = (slot + 1) % pool.count
        state.requests[vendor, default: 0] += 1
        let reply: AIHTTPReply
        do { reply = try await transport.send(request) }
        catch {
            try check(id)
            if let failure = error as? AIFailure { throw failure }
            if let url = error as? URLError, url.code == .timedOut { throw AIFailure(.timeout) }
            if error is CancellationError { throw AIFailure(.cancelled) }
            throw AIFailure(.network)
        }
        try check(id)
        if !(200..<300).contains(reply.status) {
            let error = reply.failure(model: target.model, now: clock.now())
            let bucket: AICooldowns.Bucket
            if id == nil {
                // Used-up voice quota must not pause text or recording review on the same key.
                bucket = .model(target.origin, target.model)
            } else if error.scope == .global {
                bucket = .all(target.origin)
            } else if error.kind == .quota && state.independent.contains(vendor) && vendor != .compatible {
                bucket = .slot(target.origin, error.scope == .model ? target.model : "", slot)
            } else if error.scope == .model {
                bucket = .model(target.origin, target.model)
            } else {
                bucket = .group(target.origin)
            }
            cooldowns.block(bucket, failure: error, now: clock.now())
            throw error
        }
        if let deadline, clock.now() > deadline { throw AIFailure(.timeout) }
        return try AIWireOutput.read(reply.data, target: target, action: action,
                                     secrets: keys.values.joined().map(\.secret))
    }
}

extension PersonalAI: YouTubeCaptionClient {
    /// One Gemini request for one excerpt. No Groq or managed fallback, no retry with another key:
    /// the learner sees the error and decides.
    public func youtubeCaptions(for clip: YouTubeClip, start: Int, revision: UInt64) async throws -> String {
        guard YouTubeAICaptions.validStart(start) else { throw AIFailure(.schema) }
        guard state.enabled, (keys[.gemini] ?? []).isEmpty == false else { throw AIFailure(.disabled) }
        let address = "https://www.youtube.com/watch?v=" + clip.id
        let deadline = clock.now().addingTimeInterval(90)
        let output = try await run(revision) { id in
            try await self.send(id, vendor: .gemini, action: .video(url: address, start: start), deadline: deadline)
        }
        guard case .text(let text) = output else { throw AIFailure(.schema) }
        do {
            return try YouTubeAICaptions.webVTT(fromModelOutput: text, start: start)
        } catch YouTubeAICaptions.Failure.noSpeech {
            throw YouTubeAICaptions.Failure.noSpeech
        } catch {
            SupportLog.shared.record(AIFailure(.schema))
            throw AIFailure(.schema)
        }
    }
}

extension PersonalAI: CloudReviewClient {
    public func reviewRecording(audio: Data, target: String, english: Bool, approval: CloudApproval,
                                update: @escaping @Sendable (CloudStage) -> Void) async throws -> CloudFeedback {
        guard approval.valid(in: state) else { throw AIFailure(.permission) }
        guard !target.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, target.utf8.count <= 4_096,
              !keys.values.joined().contains(where: { target.contains($0.secret.raw) })
        else { throw AIFailure(.schema) }
        // Pin one key per provider for all turns. Key removal, reordering,
        // provider changes or permission changes revoke the entire review.
        let timer = clock
        let budget = AIRecordingBudget(clock: timer)
        return try await run(approval.revision) { id in
            update(.preparing)
            let prepared = try await ReviewWaveConversion.prepare(audio)
            let dispatch: @Sendable (AIVendor, RecordingStep, Int) async throws -> String = { vendor, step, turn in
                try await self.check(id)
                switch step {
                case .transcribe: update(.transcribing(vendor, turn))
                case .feedback(_, let attach): update(.feedback(vendor, turn, textOnly: !attach))
                }
                do {
                    return try await self.sendRecording(id: id, approval: approval, vendor: vendor,
                                                        step: step, take: prepared,
                                                        sentence: target, english: english, budget: budget)
                } catch let error as AIFailure {
                    if approval.allowGroq && turn < 4 && error.mayRecoverRecording(for: vendor) { update(.waiting) }
                    throw error
                }
            }
            let review: RecordingReview
            if approval.primary == .groq {
                let text = try await dispatch(.groq, .transcribe, 1)
                let result = try await dispatch(.groq, .feedback(transcript: text, attachAudio: false), 1)
                review = .groq(transcript: text, feedback: result)
            } else {
                review = try await AIRecordingRetry.run(recordingConsent: approval.allowGroq, clock: timer, budget: budget,
                    validate: { try await self.check(id) },
                    send: { try await dispatch($0.provider, $0.step, $0.number) })
            }
            try await self.check(id)
            try budget.remaining()
            return try CloudFeedback(review: review)
        }
    }

    private func sendRecording(id: UUID, approval: CloudApproval, vendor: AIVendor,
                               step: RecordingStep, take: Data, sentence: String, english: Bool,
                               budget: AIRecordingBudget) async throws -> String {
        try check(id)
        try budget.remaining()
        guard approval.valid(in: state),
              vendor == approval.primary || (vendor == .groq && approval.allowGroq),
              let pool = keys[vendor], !pool.isEmpty else { throw AIFailure(.permission) }
        let target = try AITarget(vendor: vendor, state: state)
        let name = CloudWire.model(step, target: target)
        // The next index may be on cooldown. Choose before pinning, never
        // rotate inside one approved review. A shared/global hold covers all
        // keys. Check the coaching model before uploading any new audio.
        let start = cursor[vendor] ?? 0
        let candidates = recordingPins[vendor].map { [$0] } ?? pool.indices.map { (start + $0) % pool.count }
        var pending: AIFailure?
        var chosen: Int?
        let now = clock.now()
        for index in candidates where pool.indices.contains(index) {
            if let hold = cooldowns.blocked(origin: target.origin, model: name, slot: index, now: now)
                ?? cooldowns.blocked(origin: target.origin, model: target.model, slot: index, now: now) {
                if (hold.retrySeconds ?? 0) < (pending?.retrySeconds ?? Int.max) { pending = hold }
            } else {
                chosen = index
                break
            }
        }
        guard let slot = chosen else { throw pending ?? AIFailure(.unavailable) }
        recordingPins[vendor] = slot
        var request = try CloudWire.request(step: step, target: target, key: pool[slot], take: take,
                                            sentence: sentence, english: english)
        try check(id)
        request.timeoutInterval = min(request.timeoutInterval, try budget.remaining())
        cursor[vendor] = (slot + 1) % pool.count
        state.requests[vendor, default: 0] += 1
        let reply: AIHTTPReply
        do { reply = try await transport.send(request) }
        catch {
            try check(id)
            if let failure = error as? AIFailure { throw failure }
            if let error = error as? URLError, error.code == .timedOut { throw AIFailure(.timeout) }
            if error is CancellationError { throw AIFailure(.cancelled) }
            throw AIFailure(.network)
        }
        try check(id)
        if !(200..<300).contains(reply.status) {
            let error = reply.failure(model: name, now: clock.now())
            let bucket: AICooldowns.Bucket
            if error.scope == .global {
                bucket = .all(target.origin)
            } else if error.kind == .quota && state.independent.contains(vendor) {
                bucket = .slot(target.origin, error.scope == .model ? name : "", slot)
            } else if error.scope == .model {
                bucket = .model(target.origin, name)
            } else {
                bucket = .group(target.origin)
            }
            cooldowns.block(bucket, failure: error, now: clock.now())
            throw error
        }
        try budget.remaining()
        return try CloudWire.decode(reply.data, step: step, target: target, secrets: keys.values.joined().map(\.secret))
    }
}

#if os(iOS)
extension PersonalAI: LiveTranscriptionClient {
    public func transcribeLive(_ input: LiveInput,
                               permitted: @escaping @Sendable () async -> Bool,
                               update: @escaping @Sendable (LiveProgress) async -> Void) async throws -> String {
        guard await permitted() else { throw AIFailure(.permission) }
        let route = try await DeviceLiveRoute()
        return try await runLive(input, socket: DeviceLiveSocket(), permitted: {
            guard await permitted() else { return false }
            return await route.valid()
        }, update: update)
    }
}
#endif

extension PersonalAI {
    func runLive(_ input: LiveInput, socket: any LiveSocket,
                 permitted: @escaping @Sendable () async -> Bool,
                 update: @escaping @Sendable (LiveProgress) async -> Void) async throws -> String {
        guard state.primary == .gemini, state.ready, input.revision == state.revision, await permitted()
        else { throw AIFailure(.permission) }
        let timer = clock
        return try await run(input.revision) { id in
            let stop = try await self.liveStop(id)
            try await input.claim(cancel: stop)
            let driver = LiveDriver(input: input, socket: socket, clock: timer,
                issue: { try await self.issueLiveTicket(id: id) },
                policy: {
                    guard await permitted() else { throw AIFailure(.permission) }
                    try await self.check(id)
                },
                rejectEcho: { try await self.validateTranscript($0, id: id) },
                progress: update)
            let transcript = try await driver.run()
            try await self.check(id)
            return transcript
        }
    }

    private func liveStop(_ id: UUID) throws -> @Sendable () -> Void {
        try check(id)
        guard let cancelWork else { throw AIFailure(.cancelled) }
        // Scoped to the current job. Aborting an old input cannot stop a new one.
        return cancelWork
    }

    private func validateTranscript(_ text: String, id: UUID) throws {
        try check(id)
        guard !keys.values.joined().contains(where: { text.contains($0.secret.raw) }) else {
            throw AIFailure(.schema)
        }
    }

    private func issueLiveTicket(id: UUID) async throws -> AISecret {
        try check(id)
        guard state.primary == .gemini, let pool = keys[.gemini], !pool.isEmpty else {
            throw AIFailure(.permission)
        }
        let index = (cursor[.gemini] ?? 0) % pool.count
        let entry = pool[index]
        if let blocked = cooldowns.blocked(origin: entry.origin, model: LiveWire.model, slot: index, now: clock.now()) {
            throw blocked
        }
        let request = try LiveWire.provision(entry)
        try check(id)
        state.requests[.gemini, default: 0] += 1
        cursor[.gemini] = (index + 1) % pool.count
        let reply: AIHTTPReply
        do { reply = try await transport.send(request) }
        catch {
            try check(id)
            if let failure = error as? AIFailure { throw failure }
            if let error = error as? URLError, error.code == .timedOut { throw AIFailure(.timeout) }
            if error is CancellationError { throw AIFailure(.cancelled) }
            throw AIFailure(.network)
        }
        try check(id)
        guard (200..<300).contains(reply.status) else {
            let failure = reply.failure(model: LiveWire.model, now: clock.now())
            let bucket: AICooldowns.Bucket
            if failure.scope == .global { bucket = .all(entry.origin) }
            else if failure.kind == .quota && state.independent.contains(.gemini) {
                bucket = .slot(entry.origin, failure.scope == .model ? LiveWire.model : "", index)
            } else if failure.scope == .model { bucket = .model(entry.origin, LiveWire.model) }
            else { bucket = .group(entry.origin) }
            cooldowns.block(bucket, failure: failure, now: clock.now())
            throw failure
        }
        return try LiveWire.ticket(reply.data, rejecting: keys.values.joined().map(\.secret))
    }
}

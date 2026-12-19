import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif
import SpeaklyCore
@testable import SpeaklyServices
import Testing

private let fixtureInvite = String(repeating: "I", count: 43)
private let fixtureAccess = String(repeating: "A", count: 43)
private let fixtureRefresh = String(repeating: "R", count: 43)
private let fixtureNext = String(repeating: "N", count: 43)
private let fixtureSystem = "Teach one English phrase."
private let fixtureUser = "A synthetic example."

private func managedReply(_ status: Int, _ value: [String: any Sendable] = [:], retry: String? = nil) -> AIHTTPReply {
    AIHTTPReply(status: status, data: (try? JSONSerialization.data(withJSONObject: value)) ?? Data(), retryAfter: retry)
}

private let firstGrant = managedReply(200, [
    "token": fixtureAccess, "expiresAt": 1_700_000_900,
    "refreshToken": fixtureRefresh, "refreshExpiresAt": 1_700_604_800
])
private let nextGrant = managedReply(200, ["token": fixtureNext, "expiresAt": 1_700_001_800])
private let geminiText = managedReply(200, ["text": #"{"answer":"Hi"}"#, "provider": "gemini", "model": "gemini-3.1-flash-lite"])
private let groqText = managedReply(200, ["text": #"{"answer":"Hello"}"#, "provider": "groq", "model": "qwen/qwen3.8-27b"])

private final class ManagedVaultFixture: ManagedTokenVault, @unchecked Sendable {
    private let lock = NSLock()
    private var stored: Data?

    private var failRead = false
    private var failDelete = false
    func failNextRead() { lock.withLock { failRead = true } }
    func failNextDelete() { lock.withLock { failDelete = true } }
    func read() throws -> Data? {
        try lock.withLock {
            if failRead { failRead = false; throw AIFailure(.storage) }
            return stored
        }
    }
    func replace(_ data: Data?) throws {
        try lock.withLock {
            if data == nil && failDelete { failDelete = false; throw AIFailure(.storage) }
            stored = data
        }
    }
}

private actor ManagedHTTPFixture: AIHTTPTransport {
    struct Call: Sendable {
        let path: String
        let pinned: Bool
        let method: String?
        let json: Bool
        let noCookie: Bool
        let noProviderKey: Bool
        let access: Bool
        let refresh: Bool
        let next: Bool
        let versioned: Bool
        let anonymous: Bool
        let inviteOnly: Bool
        let emptyBody: Bool
        let syntheticTextOnly: Bool
        let allowGroq: Bool?
    }

    private var replies: [AIHTTPReply]
    private var calls: [Call] = []

    init(_ replies: [AIHTTPReply]) { self.replies = replies }

    func send(_ request: URLRequest) async throws -> AIHTTPReply {
        let path = request.url?.path ?? ""
        let authorization = request.value(forHTTPHeaderField: "Authorization")
        let object = request.httpBody.flatMap { (try? JSONSerialization.jsonObject(with: $0)) as? [String: Any] }
        calls.append(Call(
            path: path,
            pinned: request.url?.absoluteString == "https://speakly-gemini-probe-sg.onrender.com" + path,
            method: request.httpMethod,
            json: request.value(forHTTPHeaderField: "Content-Type")?.hasPrefix("application/json") == true,
            noCookie: request.value(forHTTPHeaderField: "Cookie") == nil && !request.httpShouldHandleCookies,
            noProviderKey: request.value(forHTTPHeaderField: "x-goog-api-key") == nil,
            access: authorization == "Bearer " + fixtureAccess,
            refresh: authorization == "Bearer " + fixtureRefresh,
            next: authorization == "Bearer " + fixtureNext,
            versioned: request.value(forHTTPHeaderField: "X-Speakly-Enrollment") == ManagedGrant.persistentVersion,
            anonymous: authorization == nil,
            inviteOnly: object?.count == 1 && object?["code"] as? String == fixtureInvite,
            emptyBody: object?.isEmpty == true,
            syntheticTextOnly: object?.count == 3 && object?["system"] as? String == fixtureSystem
                && object?["user"] as? String == fixtureUser && object?["allowGroq"] is Bool,
            allowGroq: object?["allowGroq"] as? Bool
        ))
        guard !replies.isEmpty else { throw AIFailure(.schema) }
        return replies.removeFirst()
    }

    func recorded() -> [Call] { calls }
}

private func managedClient(_ wire: ManagedHTTPFixture, direct: ManagedHTTPFixture, vault: ManagedVaultFixture,
                           clock: AIClockFixture) -> PersonalAI {
    PersonalAI(transport: direct, clock: clock, managed: ManagedTextChannel(transport: wire, vault: vault))
}

private func enroll(_ client: PersonalAI, allowGroq: Bool = false) async throws -> AIState {
    let initial = await client.snapshot()
    var active = try await client.activateManagedInvite(AISecret(fixtureInvite), allowGroq: allowGroq,
                                                        revision: initial.revision)
    if !active.useManagedText {
        active = try await client.apply(.useManagedText(true), revision: active.revision)
    }
    return active
}

private func syntheticText(_ client: PersonalAI, revision: UInt64) async throws -> AITextResult {
    try await client.generate(system: fixtureSystem, user: fixtureUser, revision: revision)
}

@Test func managedActivationIsExplicitAndBindsOnlyTextToSpeakly() async throws {
    let wire = ManagedHTTPFixture([firstGrant, geminiText])
    let direct = ManagedHTTPFixture([])
    let vault = ManagedVaultFixture()
    let client = managedClient(wire, direct: direct, vault: vault, clock: AIClockFixture())
    let initial = await client.snapshot()
    #expect(initial.managedBuild)
    #expect(!initial.managedSessionAvailable && !initial.textReady && !initial.ready)
    #expect(await wire.recorded().isEmpty)

    await #expect(throws: (any Error).self) { _ = try await syntheticText(client, revision: initial.revision) }
    await #expect(throws: (any Error).self) {
        _ = try await client.activateManagedInvite(AISecret(fixtureInvite + "x"), allowGroq: false,
                                                   revision: initial.revision)
    }
    #expect(await wire.recorded().isEmpty)

    let active = try await enroll(client)
    #expect(active.managedSessionAvailable && active.useManagedText && !active.managedAllowGroq)
    #expect(active.textReady && !active.ready && !active.enabled)
    #expect(active.textDestination.lowercased().contains("speakly"))
    #expect(CloudApproval(state: active, confirmed: true) == nil)

    await #expect(throws: AIFailure(.cancelled)) {
        _ = try await syntheticText(client, revision: initial.revision)
    }
    let result = try await syntheticText(client, revision: active.revision)
    #expect(result.provider == .gemini)

    let calls = await wire.recorded()
    #expect(calls.map(\.path) == ["/v1/mobile/session", "/v1/mobile/text"])
    #expect(calls.allSatisfy { $0.pinned && $0.method == "POST" && $0.json && $0.noCookie && $0.noProviderKey })
    #expect(calls.first?.anonymous == true && calls.first?.inviteOnly == true && calls.first?.versioned == true)
    #expect(calls.last?.versioned == false)
    #expect(calls.last?.access == true && calls.last?.syntheticTextOnly == true && calls.last?.allowGroq == false)
    #expect(await direct.recorded().isEmpty)
}

@Test func managedFallbackNeedsConsentAndDoesNotEnableAudio() async throws {
    let wire = ManagedHTTPFixture([firstGrant, groqText, groqText])
    let direct = ManagedHTTPFixture([])
    let client = managedClient(wire, direct: direct, vault: ManagedVaultFixture(), clock: AIClockFixture())
    let active = try await enroll(client)

    await #expect(throws: (any Error).self) { _ = try await syntheticText(client, revision: active.revision) }
    let disposition = await client.snapshot()
    let opted = try await client.apply(.managedGroq(true), revision: disposition.revision)
    #expect(opted.managedAllowGroq && !opted.recordingFallback)
    #expect(CloudApproval(state: opted, confirmed: true) == nil)
    let result = try await syntheticText(client, revision: opted.revision)
    #expect(result.provider == .groq)
    #expect(await wire.recorded().filter { $0.path == "/v1/mobile/text" }.compactMap(\.allowGroq) == [false, true])
    #expect(await direct.recorded().isEmpty)
}

@Test func managedSessionRestoresWithoutNetworkAndRefreshesOnlyWhenNeeded() async throws {
    let wire = ManagedHTTPFixture([firstGrant, nextGrant, geminiText])
    let direct = ManagedHTTPFixture([])
    let vault = ManagedVaultFixture()
    let clock = AIClockFixture()
    let initial = managedClient(wire, direct: direct, vault: vault, clock: clock)
    _ = try await enroll(initial)
    let second = managedClient(wire, direct: direct, vault: vault, clock: clock)
    vault.failNextRead()
    let locked = await second.snapshot()
    #expect(locked.managedReadFailed && locked.useManagedText && !locked.textReady)
    var reopened = await second.snapshot()
    #expect(!reopened.managedReadFailed && reopened.revision != locked.revision)
    #expect(reopened.managedSessionAvailable)
    #expect(await wire.recorded().map(\.path) == ["/v1/mobile/session"])
    try await clock.sleep(milliseconds: 901_000)
    if !reopened.useManagedText {
        reopened = try await second.apply(.useManagedText(true), revision: reopened.revision)
    }
    _ = try await syntheticText(second, revision: reopened.revision)

    let calls = await wire.recorded()
    #expect(calls.map(\.path) == ["/v1/mobile/session", "/v1/mobile/refresh", "/v1/mobile/text"])
    #expect(calls.dropFirst().first?.refresh == true && calls.dropFirst().first?.emptyBody == true)
    #expect(calls.last?.next == true && calls.last?.syntheticTextOnly == true)
    #expect(await direct.recorded().isEmpty)
}

@Test func managedInvalidResponsesAndRevokedSessionsSendNoExtraText() async throws {
    for failure in [302, 401, 429] {
        let wire = ManagedHTTPFixture([firstGrant, managedReply(failure), managedReply(401)])
        let direct = ManagedHTTPFixture([])
        let client = managedClient(wire, direct: direct, vault: ManagedVaultFixture(), clock: AIClockFixture())
        let active = try await enroll(client)
        await #expect(throws: (any Error).self) { _ = try await syntheticText(client, revision: active.revision) }
        let calls = await wire.recorded()
        #expect(calls.filter { $0.path == "/v1/mobile/text" }.count == 1)
        #expect(calls.filter { $0.path == "/v1/mobile/refresh" }.count <= (failure == 401 ? 1 : 0))
        if failure == 401 {
            let rejected = await client.snapshot()
            #expect(rejected.useManagedText && !rejected.managedSessionAvailable && !rejected.textReady)
            let personal = try await client.apply(.useManagedText(false), revision: rejected.revision)
            #expect(!personal.useManagedText && !personal.enabled && !personal.textReady)
            #expect(await wire.recorded().count == calls.count)
        }
        #expect(await direct.recorded().isEmpty)
    }
}

@Test func managedClearAllDisablesPersonalKeysEvenWhenDeleteFails() async throws {
    let vault = ManagedVaultFixture()
    let client = managedClient(ManagedHTTPFixture([firstGrant]), direct: ManagedHTTPFixture([]),
                               vault: vault, clock: AIClockFixture())
    let active = try await enroll(client)
    let keyed = try await client.apply(.add(vendor: .gemini, secret: AISecret("AQ.testOnlyFixture"),
                                            confirmed: true, base: "", model: ""), revision: active.revision)
    let enabled = try await client.apply(.enabled(true), revision: keyed.revision)
    #expect(enabled.ready && enabled.textReady)
    vault.failNextDelete()
    await #expect(throws: AIFailure(.storage)) {
        _ = try await client.apply(.clearAll, revision: enabled.revision)
    }
    let cleared = await client.snapshot()
    #expect(!cleared.enabled && !cleared.ready && !cleared.textReady && cleared.keyCounts.isEmpty)
    #expect(cleared.useManagedText && !cleared.managedSessionAvailable)
    _ = try await client.apply(.forgetManaged, revision: cleared.revision)
    #expect(try vault.read() == nil)
}

@Test func managedForgetClearsGrantAndInvalidatesPriorRevision() async throws {
    let wire = ManagedHTTPFixture([firstGrant])
    let direct = ManagedHTTPFixture([])
    let vault = ManagedVaultFixture()
    let clock = AIClockFixture()
    let client = managedClient(wire, direct: direct, vault: vault, clock: clock)
    let active = try await enroll(client)
    let forgotten = try await client.apply(.forgetManaged, revision: active.revision)
    #expect(!forgotten.managedSessionAvailable && !forgotten.textReady)
    await #expect(throws: (any Error).self) { _ = try await syntheticText(client, revision: active.revision) }
    let reopened = managedClient(wire, direct: direct, vault: vault, clock: clock)
    let state = await reopened.snapshot()
    #expect(!state.managedSessionAvailable && !state.textReady)
    #expect(try vault.read() == nil)
    #expect(await wire.recorded().map(\.path) == ["/v1/mobile/session"])
}

@Test func managedRoutesRejectDestinationChangesAndInvitesReadLocally() throws {
    let base = "https://speakly-gemini-probe-sg.onrender.com"
    let route = "/v1/mobile/text"
    #expect(ManagedTextChannel.isAllowedURL(try #require(URL(string: base + route))))
    for input in [
        "http://speakly-gemini-probe-sg.onrender.com" + route, base + ".evil.invalid" + route,
        base + ":443" + route, base + route + "?destination=other", base + route + "#fragment",
        base + route + "/", base + "/v1/mobile/../mobile/text", base + "/v1/mobile/%74ext",
        "https://tester@speakly-gemini-probe-sg.onrender.com" + route,
        base + "/v1/mobile/audio", base + "/speech"
    ] {
        #expect(!ManagedTextChannel.isAllowedURL(try #require(URL(string: input))))
    }
    let temp = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
    try FileManager.default.createDirectory(at: temp, withIntermediateDirectories: false)
    defer { try? FileManager.default.removeItem(at: temp) }
    let invite = temp.appendingPathComponent("synthetic.speaklyinvite")
    try Data((fixtureInvite + "\r\n").utf8).write(to: invite)
    let token = try ManagedInviteFile.read(invite)
    #expect(String(reflecting: token) == "<redacted>")

    let alias = temp.appendingPathComponent("alias.speaklyinvite")
    try FileManager.default.createSymbolicLink(at: alias, withDestinationURL: invite)
    #expect(throws: (any Error).self) { _ = try ManagedInviteFile.read(alias) }
    #expect(throws: (any Error).self) { _ = try ManagedInviteFile.read(try #require(URL(string: base + "/synthetic.speaklyinvite"))) }
    try Data((base + "/not-an-invitation").utf8).write(to: invite)
    #expect(throws: (any Error).self) { _ = try ManagedInviteFile.read(invite) }
}

@Test func managedSelectionLeavesBYOKAndItsRecordingGrantIndependent() async throws {
    let wire = ManagedHTTPFixture([firstGrant, geminiText])
    let direct = ManagedHTTPFixture([managedReply(200,
        ["candidates": [["content": ["parts": [["text": "Personal reply"]]]]]])])
    let client = managedClient(wire, direct: direct, vault: ManagedVaultFixture(), clock: AIClockFixture())
    let active = try await enroll(client)
    let keyed = try await client.apply(.add(vendor: .gemini, secret: AISecret("AQ.testOnlyFixture"),
                                            confirmed: true, base: "", model: ""), revision: active.revision)
    let withDirect = try await client.apply(.enabled(true), revision: keyed.revision)
    #expect(withDirect.useManagedText && withDirect.ready && withDirect.textReady)
    let separate = try #require(CloudApproval(state: withDirect, confirmed: true))
    #expect(separate.primary == .gemini && !separate.allowGroq)
    _ = try await syntheticText(client, revision: withDirect.revision)
    let byok = try await client.apply(.useManagedText(false), revision: withDirect.revision)
    #expect(byok.ready && byok.textReady && byok.destination == "generativelanguage.googleapis.com")
    let result = try await syntheticText(client, revision: byok.revision)
    #expect(result.text == "Personal reply")
    #expect(await wire.recorded().map(\.path) == ["/v1/mobile/session", "/v1/mobile/text"])
    let requests = await direct.recorded()
    #expect(requests.count == 1 && requests.first?.noProviderKey == false)
}

@Test func managedExpiredGrantNeverSilentlySwitchesToPersonalKeys() async throws {
    // One isolated vault per path: an explicit choice must persist on the next
    // launch, without erasing the stored selection needed to test the other path.
    for reopen in [false, true] {
        let wire = ManagedHTTPFixture([firstGrant])
        let direct = ManagedHTTPFixture([])
        let vault = ManagedVaultFixture()
        let clock = AIClockFixture()
        let client = managedClient(wire, direct: direct, vault: vault, clock: clock)
        _ = try await enroll(client, allowGroq: true)
        try await clock.sleep(milliseconds: 604_801_000)
        let session = reopen ? managedClient(wire, direct: direct, vault: vault, clock: clock) : client
        let before = await session.snapshot()
        let keyed = try await session.apply(.add(vendor: .gemini, secret: AISecret("AQ.testOnlyFixture"),
                                                confirmed: true, base: "", model: ""), revision: before.revision)
        let backup = try await session.apply(.add(vendor: .groq, secret: AISecret("gsk_testOnlyFixture"),
                                                 confirmed: true, base: "", model: ""), revision: keyed.revision)
        let enabled = try await session.apply(.enabled(true), revision: backup.revision)
        let after = try await session.apply(.recordingFallback(true), revision: enabled.revision)
        #expect(after.ready && after.useManagedText && !after.textReady && !after.managedSessionAvailable)
        await #expect(throws: AIFailure(.managedInvite)) {
            _ = try await syntheticText(session, revision: after.revision)
        }

        let action: AIChange = reopen ? .forgetManaged : .useManagedText(false)
        let personal = try await session.apply(action, revision: after.revision)
        #expect(!personal.useManagedText && !personal.managedAllowGroq && !personal.managedSessionAvailable)
        #expect(personal.enabled && personal.textReady && personal.textDestination == after.destination)
        #expect(personal.keyCounts == after.keyCounts && personal.recordingFallback && !personal.textFallback)
        await #expect(throws: AIFailure(.cancelled)) {
            _ = try await syntheticText(session, revision: after.revision)
        }
        let next = await managedClient(wire, direct: direct, vault: vault, clock: clock).snapshot()
        #expect(!next.useManagedText && !next.managedSessionAvailable && !next.enabled)
        #expect(try vault.read() == nil)
        #expect(await direct.recorded().isEmpty)
        #expect(await wire.recorded().map(\.path) == ["/v1/mobile/session"])
    }

    // The screen may still display the active switch after the clock crosses
    // expiry. Tapping it off must not require a second tap or a network refresh.
    let wire = ManagedHTTPFixture([firstGrant])
    let direct = ManagedHTTPFixture([])
    let clock = AIClockFixture()
    let client = managedClient(wire, direct: direct, vault: ManagedVaultFixture(), clock: clock)
    let displayed = try await enroll(client)
    try await clock.sleep(milliseconds: 604_801_000)
    let personal = try await client.apply(.useManagedText(false), revision: displayed.revision)
    #expect(!personal.useManagedText && !personal.managedSessionAvailable && !personal.textReady)
    #expect(await direct.recorded().isEmpty)
    #expect(await wire.recorded().map(\.path) == ["/v1/mobile/session"])
}

@Test func enteredTesterCodeRestoresAfterLongIdleAndTransientFailureWithoutRepeatingEnrollment() async throws {
    let vault = ManagedVaultFixture(), direct = ManagedHTTPFixture([]), clock = AIClockFixture()
    let durable = managedReply(200, ["token": fixtureAccess, "expiresAt": 1_700_000_900,
                                     "refreshToken": fixtureRefresh, "enrollment": "tester-v1"])
    let later = 1_700_000_000 + 400 * 86_400
    let wire = ManagedHTTPFixture([durable, managedReply(503), managedReply(200, ["token": fixtureNext, "expiresAt": later + 86_400]),
                                   managedReply(200, ["token": fixtureNext, "expiresAt": later + 900]),
                                   geminiText, managedReply(401)])
    let initial = managedClient(wire, direct: direct, vault: vault, clock: clock)
    let before = await initial.snapshot()
    let code = try ManagedInviteFile.entered(" \t" + fixtureInvite + "\r\n")
    let active = try await initial.activateManagedInvite(code, allowGroq: false, revision: before.revision)
    #expect(active.textReady && active.managedEnrollmentPersistent && !active.ready)
    #expect(CloudApproval(state: active, confirmed: true) == nil)
    let saved = try #require(try vault.read())
    #expect(saved.range(of: Data(fixtureInvite.utf8)) == nil)
    try await clock.sleep(milliseconds: 400 * 86_400_000)
    let reopened = managedClient(wire, direct: direct, vault: vault, clock: clock)
    let idle = await reopened.snapshot()
    #expect(idle.textReady && idle.managedEnrollmentPersistent && idle.useManagedText)
    #expect(await wire.recorded().map(\.path) == ["/v1/mobile/session"])
    await #expect(throws: AIFailure(.unavailable, status: 503)) { _ = try await syntheticText(reopened, revision: idle.revision) }
    #expect((await reopened.snapshot()).managedSessionAvailable)
    await #expect(throws: AIFailure(.schema)) { _ = try await syntheticText(reopened, revision: idle.revision) }
    #expect((await reopened.snapshot()).managedSessionAvailable)
    let result = try await syntheticText(reopened, revision: idle.revision)
    #expect(result.provider == .gemini)
    try await clock.sleep(milliseconds: 901_000)
    await #expect(throws: AIFailure(.managedInvite, status: 401)) { _ = try await syntheticText(reopened, revision: idle.revision) }
    let revoked = await reopened.snapshot()
    #expect(!revoked.textReady && !revoked.managedEnrollmentPersistent && revoked.useManagedText)
    let afterRelaunch = await managedClient(wire, direct: direct, vault: vault, clock: clock).snapshot()
    #expect(afterRelaunch.useManagedText && !afterRelaunch.textReady)
    let tombstone = try #require(try vault.read())
    #expect(tombstone.range(of: Data(fixtureRefresh.utf8)) == nil)
    #expect(await wire.recorded().map(\.path) == ["/v1/mobile/session","/v1/mobile/refresh","/v1/mobile/refresh",
                                                   "/v1/mobile/refresh","/v1/mobile/text","/v1/mobile/refresh"])
    #expect(await direct.recorded().isEmpty)
}

private func checkTesterEntrySyntaxAndActivation() async throws {
    let label = "TESTER_KEY="
    #expect(ManagedInviteFile.format(of: " \t") == .empty)
    #expect(ManagedInviteFile.format(of: label) == .incomplete(0))
    #expect(ManagedInviteFile.format(of: "short") == .incomplete(5))
    #expect(ManagedInviteFile.format(of: label + "A-_9") == .incomplete(4))
    let invalid = [label + fixtureInvite + "=", "tester_key=" + fixtureInvite,
                   label + " " + fixtureInvite, "export " + label + fixtureInvite, label + "⟨" + fixtureInvite + "⟩",
                   label + "\u{301}" + fixtureInvite, label + "\n" + fixtureInvite, "TESTER_KEY=" + fixtureInvite,
                   label + fixtureInvite + "\n" + label + fixtureInvite, fixtureInvite + "\u{a0}",
                   String(repeating: " ", count: ManagedInviteFile.maximumEntryBytes) + fixtureInvite]
    for raw in invalid {
        #expect(ManagedInviteFile.format(of: raw) == .invalid)
        #expect(throws: AIFailure(.managedInvite)) { _ = try ManagedInviteFile.entered(raw) }
    }
    #expect(throws: AIFailure(.managedInvite)) { _ = try ManagedInviteFile.entered(label + "short") }
    struct Offline: AIHTTPTransport {
        let code: URLError.Code
        func send(_ request: URLRequest) async throws -> AIHTTPReply { throw URLError(code) }
    }
    for (code, kind): (URLError.Code, AIFailure.Kind) in [(.notConnectedToInternet, .network), (.timedOut, .timeout)] {
        let direct = ManagedHTTPFixture([]), vault = ManagedVaultFixture()
        let client = PersonalAI(transport: direct, clock: AIClockFixture(),
                                managed: ManagedTextChannel(transport: Offline(code: code), vault: vault))
        let initial = await client.snapshot()
        let parsed = try ManagedInviteFile.entered(label + fixtureInvite)
        await #expect(throws: AIFailure(kind)) {
            _ = try await client.activateManagedInvite(parsed, allowGroq: false, revision: initial.revision)
        }
        #expect(!(await client.snapshot()).managedSessionAvailable)
        #expect(try vault.read() == nil)
        #expect(await direct.recorded().isEmpty)
    }
    for raw in [fixtureInvite, " \t" + label + fixtureInvite + "\r\n"] {
        let wire = ManagedHTTPFixture([managedReply(401, ["error": "untrusted diagnostic"]), firstGrant])
        let direct = ManagedHTTPFixture([]), vault = ManagedVaultFixture()
        let client = managedClient(wire, direct: direct, vault: vault, clock: AIClockFixture())
        let initial = await client.snapshot()
        #expect(ManagedInviteFile.format(of: raw) == .complete)
        let parsed = try ManagedInviteFile.entered(raw)
        #expect(String(reflecting: parsed) == "<redacted>")
        #expect(await wire.recorded().isEmpty)
        #expect(!initial.managedSessionAvailable && !initial.textReady)
        await #expect(throws: AIFailure(.managedInvite, status: 401)) {
            _ = try await client.activateManagedInvite(parsed, allowGroq: false, revision: initial.revision)
        }
        let rejected = await client.snapshot()
        #expect(!rejected.managedSessionAvailable && !rejected.textReady)
        #expect(try vault.read() == nil)
        let active = try await client.activateManagedInvite(parsed, allowGroq: false, revision: rejected.revision)
        #expect(active.managedSessionAvailable && active.useManagedText && active.textReady)
        #expect(!active.managedEnrollmentPersistent && !active.managedAllowGroq && !active.ready)
        #expect(CloudApproval(state: active, confirmed: true) == nil)
        let calls = await wire.recorded()
        #expect(calls.count == 2 && calls.allSatisfy { $0.path == "/v1/mobile/session" && $0.inviteOnly && $0.anonymous })
        #expect(await direct.recorded().isEmpty)
    }
}

@Test func missingOrAmbiguousEnrollmentDoesNotBecomePermanentAndTypedSecretsStayLocal() async throws {
    try await checkTesterEntrySyntaxAndActivation()
    for raw in ["", String(repeating: "I", count: 42), fixtureInvite + "x", "https://example.invalid/" + fixtureInvite,
                fixtureInvite + "\u{200b}", fixtureInvite + " " + fixtureInvite, String(repeating: " ", count: 125) + fixtureInvite] {
        #expect(throws: AIFailure(.managedInvite)) { _ = try ManagedInviteFile.entered(raw) }
    }
    #expect(String(reflecting: try ManagedInviteFile.entered(fixtureInvite)) == "<redacted>")
    let base: [String: any Sendable] = ["token": fixtureAccess, "expiresAt": 1_700_000_900, "refreshToken": fixtureRefresh]
    let variants: [[String: any Sendable]] = [[:], ["enrollment": "unknown"], ["enrollment": "tester-v1", "refreshExpiresAt": 1_700_604_800],
                                             ["enrollment": "tester-v1", "expiresAt": 1_700_086_400]]
    for fields in variants {
        let wire = ManagedHTTPFixture([managedReply(200, base.merging(fields) { _, new in new })])
        let vault = ManagedVaultFixture(), direct = ManagedHTTPFixture([])
        let client = managedClient(wire, direct: direct, vault: vault, clock: AIClockFixture())
        await #expect(throws: (any Error).self) { _ = try await enroll(client) }
        #expect(!(await client.snapshot()).textReady)
        #expect(try vault.read() == nil)
        #expect(await direct.recorded().isEmpty)
    }
}

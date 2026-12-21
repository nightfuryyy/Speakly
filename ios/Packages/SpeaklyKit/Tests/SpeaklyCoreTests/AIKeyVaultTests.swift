import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif
import SpeaklyCore
@testable import SpeaklyServices
import Testing

private struct NoProvider: AIHTTPTransport {
    func send(_ request: URLRequest) async throws -> AIHTTPReply {
        Issue.record("Unexpected provider call")
        throw AIFailure(.permission)
    }
}

// Test-only. In-memory fixture; every access to records and failure mode is locked.
private final class MemoryAIKeys: AIKeyVault, @unchecked Sendable {
    private let lock = NSLock()
    private var records = [AIVendor: Data]()
    private var error = false
    func refuse(_ flag: Bool) { lock.withLock { error = flag } }
    func read(_ vendor: AIVendor) throws -> Data? {
        try lock.withLock {
            if error { throw AIFailure(.storage) }
            return records[vendor]
        }
    }
    func store(_ data: Data, for vendor: AIVendor) throws {
        try lock.withLock {
            if error { throw AIFailure(.storage) }
            records[vendor] = data
        }
    }
    func delete(_ vendor: AIVendor) throws {
        try lock.withLock {
            if error { throw AIFailure(.storage) }
            records[vendor] = nil
        }
    }
}

@discardableResult
private func editKeys(_ ai: PersonalAI, _ command: AIChange) async throws -> AIState {
    let revision = await ai.snapshot().revision
    return try await ai.apply(command, revision: revision)
}

private func vaultKey(_ provider: AIVendor, name: String = "sample") -> AIChange {
    let prefix = provider == .gemini ? "AQ." : "gsk_"
    return .add(vendor: provider, secret: AISecret(prefix + name), confirmed: true, base: "", model: "")
}

@Test func saveKeysPerProviderWithoutSavingAIOrSharingPermissions() async throws {
    let vault = MemoryAIKeys()
    let first = PersonalAI(transport: NoProvider(), vault: vault)
    try await editKeys(first, vaultKey(.gemini))
    try await editKeys(first, vaultKey(.groq))
    try await editKeys(first, .enabled(true))
    try await editKeys(first, .textFallback(true))
    try await editKeys(first, .recordingFallback(true))
    #expect(try vault.read(.gemini) == nil)
    #expect(try vault.read(.groq) == nil)
    try await editKeys(first, .remember(.gemini, true))
    try await editKeys(first, vaultKey(.gemini, name: "another"))
    let second = PersonalAI(transport: NoProvider(), vault: vault)
    let restored = await second.snapshot()
    #expect(restored.keyCounts[.gemini] == 2)
    #expect(restored.keyCounts[.groq] == nil)
    #expect(restored.remembered == [.gemini])
    #expect(!restored.ready && !restored.enabled && !restored.textFallback && !restored.recordingFallback)
    try await editKeys(second, .remove(vendor: .gemini, index: 1))
    let third = PersonalAI(transport: NoProvider(), vault: vault)
    let retained = await third.snapshot()
    #expect(retained.keyCounts[.gemini] == 1)
    let reduced = try await editKeys(third, .remember(.gemini, false))
    #expect(reduced.keyCounts[.gemini] == 1 && reduced.remembered.isEmpty)
    #expect(try vault.read(.gemini) == nil)
}

@Test func uncertainRemovalDisablesAndQuarantinesKeys() async throws {
    let vault = MemoryAIKeys()
    let ai = PersonalAI(transport: NoProvider(), vault: vault)
    try await editKeys(ai, vaultKey(.gemini))
    try await editKeys(ai, .enabled(true))
    try await editKeys(ai, .remember(.gemini, true))
    vault.refuse(true)
    do {
        try await editKeys(ai, .remove(vendor: .gemini, index: 0))
        Issue.record("Removal should be reported as uncertain")
    } catch let failure as AIFailure { #expect(failure.kind == .storage) }
    let state = await ai.snapshot()
    #expect(!state.enabled && !state.ready && state.keyCounts.isEmpty)
    #expect(state.locked == [.gemini])
    vault.refuse(false)
    let removed = try await editKeys(ai, .discardLocked(.gemini))
    #expect(removed.locked.isEmpty)
    #expect(try vault.read(.gemini) == nil)
}

@Test func restoreRevalidatesOriginsAndLimits() async throws {
    let vault = MemoryAIKeys()
    let record = AIKeyRecord(version: 1, vendor: "compatible", origin: "wrong.example",
                             base: "https://api.deepseek.com", model: "test/model", values: ["mock"])
    try vault.store(JSONEncoder().encode(record), for: .compatible)
    try vault.store(Data(count: AIKeyRecord.limit + 1), for: .groq)
    let session = PersonalAI(transport: NoProvider(), vault: vault)
    let settings = await session.snapshot()
    #expect(settings.keyCounts.isEmpty)
    #expect(settings.locked == [.compatible, .groq])
    let after = try await editKeys(session, .clearAll)
    #expect(after.locked.isEmpty && after.remembered.isEmpty)
    #expect(try vault.read(.groq) == nil)
    #expect(try vault.read(.compatible) == nil)
}

// Test-only activation preference.
private final class MemoryActivation: AIActivationStore, @unchecked Sendable {
    private let lock = NSLock()
    private var saved: (enabled: Bool, primary: AIVendor)?
    func read() -> (enabled: Bool, primary: AIVendor)? { lock.withLock { saved } }
    func write(enabled: Bool, primary: AIVendor) { lock.withLock { saved = (enabled, primary) } }
}

@Test func relaunchRestoresOnlyTheAISwitchAndProviderWithOpenedKeys() async throws {
    let vault = MemoryAIKeys()
    let activation = MemoryActivation()
    let first = PersonalAI(transport: NoProvider(), vault: vault, activation: activation)
    try await editKeys(first, vaultKey(.gemini))
    try await editKeys(first, vaultKey(.groq))
    try await editKeys(first, .remember(.gemini, true))  // Only remembered keys reach the Keychain.
    try await editKeys(first, .enabled(true))
    try await editKeys(first, .textFallback(true))

    let second = await PersonalAI(transport: NoProvider(), vault: vault, activation: activation).snapshot()
    #expect(second.enabled && second.primary == .gemini)
    #expect(!second.textFallback && !second.recordingFallback && second.voice == nil)

    let third = PersonalAI(transport: NoProvider(), vault: vault, activation: activation)
    try await editKeys(third, .enabled(false))
    #expect(await PersonalAI(transport: NoProvider(), vault: vault, activation: activation).snapshot().enabled == false)

    // A saved provider whose keys did not open never turns AI on.
    activation.write(enabled: true, primary: .compatible)
    #expect(await PersonalAI(transport: NoProvider(), vault: vault, activation: activation).snapshot().enabled == false)
}

@Test func retiredGeminiModelKeepsSavedKeys() async throws {
    let vault = MemoryAIKeys()
    let record = AIKeyRecord(version: 1, vendor: "gemini", origin: "generativelanguage.googleapis.com",
                             base: "", model: "gemini-retired-model", values: ["AQ.sample"])
    try vault.store(JSONEncoder().encode(record), for: .gemini)
    let state = await PersonalAI(transport: NoProvider(), vault: vault).snapshot()
    #expect(state.keyCounts[.gemini] == 1)
    #expect(!state.locked.contains(.gemini))
    #expect(state.geminiModel == AIContract.gemini[0])

    let moved = AIKeyRecord(version: 1, vendor: "gemini", origin: "evil.example",
                            base: "", model: "gemini-retired-model", values: ["AQ.sample"])
    try vault.store(JSONEncoder().encode(moved), for: .gemini)
    #expect(await PersonalAI(transport: NoProvider(), vault: vault).snapshot().locked.contains(.gemini))
}

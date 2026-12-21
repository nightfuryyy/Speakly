import Foundation
import SpeaklyCore
#if os(iOS)
import Security
#endif

protocol AIKeyVault: Sendable {
    func read(_ vendor: AIVendor) throws -> Data?
    func store(_ data: Data, for vendor: AIVendor) throws
    func delete(_ vendor: AIVendor) throws
}

/// The AI on/off switch and the chosen provider, like the web keeps AI on while keys exist.
/// Never keys, cross-provider consent (fallbacks), voice or quota state.
protocol AIActivationStore: Sendable {
    func read() -> (enabled: Bool, primary: AIVendor)?
    func write(enabled: Bool, primary: AIVendor)
}

/// Private to this service. Its encoding is never accepted as a backup or a
/// learner file. No AI activation, cross-provider consent or quota flags persist here.
struct AIKeyRecord: Codable, CustomStringConvertible, CustomDebugStringConvertible, CustomReflectable {
    var description: String { "<redacted>" }
    var debugDescription: String { description }
    var customMirror: Mirror { Mirror(self, children: EmptyCollection<(label: String?, value: Any)>()) }
    let version: Int
    let vendor: String
    let origin: String
    let base: String
    let model: String
    let values: [String]
    static let limit = 3_584

    static func seal(_ credentials: [AICredential], for vendor: AIVendor, state: AIState) throws -> Data {
        let target = try AITarget(vendor: vendor, state: state)
        guard !credentials.isEmpty, credentials.allSatisfy({ $0.origin == target.origin }) else {
            throw AIFailure(.storage)
        }
        let record = AIKeyRecord(version: 1, vendor: vendor.rawValue, origin: target.origin,
                                 base: vendor == .compatible ? target.base : "", model: target.model,
                                 values: credentials.map { $0.secret.raw })
        let bytes = try JSONEncoder().encode(record)
        guard bytes.count <= limit else { throw AIFailure(.storageSize) }
        return bytes
    }

    static func open(_ data: Data, for vendor: AIVendor, state: inout AIState) throws -> [AICredential] {
        guard data.count <= limit, let record = try? JSONDecoder().decode(Self.self, from: data),
              record.version == 1, record.vendor == vendor.rawValue, !record.values.isEmpty,
              record.values.count <= ((vendor == .gemini || vendor == .groq) ? 100 : 1),
              Set(record.values).count == record.values.count else { throw AIFailure(.storage) }
        var next = state
        if vendor == .compatible {
            next.compatibleBase = record.base
            next.compatibleModel = record.model
        }
        // An update may retire a model. Keep the keys and move to the current default model.
        if vendor == .gemini {
            next.geminiModel = AIContract.gemini.contains(record.model) ? record.model : AIContract.gemini[0]
        }
        let target = try AITarget(vendor: vendor, state: next)
        let appChosenModel = vendor == .gemini || vendor == .groq || vendor == .router
        guard target.origin == record.origin, target.model == record.model || appChosenModel,
              (vendor == .compatible ? target.base : "") == record.base,
              record.values.allSatisfy({ credential in
                  AIContract.accepts(credential, vendor: vendor, base: target.base) &&
                      !record.base.contains(credential) && !record.model.contains(credential)
              }) else { throw AIFailure(.storage) }
        state = next
        return record.values.map { AICredential(origin: target.origin, secret: AISecret($0)) }
    }
}

#if os(iOS)
struct DeviceAIActivation: AIActivationStore {
    private let key = "speakly.ai.personal.activation"
    func read() -> (enabled: Bool, primary: AIVendor)? {
        guard let raw = UserDefaults.standard.dictionary(forKey: key),
              let enabled = raw["enabled"] as? Bool, let name = raw["primary"] as? String,
              let primary = AIVendor(rawValue: name) else { return nil }
        return (enabled, primary)
    }
    func write(enabled: Bool, primary: AIVendor) {
        UserDefaults.standard.set(["enabled": enabled, "primary": primary.rawValue], forKey: key)
    }
}

struct DeviceAIKeyVault: AIKeyVault {
    private let area = DeviceSecretArea(service: "com.nightfuryyy.speakly.ios.personal-ai.v1")
    func read(_ vendor: AIVendor) throws -> Data? { try area.read(vendor.rawValue) }
    func store(_ data: Data, for vendor: AIVendor) throws { try area.store(data, account: vendor.rawValue) }
    func delete(_ vendor: AIVendor) throws { try area.delete(vendor.rawValue) }
}

struct DeviceSecretArea {
    let service: String
    private func query(_ account: String) -> [String: Any] {
        [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecAttrSynchronizable as String: false
        ]
    }

    func read(_ account: String) throws -> Data? {
        var find = query(account)
        find[kSecMatchLimit as String] = kSecMatchLimitOne
        find[kSecReturnData as String] = true
        var result: CFTypeRef?
        let code = SecItemCopyMatching(find as CFDictionary, &result)
        if code == errSecItemNotFound { return nil }
        guard code == errSecSuccess, let data = result as? Data else { throw AIFailure(.storage) }
        return data
    }

    func store(_ data: Data, account: String) throws {
        let target = query(account)
        let values: [String: Any] = [
            kSecValueData as String: data,
            kSecAttrAccessible as String: kSecAttrAccessibleWhenUnlockedThisDeviceOnly
        ]
        let status = SecItemUpdate(target as CFDictionary, values as CFDictionary)
        if status == errSecSuccess { return }
        guard status == errSecItemNotFound else { throw AIFailure(.storage) }
        let item = target.merging(values) { _, new in new }
        guard SecItemAdd(item as CFDictionary, nil) == errSecSuccess else { throw AIFailure(.storage) }
    }

    func delete(_ account: String) throws {
        let status = SecItemDelete(query(account) as CFDictionary)
        guard status == errSecSuccess || status == errSecItemNotFound else { throw AIFailure(.storage) }
    }
}
#endif

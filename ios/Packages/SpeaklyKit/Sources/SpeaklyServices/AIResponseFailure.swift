import Foundation
import SpeaklyCore

extension AIHTTPReply {
    /// Derive only closed diagnostics. Never persist/return raw provider errors.
    func failure(model: String, now: Date) -> AIFailure {
        if (300..<400).contains(status) { return AIFailure(.redirect) }
        guard (400..<600).contains(status), data.count <= 512 * 1024 else { return AIFailure(.schema) }
        let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any]
        let err = obj?["error"] as? [String: Any] ?? [:]
        let details = err["details"] as? [[String: Any]] ?? []
        let message = String((err["message"] as? String ?? "").prefix(4096)).lowercased()
        let reasons = [err["reason"], err["code"], err["status"]] + details.map { $0["reason"] }
        let codes = Set(reasons.compactMap { ($0 as? String)?.uppercased() })
        let violations = details.flatMap { $0["violations"] as? [[String: Any]] ?? [] }
        let quota = [message] + codes.map { $0.lowercased() } +
            violations.compactMap { ($0["quotaId"] as? String)?.lowercased() }
        let kind: AIFailure.Kind
        if status == 401 || codes.contains("KEY") ||
            codes.contains(where: { $0.hasPrefix("API_KEY_") || $0 == "UNAUTHENTICATED" }) ||
            message.contains("api key not valid") || message.contains("api_key_invalid") {
            kind = .key
        } else if status == 402 ||
                    !codes.isDisjoint(with: ["BILLING", "BILLING_REQUIRED", "BILLING_NOT_ENABLED", "BILLING_DISABLED"]) ||
                    message.range(of: #"billing (?:must be enabled|is not enabled|is disabled|is required)|(?:enable|activate|set up) billing|paid (?:plan|tier) (?:is )?required"#, options: .regularExpression) != nil {
            kind = .billing
        } else if [400, 403].contains(status) && (codes.contains("REGION") ||
                    codes.contains(where: {
                        $0.range(of: #"^(?:(?:USER_|CALLER_|API_)?(?:LOCATION|REGION|COUNTRY)_NOT_SUPPORTED|UNSUPPORTED_(?:LOCATION|REGION|COUNTRY)|GEO(?:GRAPHIC)?_RESTRICTION)$"#, options: .regularExpression) != nil
                    }) ||
                    message.range(of: #"\b(?:user|caller|request)\s+(?:location|region|country)\s+is\s+(?:not supported|unsupported)\b|\b(?:api|model|service)\s+(?:use\s+)?is\s+not\s+(?:available|supported)\s+(?:in|from)\s+(?:your|this|the caller['’]s)\s+(?:location|region|country)\b"#, options: .regularExpression) != nil) {
            kind = .region
        } else if status == 403 || !codes.isDisjoint(with: ["PERMISSION", "PERMISSION_DENIED"]) {
            kind = .permission
        } else if status == 404 || codes.contains("MODEL") {
            kind = .model
        } else if status == 413 || !codes.isDisjoint(with: ["AUDIO", "DURATION", "SAMPLE_RATE"]) {
            kind = .audio
        } else if status == 400 || codes.contains("SCHEMA") {
            kind = .schema
        } else if status == 429 {
            kind = .quota
        } else {
            kind = .unavailable
        }
        let scope: AIFailure.Scope
        if status == 429 && quota.contains(where: {
            $0.range(of: #"^rate limit$|billing.?(account|disabled)|spend.(based|limit)|per.?account|account.wide"#, options: .regularExpression) != nil
        }) {
            scope = .global
        } else if status == 503 || (!violations.isEmpty && violations.allSatisfy({
            ($0["quotaDimensions"] as? [String: Any])?["model"] as? String == model
        })) {
            scope = .model
        } else {
            scope = .project
        }

        var delays = [Double]()
        if let raw = retryAfter?.trimmingCharacters(in: .whitespacesAndNewlines), raw.utf8.count <= 128 {
            if let seconds = Double(raw) { delays.append(seconds) }
            else {
                let format = DateFormatter()
                format.locale = Locale(identifier: "en_US_POSIX")
                format.timeZone = TimeZone(secondsFromGMT: 0)
                format.dateFormat = "EEE, dd MMM yyyy HH:mm:ss z"
                if let date = format.date(from: raw) { delays.append(date.timeIntervalSince(now)) }
            }
        }
        for detail in details {
            guard let value = detail["retryDelay"] as? String,
                  value.hasSuffix("s"), let seconds = Double(value.dropLast()) else { continue }
            delays.append(seconds)
        }
        if let range = message.range(of: #"(?:retry in|try again in)\s+[0-9]+(?:\.[0-9]+)?s"#, options: .regularExpression),
           let amount = message[range].split(separator: " ").last,
           let value = Double(amount.dropLast()) { delays.append(value) }
        let seconds = delays.filter { $0 >= 0 && $0.isFinite }.max()
            .map { Int(ceil(min(31_536_000, max(1, $0)))) }
        let fallback: Int? = status == 429 ? 60 : (status == 503 ? 5 : nil)
        return AIFailure(kind, status: status, retrySeconds: seconds ?? fallback, scope: scope)
    }
}

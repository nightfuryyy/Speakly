import Foundation
import Testing
@testable import SpeaklyCore

/// Synthetic v60 response fixtures. No account, credentials or network transport.
struct NativeProgressContractTests {
    private typealias Contract = NativeProgressContract
    private typealias Object = [String: Any]
    private let scope = String(repeating: "a", count: 64)
    private let revision = "00000000-0000-4000-8000-000000000000"

    private func encode(_ object: Object) throws -> Data {
        try JSONSerialization.data(withJSONObject: object, options: [.withoutEscapingSlashes])
    }

    private func snapshot(_ data: Object) throws -> Data {
        try encode(["scope": scope, "revision": revision, "data": data])
    }

    private func accepted(_ data: Data) -> Bool {
        do {
            _ = try Contract.read(data)
            return true
        } catch {
            return false
        }
    }

    @Test func localOnlyOnEveryOS() {
        #expect(!NativeAccountGate.canSignIn)
        #expect(!NativeAccountGate.canSync)
        for english in [false, true] {
            let old = NativeAccountGate.message(english: english, supportsCallback: false)
            let recent = NativeAccountGate.message(english: english, supportsCallback: true)
            #expect(old.contains("17.4"))
            #expect(old != recent)
            for copy in [old, recent] {
                #expect(copy.contains(english ? "Nothing is queued" : "Không có dữ liệu chờ"))
                #expect(copy.contains(english ? "Review" : "Ôn tập"))
            }
        }
    }

    @Test func readCapabilitiesWithoutCreatingAnAccount() throws {
        guard case .disabled = try Contract.read(encode(["status": "disabled"])),
              case .signInRequired = try Contract.read(encode(["status": "sign-in"])) else {
            Issue.record("An unavailable server and an anonymous session have different status.")
            return
        }
        let data = try encode(["scope": scope, "revision": NSNull(), "data": NSNull()])
        guard case .empty(let cursor) = try Contract.read(data) else {
            Issue.record("An empty remote store must not trigger a restore or initial upload.")
            return
        }
        #expect(cursor.scope == scope)
        #expect(cursor.revision == nil)
    }

    @Test func rejectsInvalidOrAmbiguousEnvelope() throws {
        let failures: [Object] = [
            ["status": "enabled"],
            ["status": "disabled", "scope": scope],
            ["scope": scope, "revision": NSNull()],
            ["scope": scope, "data": NSNull()],
            ["scope": scope, "revision": revision, "data": NSNull()],
            ["scope": scope, "revision": NSNull(), "data": ["speakly-rate": 1]],
            ["scope": scope.uppercased(), "revision": NSNull(), "data": NSNull()],
            ["scope": scope + "\n", "revision": NSNull(), "data": NSNull()],
            ["scope": scope, "revision": revision, "data": ["speakly-rate": 1], "extra": true],
            ["scope": scope, "revision": "00000000-0000-3000-8000-000000000000",
             "data": ["speakly-rate": 1]],
            ["scope": scope, "revision": "00000000-0000-4000-C000-000000000000",
             "data": ["speakly-rate": 1]],
        ]
        for object in failures {
            let bytes = try encode(object)
            #expect(!accepted(bytes))
        }
        #expect(!accepted(Data("<html>".utf8)))
        #expect(!accepted(Data(repeating: 32, count: Contract.limit + 257)))
    }

    @Test func exactlySevenProgressGroups() throws {
        let bytes = try snapshot([
            "speakly-stats": ["days": ["2026-1-2": 1], "done": ["0-0"]] as Object,
            "speakly-stars": ["0-0"],
            "speakly-review": ["0-0": ["days": 1, "dueAt": 1767225600000]],
            "speakly-rate": 0.75,
            "speakly-dictation": [["score": 95, "dialogue": true] as Object],
            "speakly-drills": ["speaking-1#2"],
            "speakly-five-minute": [
                "active": ["id": "new1", "step": 2] as Object,
                "paused": [["id": "old", "step": 1] as Object],
                "reviews": ["new1": "2026-01-04"],
                "intervals": ["new1": 2],
            ] as Object,
        ])
        guard case .snapshot(let cursor, let backup) = try Contract.read(bytes) else {
            Issue.record("Valid v60 fixture was not recognized.")
            return
        }
        #expect(cursor.scope == scope)
        #expect(cursor.revision == revision)
        #expect(backup.includedGroups.count == 7)
        #expect(Set(backup.includedGroups) == Contract.groups)
        #expect(backup.skippedGroupCount == 0)
        #expect(!NativeAccountGate.canSync)
    }

    @Test func privateAndMalformedGroupsRejectTheWholeSnapshot() throws {
        let failures: [Object] = [
            [:], ["speakly-rate": true], ["speakly-dictation": [["score": 95, "dialogue": 1]]],
            ["speakly-rate": 1, "speakly-interview-profile": ["role": "example"]],
            ["speakly-rate": 1, "speakly-flashcards": []],
            ["speakly-rate": 1, "speakly-library-filters": ["level": "B1"]],
            ["speakly-rate": 1, "speakly-dictation-mistakes": []],
            ["speakly-rate": 1, "unknown": "example"],
            ["speakly-drills": ["title with spaces"]],
            ["speakly-drills": ["Uppercase"]],
            ["speakly-drills": ["one#10000"]],
            ["speakly-five-minute": ["reviews": ["Mixed": "2026-01-01"]]],
            ["speakly-five-minute": ["reviews": [:] as Object, "intervals": ["A": 1]] as Object],
            ["speakly-five-minute": [
                "reviews": [:] as Object, "active": ["id": "A", "step": 0] as Object,
            ] as Object],
            ["speakly-five-minute": [
                "reviews": [:] as Object, "paused": [["id": "A", "step": 0] as Object],
            ] as Object],
        ]
        for object in failures {
            let bytes = try snapshot(object)
            #expect(!accepted(bytes))
        }
    }

    @Test func compactDataLimitExcludesEnvelope() throws {
        let base = Array(repeating: String(repeating: "a", count: 120), count: 798)
        for n in [9, 10, 11] {
            let ids = base + [String(repeating: "a", count: 114), String(repeating: "a", count: n)]
            let data: Object = ["speakly-drills": ids]
            let compact = try encode(data)
            let bytes = try snapshot(data)
            #expect(compact.count == Contract.limit + n - 10)
            #expect(accepted(bytes) == (n <= 10))
        }
    }

    @Test func conflictsAndRateLimitsAreNotAutomaticRetries() {
        #expect(Contract.stop(status: 401, reason: "sign_in_required") == .separateAccounts)
        #expect(Contract.stop(status: 409, reason: "account_changed") == .separateAccounts)
        #expect(Contract.stop(status: 409, reason: "revision_changed") == .reviewLatest)
        #expect(Contract.stop(status: 429, reason: "busy") == .wait)
        for status in [400, 403, 409, 502, 503, 504] {
            #expect(Contract.stop(status: status, reason: "unknown") == .unavailable)
        }
    }
}

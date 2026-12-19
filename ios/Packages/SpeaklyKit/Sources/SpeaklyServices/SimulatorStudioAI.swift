#if DEBUG && targetEnvironment(simulator) && !INSTALL_A
import Foundation
import SpeaklyCore

private final class SimulatorEnrollmentVault: ManagedTokenVault, @unchecked Sendable {
    private let lock = NSLock()
    private var bytes: Data?
    func read() throws -> Data? { lock.withLock { bytes } }
    func replace(_ data: Data?) throws { lock.withLock { bytes = data } }
}

private actor SimulatorEnrollmentWire: AIHTTPTransport {
    let transcriptCoach: Bool
    private var used = false
    private var coached = false

    init(transcriptCoach: Bool) { self.transcriptCoach = transcriptCoach }

    func send(_ request: URLRequest) async throws -> AIHTTPReply {
        if transcriptCoach, request.url?.absoluteString == ManagedTextChannel.origin + "/v1/mobile/text" {
            struct Input: Decodable { let system: String; let user: String; let allowGroq: Bool }
            guard !coached else { return AIHTTPReply(status: 400, data: Data()) }
            coached = true
            guard used, request.httpMethod == "POST",
                  request.value(forHTTPHeaderField: "Authorization") == "Bearer " + String(repeating: "A", count: 43),
                  let body = request.httpBody, let input = try? JSONDecoder().decode(Input.self, from: body),
                  !input.allowGroq, input.system.contains("You have text only"),
                  let fields = try? JSONDecoder().decode([String: String].self, from: Data(input.user.utf8)),
                  Set(fields.keys) == ["draft", "reference"], fields["draft"] == "One offline fixture word.",
                  let reference = fields["reference"], !reference.isEmpty else {
                return AIHTTPReply(status: 400, data: Data())
            }
            let output = ["text": "Verified text-only coaching receipt.", "provider": "gemini", "model": AIContract.gemini[0]]
            return AIHTTPReply(status: 200, data: try JSONEncoder().encode(output))
        }
        guard request.url?.absoluteString == ManagedTextChannel.origin + "/v1/mobile/session",
              request.value(forHTTPHeaderField: "X-Speakly-Enrollment") == ManagedGrant.persistentVersion,
              request.value(forHTTPHeaderField: "Authorization") == nil, request.httpMethod == "POST",
              let body = request.httpBody, let json = try? JSONDecoder().decode([String: String].self, from: body),
              json == ["code": String(repeating: "I", count: 43)], !used else {
            return AIHTTPReply(status: 401, data: Data())
        }
        used = true
        let grant = ManagedGrant(token: String(repeating: "A", count: 43), expiresAt: Int64(Date().timeIntervalSince1970) + 900,
                                 refreshToken: String(repeating: "R", count: 43), refreshExpiresAt: nil,
                                 enrollment: ManagedGrant.persistentVersion)
        return AIHTTPReply(status: 200, data: try JSONEncoder().encode(grant))
    }
}

/// XCTest fixture only. It does not instantiate a URLSession, key store or real provider.
public actor SimulatorStudioAI: CloudReviewClient {
    private var state: AIState
    private let failFirst: Bool
    private let waitForCancel: Bool
    private let recordingFixture: Bool
    private var calls = 0
    private let allowKeyRemovalFixture: Bool
    private let voiceControlsFixture: Bool
    private var recordings = 0
    private let studioAudioFixture: Bool
    private var dictationAttempts = 0

    public init(arguments: [String]) {
        studioAudioFixture = StudioAudioFixtureData.optedIn(arguments)
        let slot = arguments.firstIndex(of: "-fixtureRun").map { $0 + 1 }
        let isolated = slot.flatMap { arguments.indices.contains($0) ? UUID(uuidString: arguments[$0]) : nil } != nil
        allowKeyRemovalFixture = isolated && arguments.contains("-uiTesting")
            && arguments.contains("-mockStudio") && arguments.contains("-mockKeyRemoval")
            && !arguments.contains("-mockRecording")
        let fixture = arguments.contains("-uiTesting") && arguments.contains("-mockStudio")
        let voiceControls = fixture && isolated && arguments.contains("-exerciseVoiceControls")
            && !arguments.contains("-mockRecording")
        let recording: Bool
        if let offset = arguments.firstIndex(of: "-fixtureRun"), arguments.indices.contains(offset + 1),
           UUID(uuidString: arguments[offset + 1]) != nil {
            recording = arguments.contains("-uiTesting") && arguments.contains("-mockRecording")
        } else {
            recording = false
        }
        var initial = AIState()
        initial.primary = .groq
        initial.enabled = recording || (fixture && !arguments.contains("-mockStudioNoKey"))
        initial.keyCounts = initial.enabled ? [.groq: 1] : [:]
        if fixture && isolated && !recording && arguments.contains("-mockExpiredManagedText") {
            // Reproduce the selected-but-unavailable route. Counts only; no grant or key material.
            initial.managedBuild = true
            initial.useManagedText = true
            initial.managedAllowGroq = true
        }
        if voiceControls {
            initial.primary = .gemini
            initial.enabled = true
            initial.keyCounts = [.groq: 1, .gemini: 2]
        }
        state = initial
        voiceControlsFixture = voiceControls
        recordingFixture = recording
        failFirst = fixture && arguments.contains("-mockStudio503")
        waitForCancel = fixture && arguments.contains("-mockStudioSlow")
    }

    /// Exercise the real enrollment actor and HTTP contract with an in-memory transport only.
    public static func isolatedEnrollmentClient(_ arguments: [String]) -> PersonalAI? {
        guard arguments.contains("-uiTesting"), arguments.contains("-mockTesterEnrollment"),
              let i = arguments.firstIndex(of: "-fixtureRun"), arguments.indices.contains(i + 1),
              UUID(uuidString: arguments[i + 1]) != nil else { return nil }
        let fake = SimulatorEnrollmentWire(transcriptCoach: arguments.contains("-mockTranscriptCoach"))
        return PersonalAI(transport: fake, managed: ManagedTextChannel(transport: fake, vault: SimulatorEnrollmentVault()))
    }

    public func snapshot() -> AIState { state }

    public func apply(_ change: AIChange, revision: UInt64) throws -> AIState {
        // No material key or transport exists. Exercise the real settings
        // consent flow with synthetic, count-only data in an isolated app run.
        if state.managedBuild && state.useManagedText && !state.managedSessionAvailable {
            guard revision == state.revision else { throw AIFailure(.cancelled) }
            switch change {
            case .useManagedText(false), .forgetManaged:
                state.useManagedText = false
                state.managedAllowGroq = false
            default: throw AIFailure(.permission)
            }
            state.revision &+= 1
            return state
        }
        if voiceControlsFixture, state.revision == revision {
            switch change {
            case .textFallback(let on): state.textFallback = on
            case .recordingFallback(let on): state.recordingFallback = on
            case .voice(let choice): state.voice = choice
            default: throw AIFailure(.permission)
            }
            state.revision &+= 1
            return state
        }
        guard allowKeyRemovalFixture, revision == state.revision else { throw AIFailure(.permission) }
        switch change {
        case .enabled(let flag): state.enabled = flag
        case .clearAll:
            state.enabled = false
            state.keyCounts = [:]
        case .remove(let vendor, let index):
            guard vendor == .groq, index == 0, state.keyCounts[.groq] == 1 else { throw AIFailure(.schema) }
            state.keyCounts = [:]
        default: throw AIFailure(.permission)
        }
        state.revision &+= 1
        return state
    }

    public func listModels(revision: UInt64) throws -> [String] {
        guard voiceControlsFixture, revision == state.revision else { throw AIFailure(.permission) }
        return Array(AIContract.gemini.prefix(2))
    }

    public func probe(revision: UInt64) throws {
        guard voiceControlsFixture, revision == state.revision else { throw AIFailure(.permission) }
        throw AIFailure(.quota, status: 429)
    }

    public func speak(text: String, revision: UInt64) async throws {
        guard voiceControlsFixture, state.revision == revision, state.voice == .kore,
              text == "Could you repeat that, please?" else { throw AIFailure(.permission) }
        // Provide a window in which to stop the button's in-flight operation.
        // No test consumes a real key, requests speech or touches AVAudioSession.
        try await Task.sleep(for: .seconds(20))
        throw AIFailure(.timeout)
    }

    public func cancel() {}

    public func generate(system: String, user: String, revision: UInt64) async throws -> AITextResult {
        try Task.checkCancellation()
        guard state.textReady, revision == state.revision else { throw AIFailure(.disabled) }
        calls += 1
        state.requests[.groq] = calls
        if waitForCancel { try await Task.sleep(for: .seconds(18)) }
        if failFirst && calls == 1 { throw AIFailure(.unavailable, status: 503) }
        try Task.checkCancellation()

        let reply: [String: Any]
        if system.contains("English-learning assistant") && user.contains("resilient") {
            // A contextual preamble would make this synthetic provider fail, rather than give a false pass.
            guard !system.contains("Current page:") else { throw AIFailure(.schema) }
            reply = ["answer": "Resilient means able to recover after setbacks.", "ipa": "/rɪˈzɪliənt/"]
        } else if system.contains("distinct English job interview questions") {
            // Require the exact approved synthetic payload; reject extra saved fields.
            guard let fields = try JSONSerialization.jsonObject(with: Data(user.utf8)) as? [String: Any],
                  Set(fields.keys) == ["count", "targetRole"], fields["targetRole"] as? String == "Release engineer",
                  let count = fields["count"] as? Int, [3, 6].contains(count) else { throw AIFailure(.schema) }
            reply = ["questions": (1...count).map { ["en": "Which release step \($0) would you verify?",
                      "vi": "Bạn sẽ kiểm tra bước nào?", "tip": "Nêu một ví dụ cụ thể."] }]
        } else if system.contains("Review one typed interview answer") {
            guard let fields = try? JSONDecoder().decode([String: String].self, from: Data(user.utf8)),
                  fields == ["question": "Which release step 1 would you verify?", "typedAnswer": "I tested rollback."]
            else { throw AIFailure(.schema) }
            reply = ["content": "You named the check.", "usage": "", "suggestion": "",
                     "reply": "How did you verify rollback?", "translation": "Bạn kiểm tra việc quay lại ra sao?", "hint": "Nêu dấu hiệu."]
        } else if system.contains("exactly 8 distinct terms") {
            reply = ["title": "Fixture work idioms", "titleVi": "Thành ngữ công việc mẫu",
                     "payload": ["items": Self.idioms]]
        } else if studioAudioFixture, system.contains("English study exercise (Dictation)"),
                  user.contains("late train") {
            dictationAttempts += 1
            // First response intentionally lacks the second translation so the
            // real Studio validator, not the fixture, must reject that exercise.
            let translations = dictationAttempts == 1 ? Array(StudioAudioFixtureData.dictationVI.prefix(1))
                : StudioAudioFixtureData.dictationVI
            reply = ["title": "Fixture station dictation", "titleVi": "Nghe chép mẫu ở ga",
                     "payload": ["segments": StudioAudioFixtureData.dictation, "translations": translations]]
        } else if studioAudioFixture, system.contains("English study exercise (Practice song)"),
                  user.contains("commuting home") {
            reply = ["title": "Fixture commute song", "titleVi": "Bài hát mẫu về đường về",
                     "payload": ["lyrics": StudioAudioFixtureData.lyrics, "translations": StudioAudioFixtureData.lyricsVI,
                                 "notes": StudioAudioFixtureData.notes, "blanks": StudioAudioFixtureData.blanks]]
        } else if system.contains("Speaking scenario") {
            reply = ["title": "Fixture speaking exercise", "titleVi": "Bài luyện nói mẫu",
                     "payload": ["prompt": "Ask a colleague to swap shifts.", "promptVi": "Nhờ đồng nghiệp đổi ca.",
                                 "example": "Could we swap shifts on Friday?", "exampleVi": "Thứ Sáu mình đổi ca được không?",
                                 "tip": "Give one clear reason.", "tipVi": "Nêu một lý do rõ ràng."]]
        } else { throw AIFailure(.schema) }

        let data = try JSONSerialization.data(withJSONObject: reply, options: [.sortedKeys])
        return AITextResult(text: String(decoding: data, as: UTF8.self),
                            provider: .groq, model: "speakly-ui-test-fixture-model")
    }

    public func reviewRecording(audio: Data, target: String, english: Bool, approval: CloudApproval,
                                update: @escaping @Sendable (CloudStage) -> Void) async throws -> CloudFeedback {
        // This actor has no transport. Even a forged SwiftUI action without the
        // explicit fixture flags cannot read a result or increment the counter.
        try Task.checkCancellation()
        guard recordingFixture, approval.valid(in: state), !target.isEmpty else {
            throw AIFailure(.permission)
        }
        _ = try ReviewWave.validate(audio, ready: true)
        let i = audio.startIndex + 44
        let marker = Int(audio[i]) | (Int(audio[i + 1]) << 8)
        let attempt = (marker - 1_000) / 256
        guard (1...8).contains(attempt), marker == 1_000 + attempt * 256 else {
            throw AIFailure(.audio)
        }
        recordings += 1
        let evidence = #"{"meaning":"Simulated request \#(recordings) for take \#(attempt).","usage":""}"#
        update(.feedback(.groq, 1, textOnly: true))
        return try CloudFeedback(review: .groq(transcript: "Synthetic transcript for take \(attempt).",
                                               feedback: evidence))
    }

    private static var idioms: [[String: String]] {
        [
            ("cut corners", "làm tắt cho nhanh", "We should not cut corners on testing.", "Đừng làm tắt khi kiểm thử."),
            ("on the same page", "hiểu và thống nhất với nhau", "We are on the same page now.", "Bây giờ chúng ta đã hiểu và thống nhất với nhau."),
            ("get the ball rolling", "bắt tay vào việc", "Let's get the ball rolling today.", "Hôm nay mình bắt tay vào việc nhé."),
            ("out of the loop", "không được cập nhật", "I felt out of the loop yesterday.", "Hôm qua tôi có cảm giác không được cập nhật."),
            ("call it a day", "kết thúc công việc hôm nay", "We can call it a day now.", "Giờ mình có thể kết thúc công việc hôm nay."),
            ("back to square one", "quay lại từ đầu", "We are back to square one again.", "Chúng ta lại phải quay về điểm xuất phát."),
            ("under the weather", "thấy không khỏe", "I feel under the weather today.", "Hôm nay tôi thấy không khỏe."),
            ("a piece of cake", "rất dễ", "The last task was a piece of cake.", "Việc cuối cùng rất dễ."),
        ].map { ["term": $0.0, "meaningVi": $0.1, "sentence": $0.2, "sentenceVi": $0.3] }
    }
}
#endif

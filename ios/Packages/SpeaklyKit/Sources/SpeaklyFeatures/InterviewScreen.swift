#if os(iOS)
import Foundation
import SpeaklyCore
import SpeaklyDesign
import SwiftUI

public struct InterviewScreen: View {
    private let english: Bool
    private let quickEntry: Bool
    private let profiles: (any InterviewProfileStore)?
    private let onProfileChange: @MainActor () -> Void
    private let reviewer: (any InterviewReviewer)?
    private let client: (any AIClient)?
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.speaklyAISettingsEpoch) private var aiEpoch
    private struct ReviewerVersion: Equatable {
        let scene: ScenePhase
        let settings: UInt64
    }
    @State private var configuredReviewer: (any InterviewReviewer)?
    private let makeAudio: @MainActor (LearningCard) -> any PracticeAudio
    @State private var profile = InterviewProfile()
    /// What the setup form started from, to tell typed context from restored context.
    @State private var baseline = InterviewProfile()
    @State private var restored: InterviewSavedProfile?
    @State private var loaded = false
    @State private var saving = false
    @State private var problem = false
    @State private var confirmClear = false
    @State private var autoRead = true
    @State private var active: InterviewRun?
    @State private var fromQuickEntry = false
    @Environment(\.dismiss) private var dismiss
    private let tracks: [InterviewTrack]
    private let publicTrackIDs: Set<String>

    public init(english: Bool, quickEntry: Bool = false, profiles: (any InterviewProfileStore)? = nil,
                onProfileChange: @escaping @MainActor () -> Void = {},
                reviewer: (any InterviewReviewer)? = nil,
                client: (any AIClient)? = nil,
                tracks: [InterviewTrack] = InterviewTrack.bundled, publicTrackIDs: Set<String> = [],
                makeAudio: @escaping @MainActor (LearningCard) -> any PracticeAudio) {
        self.english = english
        self.profiles = profiles
        self.quickEntry = quickEntry
        self.onProfileChange = onProfileChange
        self.reviewer = reviewer
        self.client = client
        self.tracks = tracks.contains(where: { $0.id == "general" }) ? tracks : InterviewTrack.bundled
        self.publicTrackIDs = publicTrackIDs
        self.makeAudio = makeAudio
    }

    private func t(_ vi: String, _ en: String) -> String { english ? en : vi }

    public var body: some View {
        Group {
            if let active {
                InterviewRound(initial: active, english: english, autoRead: autoRead,
                               reviewer: reviewer ?? configuredReviewer,
                               makeAudio: makeAudio, reset: { self.active = nil; fromQuickEntry = false },
                               exit: fromQuickEntry ? { dismiss() } : nil).id(active.id)
                    .safeAreaInset(edge: .top, spacing: 0) {
                        if !publicTrackIDs.isEmpty && !active.isGenerated {
                            PublicLessonSourceLabel(online: publicTrackIDs.contains(active.track.id), english: english)
                                .frame(maxWidth: .infinity).padding(.vertical, 4)
                                .background(SpeaklyWeb.canvas)
                        }
                    }
            } else if loaded {
                setup
            } else {
                ProgressView(t("Đang mở bài…", "Opening interview…")).speaklyStatePage()
            }
        }
        .navigationTitle(t("Phỏng vấn", "Interview"))
        .navigationBarTitleDisplayMode(.inline)
        .navigationBarBackButtonHidden(active != nil)
        // Tapping the current tab again pops to its root and would drop the answers without asking.
        .toolbar(active != nil ? .hidden : .automatic, for: .tabBar)
        // Back already asks before discarding answers; swipe-down and the sheet's Done must too.
        .guardsExit(when: active != nil || typed(profile) != typed(baseline))
        .task(id: ReviewerVersion(scene: scenePhase, settings: aiEpoch)) {
            guard let client, reviewer == nil, scenePhase == .active else { return }
            let state = await client.snapshot()
            guard !Task.isCancelled else { return }
            configuredReviewer = InterviewTextReviewer(client: client, settings: state, english: english)
        }
        .task {
            guard !loaded else { return }
            defer { loaded = true }
            do {
                let snapshot = try await profiles?.read()
                restored = snapshot
                if let saved = snapshot?.profile, saved.remember { profile = saved; baseline = saved }
            } catch { problem = true }
            if quickEntry && active == nil {
                // Existing optional profile stays available in setup; entry never needs a key.
                active = try? InterviewRun(profile: profile, tracks: tracks)
                fromQuickEntry = active != nil
            }
        }
    }

    private func typed(_ value: InterviewProfile) -> [String] {
        [value.currentJob, value.title, value.preferences, value.job]
    }

    private var setup: some View {
        InterviewQuestionSetup(english: english, count: profile.bounded.size, client: client, start: { count, generated in
            guard active == nil, profile.bounded.size == count else { return }
            active = try InterviewRun(profile: profile, tracks: tracks, generated: generated)
        }) {
            Section {
                Picker(t("Nhóm câu hỏi", "Question set"), selection: Binding(
                    get: { tracks.first(where: { $0.id == profile.trackId })?.id ?? "general" },
                    set: { profile.trackId = $0 }
                )) {
                    ForEach(tracks) { Text($0.name(english)).tag($0.id) }
                }
                .accessibilityIdentifier("interview.track")
                if !tracks.contains(where: { $0.id == profile.trackId }) {
                    Text(t("Chưa có nhóm đã lưu. Tạm dùng bộ tổng quát, không đổi lựa chọn cũ.",
                           "Saved track unavailable. General questions are shown without changing your preference."))
                }
                Picker(t("Kinh nghiệm", "Experience"), selection: $profile.level) {
                    ForEach(InterviewLevel.allCases, id: \.self) { Text($0.title(english)).tag($0) }
                }.accessibilityIdentifier("interview.level")
                Picker(t("Số câu", "Question count"), selection: $profile.size) {
                    Text(t("3 câu", "3 questions")).tag(3)
                    Text(t("6 câu", "6 questions")).tag(6)
                }.pickerStyle(.segmented).accessibilityIdentifier("interview.count")
                Toggle(t("Tự đọc câu tiếp theo", "Read the next question aloud"), isOn: $autoRead)
                    .accessibilityIdentifier("interview.auto")
                Button {
                    do { active = try InterviewRun(profile: profile, tracks: tracks) }
                    catch { problem = true }
                } label: {
                    Label(t("Bắt đầu phỏng vấn", "Start interview"), systemImage: "play.circle.fill")
                        .frame(minHeight: 44)
                }
                .buttonStyle(SpeaklyPrimaryButtonStyle())
                .accessibilityIdentifier("interview.start")
            } header: {
                Text(t("Thiết lập phỏng vấn", "Set up interview"))
            } footer: {
                Text(t("Bộ có sẵn giữ nguyên thứ tự câu hỏi. Kinh nghiệm là bối cảnh, không thay đổi câu hỏi.",
                       "Bank questions have a fixed order. Experience provides context, not a different question set."))
            }
            Section {
                DisclosureGroup(t("Bối cảnh phỏng vấn", "Interview context")) {
                    field(t("Công việc hiện tại", "Current work"), $profile.currentJob, 240)
                    field(t("Vị trí ứng tuyển", "Target role"), $profile.title, 90)
                    field(t("Mong muốn khi phỏng vấn", "Interview preferences"), $profile.preferences, 800)
                    field(t("Mô tả công việc", "Job description"), $profile.job, 1_600)
                }
                if let restored {
                    Button(t("Lưu hồ sơ trên thiết bị này", "Save profile on this device")) {
                        var requested = profile.bounded
                        requested.remember = true
                        write(requested)
                    }.accessibilityIdentifier("interview.save")
                    if restored.profile != nil {
                        Button(t("Xóa hồ sơ đã lưu", "Delete saved profile"), role: .destructive) { confirmClear = true }
                            .accessibilityIdentifier("interview.delete")
                    }
                    if profile.remember && restored.profile == profile {
                        Label(t("Đã lưu hồ sơ", "Profile saved"), systemImage: "checkmark.circle")
                    }
                }
            } footer: {
                Text(t("Chỉ lưu bối cảnh khi bạn bấm lưu. Câu trả lời và bản ghi không nằm trong hồ sơ.",
                       "Only save context by pressing Save. Answers and recordings are not part of the profile."))
            }
            if problem {
                Label(t("Có lỗi khi mở hoặc lưu hồ sơ. Hãy mở lại màn hình trước khi lưu tiếp.",
                        "Could not load or save the profile. Reopen this screen before saving again."),
                      systemImage: "exclamationmark.triangle")
            }
        }
        .disabled(saving)
        .confirmationDialog(t("Xóa hồ sơ phỏng vấn?", "Delete interview profile?"), isPresented: $confirmClear) {
            Button(t("Xóa hồ sơ", "Delete profile"), role: .destructive) { write(nil) }
        }
    }

    private func field(_ label: String, _ binding: Binding<String>, _ max: Int) -> some View {
        TextField(label, text: binding, axis: .vertical)
            .accessibilityLabel(label).lineLimit(1...5)
            .onChange(of: binding.wrappedValue) { _, value in
                if value.utf16.count > max { binding.wrappedValue = InterviewProfile.clip(value, max) }
            }
    }

    private func write(_ value: InterviewProfile?) {
        guard !saving, let restored, let profiles else { return }
        saving = true
        Task {
            defer { saving = false }
            do {
                let replacement = try await profiles.replace(value, expected: restored.revision)
                self.restored = replacement
                profile = replacement.profile ?? InterviewProfile()
                baseline = profile
                problem = false
                onProfileChange()
            } catch {
                problem = true
                onProfileChange()
            }
        }
    }
}

private struct InterviewRound: View {
    let initial: InterviewRun
    let english: Bool
    let autoRead: Bool
    let reviewer: (any InterviewReviewer)?
    let makeAudio: @MainActor (LearningCard) -> any PracticeAudio
    let reset: () -> Void
    let exit: (() -> Void)?
    @State private var leavingScreen = false
    @State private var leave = InterviewLeave()
    @State private var current: InterviewRun?
    @State private var confirmReset = false
    @State private var invalid = false

    private var run: InterviewRun { current ?? initial }
    private func t(_ vi: String, _ en: String) -> String { english ? en : vi }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Text(run.isGenerated ? t("Bộ câu hỏi phỏng vấn AI", "AI interview questions")
                     : run.track.name(english) + " · " + run.profile.level.title(english))
                    .font(SpeaklyWeb.wordmarkFont).foregroundStyle(SpeaklyWeb.bodyText)
                if let question = run.question {
                    let number = "\(run.index + 1)/\(run.questions.count)"
                    Text((run.followUp == nil ? t("Câu ", "Question ") : t("Câu hỏi thêm · ", "Follow-up · ")) + number)
                        .speaklyStep()
                        .accessibilityIdentifier("interview.counter")
                    ProgressView(value: Double(run.index + 1), total: Double(run.questions.count))
                        .accessibilityHidden(true)
                    InterviewTurn(run: run, prompt: question, english: english, autoRead: autoRead,
                                  reviewer: reviewer, makeAudio: makeAudio, advance: move, leave: leave)
                        .id(run.questionID)
                } else {
                    summary
                }
                if invalid {
                    Text(t("Chưa thể chuyển câu. Kiểm tra lại câu trả lời.",
                           "Cannot continue. Check your answer."))
                }
            }
            .padding(18)
            .frame(maxWidth: 600, alignment: .leading)
            .frame(maxWidth: .infinity)
        }
        .id(run.questionID)
        .speaklyStudyPage()
        .scrollDismissesKeyboard(.interactively)
        .toolbar {
            ToolbarItem(placement: .topBarLeading) {
                Button { leavingScreen = exit != nil; confirmReset = true } label: {
                    Label(t("Trở lại", "Back"), systemImage: "chevron.backward")
                }.accessibilityIdentifier("interview.back")
            }
            ToolbarItem(placement: .topBarTrailing) {
                Button(t("Tùy chỉnh", "Customize")) { leavingScreen = false; confirmReset = true }
                    .accessibilityLabel(t("Tùy chỉnh buổi phỏng vấn", "Customize interview"))
                    .accessibilityIdentifier("interview.customize")
            }
        }
        .alert(t("Rời buổi phỏng vấn và bỏ các câu trả lời?",
                 "Leave this interview and discard your answers?"), isPresented: $confirmReset) {
            Button(t("Rời buổi phỏng vấn", "Leave interview"), role: .destructive) {
                leave.discarding = true
                if leavingScreen, let exit { exit() } else { reset() }
            }
                .accessibilityIdentifier("interview.discard")
            Button(t("Tiếp tục phỏng vấn", "Keep practising"), role: .cancel) {}
                .accessibilityIdentifier("interview.keep")
        }
    }

    private func move(_ text: String, _ recorded: Bool, _ result: InterviewReview?, _ follow: Bool) {
        var next = run
        do {
            try next.advance(answer: text, recorded: recorded, review: result, askFollowUp: follow)
            current = next
            invalid = false
        } catch { invalid = true }
    }

    private var summary: some View {
        VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 10) {
                SpeaklyDisplay(t("Tổng kết buổi phỏng vấn", "Interview summary"), style: .title2)
                    .accessibilityIdentifier("interview.summary")
                Text(t("Đã trả lời: ", "Answered: ") + "\(run.answered)/\(run.entries.count)")
                    .font(SpeaklyWeb.wordmarkFont).foregroundStyle(SpeaklyWeb.ink)
                Text(t("Lượt AI góp ý: ", "AI reviews: ") + "\(run.reviewed)")
                Text(t("Câu hỏi thêm: ", "Follow-ups: ") + "\(run.extraCount)")
            }
            .speaklyStudyCard()
            InterviewNotes(run: run, english: english)
            ForEach(run.entries) { entry in
                Divider()
                Text(entry.summary(english)).textSelection(.enabled)
            }
        }
    }
}
#endif

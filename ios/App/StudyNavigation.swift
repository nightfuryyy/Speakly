#if !INSTALL_A
import SpeaklyCore
import SpeaklyFeatures
import SpeaklyServices
import SwiftUI

struct StudyNavigation: View {
    let model: PracticeModel
    let review: ReviewModel
    let reminders: ReviewReminderModel
    let store: ReviewSnapshotStore
    let directory: URL
    let english: Bool

    private enum Tab { case today, library, review, progress, advanced }
    @State private var selected: Tab = .today
    @State private var settings = false
    @State private var libraryPath = NavigationPath()
    @State private var advancedBusy = false

    private func root(_ name: String) -> URL { Bundle.main.bundleURL.appendingPathComponent(name) }
    private func t(_ vi: String, _ en: String) -> String { english ? en : vi }

    var body: some View {
        TabView(selection: $selected) {
            NavigationStack {
                today
            }
            .tabItem { Label(t("Hôm nay", "Today"), systemImage: "mic") }.tag(Tab.today)
            NavigationStack(path: $libraryPath) {
                library
            }
            .tabItem { Label(t("Kho bài", "Library"), systemImage: "books.vertical") }.tag(Tab.library)
            NavigationStack {
                ReviewScreen(model: review, english: english) {
                    ReviewTransferScreen(store: store, english: english, starterIDs: review.starterIDs,
                                         onChanged: { review.refresh() })
                }
                .toolbar { settingsButton }
            }
            .tabItem { Label(t("Ôn tập", "Review"), systemImage: "square.stack") }.tag(Tab.review)
            NavigationStack {
                ReviewProgressScreen(model: review, english: english)
                    .toolbar { settingsButton }
            }
            .tabItem { Label(t("Tiến độ", "Progress"), systemImage: "chart.bar") }.tag(Tab.progress)
            NavigationStack {
                AdvancedPracticeScreen(
                    english: english,
                    audio: DevicePronunciationAudio(root: root("Pronunciation")),
                    shadow: DeviceAdvancedShadow(),
                    onBusy: { advancedBusy = $0 }
                )
            }
            .tabItem { Label(t("Nâng cao", "Advanced"), systemImage: "trophy") }.tag(Tab.advanced)
        }
        .sheet(isPresented: $settings) {
            NavigationStack {
                InstallProbe(reminders: reminders)
                    .toolbar {
                        ToolbarItem(placement: .confirmationAction) {
                            Button(t("Xong", "Done")) { settings = false }
                        }
                    }
            }
        }
        .task { if review.page == nil { review.refresh() } }
        .reviewReminderLifecycle(model: reminders, english: english, canOpenReview: safeToOpenReview) {
            selected = .review
        }
    }

    private var safeToOpenReview: Bool {
        guard !settings, !review.saving, model.mode == .idle, !advancedBusy else { return false }
        // Child lessons may be recording. Defer navigation until they leave
        // their nested screen; never switch away from a document picker.
        return selected != .library || libraryPath.isEmpty
    }

    private var settingsButton: some View {
        Button { settings = true } label: {
            Label(t("Cài đặt", "Settings"), systemImage: "gearshape")
        }
        .accessibilityIdentifier("settings.open")
        .disabled(model.mode != .idle)
    }

    private var today: some View {
        PracticeScreen(model: model, english: english)
            .navigationTitle("Speakly")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    if let position = model.practice?.index {
                        let id = "0-\(position)"
                        let saved = review.savedIDs.contains(id)
                        Button {
                            review.change(.toggle(id))
                        } label: {
                            Label(saved ? t("Bỏ lưu", "Remove bookmark") : t("Lưu câu", "Bookmark"),
                                  systemImage: saved ? "bookmark.fill" : "bookmark")
                        }
                        .disabled(review.page == nil || review.saving || model.mode != .idle)
                        .accessibilityIdentifier("sentence.save")
                    }
                }
                ToolbarItem(placement: .topBarTrailing) { settingsButton }
            }
            .onChange(of: model.recordedCount) { _, _ in
                if let position = model.practice?.index {
                    review.change(.practice("0-\(position)", SpeakingStats.localDay(Date())))
                }
            }
            .safeAreaInset(edge: .top) {
                if review.issue != nil {
                    Button(t("Chưa lưu được tiến độ. Tải lại", "Progress unavailable. Reload")) {
                        review.refresh()
                    }
                    .font(.footnote)
                }
            }
    }

    private var library: some View {
        List {
            NavigationLink {
                LearningLibraryScreen(
                    store: LearningFileStore(content: root("Learning"), directory: directory),
                    english: english, savedIDs: review.savedIDs,
                    onBookmark: { id in review.change(.toggle(id)) },
                    makeAudio: { card in
                        LearningAudio(card: card, device: DeviceAudio(content: root("Lesson")))
                    })
            } label: {
                shelf("Luyện nói và nghe", "Speaking and listening", "bubble.left.and.bubble.right",
                      "Chủ đề, hội thoại, luyện đọc, từ vựng và Buổi 5 phút.",
                      "Topics, roleplay, reading, vocabulary and five-minute practice.")
            }
            .accessibilityIdentifier("library.lessons")
            NavigationLink {
                PronunciationScreen(english: english, library: BundlePronunciationLibrary(root: root("Pronunciation")),
                                    audio: DevicePronunciationAudio(root: root("Pronunciation")))
            } label: {
                shelf("Phát âm", "Pronunciation", "waveform",
                      "IPA, từ dễ nhầm, nhịp câu, trọng âm, âm cuối và nối âm.",
                      "IPA, tricky words, sentence rhythm, stress, endings and linking.")
            }
            .accessibilityIdentifier("library.pronunciation")
            NavigationLink {
                MediaPracticeScreen(english: english, service: DeviceMediaService(content: root("Media")))
            } label: {
                shelf("Nghe chép, phim và bài hát", "Dictation, films and songs", "headphones",
                      "Nghe bằng giọng máy, luyện theo từng câu và khám phá nguồn xem.",
                      "Use device speech, practise line by line and explore video resources.")
            }
            .accessibilityIdentifier("library.media")
            NavigationLink {
                LocalMediaScreen(english: english, service: DeviceLocalMediaService())
            } label: {
                shelf("Tệp nghe và phụ đề", "Audio and subtitles", "document.badge.plus",
                      "Chọn tệp trên máy và phụ đề SRT hoặc VTT. Không tải lên mạng.",
                      "Choose a local file and SRT or VTT captions. No upload.")
            }
            .accessibilityIdentifier("library.localTrack")
        }
        .navigationTitle(t("Kho bài", "Library"))
        .toolbar { settingsButton }
    }

    private func shelf(_ vi: String, _ en: String, _ image: String,
                       _ detailVI: String, _ detailEN: String) -> some View {
        Label {
            VStack(alignment: .leading, spacing: 6) {
                Text(t(vi, en)).font(.headline)
                Text(t(detailVI, detailEN)).font(.subheadline).foregroundStyle(.secondary)
            }.padding(.vertical, 8)
        } icon: {
            Image(systemName: image).foregroundStyle(.tint)
        }
    }
}
#endif

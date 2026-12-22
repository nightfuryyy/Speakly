#if os(iOS)
import Foundation
import Observation
import SpeaklyCore
import SpeaklyDesign
import SwiftUI

@MainActor @Observable
final class MediaSession {
    private let service: any MediaPracticeService
    private(set) var library: MediaLibrary?
    private(set) var loadFailed = false
    private(set) var playing: String?
    private(set) var audioFailed = false
    private(set) var dictation = MediaDictationHistory()
    private(set) var historyFailed = false
    private(set) var historySaving = false
    @ObservationIgnored private var historyWork: Task<Void, Never>?
    @ObservationIgnored private var historyToken: UInt64 = 0
    @ObservationIgnored private var opening = false
    var repeatSample = false
    var speed = 1.0
    @ObservationIgnored private var playback: Task<Void, Never>?
    @ObservationIgnored private var ticket: UInt64 = 0

    init(service: any MediaPracticeService) { self.service = service }

    var speakingSource: (any MediaSpeakingSource)? { service as? any MediaSpeakingSource }

    func load() async {
        guard library == nil, !opening else { return }
        opening = true
        defer { opening = false }
        loadFailed = false
        do {
            let result = try await service.load()
            try Task.checkCancellation()
            library = result
        } catch is CancellationError {
            return
        } catch {
            loadFailed = true
        }
    }

    func loadHistory(library: MediaLibrary) async {
        guard let storage = service as? any MediaDictationPersistence else { return }
        // Let an in-flight write finish before reading the current snapshot.
        await historyWork?.value
        guard !Task.isCancelled, !historySaving else { return }
        historyToken &+= 1
        // A restore may have replaced the entire history since the last appearance.
        dictation = MediaDictationHistory()
        historyFailed = false
        let token = historyToken
        do {
            let restored = try await storage.dictationHistory(library: library)
            try Task.checkCancellation()
            guard historyToken == token, !historySaving else { return }
            dictation = restored
            historyFailed = false
        } catch is CancellationError {
            return
        } catch {
            guard historyToken == token, !historySaving else { return }
            historyFailed = true
        }
    }

    func mark(_ id: String, result: MediaDictation) {
        // The web backup whitelist only contains stable bundled media IDs.
        // An anonymous public download has session-local scoring, not SRS.
        guard !MediaLibrary.isPublic(id), let library, let storage = service as? any MediaDictationPersistence else { return }
        let submission = MediaDictationHistory.Submission(id: id, result: result)
        let previous = historyWork
        historyToken &+= 1
        let token = historyToken
        historySaving = true
        historyWork = Task { [weak self] in
            await previous?.value
            do {
                let saved = try await storage.recordDictation(submission, library: library)
                guard self?.historyToken == token else { return }
                self?.dictation = saved
                self?.historyFailed = false
            } catch {
                guard self?.historyToken == token else { return }
                self?.historyFailed = true
            }
            if self?.historyToken == token {
                self?.historyWork = nil
                self?.historySaving = false
            }
        }
    }

    func stop() {
        ticket &+= 1
        playback?.cancel()
        playback = nil
        service.stop()
        playing = nil
        audioFailed = false
    }

    func toggle(_ id: String, _ sound: MediaSound) {
        let stopping = id == playing
        stop()
        guard !stopping else { return }
        let token = ticket
        playing = id
        playback = Task { [weak self, service, speed] in
            do {
                try Task.checkCancellation()
                repeat {
                    try await service.play(sound, speed: speed)
                    try Task.checkCancellation()
                    if self?.repeatSample == true { try await Task.sleep(for: .milliseconds(250)) }
                } while self?.repeatSample == true && self?.ticket == token
            } catch {
                if !(error is CancellationError), self?.ticket == token { self?.audioFailed = true }
            }
            if self?.ticket == token {
                self?.playing = nil
                self?.playback = nil
            }
        }
    }
}

struct MediaControls: View {
    @Bindable var session: MediaSession
    let english: Bool

    var body: some View {
        Picker(english ? "Speed" : "Tốc độ", selection: $session.speed) {
            ForEach([0.5, 0.75, 1.0, 1.25], id: \.self) { rate in
                Text(rate.formatted() + "×").tag(rate)
            }
        }
        .onChange(of: session.speed) { _, _ in session.stop() }
        if session.audioFailed {
            Label(english ? "Playback unavailable. Check your installed English (US) voice or read the text."
                          : "Chưa phát được. Kiểm tra giọng Anh–Mỹ trên máy hoặc xem lời.",
                  systemImage: "exclamationmark.triangle")
                .font(.callout)
                .accessibilityIdentifier("media.voiceUnavailable")
        }
    }
}

struct MediaPlay: View {
    let session: MediaSession
    let id: String
    let source: MediaSound
    let label: String
    let english: Bool

    var body: some View {
        let active = session.playing == id
        Button {
            session.toggle(id, source)
        } label: {
            Label(active ? (english ? "Stop" : "Dừng") : label,
                  systemImage: active ? "stop.fill" : "play.fill")
                .frame(maxWidth: .infinity, minHeight: 32, alignment: .leading)
        }
        .buttonStyle(SpeaklyAudioButtonStyle(active ? .stop : .idle))
        .accessibilityIdentifier("media.play." + id)
    }
}

public struct MediaPracticeScreen: View {
    @State private var session: MediaSession
    @Environment(\.scenePhase) private var scenePhase
    private let english: Bool
    private let review: ReviewModel?
    private let savedRetryDestination: (@MainActor (MediaShelfPosition) -> AnyView)?
    private let initialFilmCueID: String?
    private let initialDictationMistakes: Bool
    private let curriculum: PublicSourceSelection?

    public init(english: Bool, service: any MediaPracticeService, review: ReviewModel? = nil,
                initialDictationMistakes: Bool = false, initialFilmCueID: String? = nil,
                savedRetryDestination: (@MainActor (MediaShelfPosition) -> AnyView)? = nil,
                curriculum: PublicSourceSelection? = nil) {
        self.savedRetryDestination = savedRetryDestination
        self.initialFilmCueID = initialFilmCueID
        self.initialDictationMistakes = initialDictationMistakes
        self.english = english
        self.review = review
        self.curriculum = curriculum
        _session = State(initialValue: MediaSession(service: service))
    }

    public var body: some View {
        Group {
            if let library = session.library {
                if let id = initialFilmCueID {
                    if let film = library.films.first(where: { $0.cues.contains(where: { $0.id == id }) }),
                       let line = film.cues.firstIndex(where: { $0.id == id }) {
                        MediaFilmScreen(film: film, session: session, english: english, initialLine: line,
                                        library: library, review: review)
                    } else { Text(english ? "This original film line is unavailable." : "Câu phim gốc không còn trong kho.") }
                } else if initialDictationMistakes {
                    MediaDictationScreen(library: library, session: session, english: english,
                                         review: review, mistakesOnly: true, savedRetryDestination: savedRetryDestination)
                } else { menu(library.preferringPublic(curriculum?.downloads ?? [])) }
            } else if session.loadFailed {
                ContentUnavailableView {
                    Label(english ? "Lessons unavailable" : "Chưa mở được bài học", systemImage: "books.vertical")
                } description: {
                    Text(english ? "The media catalog could not be opened." : "Không đọc được danh mục bài nghe.")
                } actions: {
                    Button(english ? "Try again" : "Thử lại") { Task { await session.load() } }
                }
                .speaklyStatePage()
            } else {
                ProgressView(english ? "Opening lessons…" : "Đang mở bài…").speaklyStatePage()
            }
        }
        .navigationTitle(english ? "Listening practice" : "Luyện nghe")
        .task { await session.load() }
        .onDisappear { session.stop() }
        .onChange(of: scenePhase) { _, phase in if phase != .active { session.stop() } }
    }

    private func menu(_ library: MediaLibrary) -> some View {
        SpeaklyList {
            Section {
                NavigationLink {
                    MediaDictationScreen(library: library, session: session, english: english, review: review,
                                         savedRetryDestination: savedRetryDestination)
                } label: {
                    Label(english ? "Dictation" : "Nghe chép", systemImage: "text.cursor")
                    Text("\(library.dialogues.count)").foregroundStyle(SpeaklyWeb.muted)
                }
                .accessibilityIdentifier("media.dictation")
                NavigationLink {
                    MediaFilmChooser(library: library, session: session, english: english, review: review)
                } label: {
                    Label(english ? "Film lines" : "Theo phim", systemImage: "film")
                }
                .accessibilityIdentifier("media.films")
                NavigationLink {
                    MediaSongChooser(library: library, session: session, english: english, review: review)
                } label: {
                    Label(english ? "Songs" : "Bài hát", systemImage: "music.note")
                }
                .accessibilityIdentifier("media.songs")
            } footer: {
                if curriculum?.preferred == .online {
                    let tags = [
                        library.films.contains { MediaLibrary.isPublic($0.id) },
                        library.dialogues.contains { MediaLibrary.isPublic($0.id) },
                        library.songs.contains { MediaLibrary.isPublic($0.id) },
                        library.watch.contains { MediaLibrary.isPublic($0.id) }
                    ]
                    Text(tags.contains(true)
                         ? (english ? "Some titles use downloaded public lessons. Others are bundled."
                                    : "Một số bài dùng kho công khai đã tải. Các bài khác dùng kho có sẵn.")
                         : (english ? "No public media downloaded. Using bundled lessons."
                                    : "Chưa tải nhóm nghe công khai. Đang dùng bài có sẵn."))
                        .accessibilityIdentifier("media.curriculum.source")
                }
                Text(english ? "An installed English (US) voice reads the lines. Original film and vocal recordings are not included."
                             : "Bài dùng giọng Anh–Mỹ trên máy để đọc câu. Không kèm giọng hát hoặc âm thanh phim gốc.")
            }
            Section {
                NavigationLink {
                    MediaWatchScreen(library: library, english: english)
                } label: {
                    Label(english ? "Watch on the source site" : "Nguồn xem thêm", systemImage: "arrow.up.forward.app")
                }
                .accessibilityIdentifier("media.watch")
                DisclosureGroup(english ? "Credits and sources" : "Nguồn và ghi công") {
                    Text(library.notice)
                    Text(english ? "Excerpts and translations are adapted for learning. Credits appear with each film or song."
                                 : "Trích đoạn và bản dịch dùng để luyện tập. Nguồn được ghi trong từng phim hoặc bài hát.")
                    ForEach(library.films) { film in
                        DisclosureGroup(film.title) { Text(film.credit).font(.callout) }
                    }
                }
            }
        }
    }
}

struct MediaFilmChooser: View {
    let library: MediaLibrary
    let session: MediaSession
    let english: Bool
    let review: ReviewModel?
    @AppStorage("speakly.media.lastBundledFilm") private var selection = ""
    @State private var publicChoice: String?

    var body: some View {
        let films = library.films
        let initial = films.first(where: { MediaLibrary.isPublic($0.id) })?.id ?? selection
        if let film = films.first(where: { $0.id == (publicChoice ?? initial) }) ?? films.first {
            MediaFilmScreen(film: film, session: session, english: english, library: library, review: review)
                .id(film.id)
                .toolbar {
                    ToolbarItem(placement: .topBarTrailing) {
                        Menu(english ? "Change film" : "Đổi phim") {
                            ForEach(library.films) { item in
                                Button(item.title) {
                                    session.stop()
                                    publicChoice = item.id
                                    if !MediaLibrary.isPublic(item.id) { selection = item.id }
                                }
                            }
                        }
                        .accessibilityIdentifier("media.film.choose")
                    }
                }
        }
    }
}

struct MediaSongChooser: View {
    let library: MediaLibrary
    let session: MediaSession
    let english: Bool
    let review: ReviewModel?
    @AppStorage("speakly.media.lastBundledSong") private var selection = ""
    @State private var publicChoice: String?

    var body: some View {
        let songs = library.songs
        let initial = songs.first(where: { MediaLibrary.isPublic($0.id) })?.id ?? selection
        if let song = songs.first(where: { $0.id == (publicChoice ?? initial) }) ?? songs.first {
            MediaSongScreen(song: song, session: session, english: english, review: review)
                .id(song.id)
                .toolbar {
                    ToolbarItem(placement: .topBarTrailing) {
                        Menu(english ? "Change song" : "Đổi bài hát") {
                            ForEach(library.songs) { item in
                                Button(item.title) {
                                    session.stop()
                                    publicChoice = item.id
                                    if !MediaLibrary.isPublic(item.id) { selection = item.id }
                                }
                            }
                        }
                        .accessibilityIdentifier("media.song.choose")
                    }
                }
        }
    }
}

struct MediaWatchScreen: View {
    let library: MediaLibrary
    let english: Bool
    @State private var filter = "all"
    @State private var search = ""

    @Environment(\.openURL) private var openURL
    @State private var openFailed = false
    @State private var searching = false

    // Only the explicitly scoped Simulator test may intercept the system handoff.
    // The real action reports whether iOS accepted the URL, not HTTP availability.
    private var opener: (action: OpenURLAction, id: String) {
        #if DEBUG && targetEnvironment(simulator)
        let args = ProcessInfo.processInfo.arguments
        if args.contains("-uiTesting"), args.contains("-watchOpenBlocked"),
           let slot = args.firstIndex(of: "-fixtureRun"), args.indices.contains(slot + 1),
           UUID(uuidString: args[slot + 1]) != nil {
            return (OpenURLAction { _ in .discarded }, "watch.blocked.")
        }
        #endif
        return (openURL, "watch.open.")
    }

    private func label(_ item: MediaLibrary.Watch) -> String {
        guard english else { return item.title }
        switch item.title {
        case "Chọn tiêu chí tuyển dụng": return "Choosing hiring criteria"
        case "Hẹn phỏng vấn qua điện thoại": return "Scheduling an interview by phone"
        case "Đi phỏng vấn": return "At a job interview"
        case "Thuyết trình ngắn": return "Giving a short presentation"
        case "Ngày đầu đi làm": return "Your first day at work"
        default: return item.title
        }
    }

    private var results: [MediaLibrary.Watch] {
        library.watch.filter { item in
            item.matches(filter) && (search.isEmpty ||
                [label(item), item.title, item.task, item.source, item.situation].joined(separator: " ")
                    .localizedCaseInsensitiveContains(search))
        }
    }

    var body: some View {
        let destination = opener
        let visibleItems = results
        SpeaklyList {
            Section {
                Picker(english ? "Filter" : "Lọc nguồn", selection: $filter) {
                    Text(english ? "All" : "Tất cả").tag("all")
                    Text(english ? "Videos" : "Video bài học").tag("lesson")
                    Text(english ? "Films and trailers" : "Phim và trailer").tag("film")
                    ForEach(["A1–A2", "A2–B1", "B1–B2"], id: \.self) { Text($0).tag($0) }
                }
                .pickerStyle(.menu)
                .accessibilityIdentifier("watch.filter")
            } footer: {
                Text(english ? "Links open external websites. Availability varies by region."
                             : "Liên kết mở trang ngoài. Khả năng xem tùy nguồn và khu vực.")
            }
            if visibleItems.isEmpty {
                Button(english ? "No results. Clear filters" : "Không có kết quả. Bỏ bộ lọc") {
                    search = ""
                    filter = "all"
                    searching = false
                }
                .accessibilityIdentifier("watch.clear")
            }
            ForEach(visibleItems) { item in
                VStack(alignment: .leading, spacing: 8) {
                    Text(label(item)).font(.headline)
                    PublicLessonSourceLabel(online: MediaLibrary.isPublic(item.id), english: english)
                    Text(item.level + " · " + (english ? (item.url.host ?? "") : item.source))
                        .font(.subheadline).foregroundStyle(SpeaklyWeb.muted)
                    if !english { Text(item.situation) }
                    Text(item.task).font(.body.weight(.medium))
                    if !english { Text(item.access).font(.callout).foregroundStyle(SpeaklyWeb.muted) }
                    Button {
                        destination.action(item.url) { accepted in
                            if !accepted { openFailed = true }
                        }
                    } label: {
                        Text(english ? "Open original" : "Mở trang gốc").frame(minHeight: 44)
                    }
                    .buttonStyle(.borderless)
                    .accessibilityAddTraits(.isLink)
                    .accessibilityLabel((english ? "Open original: " : "Mở trang gốc: ") + label(item))
                    .accessibilityIdentifier(destination.id + item.id)
                }.padding(.vertical, 6)
            }
        }
        .navigationTitle(english ? "Watch" : "Nguồn xem thêm")
        .searchable(text: $search, isPresented: $searching, placement: .navigationBarDrawer(displayMode: .always),
                    prompt: english ? "Topic or title" : "Chủ đề hoặc tên bài")
        .alert(english ? "Couldn’t open this source" : "Không mở được nguồn này", isPresented: $openFailed) {
            Button(english ? "Close" : "Đóng", role: .cancel) {}
        } message: {
            Text(english ? "Try another source or return to the lesson."
                         : "Bạn có thể thử nguồn khác hoặc quay lại bài học.")
        }
    }
}
#endif

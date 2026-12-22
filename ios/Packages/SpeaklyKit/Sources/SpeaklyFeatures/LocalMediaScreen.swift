import Foundation

/// File chooser callbacks carry the requested slot, not mutable presentation state.
nonisolated struct LocalMediaPickLedger {
    enum Slot: Hashable, Sendable { case media, subtitles }

    struct Request: Identifiable, Equatable, Sendable {
        let id: UUID
        let slot: Slot
    }

    private var pending: [Slot: UUID] = [:]

    mutating func start(_ slot: Slot) -> Request {
        let id = UUID()
        pending[slot] = id
        return Request(id: id, slot: slot)
    }

    mutating func finish(_ request: Request) -> Bool {
        guard pending[request.slot] == request.id else { return false }
        pending.removeValue(forKey: request.slot)
        return true
    }

    mutating func discardAll() { pending.removeAll() }
}

#if os(iOS)
import Observation
import SpeaklyCore
import SpeaklyDesign
import SwiftUI
import UniformTypeIdentifiers

@MainActor @Observable
private final class LocalMediaSession {
    @ObservationIgnored private let service: any LocalMediaService
    @ObservationIgnored private var revision: UInt64 = 0
    @ObservationIgnored private var work: Task<Void, Never>?
    var media: URL?
    var captions: URL?
    var join = false
    var track: LocalTrack?
    var index = 0
    var offset = 0
    var rate = 1.0
    var show = false
    var problem: LocalTrackError?
    var opening = false
    var playing = false
    var answer = ""
    var answerRejected = false
    var score: MediaDictation?
    var marks: [Int] = []
    var marking = false
    var marksFailed = false
    var supportsMarks: Bool { service is any LocalCueMarker }
    #if DEBUG && targetEnvironment(simulator)
    var fixtureFiles: (any SimulatorLocalMediaFiles)? {
        guard let source = service as? any SimulatorLocalMediaFiles, source.fixtureAvailable else { return nil }
        return source
    }
    #endif
    @ObservationIgnored private var markingTask: Task<Void, Never>?
    @ObservationIgnored private var markToken: UInt64 = 0

    var speakingSource: (any MediaSpeakingSource)? { service as? any MediaSpeakingSource }
    private var pickedPair: (media: URL, subtitles: URL, join: Bool)?
    private var savedDocument: MediaShelfSource?
    private var savedSourceID: UUID? { savedDocument?.id }
    var savedRevision = 0
    var shelfNotice: String?
    private var savedTarget: (MediaShelfSource, Int, Int?)?
    @ObservationIgnored private var retryWrite: Task<Void, Never>?
    private var savedLine: Int? {
        guard let track, let savedDocument else { return nil }
        return savedDocument.savedIndex(for: index, in: track)
    }
    var canTrackMistakes: Bool { savedLine != nil }

    func record(_ result: MediaDictation, english: Bool) {
        guard let key = savedSourceID, let savedLine, let track, track.cues.indices.contains(index),
              let digest = (service as? any MediaFileIdentitySource)?.openedMediaDigest else { return }
        let cue = track.cues[index], previous = retryWrite, shift = offset
        retryWrite = Task { [weak self] in
            await previous?.value
            do {
                try await MediaShelf.shared.recordLocal(sourceID: key, digest: digest, cue: cue,
                    preferredIndex: savedLine, exact: result.corrections.isEmpty, offset: shift)
            }
            catch { self?.shelfNotice = english ? "The score was checked, but the saved review queue could not be updated."
                                                : "Đã chấm bài nhưng chưa cập nhật được danh sách cần ôn." }
        }
    }

    var restoring: Bool { savedTarget != nil }
    var restoringSource: UUID? { savedTarget?.0.id }
    func cancelRestore() {
        savedTarget = nil; shelfNotice = nil; media = nil; captions = nil
        stop()
    }

    @discardableResult func saveSource(english: Bool) async -> MediaShelfPosition? {
        guard let track, let pair = pickedPair,
              let digest = (service as? any MediaFileIdentitySource)?.openedMediaDigest else { return nil }
        let (movie, captions, joined) = pair
        let key = savedDocument?.reusableID(for: track, digest: digest) ?? UUID()
        do {
            func bookmark(_ url: URL) throws -> Data {
                let accessible = url.startAccessingSecurityScopedResource()
                defer { if accessible { url.stopAccessingSecurityScopedResource() } }
                return try url.bookmarkData(options: [.minimalBookmark], includingResourceValuesForKeys: nil,
                                            relativeTo: nil)
            }
            let source = try MediaShelfSource(id: key, title: movie.deletingPathExtension().lastPathComponent,
                media: try bookmark(movie), subtitles: try bookmark(captions), mediaDigest: digest, cues: track.cues,
                selection: index, offset: offset, join: joined)
            try await MediaShelf.shared.save(source)
            guard self.track?.id == track.id else { return nil }
            savedDocument = source
            savedRevision += 1
            shelfNotice = english ? "Saved on this device." : "Đã lưu trên thiết bị."
            return MediaShelfPosition(sourceID: key, line: source.selection, youtube: false, cardOffset: source.offset)
        } catch {
            shelfNotice = english ? "Could not save. Check file access or remove an older source."
                                  : "Chưa lưu được. Kiểm tra quyền đọc hoặc xóa nguồn cũ nếu kho đã đầy."
            return nil
        }
    }

    func reopen(_ source: MediaShelfSource, line: Int, english: Bool, offset: Int? = nil) {
        guard source.lines.indices.contains(line), let mediaBookmark = source.mediaBookmark,
              let subBookmark = source.subtitlesBookmark else { return }
        stop()
        savedTarget = (source, line, offset)
        do {
            func resolve(_ data: Data) throws -> URL {
                var stale = false
                let url = try URL(resolvingBookmarkData: data, options: [], relativeTo: nil,
                                  bookmarkDataIsStale: &stale)
                guard !stale, url.isFileURL else { throw LocalTrackError.invalidFile }
                return url
            }
            let a = try resolve(mediaBookmark), b = try resolve(subBookmark)
            media = a; captions = b; join = source.join; shelfNotice = nil; open()
        } catch {
            media = nil; captions = nil; join = source.join
            shelfNotice = english ? "Select the matching media and caption files again to restore this line."
                                  : "Chọn lại đúng hai tệp để mở câu đã lưu."
        }
    }

    func refreshMarks(toggling line: Int? = nil, clearAll: Bool = false) {
        guard let store = service as? any LocalCueMarker else { return }
        let trackID = track?.id
        markToken &+= 1
        markingTask?.cancel()
        let token = markToken
        marking = true
        marksFailed = false
        markingTask = Task { [weak self] in
            do {
                try Task.checkCancellation()
                let result: [Int]
                if clearAll {
                    try await store.clearCueMarks()
                    result = []
                } else if let trackID {
                    result = try await store.marks(for: trackID, toggling: line)
                } else {
                    result = []
                }
                if self?.markToken == token { self?.marks = result }
            } catch {
                if self?.markToken == token { self?.marksFailed = true }
            }
            if self?.markToken == token {
                self?.marking = false
                self?.markingTask = nil
            }
        }
    }

    init(service: any LocalMediaService) { self.service = service }

    func stop() {
        revision &+= 1
        work?.cancel()
        work = nil
        service.stop()
        playing = false
        opening = false
        problem = nil
    }

    func clear() {
        stop()
        service.close()
        markToken &+= 1
        markingTask?.cancel()
        markingTask = nil
        marking = false
        marks = []
        marksFailed = false
        media = nil
        captions = nil
        track = nil
        shelfNotice = nil; savedTarget = nil; pickedPair = nil; savedDocument = nil
        answer = ""
        answerRejected = false
        score = nil
        show = false
        index = 0
        offset = 0
    }

    func select(_ line: Int) {
        stop()
        index = line
        answer = ""
        answerRejected = false
        score = nil
        show = false
    }

    func open() {
        guard let media, let captions else { return }
        stop()
        let ticket = revision
        let target = savedTarget
        opening = true
        work = Task { [weak self, service, join] in
            do {
                try Task.checkCancellation()
                let track: LocalTrack, line: Int
                if let (source, savedLine, _) = target {
                    guard let restoring = service as? any LocalMediaRestoring else { throw LocalTrackError.unavailable }
                    (track, line) = try await restoring.reopen(media: media, subtitles: captions, source: source, line: savedLine)
                } else {
                    track = try await service.open(media: media, subtitles: captions, join: join)
                    line = 0
                }
                guard let self, self.revision == ticket else { return }
                self.track = track
                self.marks = []
                self.pickedPair = (media, captions, join)
                self.savedDocument = target?.0
                self.shelfNotice = nil
                self.index = line; self.offset = target?.2 ?? target?.0.offset ?? 0
                self.savedTarget = nil
                self.refreshMarks()
                self.answer = ""
                self.answerRejected = false
                self.score = nil
                self.show = false
                self.media = nil
                self.captions = nil
            } catch {
                if self?.revision == ticket && !(error is CancellationError) {
                    SupportLog.shared.record(.media)
                    self?.problem = error as? LocalTrackError ?? .invalidFile
                }
            }
            if self?.revision == ticket {
                self?.opening = false
                self?.work = nil
            }
        }
    }

    func listen(repeating: Bool = false) {
        guard let track else { return }
        if playing { stop(); return }
        stop()
        playing = true
        let ticket = revision
        work = Task { [weak self, service, index, offset, rate] in
            do {
                repeat {
                    try await service.play(id: track.id, index: index, offset: offset, rate: rate)
                    try Task.checkCancellation()
                    if repeating { try await Task.sleep(for: .milliseconds(200)) }
                } while repeating && self?.revision == ticket
            } catch {
                if self?.revision == ticket && !(error is CancellationError) {
                    self?.problem = error as? LocalTrackError ?? .unavailable
                }
            }
            if self?.revision == ticket {
                self?.playing = false
                self?.work = nil
            }
        }
    }
}

public struct LocalMediaScreen: View {
    private enum ScrollTarget: Hashable { case currentCue }

    private let english: Bool
    @Environment(\.scenePhase) private var phase
    @State private var session: LocalMediaSession
    @State private var picks = LocalMediaPickLedger()
    @State private var systemPick: LocalMediaPickLedger.Request?
    @State private var showingPicker = false
    #if DEBUG && targetEnvironment(simulator)
    @State private var fixturePick: LocalMediaPickLedger.Request?
    @State private var fixtureWrite: Task<Void, Never>?
    #endif
    private let initialPosition: MediaShelfPosition?
    private let review: ReviewModel?
    @State private var card: ReviewCard?
    @State private var confirmErase = false
    @State private var speaking = false
    @State private var repeatCue = false
    @State private var wordRange: ClosedRange<Int>?
    @State private var openedInitial: MediaShelfPosition?
    @State private var openingInitial = false
    @FocusState private var writing: Bool

    public init(english: Bool, service: any LocalMediaService, initialPosition: MediaShelfPosition? = nil,
                review: ReviewModel? = nil) {
        self.initialPosition = initialPosition; self.review = review
        self.english = english
        _session = State(initialValue: LocalMediaSession(service: service))
    }

    private func t(_ vi: String, _ en: String) -> String { english ? en : vi }

    private var picking: Bool {
        #if DEBUG && targetEnvironment(simulator)
        systemPick != nil || fixturePick != nil || fixtureWrite != nil
        #else
        systemPick != nil
        #endif
    }

    private var lessonList: some View {
        SpeaklyList {
            if let track = session.track, track.cues.indices.contains(session.index) {
                exercise(track, cue: track.cues[session.index])
            }
            Section {
                MediaShelfBrowser(english: english, youtube: false, revision: session.savedRevision) { source, position in
                    session.reopen(source, line: position.line, english: english, offset: position.retryOffset ?? position.cardOffset)
                }
                if let notice = session.shelfNotice { Text(notice).font(.callout) }
            }
            importer
            if session.supportsMarks {
                Section {
                    Button(t("Xóa mọi dấu trang tệp cá nhân", "Clear all local media bookmarks"), role: .destructive) {
                        confirmErase = true
                    }
                    .disabled(session.marking || session.opening)
                    .confirmationDialog(t("Xóa tất cả dấu trang tệp cá nhân?", "Clear all local media bookmarks?"),
                                        isPresented: $confirmErase, titleVisibility: .visible) {
                        Button(t("Xóa dấu trang", "Remove bookmarks"), role: .destructive) {
                            session.refreshMarks(clearAll: true)
                        }
                        Button(t("Hủy", "Cancel"), role: .cancel) {}
                    }
                    if session.marksFailed {
                        Text(t("Không thể cập nhật dấu trang. Hãy thử lại.", "Could not update bookmarks. Try again."))
                    }
                } footer: {
                    Text(t("Mở lại đúng tệp và phụ đề để thấy câu đã lưu.",
                           "Reopen the same file and subtitles to see saved lines."))
                }
            }
        }
    }

    public var body: some View {
        let request = systemPick
        ScrollViewReader { scroll in
            lessonList.safeAreaInset(edge: .bottom, spacing: 0) { stagedImport }
                .safeAreaInset(edge: .top, spacing: 0) {
                    if let issue = session.problem {
                        VStack(alignment: .leading, spacing: 4) {
                            HStack(alignment: .firstTextBaseline, spacing: 8) {
                                Image(systemName: "exclamationmark.triangle").accessibilityHidden(true)
                                Text(message(issue)).accessibilityIdentifier("media.local.problem")
                            }
                            // A failed candidate never replaces the current lesson. Take the
                            // learner directly back to its unchanged passage and controls.
                            if session.track != nil {
                                Button {
                                    scroll.scrollTo(ScrollTarget.currentCue, anchor: .center)
                                } label: {
                                    Label(t("Về câu ", "Return to line ") + String(session.index + 1),
                                          systemImage: "arrow.uturn.backward")
                                        .frame(minHeight: 44)
                                }
                                .buttonStyle(.borderless)
                                .accessibilityIdentifier("media.local.returnToCue")
                            }
                        }
                        .font(.callout)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal)
                        .padding(.vertical, 8)
                        .background(SpeaklyWeb.surface)
                    }
                }
        }
        .onChange(of: session.track?.id) { _, _ in wordRange = nil }
        .onChange(of: session.index) { _, _ in wordRange = nil }
        .scrollDismissesKeyboard(.interactively)
        .toolbar {
            ToolbarItemGroup(placement: .keyboard) {
                if writing {
                    Button(session.playing ? t("Dừng", "Stop") : t("Nghe lại", "Listen again")) {
                        session.listen(repeating: repeatCue)
                    }
                    Spacer()
                    Button(t("Xong", "Done")) { writing = false }
                }
            }
        }
        .navigationTitle(t("Tệp của tôi", "My media"))
        .task(id: initialPosition) {
            guard let position = initialPosition, !position.youtube else { return }
            // Coming back to this tab restarts the task. Do not reload over an open lesson,
            // or bring back one the learner closed.
            guard openedInitial != position else { return }
            openedInitial = position
            openingInitial = true
            defer { openingInitial = false }
            do {
                let source = try await MediaShelf.shared.resolve(position)
                try Task.checkCancellation()
                session.reopen(source, line: position.line, english: english, offset: position.retryOffset ?? position.cardOffset)
            } catch is CancellationError {} catch {
                session.shelfNotice = t("Nguồn đã bị xóa hoặc không còn đọc được.", "This saved source is missing or unavailable.")
            }
        }
        .sheet(item: $card) { draft in
            if let review { ReviewEditor(model: review, card: draft, english: english) }
        }
        .fileImporter(isPresented: $showingPicker,
                      allowedContentTypes: request?.slot == .subtitles ? [.data] : [.movie, .audio],
                      allowsMultipleSelection: false) { result in
            guard let request else { return }
            switch result {
            case .success(let urls):
                if urls.count == 1, let file = urls.first { receiveSelection(.success(file), for: request) }
                else { receiveSelection(.failure(LocalTrackError.invalidFile), for: request) }
            case .failure(let error):
                receiveSelection(.failure(error), for: request)
            }
        } onCancellation: {
            guard let request else { return }
            cancelPick(request)
        }
        #if DEBUG && targetEnvironment(simulator)
        .sheet(item: $fixturePick) { selected in
            SimulatorMediaPicker(choices: selected.slot == .subtitles ? [.localVTT, .oversized] : [.wave],
                                 prefix: "media.local.fixture.choose.") { option in
                fixtureSelection(option, for: selected)
            }
            .disabled(fixtureWrite != nil)
            .interactiveDismissDisabled(fixtureWrite != nil)
        }
        .onChange(of: fixturePick) { old, new in
            if let old, new == nil { cancelPick(old) }
        }
        #endif
        .onChange(of: phase) { _, newValue in
            if newValue == .background { session.stop() }
        }
        .onDisappear {
            #if DEBUG && targetEnvironment(simulator)
            fixtureWrite?.cancel()
            fixtureWrite = nil
            fixturePick = nil
            #endif
            picks.discardAll()
            systemPick = nil
            showingPicker = false
            // Also runs on a tab switch: stop the audio, keep the lesson and the typed answer.
            // Leaving the screen releases the service, which deletes its temporary copy.
            // A saved lesson interrupted before it opened is tried again on return.
            if openingInitial || (session.opening && session.track == nil
                                   && session.restoringSource == initialPosition?.sourceID) {
                openedInitial = nil
            }
            session.stop()
        }
        .guardsExit(when: session.track != nil && session.score == nil && !session.answer.isEmpty)
    }

    private var importer: some View {
        Section {
            if session.restoring {
                Text(t("Để mở mốc đã lưu, chọn lại đúng bản âm thanh và phụ đề.", "To restore this line, choose the same media and caption files."))
                Button(t("Bỏ mở nguồn đã lưu", "Cancel restoring this source"), role: .cancel) { session.cancelRestore() }
            }
            Text(t("Chọn hai tệp bạn có quyền sử dụng, từ cùng một bản phim. Chỉ phát âm thanh.",
                   "Choose a matching pair of files you have the right to use. Only audio plays."))
            Button {
                choose(.media)
            } label: {
                Label(session.media == nil ? t("Chọn phim hoặc âm thanh", "Choose movie or audio")
                                          : t("Đã chọn âm thanh. Đổi tệp", "Audio selected. Change file"),
                      systemImage: session.media == nil ? "waveform" : "checkmark.circle")
            }
            .disabled(session.opening || picking)
            .accessibilityIdentifier("media.local.media")
            Button {
                choose(.subtitles)
            } label: {
                Label(session.captions == nil ? t("Chọn phụ đề", "Choose subtitles")
                                             : t("Đã chọn phụ đề. Đổi tệp", "Subtitles selected. Change file"),
                      systemImage: session.captions == nil ? "captions.bubble" : "checkmark.circle")
            }
            .disabled(session.opening || picking)
            .accessibilityIdentifier("media.local.subtitles")
            Toggle(t("Ghép hai dòng khi câu còn dang dở", "Join nearby unfinished lines"), isOn: $session.join)
                .disabled(session.opening || session.restoring || picking)
        } header: {
            Text(t("Phim hoặc âm thanh + phụ đề", "Media + subtitles"))
        } footer: {
            HStack(alignment: .firstTextBaseline) {
                Text(t("Video hoặc âm thanh + phụ đề SRT/VTT. Không tải lên mạng.",
                       "Video or audio + SRT/VTT subtitles. Nothing is uploaded."))
                Spacer(minLength: 0)
                SpeaklyInfoButton(t("Định dạng hỗ trợ", "Supported files"), message: t(
                    "MP4, MOV, M4A, MP3 hoặc WAV, tối đa 300 MB và 2 giờ. Phụ đề tiếng Anh SRT/VTT, UTF-8, tối đa 5 MB. Bản sao âm thanh chỉ dùng tạm trong phiên này; rời màn hình để đóng bài.",
                    "MP4, MOV, M4A, MP3 or WAV, up to 300 MB and 2 hours. English UTF-8 SRT/VTT subtitles up to 5 MB. The audio copy is temporary; leaving the screen closes it."))
            }
        }
    }

    @ViewBuilder private var stagedImport: some View {
        if session.track == nil || session.media != nil || session.captions != nil || session.opening {
            VStack(alignment: .leading, spacing: 4) {
                if let file = session.media {
                    stagedName(file, prefix: t("Âm thanh: ", "Audio: "), id: "media.local.mediaName")
                }
                if let file = session.captions {
                    stagedName(file, prefix: t("Phụ đề: ", "Subtitles: "), id: "media.local.subtitlesName")
                }
                if session.opening {
                    HStack {
                        ProgressView(t("Đang kiểm tra tệp…", "Checking files…"))
                        Spacer(minLength: 0)
                        Button(t("Hủy nhập", "Cancel import"), role: .cancel) { session.stop() }
                            .buttonStyle(SpeaklyLinkButtonStyle())
                    }
                } else {
                    Button(session.track == nil ? t("Mở bài", "Open lesson") : t("Thay bài đang mở", "Replace current lesson")) {
                        session.open()
                    }
                    .frame(minHeight: 44)
                    .buttonStyle(SpeaklyPrimaryButtonStyle())
                    .disabled(session.media == nil || session.captions == nil || picking)
                    .accessibilityIdentifier("media.local.open")
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal)
            .padding(.vertical, 6)
            .background(SpeaklyWeb.surface)
        }
    }

    private func stagedName(_ file: URL, prefix: String, id: String) -> some View {
        Text(verbatim: prefix + file.lastPathComponent)
            .font(.caption).foregroundStyle(SpeaklyWeb.muted).lineLimit(1).truncationMode(.middle)
            .privacySensitive().accessibilityIdentifier(id)
    }

    private func choose(_ slot: LocalMediaPickLedger.Slot) {
        guard !picking, !session.opening else { return }
        session.stop()
        let request = picks.start(slot)
        #if DEBUG && targetEnvironment(simulator)
        if session.fixtureFiles != nil {
            fixturePick = request
            return
        }
        #endif
        systemPick = request
        showingPicker = true
    }

    private func cancelPick(_ request: LocalMediaPickLedger.Request) {
        guard picks.finish(request) else { return }
        if systemPick == request { systemPick = nil }
    }

    private func receiveSelection(_ result: Result<URL, any Error>, for request: LocalMediaPickLedger.Request) {
        guard picks.finish(request) else { return }
        if systemPick == request { systemPick = nil }
        switch result {
        case .success(let selected):
            switch request.slot {
            case .media: session.media = selected
            case .subtitles: session.captions = selected
            }
        case .failure(let error):
            if (error as? CocoaError)?.code != .userCancelled && !(error is CancellationError) {
                session.problem = .invalidFile
            }
        }
    }

    #if DEBUG && targetEnvironment(simulator)
    private func fixtureSelection(_ option: SimulatorMediaChoice?, for request: LocalMediaPickLedger.Request) {
        guard fixturePick == request, fixtureWrite == nil else { return }
        guard let option, let fixtureFiles = session.fixtureFiles else {
            cancelPick(request)
            fixturePick = nil
            return
        }
        fixtureWrite = Task {
            let result: Result<URL, any Error>
            do { result = .success(try await fixtureFiles.fixtureURL(option)) }
            catch { result = .failure(error) }
            guard !Task.isCancelled, fixturePick == request else { return }
            // Commit the correct slot before dismissing the picker. A second
            // presenter cannot outrun an outstanding synthetic file write.
            receiveSelection(result, for: request)
            fixtureWrite = nil
            fixturePick = nil
        }
    }
    #endif

    private func message(_ issue: LocalTrackError) -> String {
        switch issue {
        case .size:
            return t("Tệp quá lớn hoặc phụ đề có quá nhiều dòng.", "The file is too large or has too many cues.")
        case .duration:
            return t("Chọn tệp dài tối đa 2 giờ.", "Choose a file up to two hours long.")
        case .subtitles:
            return t("Không có lời thoại hợp lệ trong khoảng phát. Kiểm tra phụ đề UTF-8 và mốc giờ.",
                     "No usable dialogue in range. Check UTF-8 subtitles and timestamps.")
        case .codec:
            return t("Không hỗ trợ định dạng hoặc tệp được bảo vệ. Thử MP3 hoặc WAV.",
                     "Unsupported or protected media. Try MP3 or WAV.")
        case .invalidFile:
            return t("Không mở được tệp. Kiểm tra định dạng, dung lượng trống và quyền truy cập.",
                     "Check file type, available space and permission to read the file.")
        case .unavailable:
            return t("Chưa phát được. Hãy thử lại.", "Playback failed. Try again.")
        case .outOfRange:
            return t("Mốc phát nằm ngoài tệp. Đặt lại độ lệch.", "This line is out of range. Reset the timing offset.")
        }
    }

    @ViewBuilder
    private var bookmarks: some View {
        let saved = session.marks.contains(session.index)
        Button {
            session.refreshMarks(toggling: session.index)
        } label: {
            Label(saved ? t("Bỏ dấu trang câu này", "Remove this bookmark") : t("Lưu mốc câu này", "Bookmark this time"),
                  systemImage: saved ? "bookmark.fill" : "bookmark")
        }
        .disabled(session.marking)
        .accessibilityIdentifier("media.local.bookmark")
        if !session.marks.isEmpty {
            DisclosureGroup(t("Đã lưu trên máy: ", "Saved on device: ") + String(session.marks.count)) {
                ForEach(session.marks, id: \.self) { line in
                    Button(t("Câu ", "Line ") + String(line + 1)) { session.select(line) }
                }
            }
        }
    }

    private func cueStep(_ delta: Int, total: Int) -> some View {
        let forward = delta > 0
        let next = session.index + delta
        return Button {
            guard (0..<total).contains(next) else { return }
            writing = false
            session.select(next)
        } label: {
            Label(forward ? t("Câu tiếp", "Next line") : t("Câu trước", "Previous line"),
                  systemImage: forward ? "chevron.forward" : "chevron.backward")
                .frame(minHeight: 44)
                .fixedSize(horizontal: true, vertical: false)
        }
        .buttonStyle(.borderless)
        .disabled(!(0..<total).contains(next))
        .accessibilityIdentifier(forward ? "media.local.nextCue" : "media.local.previousCue")
    }

    @ViewBuilder
    private func exercise(_ track: LocalTrack, cue: LocalTrack.Cue) -> some View {
        let phrase = MediaPhrase(cue.text)
        let unit = phrase.text(in: wordRange) ?? ""
        Section {
            Stepper(t("Câu ", "Line ") + "\(session.index + 1)/\(track.cues.count)",
                    value: Binding(get: { session.index }, set: { session.select($0) }),
                    in: 0...(track.cues.count - 1))
                .accessibilityIdentifier("media.local.cue")
            if track.cues.count > 1 {
                Slider(value: Binding(get: { Double(session.index) }, set: { session.select(Int($0.rounded())) }),
                       in: 0...Double(track.cues.count - 1), step: 1)
                    .accessibilityLabel(t("Chọn câu", "Jump to line"))
                    .accessibilityValue("\(session.index + 1)")
                    .accessibilityIdentifier("media.local.cueSlider")
            }
            Picker(t("Tốc độ", "Speed"), selection: $session.rate) {
                ForEach([0.5, 0.75, 1.0, 1.25], id: \.self) { rate in Text(rate.formatted() + "×").tag(rate) }
            }
            .onChange(of: session.rate) { _, _ in session.stop() }
            let shift = Double(session.offset) / 10
            Stepper(t("Độ lệch: ", "Offset: ") + shift.formatted(.number.precision(.fractionLength(1))) + " s",
                    value: $session.offset, in: -100...100)
                .onChange(of: session.offset) { _, _ in session.stop() }
            if session.offset != 0 {
                Button(t("Đặt lại mốc phát", "Reset timing")) { session.offset = 0 }
            }
            Button {
                session.listen(repeating: repeatCue)
            } label: {
                Label(session.playing ? t("Dừng", "Stop") : t("Nghe câu", "Play line"),
                      systemImage: session.playing ? "stop.fill" : "play.fill")
                    .frame(minHeight: 44)
            }
            .accessibilityIdentifier("media.local.play")
            Toggle(t("Lặp đoạn theo hai mốc", "Repeat between cue boundaries"), isOn: $repeatCue)
                .onChange(of: repeatCue) { _, _ in session.stop() }
            if let speakingSource = session.speakingSource {
                if phrase.words.count > 1 {
                    MediaPhrasePicker(phrase: phrase, english: english, selection: $wordRange)
                    Text(t("Âm thanh gốc phát cả câu. Khi luyện từ hoặc cụm từ, mẫu đọc là giọng máy.",
                           "The original audio uses the whole timed line. Word and phrase samples use the device voice."))
                        .font(.caption).foregroundStyle(SpeaklyWeb.muted)
                }
                Button(t("Nói theo và nghe lại", "Speak and listen back")) { session.stop(); speaking = true }
                    .sheet(isPresented: $speaking) { MediaSpeakingTurn(text: unit.isEmpty ? cue.text : unit, english: english, source: speakingSource, progress: review) }
            }
            DisclosureGroup(t("Gợi ý điền từ", "Fill-in hint")) {
                ForEach(MediaDictation.hint([cue.text], focusing: []), id: \.self) { Text(verbatim: $0).privacySensitive() }
            }
            TextField(t("Nhập lời bạn nghe", "Type what you hear"), text: $session.answer, axis: .vertical)
                .lineLimit(2...6)
                .accessibilityIdentifier("media.local.dictation.answer")
                .focused($writing)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .privacySensitive()
                .onChange(of: session.answer) { _, _ in session.score = nil; session.answerRejected = false }
            Button(t("Kiểm tra", "Check")) {
                writing = false
                do {
                    let checked = try MediaDictation.check([cue.text], answer: session.answer)
                    session.score = checked; session.show = true
                    session.record(checked, english: english)
                    announceResult(t("Độ khớp văn bản: ", "Text match: ") + "\(checked.score)%")
                } catch { session.answerRejected = true }
            }
            .disabled(!MediaDictation.containsWords(session.answer))
            .accessibilityIdentifier("media.local.dictation.check")
            if session.answerRejected || session.answer.utf8.count > MediaDictation.maximumAnswerBytes {
                Text(t("Câu trả lời quá dài để so từng từ. Hãy rút ngắn rồi kiểm tra lại.",
                       "This answer is too long to compare word by word. Shorten it and check again."))
                    .font(.callout).foregroundStyle(SpeaklyWeb.danger)
                    .accessibilityIdentifier("media.local.dictation.tooLong")
            }
            if !session.canTrackMistakes {
                Text(t("Chỉ nguồn đã bấm lưu mới thêm lỗi vào Ôn tập trên máy.",
                       "Only explicitly saved sources add mistakes to Review on this device."))
                    .font(.caption).foregroundStyle(SpeaklyWeb.muted)
            }
            if let score = session.score {
                Text(t("Độ khớp văn bản: ", "Text match: ") + "\(score.score)%").font(.headline)
                DictationCorrections(score, english: english, identifier: "media.local.dictation.corrections")
            }
            if session.score != nil || session.show {
                Text(verbatim: cue.text).textSelection(.enabled).privacySensitive()
                    .accessibilityIdentifier("media.local.transcript")
            }
            // Keep accessible step controls beside the passage as well as a quick-jump slider above.
            if track.cues.count > 1 {
                let progress = t("Câu ", "Line ") + String(session.index + 1) + "/" + String(track.cues.count)
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 10) {
                        cueStep(-1, total: track.cues.count)
                        Spacer(minLength: 0)
                        Text(progress).font(.subheadline)
                        Spacer(minLength: 0)
                        cueStep(1, total: track.cues.count)
                    }
                    VStack(alignment: .leading, spacing: 4) {
                        Text(progress).font(.subheadline)
                        cueStep(-1, total: track.cues.count)
                        cueStep(1, total: track.cues.count)
                    }
                }
            }
            Button(session.show ? t("Ẩn lời", "Hide line") : t("Xem lời", "Show line")) {
                session.show.toggle()
                if !session.show { session.score = nil }
            }
            .accessibilityIdentifier("media.local.reveal")
            .id(ScrollTarget.currentCue)
            Button(t("Lưu nguồn và vị trí trên máy", "Save source and position on device")) {
                Task { await session.saveSource(english: english) }
            }.accessibilityIdentifier("media.local.saveSource")
            Text(t("Khi bấm lưu, Speakly giữ phụ đề, mốc và quyền mở tệp trên máy để tìm lại. Không sao lưu lên mạng.",
                   "Saving keeps captions, timing and file access on this device for search; nothing is uploaded."))
                .font(.caption).foregroundStyle(SpeaklyWeb.muted)
            if review != nil {
                Button(t("Lưu nguồn và tạo thẻ từ câu", "Save source and create flashcard")) {
                    session.stop()
                    Task {
                        guard let origin = await session.saveSource(english: english) else { return }
                        card = ReviewCard(id: UUID().uuidString.lowercased(), front: String((unit.isEmpty ? cue.text : unit).prefix(400)),
                                          back: "", example: String(cue.text.prefix(600)),
                                          source: MediaCardOrigin.saved(origin).encoded)
                    }
                }.accessibilityIdentifier("media.local.card")
            }
            if session.supportsMarks { bookmarks }
            Button(t("Đóng bài và xóa bản sao tạm", "Close lesson and remove temporary copy"), role: .destructive) {
                session.clear()
            }
            .accessibilityIdentifier("media.local.close")
        } header: {
            Text(cue.start.formatted() + " – " + cue.end.formatted() + " s")
        }
        .disabled(session.opening)
    }
}
#endif

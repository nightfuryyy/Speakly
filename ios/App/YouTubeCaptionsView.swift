#if !INSTALL_A
import Foundation
import SpeaklyCore
import SpeaklyServices
import SpeaklyDesign
import SpeaklyFeatures
import SwiftUI
import UniformTypeIdentifiers

/// One selected file, one video, one view lifetime. Reading the captions does not load the player.
struct YouTubeCaptionsView: View {
    let clip: YouTubeClip
    let english: Bool
    let playerReady: Bool
    let resumed: Bool
    let loopFailed: Bool
    let saved: () -> Void
    let stopLoop: () -> Void
    let loop: (YouTubeCaptions.Seek, YouTubeCaptions.Seek) -> Void
    let showSelection: () -> Void
    let showComposer: () -> Void
    let jump: (YouTubeCaptions.Seek) -> Void
    let captionAI: YouTubeAICaptionsPanel.Client?
    /// The parent can close these captions too, so it needs to know what that would discard.
    let unsavedChanged: (Bool) -> Void

    private struct Import: Identifiable {
        let id = UUID()
        let url: URL
    }
    private enum Mode: String, Hashable { case scenes, lines }
    private enum ReviewUpdate { case idle, saving, saved, failed }
    @State private var picker = false
    @State private var pasted = ""
    @State private var pasteID: UUID?
    @State private var generated: String?
    @State private var sourceID = UUID()
    @State private var title = ""
    @State private var savedNotice = false
    @State private var isSaved = false
    @State private var savedTitle = ""
    @State private var savedOffset = 0
    @State private var retryWrite: Task<Void, Never>?
    @State private var reviewUpdate = ReviewUpdate.idle
    @State private var looping = false
    @State private var dictating = false
    @State private var transcriptOpen = false
    @FocusState private var writing: Bool
    @State private var answer = ""
    @State private var answerRevision = UUID()
    @State private var answerRejected = false
    @State private var saveFailed = false
    @State private var result: MediaDictation?
    #if DEBUG && targetEnvironment(simulator)
    @State private var fixturePicker = false
    @State private var fixturePickID: UUID?
    #endif
    @State private var job: Import?
    @State private var captions: YouTubeCaptions?
    @State private var issue: LocalTrackError?
    @State private var mode: Mode = .scenes
    @State private var selected = 0
    @State private var page = 0
    @State private var offset = 0
    @Environment(\.scenePhase) private var phase

    private static let perPage = 20
    private let importer = DeviceCaptionImport()
    private static let captionTypes = ["srt", "vtt"].compactMap { UTType(filenameExtension: $0) } + [.plainText]
    private func t(_ vi: String, _ en: String) -> String { english ? en : vi }

    private var unsaved: Bool {
        if !pasted.isEmpty || (result == nil && !answer.isEmpty) { return true }
        return captions != nil && (!isSaved || title != savedTitle || offset != savedOffset)
    }

    private var dictationInput: Binding<String> {
        let revision = answerRevision
        return Binding(get: { answer }, set: { next in
            guard revision == answerRevision, result == nil, next != answer else { return }
            // Refuse an oversized paste; never erase what was already typed.
            if next.utf8.count <= MediaDictation.maximumAnswerBytes { answer = next; answerRejected = false }
            else {
                answerRejected = true
                answerRevision = UUID()  // Show the kept answer again, not the refused paste.
            }
        })
    }

    init(clip: YouTubeClip, english: Bool, playerReady: Bool, restored: YouTubeCaptions.RestoredPassage?,
         loopFailed: Bool, saved: @escaping () -> Void, stopLoop: @escaping () -> Void,
         loop: @escaping (YouTubeCaptions.Seek, YouTubeCaptions.Seek) -> Void,
         showSelection: @escaping () -> Void, showComposer: @escaping () -> Void,
         jump: @escaping (YouTubeCaptions.Seek) -> Void, captionAI: YouTubeAICaptionsPanel.Client? = nil,
         unsavedChanged: @escaping (Bool) -> Void = { _ in }) {
        self.clip = clip; self.english = english; self.playerReady = playerReady
        self.captionAI = captionAI
        self.unsavedChanged = unsavedChanged
        resumed = restored != nil
        self.loopFailed = loopFailed; self.saved = saved; self.stopLoop = stopLoop
        self.loop = loop; self.showSelection = showSelection; self.showComposer = showComposer; self.jump = jump
        if let restored {
            let index: Int
            switch restored.location {
            case .scene(let scene):
                _mode = State(initialValue: .scenes)
                index = scene
            case .line(let line):
                _mode = State(initialValue: .lines)
                index = line
            }
            _sourceID = State(initialValue: restored.sourceID)
            _title = State(initialValue: restored.title)
            _captions = State(initialValue: restored.captions)
            _selected = State(initialValue: index)
            _page = State(initialValue: index / Self.perPage)
            _offset = State(initialValue: restored.offset)
            _isSaved = State(initialValue: true)
            _savedTitle = State(initialValue: restored.title)
            _savedOffset = State(initialValue: restored.offset)
            _dictating = State(initialValue: restored.opensDictation)
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Divider()
            Text(t("Luyện với phụ đề có sẵn", "Practice with local captions"))
                .font(.headline).accessibilityAddTraits(.isHeader)
            if resumed, let captions { exercise(captions).disabled(job != nil) }
            Text(t("Chọn tệp SRT/VTT của đúng video này (tối đa 5 MB). Không tải lên mạng.",
                   "Choose an SRT/VTT file for this video (up to 5 MB). Nothing is uploaded."))
                .font(.callout).foregroundStyle(SpeaklyWeb.muted)
            if job == nil {
                Button {
                    chooseFile()
                } label: {
                    Label(captions == nil ? t("Chọn tệp phụ đề", "Choose caption file")
                                        : t("Đổi tệp phụ đề", "Replace caption file"),
                          systemImage: "captions.bubble")
                        .frame(minHeight: 44, alignment: .leading)
                }
                .accessibilityIdentifier("youtube.captions.choose")
            } else {
                ProgressView(t("Đang đọc phụ đề…", "Opening captions…"))
                Button(t("Hủy nhập", "Cancel import"), role: .cancel) { job = nil }
                    .buttonStyle(SpeaklyLinkButtonStyle())
            }
            DisclosureGroup(t("Dán phụ đề SRT/VTT", "Paste timed SRT/VTT captions")) {
                TextField(t("Văn bản phụ đề có mốc", "Timed caption text"), text: Binding(
                    get: { pasted }, set: { next in
                        if next.utf8.count <= YouTubeCaptions.subtitleBytes { pasted = next }
                        else { issue = .size }
                    }), axis: .vertical)
                    .lineLimit(2...6).speaklyInput().privacySensitive()
                    .accessibilityIdentifier("youtube.captions.pasted")
                Button(t("Dùng phụ đề đã dán", "Use pasted captions")) {
                    job = nil; issue = nil; generated = nil; pasteID = UUID()
                }
                .buttonStyle(SpeaklySecondaryButtonStyle())
                .disabled(pasted.isEmpty)
            }
            if let captionAI, job == nil {
                YouTubeAICaptionsPanel(clip: clip, english: english, client: captionAI) { vtt in
                    issue = nil; generated = vtt; pasteID = UUID()
                }
            }
            if let issue {
                Label(message(issue), systemImage: "exclamationmark.triangle").font(.callout)
                    .accessibilityIdentifier("youtube.captions.issue")
            }
            if !resumed, let captions { exercise(captions).disabled(job != nil) }
        }
        .task {
            // After layout, put the requested saved cue in view instead of landing at the importer.
            guard resumed else { return }
            await Task.yield()
            if !Task.isCancelled { showSelection() }
        }
        .task(id: pasteID) {
            guard let id = pasteID else { return }
            do {
                let decoded = try await importer.paste(generated ?? pasted)
                try Task.checkCancellation()
                guard pasteID == id else { return }
                resetDetail()
                captions = decoded; sourceID = UUID(); title = ""; isSaved = false; savedNotice = false
                choose(decoded.scenes.isEmpty ? .lines : .scenes, decoded)
                offset = 0; issue = nil
                if generated == nil { pasted = "" }
            } catch is CancellationError {} catch { issue = (error as? LocalTrackError) ?? .subtitles }
            if pasteID == id { pasteID = nil; generated = nil }
        }
        .fileImporter(isPresented: $picker, allowedContentTypes: Self.captionTypes) {
            receiveSelection($0)
        }
        #if DEBUG && targetEnvironment(simulator)
        .sheet(isPresented: $fixturePicker) {
            SimulatorMediaPicker(choices: [.lateVTT, .shortVTT, .oversized],
                                 prefix: "youtube.captions.fixture.choose.", pick: fixtureSelection)
        }
        #endif
        .task(id: job?.id) {
            guard let request = job else { return }
            do {
                let decoded = try await importer.open(request.url)
                try Task.checkCancellation()
                guard job?.id == request.id else { return }
                resetDetail()
                captions = decoded; sourceID = UUID(); title = ""; isSaved = false; savedNotice = false
                choose(decoded.scenes.isEmpty ? .lines : .scenes, decoded)
                offset = 0
            } catch is CancellationError {
                return
            } catch {
                guard job?.id == request.id else { return }
                issue = (error as? LocalTrackError) ?? .invalidFile
            }
            if job?.id == request.id { job = nil }
        }
        .onChange(of: writing) { _, focused in
            if focused && dictating && result == nil { showComposer() }
        }
        .onChange(of: result?.score) { _, score in
            if score != nil { showSelection() }
        }
        .onDisappear {
            #if DEBUG && targetEnvironment(simulator)
            fixturePickID = nil
            #endif
            job = nil; pasteID = nil; generated = nil
            stopLoop(); looping = false; writing = false
        }
        .guardsExit(when: unsaved)
        .onChange(of: unsaved, initial: true) { _, value in unsavedChanged(value) }
        .onChange(of: loopFailed) { _, failed in if failed { looping = false } }
        .onChange(of: playerReady) { _, ready in if !ready { looping = false } }
        .onChange(of: phase) { _, value in
            if value == .background { job = nil; pasteID = nil; generated = nil; stopLoop(); looping = false }
        }
    }

    private func chooseFile() {
        issue = nil
        #if DEBUG && targetEnvironment(simulator)
        if SimulatorMediaFiles.root != nil {
            fixturePickID = nil
            fixturePicker = true
            return
        }
        #endif
        picker = true
    }

    private func receiveSelection(_ result: Result<URL, any Error>) {
        switch result {
        case .success(let url): pasteID = nil; job = Import(url: url)
        case .failure: issue = .invalidFile
        }
    }

    #if DEBUG && targetEnvironment(simulator)
    private func fixtureSelection(_ option: SimulatorMediaChoice?) {
        fixturePicker = false
        guard let option else { return }
        let ticket = UUID()
        fixturePickID = ticket
        Task {
            let result: Result<URL, any Error>
            do { result = .success(try await SimulatorMediaFiles.pickerResult(option)) }
            catch { result = .failure(error) }
            guard fixturePickID == ticket else { return }
            receiveSelection(result)
            fixturePickID = nil
        }
    }
    #endif

    @ViewBuilder
    private func exercise(_ track: YouTubeCaptions) -> some View {
        Text(t("Cảnh 10–30 giây được chia theo lời và mốc phụ đề. Chưa phân tích nhạc, tạp âm hay xác minh mốc bằng âm thanh.",
               "The 10–30 second scenes use subtitle text and timestamps only. Audio, music and background noise are not analysed."))
            .font(.callout).foregroundStyle(SpeaklyWeb.muted)
        if track.scenes.isEmpty {
            Text(t("Chưa có cảnh phù hợp 10–30 giây. Bạn vẫn có thể chọn từng câu.",
                   "No suitable 10–30 second scenes. You can still pick individual lines."))
                .font(.callout).accessibilityIdentifier("youtube.captions.noScenes")
        } else {
            Picker(t("Cách xem phụ đề", "Caption view"), selection: Binding(
                get: { mode }, set: { choose($0, track) }
            )) {
                Text(t("Cảnh (\(track.scenes.count))", "Scenes (\(track.scenes.count))")).tag(Mode.scenes)
                Text(t("Dòng (\(track.cues.count))", "Lines (\(track.cues.count))")).tag(Mode.lines)
            }
            .accessibilityIdentifier("youtube.captions.mode")
        }
        let count = mode == .scenes ? track.scenes.count : track.cues.count
        if count > 0 {
            if let interval = selection(track, index: selected) {
                detail(track, interval)
            }
            let first = page * Self.perPage
            let stop = min(first + Self.perPage, count)
            if first < stop {
                Divider()
                Text(t("Chọn đoạn", "Choose a passage"))
                    .font(.headline).accessibilityAddTraits(.isHeader)
                ForEach(first..<stop, id: \.self) { index in
                    if let info = selection(track, index: index) {
                        let title = (mode == .scenes ? t("Cảnh ", "Scene ") : t("Dòng ", "Line "))
                            + String(index + 1) + " · " + time(info.start) + "–" + time(info.end)
                        Button {
                            if selected != index { resetDetail(); selected = index }
                            showSelection()
                        } label: {
                            Label {
                                VStack(alignment: .leading, spacing: 4) {
                                    Text(title).font(.subheadline.weight(.semibold))
                                    Text(verbatim: track.cues[info.cueIndices.lowerBound].text)
                                        .font(.callout).foregroundStyle(SpeaklyWeb.muted).lineLimit(2).privacySensitive()
                                }
                            } icon: {
                                Image(systemName: selected == index ? "checkmark.circle.fill" : "circle")
                            }
                            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityAddTraits(selected == index ? .isSelected : [])
                        .accessibilityIdentifier("youtube.captions.choice.\(index)")
                    }
                }
            }
            if count > Self.perPage {
                Stepper(t("Trang ", "Page ") + "\(page + 1)/\((count + Self.perPage - 1) / Self.perPage)",
                        value: $page, in: 0...((count - 1) / Self.perPage))
            }
        }
    }

    private struct Segment {
        let start, end: Double
        let cueIndices: Range<Int>
    }

    private func selection(_ track: YouTubeCaptions, index: Int) -> Segment? {
        if mode == .scenes {
            guard track.scenes.indices.contains(index) else { return nil }
            let scene = track.scenes[index]
            return Segment(start: scene.start, end: scene.end, cueIndices: scene.cueIndices)
        }
        guard track.cues.indices.contains(index) else { return nil }
        let cue = track.cues[index]
        return Segment(start: cue.start, end: cue.end, cueIndices: index..<(index + 1))
    }

    @ViewBuilder
    private func detail(_ track: YouTubeCaptions, _ interval: Segment) -> some View {
        let begin = YouTubeCaptions.seek(start: interval.start, offsetTenths: offset)
        Divider()
        Text(t("Đoạn đang chọn · ", "Selected passage · ") + time(interval.start) + "–" + time(interval.end))
            .id("youtube.captions.selected")
            .font(.headline).accessibilityAddTraits(.isHeader)
            .accessibilityIdentifier("youtube.captions.selected")
        if resumed {
            Text(t("Video đã lưu: ", "Saved video: ") + clip.id)
                .font(.caption).privacySensitive()
                .accessibilityIdentifier("youtube.captions.savedVideo")
        }
        dictationPanel(track, interval)
        Button {
            transcriptOpen.toggle()
        } label: {
            Label(transcriptOpen ? t("Ẩn lời thoại", "Hide transcript") : t("Xem lời thoại", "Show transcript"),
                  systemImage: transcriptOpen ? "chevron.up" : "chevron.down")
                .frame(minHeight: 44, alignment: .leading)
        }
        .accessibilityValue(transcriptOpen ? t("Đã mở", "Expanded") : t("Đã thu", "Collapsed"))
        .accessibilityIdentifier("youtube.captions.transcript")
        if transcriptOpen {
            VStack(alignment: .leading, spacing: 8) {
                ForEach(interval.cueIndices, id: \.self) { line in
                    Text(verbatim: track.cues[line].text).textSelection(.enabled).privacySensitive()
                        .accessibilityIdentifier("youtube.captions.transcript.line.\(line)")
                }
            }.padding(.vertical, 8)
        }
        let shift = (Double(offset) / 10).formatted(.number.precision(.fractionLength(1)))
        Stepper(t("Độ lệch: ", "Offset: ") + shift + " s", value: $offset, in: -100...100)
            .onChange(of: offset) { _, _ in
                stopLoop()
                looping = false
                savedNotice = false
            }
            .accessibilityIdentifier("youtube.captions.offset")
        if offset != 0 {
            Button(t("Đặt lại mốc", "Reset timing")) { offset = 0 }.buttonStyle(SpeaklyLinkButtonStyle())
        }
        TextField(t("Tên nguồn đã lưu (tùy chọn)", "Saved title (optional)"), text: Binding(
            get: { title }, set: { title = String($0.prefix(120)) }))
            .speaklyInput().privacySensitive()
        Button(t("Lưu nguồn phụ đề và vị trí trên máy", "Save captions and position on device")) {
            do {
                let name = title.trimmingCharacters(in: .whitespacesAndNewlines)
                let written = (title: title, offset: offset)
                let source = try MediaShelfSource(id: sourceID, title: name.isEmpty ? "YouTube · " + clip.id : name, videoID: clip.id,
                    cues: track.cues, selection: interval.cueIndices.lowerBound, offset: offset,
                    sceneEnd: mode == .scenes ? interval.cueIndices.upperBound : nil)
                Task {
                    do {
                        try await MediaShelf.shared.save(source)
                        guard sourceID == source.id else { return }
                        savedTitle = written.title; savedOffset = written.offset
                        isSaved = true; savedNotice = true; saveFailed = false; saved()
                    }
                    catch { saveFailed = true; announceResult(saveProblem) }
                }
            } catch { saveFailed = true; announceResult(saveProblem) }
        }
        .buttonStyle(SpeaklySecondaryButtonStyle())
        .accessibilityIdentifier("youtube.captions.save")
        if saveFailed {
            Text(saveProblem).font(.callout).foregroundStyle(SpeaklyWeb.danger)
                .accessibilityIdentifier("youtube.captions.saveError")
        }
        Text(savedNotice ? t("Đã lưu trên máy.", "Saved on this device.") :
             t("Chỉ khi bấm lưu, Speakly mới giữ phụ đề và mốc trên máy. Không tải video.",
               "Saving keeps the captions and timing locally, not the video."))
            .font(.caption).foregroundStyle(SpeaklyWeb.muted)
        if playerReady {
            if let begin {
                Button {
                    looping = false; jump(begin)
                } label: {
                    Label(t("Tới mốc ", "Seek to ") + time(Double(begin.milliseconds) / 1000),
                          systemImage: "forward.end")
                        .frame(minHeight: 44, alignment: .leading)
                }
                .accessibilityIdentifier("youtube.captions.seek")
                if let end = YouTubeCaptions.seek(start: interval.end, offsetTenths: offset),
                   end.milliseconds > begin.milliseconds {
                    Button(looping ? t("Tắt lặp đoạn", "Stop looping passage") : t("Lặp đoạn khi đang phát", "Loop passage while playing")) {
                        if looping { stopLoop() } else { loop(begin, end) }
                        looping.toggle()
                    }
                    .buttonStyle(SpeaklyLinkButtonStyle())
                    .accessibilityIdentifier("youtube.captions.loop")
                }
                Text(t("YouTube có thể nhảy tới khung hình gần mốc. Bấm phát trong trình YouTube; lặp dùng mốc đầu và cuối.",
                       "YouTube may seek to a nearby frame. Press Play in YouTube; repeat uses both passage boundaries."))
                    .font(.caption).foregroundStyle(SpeaklyWeb.muted)
            } else {
                Text(t("Mốc đã lệch ra ngoài phạm vi. Hãy đặt lại độ lệch.", "This offset is out of range. Reset timing."))
                    .font(.callout)
            }
        } else {
            Text(t("Bạn có thể đọc phụ đề mà không bật trình phát. Để chuyển mốc, hãy tải trình phát YouTube trước.",
                   "Captions can be read without the player. Load the YouTube player to seek."))
                .font(.callout).foregroundStyle(SpeaklyWeb.muted)
        }
    }

    private var saveProblem: String {
        t("Chưa lưu được. Kho có thể đã đầy, hãy xóa một nguồn cũ rồi thử lại.",
          "Could not save. The shelf may be full; remove an older source and try again.")
    }

    @ViewBuilder private func dictationPanel(_ track: YouTubeCaptions, _ interval: Segment) -> some View {
        Button(dictating ? t("Trở lại đoạn đang luyện", "Back to this passage") : t("Nghe chép đoạn này", "Dictate this passage")) {
            answerRevision = UUID(); answer = ""; answerRejected = false; result = nil; writing = false
            reviewUpdate = .idle; dictating.toggle()
            if dictating { showSelection() }
        }
        .buttonStyle(SpeaklyStepButtonStyle(primary: !dictating))
        .accessibilityIdentifier("youtube.captions.dictate")
        if dictating {
            let reference = interval.cueIndices.map { track.cues[$0].text }
            let usable = MediaDictation.supports(reference)
            if !usable {
                Text(t("Đoạn dài quá để chấm cùng lúc. Chuyển sang Dòng và chọn một câu.",
                       "This passage is too long to check in one turn. Switch to Lines and choose one cue."))
            }
            if let grade = result {
                Text(t("Độ khớp văn bản: ", "Text match: ") + "\(grade.score)%")
                    .accessibilityIdentifier("youtube.captions.dictation.score")
                switch reviewUpdate {
                case .idle:
                    EmptyView()
                case .saving:
                    ProgressView(t("Đang cập nhật mục cần ôn…", "Updating Review…"))
                case .saved:
                    Text(t("Đã cập nhật mục ôn tập trên máy.", "Review updated on this device."))
                        .font(.caption)
                        .accessibilityIdentifier("youtube.captions.dictation.committed")
                case .failed:
                    Text(t("Chưa cập nhật được danh sách cần ôn.", "The saved review queue could not be updated."))
                        .accessibilityIdentifier("youtube.captions.dictation.commitFailed")
                }
                DictationCorrections(grade, english: english, identifier: "youtube.captions.dictation.corrections")
                Text(t("Bạn đã nhập: ", "You typed: ") + answer).privacySensitive()
                Button(t("Sửa câu trả lời", "Edit answer")) {
                    answerRevision = UUID(); self.result = nil; reviewUpdate = .idle
                }
                .buttonStyle(SpeaklyLinkButtonStyle())
            } else {
                dictationComposer(reference, interval, usable: usable)
            }
            DisclosureGroup(t("Gợi ý điền từ", "Show fill-in hint")) {
                Text(MediaDictation.hint(reference, focusing: []).joined(separator: " ")).privacySensitive()
            }
            if !isSaved {
                Text(t("Lưu nguồn nếu muốn giữ lỗi để ôn lại trên máy.", "Save this source to keep its mistakes in Review on this device."))
            }
        }
    }

    private func dictationComposer(_ reference: [String], _ interval: Segment, usable: Bool) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            // Review opens in a nested navigation sheet. Keep the real actions by the input
            // rather than relying on SwiftUI to surface this destination's keyboard toolbar.
            HStack {
                Button { grade(reference, interval) } label: {
                    Text(t("Đối chiếu chữ", "Check typed words")).frame(minHeight: 32)
                }
                .frame(minHeight: 44)
                .buttonStyle(SpeaklyPrimaryButtonStyle())
                .disabled(!usable || !MediaDictation.containsWords(answer))
                .accessibilityIdentifier("youtube.captions.dictation.check")
                if writing {
                    Button { writing = false } label: {
                        Text(t("Xong", "Done")).frame(minHeight: 44)
                    }
                    .accessibilityIdentifier("youtube.captions.dictation.done")
                }
            }
            TextField(t("Nhập lời nghe được", "Type what you hear"), text: dictationInput, axis: .vertical)
                .lineLimit(2...4)
                .speaklyInput()
                .id(answerRevision)
                .privacySensitive()
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .focused($writing)
                .accessibilityIdentifier("youtube.captions.dictation.answer")
            if answerRejected {
                Text(t("Câu trả lời quá dài để so từng từ. Hãy rút ngắn hoặc chọn một câu.",
                       "This answer is too long to compare. Shorten it or choose a single line."))
                    .font(.callout).foregroundStyle(SpeaklyWeb.danger)
                    .accessibilityIdentifier("youtube.captions.dictation.tooLong")
            }
        }
        .id("youtube.captions.dictation.composer")
    }

    private func grade(_ reference: [String], _ interval: Segment) {
        guard result == nil, MediaDictation.supports(reference), MediaDictation.containsWords(answer) else { return }
        do {
            let checked = try MediaDictation.check(reference, answer: answer)
            result = checked; writing = false; answerRejected = false
            announceResult(t("Độ khớp văn bản: ", "Text match: ") + "\(checked.score)%")
            if isSaved {
                let position = MediaShelfPosition(sourceID: sourceID, line: interval.cueIndices.lowerBound,
                    youtube: true, retryEnd: mode == .scenes ? interval.cueIndices.upperBound : nil)
                let previous = retryWrite, shift = offset, entry = answerRevision
                reviewUpdate = .saving
                retryWrite = Task {
                    await previous?.value
                    do {
                        try await MediaShelf.shared.record(position, exact: checked.corrections.isEmpty, offset: shift)
                        if answerRevision == entry { reviewUpdate = .saved }
                    } catch {
                        if answerRevision == entry { reviewUpdate = .failed }
                    }
                }
            }
        } catch { answerRejected = true }
    }

    private func resetDetail() {
        stopLoop(); looping = false; answerRevision = UUID(); writing = false; answer = ""
        result = nil; dictating = false; savedNotice = false; reviewUpdate = .idle
        transcriptOpen = false; answerRejected = false; saveFailed = false
    }

    private func choose(_ newMode: Mode, _ track: YouTubeCaptions) {
        resetDetail(); mode = newMode
        let start = Double(clip.start)
        switch mode {
        case .scenes:
            selected = track.scenes.firstIndex { $0.end > start } ?? max(0, track.scenes.count - 1)
        case .lines:
            selected = track.cues.firstIndex { $0.end > start } ?? max(0, track.cues.count - 1)
        }
        page = selected / Self.perPage
    }

    private func message(_ issue: LocalTrackError) -> String {
        switch issue {
        case .size: t("Tệp phụ đề quá lớn hoặc có quá nhiều dòng.", "The caption file or cue count exceeds the limit.")
        case .subtitles: t("Không tìm thấy lời thoại hợp lệ. Thử tệp UTF-8 SRT/VTT có mốc thời gian.",
                           "No usable timed captions. Try a UTF-8 SRT/VTT file with timestamps.")
        default: t("Không đọc được tệp. Hãy chọn tệp .srt hoặc .vtt đang mở được trên máy.",
                   "Cannot read the file. Choose an accessible .srt or .vtt file.")
        }
    }

    private func time(_ value: Double) -> String {
        let tick = Int((value * 10).rounded())
        let total = tick / 10
        let seconds = total % 60
        let minutes = (total / 60) % 60
        let padded = String(format: "%02d:%02d", minutes, seconds)
        let clock = total >= 3600 ? "\(total / 3600):" + padded : padded
        return tick % 10 == 0 ? clock : clock + "." + String(tick % 10)
    }
}
#endif

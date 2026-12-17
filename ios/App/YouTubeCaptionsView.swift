#if !INSTALL_A
import Foundation
import SpeaklyCore
import SpeaklyServices
import SwiftUI
import UniformTypeIdentifiers
#if DEBUG && targetEnvironment(simulator)
import SpeaklyFeatures
#endif

/// One selected file, one video, one view lifetime. Reading the captions does not load the player.
struct YouTubeCaptionsView: View {
    let clip: YouTubeClip
    let english: Bool
    let playerReady: Bool
    let showSelection: () -> Void
    let jump: (YouTubeCaptions.Seek) -> Void

    private struct Import: Identifiable {
        let id = UUID()
        let url: URL
    }
    private enum Mode: String, Hashable { case scenes, lines }
    @State private var picker = false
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

    private let perPage = 20
    private let importer = DeviceCaptionImport()
    private static let captionTypes = ["srt", "vtt"].compactMap { UTType(filenameExtension: $0) } + [.plainText]
    private func t(_ vi: String, _ en: String) -> String { english ? en : vi }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Divider()
            Text(t("Luyện với phụ đề có sẵn", "Practice with local captions"))
                .font(.headline).accessibilityAddTraits(.isHeader)
            Text(t("Chọn phụ đề từ đúng bản video mà bạn có quyền dùng. Speakly đọc tệp UTF-8 SRT/VTT (tối đa 5 MB) trong phiên này và không gửi phụ đề lên mạng.",
                   "Choose a caption file for this exact video that you have permission to use. Speakly reads UTF-8 SRT/VTT (up to 5 MB) only for this session and does not upload captions."))
                .font(.callout).foregroundStyle(.secondary)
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
                    .frame(minHeight: 44)
            }
            if let issue {
                Label(message(issue), systemImage: "exclamationmark.triangle").font(.callout)
                    .accessibilityIdentifier("youtube.captions.issue")
            }
            if let captions { exercise(captions).disabled(job != nil) }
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
                captions = decoded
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
        .onDisappear {
            #if DEBUG && targetEnvironment(simulator)
            fixturePickID = nil
            #endif
            job = nil
        }
        .onChange(of: phase) { _, value in if value == .background { job = nil } }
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
        case .success(let url): job = Import(url: url)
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
            .font(.callout).foregroundStyle(.secondary)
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
            let first = page * perPage
            let stop = min(first + perPage, count)
            if first < stop {
                Divider()
                Text(t("Chọn đoạn", "Choose a passage"))
                    .font(.headline).accessibilityAddTraits(.isHeader)
                ForEach(first..<stop, id: \.self) { index in
                    if let info = selection(track, index: index) {
                        let title = (mode == .scenes ? t("Cảnh ", "Scene ") : t("Dòng ", "Line "))
                            + String(index + 1) + " · " + time(info.start) + "–" + time(info.end)
                        Button {
                            selected = index
                            showSelection()
                        } label: {
                            Label {
                                VStack(alignment: .leading, spacing: 4) {
                                    Text(title).font(.subheadline.weight(.semibold))
                                    Text(verbatim: track.cues[info.cueIndices.lowerBound].text)
                                        .font(.callout).foregroundStyle(.secondary).lineLimit(2).privacySensitive()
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
            if count > perPage {
                Stepper(t("Trang ", "Page ") + "\(page + 1)/\((count + perPage - 1) / perPage)",
                        value: $page, in: 0...((count - 1) / perPage))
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
        DisclosureGroup(t("Lời thoại", "Show transcript")) {
            VStack(alignment: .leading, spacing: 8) {
                ForEach(interval.cueIndices, id: \.self) { line in
                    Text(verbatim: track.cues[line].text).textSelection(.enabled).privacySensitive()
                }
            }.padding(.vertical, 8)
        }
        .accessibilityIdentifier("youtube.captions.transcript")
        let shift = (Double(offset) / 10).formatted(.number.precision(.fractionLength(1)))
        Stepper(t("Độ lệch: ", "Offset: ") + shift + " s", value: $offset, in: -100...100)
            .accessibilityIdentifier("youtube.captions.offset")
        if offset != 0 {
            Button(t("Đặt lại mốc", "Reset timing")) { offset = 0 }.frame(minHeight: 44)
        }
        if playerReady {
            if let begin {
                Button {
                    jump(begin)
                } label: {
                    Label(t("Tới mốc ", "Seek to ") + time(Double(begin.milliseconds) / 1000),
                          systemImage: "forward.end")
                        .frame(minHeight: 44, alignment: .leading)
                }
                .accessibilityIdentifier("youtube.captions.seek")
                Text(t("YouTube có thể nhảy tới khung hình gần mốc. Bài chỉ chuyển mốc bắt đầu, không cắt video.",
                       "YouTube may seek to a nearby frame. This only jumps to the start; it does not cut the video."))
                    .font(.caption).foregroundStyle(.secondary)
            } else {
                Text(t("Mốc đã lệch ra ngoài phạm vi. Hãy đặt lại độ lệch.", "This offset is out of range. Reset timing."))
                    .font(.callout)
            }
        } else {
            Text(t("Bạn có thể đọc phụ đề mà không bật trình phát. Để chuyển mốc, hãy tải trình phát YouTube trước.",
                   "Captions can be read without the player. Load the YouTube player to seek."))
                .font(.callout).foregroundStyle(.secondary)
        }
    }

    private func choose(_ newMode: Mode, _ track: YouTubeCaptions) {
        mode = newMode
        let start = Double(clip.start)
        switch mode {
        case .scenes:
            selected = track.scenes.firstIndex { $0.end > start } ?? max(0, track.scenes.count - 1)
        case .lines:
            selected = track.cues.firstIndex { $0.end > start } ?? max(0, track.cues.count - 1)
        }
        page = selected / perPage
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

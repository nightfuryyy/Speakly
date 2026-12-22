#if !INSTALL_A
import Foundation
import SpeaklyCore
import SpeaklyFeatures
import SpeaklyServices
import SpeaklyDesign
import SwiftUI
import WebKit

private struct EmbeddedLesson: Identifiable {
    let id = UUID()
    let clip: YouTubeClip
    let origin: URL
}

private struct CaptionPractice: Identifiable {
    let id = UUID()
    let saved: YouTubeCaptions.RestoredPassage?
}

private struct CaptionRestoreRequest: Identifiable {
    let id = UUID()
    let position: MediaShelfPosition
}

/// What the learner asked for that would close captions they have not saved.
private enum CaptionExit {
    case close, address(String), saved(MediaShelfPosition)
}

private struct EmbeddedJump: Sendable {
    let id = UUID()
    let time: YouTubeCaptions.Seek
    var end: YouTubeCaptions.Seek? = nil
}

private enum JumpStatus: String {
    case sent, range, unavailable
}

private enum YouTubeStatus: Equatable {
    case idle, loading, ready, unavailable, noEmbed, identity, failed, timeout

    static func event(_ code: String) -> Self? {
        switch code {
        case "ready": .ready
        case "100": .unavailable
        case "101", "150": .noEmbed
        case "153": .identity
        case "2", "5", "failed": .failed
        default: nil
        }
    }
}

struct YouTubeScreen: View {
    let english: Bool
    var initialPosition: MediaShelfPosition? = nil
    var captionAI: YouTubeAICaptionsPanel.Client? = nil
    @State private var restoreFailed = false
    @State private var address = ""
    @State private var addressRevision = UUID()
    @State private var active: EmbeddedLesson?
    @State private var status = YouTubeStatus.idle
    @State private var captionPractice: CaptionPractice?
    @State private var captionsUnsaved = false
    @State private var pendingExit: CaptionExit?
    @State private var requestedRestore: CaptionRestoreRequest?
    @State private var restoreTicket: UUID?
    @State private var openedInitial: MediaShelfPosition?
    @State private var shelfRevision = 0
    @State private var requestedJump: EmbeddedJump?
    @State private var jumpStatus: JumpStatus?
    #if DEBUG && targetEnvironment(simulator)
    @State private var savedCaptionFixtureFailed = false
    #endif
    @FocusState private var editing: Bool
    @Environment(\.scenePhase) private var phase

    private let captionImport = DeviceCaptionImport()

    private var addressEditing: Binding<String> {
        let revision = addressRevision
        return Binding(get: { address }, set: { next in
            guard revision == addressRevision, next != address else { return }
            if YouTubeClip(next)?.id != YouTubeClip(address)?.id { leaveCaptions(for: .address(next)) }
            else { edit(next) }
        })
    }

    private func edit(_ next: String) {
        restoreTicket = nil
        requestedRestore = nil
        restoreFailed = false
        clearPlayer()
        address = next
    }

    /// Saved captions being read will replace whatever is open, so nothing new may be typed there.
    private var restoring: Bool { restoreTicket != nil || requestedRestore != nil }

    private func leaveCaptions(for exit: CaptionExit) {
        // A newer choice wins over a saved source that is still opening.
        restoreTicket = nil
        requestedRestore = nil
        guard captionPractice != nil, captionsUnsaved else { closeCaptions(for: exit); return }
        editing = false
        addressRevision = UUID()  // Put back the address these captions belong to.
        pendingExit = exit
    }

    private func closeCaptions(for exit: CaptionExit) {
        switch exit {
        case .close: requestedJump = nil; captionPractice = nil; captionsUnsaved = false
        case .address(let next): captionPractice = nil; captionsUnsaved = false; edit(next)
        // The current captions stay until the saved ones have been read.
        case .saved(let position): requestedRestore = CaptionRestoreRequest(position: position)
        }
    }

    private func openSaved(_ position: MediaShelfPosition) async {
        let ticket = UUID()
        clearPlayer()
        addressRevision = UUID()
        editing = false
        restoreFailed = false
        restoreTicket = ticket
        defer { if restoreTicket == ticket { restoreTicket = nil } }
        do {
            let source = try await MediaShelf.shared.resolve(position)
            let selected = try await captionImport.restore(source, at: position)
            try Task.checkCancellation()
            guard restoreTicket == ticket else { return }
            // Publish the verified address and selected timed passage in a single MainActor turn.
            // Programmatic updates never run the text field's edit/clear handler.
            address = selected.clip.id
            captionPractice = CaptionPractice(saved: selected)
        } catch is CancellationError {} catch {
            if restoreTicket == ticket { restoreFailed = true }
        }
    }

    private func t(_ vi: String, _ en: String) -> String { english ? en : vi }

    private func clearPlayer() {
        active = nil
        requestedJump = nil
        jumpStatus = nil
        status = .idle
    }

    private func receive(_ state: YouTubeStatus, for id: UUID) {
        guard active?.id == id else { return }
        status = state
        if state != .ready && state != .loading {
            if state != .idle { SupportLog.shared.record(.youtube) }
            active = nil
            requestedJump = nil
            jumpStatus = nil
        }
    }

    private func load(_ clip: YouTubeClip) {
        editing = false
        clearPlayer()
        // SideStore may change the identifier. Never substitute the web app's domain.
        guard let origin = YouTubeClip.origin(installedID: Bundle.main.bundleIdentifier) else {
            SupportLog.shared.record(.youtube)
            status = .identity
            return
        }
        status = .loading
        active = EmbeddedLesson(clip: clip, origin: origin)
    }

    var body: some View {
        ScrollViewReader { scroll in
            ScrollView { contents(scroll: scroll) }
            .speaklyStudyPage()
        }
        .navigationTitle("YouTube")
        .task(id: initialPosition) {
            guard let position = initialPosition, position.youtube, openedInitial != position else { return }
            openedInitial = position
            await openSaved(position)
        }
        #if DEBUG && targetEnvironment(simulator)
        .task {
            // This fixture writes to the same per-test shelf as the real Save button.
            // No fixture changes the search, restore or player behavior.
            guard initialPosition == nil else { return }
            do {
                if try await SimulatorMediaFiles.seedSavedCaptionFixture() { shelfRevision += 1 }
            } catch is CancellationError {} catch {
                savedCaptionFixtureFailed = true
            }
        }
        #endif
        .task(id: requestedRestore?.id) {
            guard let request = requestedRestore else { return }
            await openSaved(request.position)
            // Handled: returning to this tab must not reopen it over newer work.
            if !Task.isCancelled, requestedRestore?.id == request.id { requestedRestore = nil }
        }
        .onDisappear {
            // Also runs on a tab switch. Unload the player, keep the captions and typed answer.
            // Only a restore that was cut short runs again; captions the learner closed stay closed.
            if restoreTicket != nil && requestedRestore == nil { openedInitial = nil }
            restoreTicket = nil; requestedRestore = nil
            clearPlayer()
        }
        .onChange(of: phase) { _, state in if state == .background { clearPlayer() } }
        .alert(t("Bỏ phụ đề chưa lưu?", "Discard unsaved captions?"), isPresented: Binding(
            get: { pendingExit != nil }, set: { if !$0 { pendingExit = nil } }
        ), presenting: pendingExit) { exit in
            Button(t("Bỏ", "Discard"), role: .destructive) {
                closeCaptions(for: exit)
                // Carry on typing the new link, once the alert has let go of the keyboard.
                if case .address = exit { Task { await Task.yield(); editing = true } }
            }
                .accessibilityIdentifier("youtube.captions.discard")
            Button(t("Ở lại", "Stay"), role: .cancel) {}
        } message: { _ in
            Text(t("Phụ đề, chỉnh sửa hoặc câu trả lời chưa lưu ở đây sẽ mất.",
                   "Unsaved captions, edits or answers here will be lost."))
        }
        .task(id: active?.id) {
            guard let id = active?.id else { return }
            do {
                try await Task.sleep(for: .seconds(20))
                if status == .loading { receive(.timeout, for: id) }
            } catch { return }
        }
    }

    @ViewBuilder
    private func contents(scroll: ScrollViewProxy) -> some View {
        VStack(alignment: .leading, spacing: 16) {
            Text(t("Dán liên kết hoặc mã video. Có thể kèm mốc bắt đầu, ví dụ t=102s.",
                   "Paste a video link or ID. A start time such as t=102s is supported."))
            TextField(t("Liên kết hoặc mã video", "YouTube link or ID"), text: addressEditing)
                .speaklyInput()
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .keyboardType(.URL)
                .focused($editing)
                .id(addressRevision)
                .privacySensitive()
                .accessibilityIdentifier("youtube.address")
            #if DEBUG && targetEnvironment(simulator)
            if savedCaptionFixtureFailed {
                Text("Synthetic saved caption setup failed.")
                    .accessibilityIdentifier("youtube.captions.fixture.seedFailed")
            }
            #endif
            if restoreTicket != nil {
                ProgressView(t("Đang mở đoạn đã lưu…", "Opening saved passage…"))
            }
            if restoreFailed {
                Text(t("Nguồn phụ đề đã bị xóa hoặc không còn đọc được.", "This saved caption source is missing or unavailable."))
                    .accessibilityIdentifier("youtube.captions.restoreError")
            }
            MediaShelfBrowser(english: english, youtube: true, revision: shelfRevision) { _, position in
                leaveCaptions(for: .saved(position))
            }
            HStack {
                Text(t("Phát qua trình phát của YouTube.", "Plays in YouTube's player."))
                    .font(.callout).foregroundStyle(SpeaklyWeb.muted)
                Spacer(minLength: 0)
                SpeaklyInfoButton(t("Dữ liệu gửi YouTube", "What YouTube receives"), message: t(
                    "Khi tải trình phát, Speakly gửi YouTube mã video, mã ứng dụng và mốc phát. Bấm chuyển mốc sẽ gửi thời gian mới. Speakly không tải video hoặc lấy phụ đề.",
                    "Loading the player shares the video ID, app ID and start time with YouTube. Seeking sends the new timestamp. Speakly does not download videos or fetch captions."))
            }
            if let clip = YouTubeClip(address) {
                if active == nil {
                    Button(t("Tải trình phát YouTube", "Load YouTube player")) { load(clip) }
                        .buttonStyle(SpeaklyPrimaryButtonStyle())
                        .accessibilityIdentifier("youtube.load")
                }
                if let active {
                    player(active).id("youtube.player")
                    if jumpStatus == .range {
                        Text(t("Mốc nằm sau cuối video. Hãy kiểm tra tệp và độ lệch.",
                               "That timestamp is beyond the video. Check the file and timing offset."))
                            .font(.callout)
                            .accessibilityIdentifier("youtube.captions.seekError")
                    } else if jumpStatus == .unavailable {
                        Text(t("Chưa chuyển được mốc. Dùng thanh thời gian của YouTube hoặc thử lại.",
                               "Could not seek. Use the YouTube scrubber or try again."))
                            .font(.callout)
                            .accessibilityIdentifier("youtube.captions.seekError")
                    }
                    Button(t("Đóng trình phát", "Close player")) { clearPlayer() }
                        .buttonStyle(SpeaklyLinkButtonStyle())
                        .accessibilityIdentifier("youtube.close")
                }
                if let notice {
                    Text(notice).font(.callout)
                        .accessibilityIdentifier("youtube.status")
                }
                Link(destination: clip.original) {
                    Label(t("Mở trên YouTube", "Open on YouTube"), systemImage: "arrow.up.right.square")
                        .frame(minHeight: 44)
                }
                .accessibilityIdentifier("youtube.external")
                if let captionPractice {
                    YouTubeCaptionsView(
                        clip: clip, english: english, playerReady: status == .ready && active != nil,
                        restored: captionPractice.saved, loopFailed: jumpStatus == .range || jumpStatus == .unavailable, saved: { shelfRevision += 1 },
                        stopLoop: { requestedJump = nil },
                        loop: { begin, end in
                            guard status == .ready, active != nil else { return }
                            jumpStatus = nil; requestedJump = EmbeddedJump(time: begin, end: end)
                            scroll.scrollTo("youtube.player", anchor: .top)
                        },
                        showSelection: { scroll.scrollTo("youtube.captions.selected", anchor: .top) },
                        showComposer: { scroll.scrollTo("youtube.captions.dictation.composer", anchor: .top) },
                        jump: { target in
                            guard status == .ready, active != nil else { return }
                            jumpStatus = nil
                            requestedJump = EmbeddedJump(time: target)
                            scroll.scrollTo("youtube.player", anchor: .top)
                        },
                        captionAI: captionAI,
                        unsavedChanged: { captionsUnsaved = $0 }
                    )
                    .id(captionPractice.id)
                    .disabled(restoring)
                    Button(t("Đóng phụ đề", "Close captions")) { leaveCaptions(for: .close) }
                        .buttonStyle(SpeaklyLinkButtonStyle())
                } else {
                    Button(t("Luyện với tệp phụ đề", "Practice with a caption file")) {
                        editing = false
                        captionPractice = CaptionPractice(saved: nil)
                    }
                    .buttonStyle(SpeaklySecondaryButtonStyle())
                    .disabled(restoring)
                    .accessibilityIdentifier("youtube.captions.open")
                }
            } else if !address.isEmpty {
                Text(t("Kiểm tra lại liên kết HTTPS hoặc mã video 11 ký tự.",
                       "Check the HTTPS link or 11-character video ID."))
                    .accessibilityIdentifier("youtube.invalid")
            }
            Text(t("Khi xem, nhấn CC nếu video có phụ đề. Nghe một câu, tạm dừng, tự nhắc lại rồi nghe lại để so sánh.",
                   "Turn on CC if available. Listen to a sentence, pause, repeat it and replay to compare."))
                .font(.callout)
        }
        .padding()
    }

    private func player(_ item: EmbeddedLesson) -> some View {
        GeometryReader { proxy in
            if proxy.size.width >= 200 {
                InlineYouTube(lesson: item, request: requestedJump) { update in
                    receive(update, for: item.id)
                } jumpResult: { command, result in
                    guard active?.id == item.id, requestedJump?.id == command else { return }
                    jumpStatus = result
                }
                    .id(item.id)
                    .frame(width: proxy.size.width, height: 270)
            } else {
                Text(t("Mở rộng cửa sổ hoặc chọn mở trên YouTube.",
                       "Widen the window or open on YouTube."))
            }
        }
        .frame(height: 270)
    }

    private var notice: String? {
        switch status {
        case .idle: nil
        case .loading: t("Đang mở trình phát…", "Opening player…")
        case .ready: t("Dùng nút phát trên video để bắt đầu.", "Use the play button on the video to start.")
        case .identity: t("YouTube chưa xác nhận được ứng dụng (153).", "YouTube could not verify the app (153).")
        case .noEmbed: t("Chủ video không cho phép nhúng.", "The owner does not allow embedding.")
        case .unavailable: t("Video riêng tư hoặc không còn khả dụng.", "The video is private or unavailable.")
        case .failed: t("Không mở được trình phát. Hãy kiểm tra kết nối.", "Cannot open the player. Check your connection.")
        case .timeout: t("Trình phát chưa phản hồi. Thử lại hoặc mở trên YouTube.", "Player timed out. Retry or open on YouTube.")
        }
    }
}

/// Local main document with no user-provided HTML or URL. Only an explicitly selected
/// timestamp is passed to the player; subtitle text, paths and file bytes never are.
private struct InlineYouTube: UIViewRepresentable {
    let lesson: EmbeddedLesson
    let request: EmbeddedJump?
    let update: @MainActor (YouTubeStatus) -> Void
    let jumpResult: @MainActor (UUID, JumpStatus) -> Void

    func makeCoordinator() -> Coordinator { Coordinator(lesson: lesson, update: update) }

    func makeUIView(context: Context) -> WKWebView {
        let configuration = WKWebViewConfiguration()
        configuration.websiteDataStore = .nonPersistent()
        configuration.allowsInlineMediaPlayback = true
        configuration.allowsPictureInPictureMediaPlayback = false
        configuration.allowsAirPlayForMediaPlayback = false
        configuration.mediaTypesRequiringUserActionForPlayback = .all
        configuration.preferences.javaScriptCanOpenWindowsAutomatically = false
        configuration.userContentController.add(context.coordinator, name: "playerStatus")
        let web = WKWebView(frame: .zero, configuration: configuration)
        web.navigationDelegate = context.coordinator
        web.uiDelegate = context.coordinator
        web.allowsLinkPreview = false
        web.scrollView.isScrollEnabled = false
        web.loadHTMLString(document, baseURL: lesson.origin)
        return web
    }

    func updateUIView(_ uiView: WKWebView, context: Context) {
        let coordinator = context.coordinator
        guard let request else {
            if coordinator.lastJump != nil {
                coordinator.lastJump = nil; coordinator.jumpTask?.cancel()
                uiView.evaluateJavaScript("stopClipLoop();", completionHandler: nil)
            }
            return
        }
        guard coordinator.ready, !coordinator.closed, coordinator.lastJump != request.id,
              (0..<86_400_000).contains(request.time.milliseconds) else { return }
        coordinator.lastJump = request.id
        coordinator.jumpTask?.cancel()
        coordinator.jumpTask = Task { @MainActor [weak uiView, weak coordinator] in
            guard let uiView, let coordinator, !coordinator.closed, coordinator.ready, !Task.isCancelled else {
                return
            }
            let result: JumpStatus
            do {
                let args: [String: Any] = ["seconds": Double(request.time.milliseconds) / 1000,
                    "end": Double(request.end?.milliseconds ?? 0) / 1000]
                let value = try await uiView.callAsyncJavaScript(
                    request.end == nil ? "stopClipLoop(); return seekClip(seconds);" : "return loopClip(seconds, end);",
                    arguments: args, contentWorld: .page)
                result = (value as? String).flatMap(JumpStatus.init(rawValue:)) ?? .unavailable
            } catch {
                result = .unavailable
            }
            guard !Task.isCancelled, !coordinator.closed, coordinator.lastJump == request.id else { return }
            jumpResult(request.id, result)
        }
    }

    static func dismantleUIView(_ web: WKWebView, coordinator: Coordinator) {
        coordinator.closed = true
        coordinator.jumpTask?.cancel()
        coordinator.jumpTask = nil
        web.navigationDelegate = nil
        web.uiDelegate = nil
        web.configuration.userContentController.removeScriptMessageHandler(forName: "playerStatus")
        web.pauseAllMediaPlayback(completionHandler: nil)
        web.stopLoading()
        web.loadHTMLString("<!doctype html><title></title>", baseURL: nil)
    }

    // https://developers.google.com/youtube/terms/required-minimum-functionality
    // Only validated ASCII ID, integer time, generated nonce and validated bundle-derived host.
    private var document: String {
        let nonce = lesson.id.uuidString
        let host = lesson.origin.host ?? ""
        return """
        <!doctype html><html><head>
        <meta name="viewport" content="width=device-width,initial-scale=1">
        <meta name="referrer" content="strict-origin-when-cross-origin">
        <meta http-equiv="Content-Security-Policy" content="default-src 'none'; base-uri 'none'; form-action 'none'; script-src 'nonce-\(nonce)' https://www.youtube.com https://s.ytimg.com; style-src 'nonce-\(nonce)'; frame-src https://www.youtube-nocookie.com https://www.youtube.com; connect-src https://www.youtube.com https://www.youtube-nocookie.com">
        <style nonce="\(nonce)">html,body,iframe{border:0;margin:0;width:100%;height:100%;display:block}</style></head>
        <body>
        <iframe id="clip" title="YouTube" allow="encrypted-media; fullscreen" allowfullscreen
          referrerpolicy="strict-origin-when-cross-origin"
          src="https://www.youtube-nocookie.com/embed/\(lesson.clip.id)?enablejsapi=1&amp;playsinline=1&amp;autoplay=0&amp;controls=1&amp;start=\(lesson.clip.start)&amp;origin=https%3A%2F%2F\(host)"></iframe>
        <script nonce="\(nonce)">
        function postStatus(code){window.webkit.messageHandlers.playerStatus.postMessage(String(code));}
        function seekClip(seconds) {
          const player = window.speaklyPlayer;
          if (!player || !Number.isFinite(seconds) || seconds < 0 || seconds >= 86400) return 'unavailable';
          let matching = false;
          try { matching = new URL(player.getVideoUrl()).searchParams.get('v') === '\(lesson.clip.id)'; }
          catch { /* use the configured clip, not a related video's timeline */ }
          const duration = player.getDuration();
          if (matching && Number.isFinite(duration) && duration > 0 && seconds >= duration) return 'range';
          const state = player.getPlayerState();
          // seekTo on an unstarted/cued player would start playback, so cue only in other states.
          if (matching && (state === 1 || state === 2)) player.seekTo(seconds, true);
          else player.cueVideoById({videoId: '\(lesson.clip.id)', startSeconds: seconds});
          return 'sent';
        }
        let clipTimer = { id: null };
        function stopClipLoop() {
          if (clipTimer.id !== null) clearInterval(clipTimer.id);
          clipTimer.id = null;
        }
        function loopClip(start, end) {
          stopClipLoop();
          const p = window.speaklyPlayer;
          if (!p || !Number.isFinite(start) || !Number.isFinite(end) ||
              start < 0 || end <= start || end >= 86400) return 'range';
          const duration = p.getDuration();
          if (Number.isFinite(duration) && duration > 0 && end > duration) return 'range';
          const result = seekClip(start);
          if (result !== 'sent') return result;
          // Never start playback. Repeat only after the learner presses Play on the iframe.
          clipTimer.id = setInterval(function() {
            try {
              if (new URL(p.getVideoUrl()).searchParams.get('v') !== '\(lesson.clip.id)') {
                stopClipLoop(); return;
              }
              if (p.getPlayerState() === 1) {
                const now = p.getCurrentTime();
                if (Number.isFinite(now) && (now < start - 0.15 || now >= end)) p.seekTo(start, true);
              }
            } catch { stopClipLoop(); }
          }, 100);
          return 'sent';
        }
        function onYouTubeIframeAPIReady(){
          window.speaklyPlayer = new YT.Player('clip',{events:{
            onReady:function(){postStatus('ready');},
            onError:function(event){stopClipLoop();postStatus(event.data);}
          }});
        }
        </script>
        <script src="https://www.youtube.com/iframe_api"></script>
        </body></html>
        """
    }

    @MainActor
    final class Coordinator: NSObject, WKNavigationDelegate, WKScriptMessageHandler, WKUIDelegate {
        let lesson: EmbeddedLesson
        let update: @MainActor (YouTubeStatus) -> Void
        var closed = false
        var ready = false
        var lastJump: UUID?
        var jumpTask: Task<Void, Never>?

        init(lesson: EmbeddedLesson, update: @escaping @MainActor (YouTubeStatus) -> Void) {
            self.lesson = lesson
            self.update = update
        }

        func userContentController(_ controller: WKUserContentController, didReceive message: WKScriptMessage) {
            let frame = message.frameInfo
            guard !closed, message.name == "playerStatus", frame.isMainFrame,
                  frame.securityOrigin.protocol == "https", frame.securityOrigin.host == lesson.origin.host,
                  let code = message.body as? String, code.utf8.count < 10,
                  let status = YouTubeStatus.event(code) else { return }
            ready = status == .ready
            update(status)
        }

        func webView(_ webView: WKWebView, decidePolicyFor navigationAction: WKNavigationAction) async
            -> WKNavigationActionPolicy {
            guard !closed, let frame = navigationAction.targetFrame, !navigationAction.shouldPerformDownload,
                  let url = navigationAction.request.url else { return .cancel }
            if frame.isMainFrame {
                // Only the locally loaded document, never an external top-level navigation.
                return navigationAction.navigationType == .other &&
                    (url == lesson.origin || url.absoluteString == "about:blank") ? .allow : .cancel
            }
            guard url.scheme == "https", url.user == nil, url.password == nil, url.port == nil,
                  ["www.youtube.com", "www.youtube-nocookie.com"].contains(url.host ?? "") else { return .cancel }
            return .allow
        }

        func webView(_ webView: WKWebView, decideMediaCapturePermissionsFor origin: WKSecurityOrigin,
                     initiatedBy frame: WKFrameInfo, type: WKMediaCaptureType) async -> WKPermissionDecision {
            .deny
        }

        func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
            if !closed { update(.failed) }
        }

        func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!,
                     withError error: Error) {
            if !closed { update(.failed) }
        }

        func webViewWebContentProcessDidTerminate(_ webView: WKWebView) {
            if !closed { update(.failed) }
        }
    }
}
#endif

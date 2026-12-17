#if !INSTALL_A
import Foundation
import SpeaklyCore
import SwiftUI
import WebKit

private struct EmbeddedLesson: Identifiable {
    let id = UUID()
    let clip: YouTubeClip
    let origin: URL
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
    @State private var address = ""
    @State private var active: EmbeddedLesson?
    @State private var status = YouTubeStatus.idle
    @FocusState private var editing: Bool
    @Environment(\.scenePhase) private var phase

    private func t(_ vi: String, _ en: String) -> String { english ? en : vi }

    private func clearPlayer() {
        active = nil
        status = .idle
    }

    private func receive(_ state: YouTubeStatus, for id: UUID) {
        guard active?.id == id else { return }
        status = state
        if state != .ready && state != .loading { active = nil }
    }

    private func load(_ clip: YouTubeClip) {
        editing = false
        clearPlayer()
        // SideStore may change the identifier. Never substitute the web app's domain.
        guard let origin = YouTubeClip.origin(installedID: Bundle.main.bundleIdentifier) else {
            status = .identity
            return
        }
        status = .loading
        active = EmbeddedLesson(clip: clip, origin: origin)
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Text(t("Dán liên kết hoặc mã video. Có thể kèm mốc bắt đầu, ví dụ t=102s.",
                       "Paste a video link or ID. A start time such as t=102s is supported."))
                TextField(t("Liên kết hoặc mã video", "YouTube link or ID"), text: $address)
                    .textFieldStyle(.roundedBorder)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .keyboardType(.URL)
                    .focused($editing)
                    .privacySensitive()
                    .onChange(of: address) { _, _ in clearPlayer() }
                    .accessibilityIdentifier("youtube.address")
                Text(t("Chỉ khi bạn chọn tải trình phát, Speakly mới kết nối với YouTube và gửi mã video, mốc bắt đầu cùng mã ứng dụng. Không tải video về máy hay tự lấy phụ đề.",
                       "Only loading the player connects Speakly to YouTube with the video ID, start time and app ID. Speakly does not download videos or fetch transcripts."))
                    .font(.callout).foregroundStyle(.secondary)
                if let clip = YouTubeClip(address) {
                    if active == nil {
                        Button(t("Tải trình phát YouTube", "Load YouTube player")) { load(clip) }
                            .buttonStyle(.borderedProminent)
                            .accessibilityIdentifier("youtube.load")
                    }
                    if let active {
                        player(active)
                        Button(t("Đóng trình phát", "Close player")) { clearPlayer() }
                            .frame(minHeight: 44)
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
        .navigationTitle("YouTube")
        .onDisappear { clearPlayer() }
        .onChange(of: phase) { _, state in if state == .background { clearPlayer() } }
        .task(id: active?.id) {
            guard let id = active?.id else { return }
            do {
                try await Task.sleep(for: .seconds(20))
                if status == .loading { receive(.timeout, for: id) }
            } catch { return }
        }
    }

    private func player(_ item: EmbeddedLesson) -> some View {
        GeometryReader { proxy in
            if proxy.size.width >= 200 {
                InlineYouTube(lesson: item) { update in receive(update, for: item.id) }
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

/// Local main document with no user-provided HTML or URL. Never bridge actions, files or user data.
private struct InlineYouTube: UIViewRepresentable {
    let lesson: EmbeddedLesson
    let update: @MainActor (YouTubeStatus) -> Void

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

    func updateUIView(_ uiView: WKWebView, context: Context) {}

    static func dismantleUIView(_ web: WKWebView, coordinator: Coordinator) {
        coordinator.closed = true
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
        function onYouTubeIframeAPIReady(){
          window.speaklyPlayer = new YT.Player('clip',{events:{
            onReady:function(){postStatus('ready');},
            onError:function(event){postStatus(event.data);}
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

import SpeaklyFeatures
import SpeaklyServices
import SpeaklyDesign
import SwiftUI
import WebKit

struct PhoneScoreLauncher: View {
    let player: PracticeModel
    let text: String
    let english: Bool
    @State private var open = false
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            if player.canScoreLocally {
                Button {
                    open = true
                } label: {
                    Label(english ? "Check each sound on device" : "Chấm từng âm trên máy",
                          systemImage: "waveform.badge.magnifyingglass")
                        .frame(minHeight: 44)
                }
                .accessibilityIdentifier("reading.score")
                .sheet(isPresented: $open) {
                    PhoneScoreView(player: player, text: text, english: english)
                }
            } else {
                let seconds = Int((player.takeDurationSeconds ?? 31).rounded(.up))
                Text(english
                     ? "This recording is \(seconds) s. On-device sound scoring supports up to 30 seconds — replay this take or record one shorter sentence."
                     : "Bản thu dài \(seconds) giây. Chấm từng âm trên máy hỗ trợ tối đa 30 giây — hãy nghe lại hoặc thu ngắn hơn cho từng câu.")
                    .font(.footnote).foregroundStyle(SpeaklyWeb.muted)
                    .accessibilityIdentifier("reading.score.tooLong")
            }
        }
    }
}

private nonisolated struct ScoredWord: Decodable, Sendable {
    struct Sound: Decodable, Sendable { let ipa, status: String; let percent: Int? }
    let text: String
    let phones: [Sound]
}

private struct PhoneScoreView: View {
    let player: PracticeModel
    let text: String
    let english: Bool
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var phase
    @State private var pcm: Data?
    @State private var words: [ScoredWord]?
    @State private var failed = false
    @State private var notice = ""
    private func t(_ vi: String, _ en: String) -> String { english ? en : vi }
    var body: some View {
        NavigationStack {
            SpeaklyList {
                Text(verbatim: text).font(.headline)
                Text(t("Điểm ước lượng từ bản thu tối đa 30 giây. Mô hình chạy trên máy. Dấu — nghĩa là chưa đủ rõ để chấm.",
                       "Estimates from up to 30 seconds of audio, processed on this device. A dash means the sound was unclear."))
                    .font(.callout)
                if let words, !words.isEmpty {
                    ForEach(words.indices, id: \.self) { i in
                        let word = words[i]
                        Section(word.text) {
                            LazyVGrid(columns: [GridItem(.adaptive(minimum: 84))]) {
                                ForEach(word.phones.indices, id: \.self) { j in
                                    let phone = word.phones[j]
                                    VStack {
                                        Text(verbatim: "/" + phone.ipa + "/").font(.title3)
                                        Text(phone.percent.map { String($0) + "%" } ?? "—").monospacedDigit()
                                        Text(phone.status == "matched" ? t("Khớp", "Matched") :
                                             phone.status == "practice" ? t("Luyện lại", "Practise") : t("Chưa rõ", "Unclear"))
                                            .font(.caption)
                                    }
                                }
                            }
                        }
                    }
                } else if failed || words != nil {
                    Text(t("Không chấm được. Hãy thu lại đúng câu, rõ tiếng và không quá 30 giây.",
                           "Unable to score. Record this line clearly in 30 seconds or less."))
                } else {
                    ProgressView(t("Đang phân tích trên máy…", "Analysing on device…"))
                }
                DisclosureGroup("Pronunciada · ZIPA · CMUdict") {
                    Text(verbatim: notice).font(.caption)
                }
            }
            .navigationTitle(t("Từng âm", "Speech sounds"))
            .toolbar { Button(t("Đóng", "Close")) { dismiss() } }
            .background {
                if let pcm, words == nil, !failed {
                    OfflineScorer(pcm: pcm, target: text) { result in
                        self.pcm = nil
                        words = result
                        failed = result == nil
                    }.frame(width: 1, height: 1).allowsHitTesting(false).accessibilityHidden(true)
                }
            }
        }
        .task {
            do {
                if let file = Bundle.main.url(forResource: "notice", withExtension: "txt", subdirectory: "Phonemes") {
                    notice = try String(contentsOf: file, encoding: .utf8)
                }
                pcm = try await ReviewWaveConversion.localPCM(player.takeForLocalScoring())
                try await Task.sleep(for: .seconds(75))
                if words == nil { failed = true; pcm = nil }
            } catch is CancellationError {} catch { failed = true }
        }
        // Leaving the app ends the analysis; finished results stay.
        .onChange(of: phase) { _, state in if state == .background && words == nil && !failed { dismiss() } }
    }
}

/// WebKit runs only the bundled scorer. No browser session, web app, URLs from content or network fetches.
private struct OfflineScorer: UIViewRepresentable {
    let pcm: Data
    let target: String
    let complete: @MainActor ([ScoredWord]?) -> Void

    func makeCoordinator() -> Coordinator { Coordinator(self) }
    func makeUIView(context: Context) -> WKWebView {
        let config = WKWebViewConfiguration()
        config.websiteDataStore = .nonPersistent()
        let view = WKWebView(frame: .zero, configuration: config)
        view.navigationDelegate = context.coordinator
        if let url = Bundle.main.url(forResource: "index", withExtension: "html", subdirectory: "Phonemes") {
            view.loadFileURL(url, allowingReadAccessTo: url.deletingLastPathComponent())
        } else { Task { complete(nil) } }
        return view
    }
    func updateUIView(_ uiView: WKWebView, context: Context) {}
    static func dismantleUIView(_ view: WKWebView, coordinator: Coordinator) {
        coordinator.work?.cancel()
        view.navigationDelegate = nil
        view.stopLoading()
    }
    final class Coordinator: NSObject, WKNavigationDelegate {
        let owner: OfflineScorer
        var work: Task<Void, Never>?
        init(_ owner: OfflineScorer) { self.owner = owner }
        func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
            guard work == nil else { return }
            work = Task { @MainActor [owner] in
                do {
                    let result = try await webView.callAsyncJavaScript("return await scoreLocal(audio, target)",
                        arguments: ["audio": owner.pcm.base64EncodedString(), "target": owner.target],
                        in: nil, contentWorld: .page)
                    guard let json = result as? String, json.utf8.count <= 512_000 else {
                        throw CocoaError(.fileReadCorruptFile)
                    }
                    let words = try JSONDecoder().decode([ScoredWord].self, from: Data(json.utf8))
                    if !Task.isCancelled { owner.complete(words) }
                } catch { if !Task.isCancelled { owner.complete(nil) } }
            }
        }
        func webViewWebContentProcessDidTerminate(_ webView: WKWebView) { owner.complete(nil) }
        func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) { owner.complete(nil) }
    }
}

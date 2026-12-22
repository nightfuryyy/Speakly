import AVFoundation
import SpeaklyCore
import SpeaklyServices
import SpeaklyDesign
import SwiftUI

struct OwnerLibraryView: View {
    let english: Bool
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var phase
    @State private var api = OwnerLibrary()
    @State private var username = ""
    @State private var password = ""
    @State private var expiry: Date?
    @State private var texts = [OwnerText]()
    @State private var tracks = [OwnerTrack]()
    @State private var audio = false
    @State private var query = ""
    @State private var group = ""
    @State private var level = ""
    @State private var kind = ""
    @State private var onlyReady = false
    @State private var player: AVAudioPlayer?
    @State private var playing: Int?
    @State private var issue = ""
    @State private var task: Task<Void, Never>?
    @State private var version = UUID()
    private func t(_ vi: String, _ en: String) -> String { english ? en : vi }

    var body: some View {
        NavigationStack {
            SpeaklyList {
                if expiry == nil {
                    Section {
                        TextField(t("Tên đăng nhập", "Username"), text: $username)
                            .textInputAutocapitalization(.never).autocorrectionDisabled().textContentType(.username)
                        SecureField(t("Mật khẩu", "Password"), text: $password).textContentType(.password)
                        Button(t("Đăng nhập", "Sign in")) { login() }
                            .disabled(username.isEmpty || password.isEmpty || task != nil)
                    } footer: {
                        Text(t("Dùng tài khoản chủ kho Speakly đã thiết lập trên Site. Thư viện chỉ mở trong phiên này.",
                               "Use the library owner's existing Speakly Site login. Access lasts for this session only."))
                        Text(verbatim: ServiceHosts.site)
                    }
                } else {
                    Picker(t("Nội dung", "Content"), selection: $audio) {
                        Text(t("Tài liệu", "Documents")).tag(false)
                        Text(t("Bài nghe", "Audio")).tag(true)
                    }.pickerStyle(.segmented).disabled(task != nil)
                    TextField(t("Tìm bài", "Search lessons"), text: $query).autocorrectionDisabled()
                    filter(t("Nhóm", "Group"), audio ? tracks.map(\.group) : texts.map(\.sourceGroup), $group)
                    if audio {
                        Toggle(t("Chỉ bài có thể nghe", "Playable only"), isOn: $onlyReady)
                    } else {
                        filter(t("Dạng bài", "Type"), texts.map(\.type), $kind)
                        filter(t("Trình độ", "Level"), texts.map(\.level), $level)
                    }
                    Button(t("Tải lại", "Reload")) { load(refresh: true) }.disabled(task != nil)
                }
                if task != nil { ProgressView() }
                if !issue.isEmpty { Text(issue).foregroundStyle(SpeaklyWeb.muted) }
                if expiry != nil {
                    if audio { recordings } else { lessons }
                }
            }
            .privacySensitive()
            .navigationTitle(t("Kho riêng Speakly", "Private library"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(expiry == nil ? t("Đóng", "Close") : t("Đăng xuất", "Sign out")) {
                        close(); dismiss()
                    }
                }
            }
        }
        .onChange(of: audio) { _, _ in
            stop(); query = ""; group = ""; level = ""; kind = ""
            load(refresh: false)
        }
        .task(id: playing) {
            guard let player else { return }
            do {
                while player.isPlaying {
                    try await Task.sleep(for: .milliseconds(250))
                }
                try Task.checkCancellation()
                if self.player === player { stop() }
            } catch {}
        }
        .task(id: expiry) {
            guard let expiry else { return }
            do {
                try await Task.sleep(for: .seconds(max(0, expiry.timeIntervalSinceNow)))
                try Task.checkCancellation()
                close()
                issue = t("Phiên đã hết hạn.", "Session expired.")
            } catch {}
        }
        .onChange(of: phase) { _, state in
            if state != .active { stop() }
            if state == .background { close(); dismiss() }
        }
        .onDisappear { close() }
    }

    private func filter(_ label: String, _ values: [String], _ binding: Binding<String>) -> some View {
        Picker(label, selection: binding) {
            Text(t("Tất cả", "All")).tag("")
            ForEach(Set(values).sorted(), id: \.self) { value in Text(verbatim: value).tag(value) }
        }
    }
    private func matches(_ text: String) -> Bool {
        query.split(whereSeparator: \.isWhitespace).allSatisfy { text.localizedStandardContains(String($0)) }
    }
    private var lessons: some View {
        let rows = texts.filter {
            (group.isEmpty || group == $0.sourceGroup) && (level.isEmpty || level == $0.level) &&
            (kind.isEmpty || kind == $0.type) && matches([$0.titleVi,$0.titleEn,$0.topic,$0.promptEn,$0.promptVi].joined(separator: " "))
        }
        return Section(t("Bài học", "Lessons") + " · " + String(rows.count)) {
            ForEach(rows) { row in
                DisclosureGroup(english ? row.titleEn : row.titleVi) {
                    OwnerExercise(row: row, english: english)
                }
            }
        }
    }
    private var recordings: some View {
        let rows = tracks.filter {
            (group.isEmpty || group == $0.group) && (!onlyReady || $0.ready == true) &&
            matches([$0.vi,$0.en,$0.source,String($0.id)].joined(separator: " "))
        }
        return Section(t("Bài nghe", "Tracks") + " · " + String(rows.count)) {
            ForEach(rows) { row in
                VStack(alignment: .leading) {
                    Text(verbatim: english ? row.en : row.vi).font(.headline)
                    Text(verbatim: row.source + " · " + String(row.seconds) + "s").font(.caption)
                    Text(verbatim: row.line)
                    if row.ready == true {
                        Button(playing == row.id ? t("Dừng", "Stop") : t("Nghe", "Play")) {
                            if playing == row.id { stop() } else { play(row.id) }
                        }.disabled(task != nil)
                    } else { Text(t("Chưa có âm thanh", "Audio unavailable")).font(.caption) }
                }
            }
        }
    }

    private func login() {
        let user = username, secret = password
        password = ""
        perform {
            let until = try await api.login(username: user, password: secret)
            try Task.checkCancellation()
            expiry = until
            let rows = try await api.lessons()
            try Task.checkCancellation()
            texts = rows
        }
    }
    private func load(refresh: Bool) {
        guard expiry != nil else { return }
        stop()
        perform {
            if audio {
                let rows = try await api.audio(refresh: refresh)
                try Task.checkCancellation()
                tracks = rows
            } else {
                let rows = try await api.lessons()
                try Task.checkCancellation()
                texts = rows
            }
        }
    }
    private func play(_ id: Int) {
        stop()
        perform {
            let bytes = try await api.play(id)
            try Task.checkCancellation()
            guard phase == .active, expiry.map({ $0 > Date() }) == true else { return }
            let next = try AVAudioPlayer(data: bytes)
            try AVAudioSession.sharedInstance().setCategory(.playback, mode: .spokenAudio)
            try AVAudioSession.sharedInstance().setActive(true)
            guard next.play() else {
                try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
                throw OwnerIssue.unavailable
            }
            player = next
            playing = id
        }
    }
    private func perform(_ operation: @escaping @MainActor () async throws -> Void) {
        guard task == nil else { return }
        issue = ""
        let key = UUID()
        version = key
        task = Task {
            defer { if version == key { task = nil } }
            do { try await operation() }
            catch {
                guard version == key, !Task.isCancelled else { return }
                switch error as? OwnerIssue {
                case .expired:
                    close()
                    issue = t("Thông tin không đúng hoặc phiên đã hết hạn.", "Invalid credentials or expired session.")
                case .limited: issue = t("Hãy thử lại sau một phút.", "Try again in a minute.")
                default: issue = t("Chưa tải được. Kiểm tra mạng và thử lại.", "Check your connection and try again.")
                }
            }
        }
    }
    private func stop() {
        guard let player else { return }
        player.stop()
        self.player = nil
        playing = nil
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    }
    private func close() {
        version = UUID()
        task?.cancel(); task = nil
        stop()
        username = ""; password = ""; query = ""; group = ""; level = ""; kind = ""
        texts = []; tracks = []
        audio = false; onlyReady = false
        let old = api
        if expiry != nil { Task { await old.close() } }
        expiry = nil
        api = OwnerLibrary()
    }
}

private struct OwnerExercise: View {
    let row: OwnerText
    let english: Bool
    @State private var choice = ""
    @State private var revealed = false
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(verbatim: row.level + " · " + row.topic).font(.caption)
            Text(verbatim: row.promptEn).bold()
            Text(verbatim: row.promptVi)
            if let choices = row.choices {
                ForEach(choices.indices, id: \.self) { i in
                    Button {
                        choice = choices[i]; revealed = false
                    } label: {
                        Label(choices[i], systemImage: choice == choices[i] ? "checkmark.circle.fill" : "circle")
                    }.buttonStyle(SpeaklyLinkButtonStyle())
                    .accessibilityAddTraits(choice == choices[i] ? .isSelected : [])
                }
            }
            Button(english ? "Show / hide answer" : "Xem / ẩn đáp án") { revealed.toggle() }.buttonStyle(SpeaklyLinkButtonStyle())
            if revealed {
                if !choice.isEmpty {
                    Label(choice == row.answerEn ? (english ? "Correct" : "Đúng") : (english ? "Not quite" : "Chưa đúng"),
                          systemImage: choice == row.answerEn ? "checkmark.circle.fill" : "xmark.circle")
                }
                Text(verbatim: row.answerEn).bold()
                Text(verbatim: row.answerVi)
                Text(verbatim: row.explanationVi)
                if let phrase = row.phraseEn, let vi = row.phraseVi { Text(verbatim: phrase + " · " + vi) }
            }
        }
    }
}

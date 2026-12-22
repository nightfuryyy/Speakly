#if os(iOS)
import Foundation
import SpeaklyCore
import SpeaklyDesign
import SwiftUI
import UIKit

// Navigation uses values, including the media shortcuts: the app's NavigationPath
// can therefore protect an active child when a review reminder arrives.
private nonisolated enum HomeMediaRoute: Hashable {
    case films, songs, dictation
    case film(String, Int), song(String, Int?)
}

private nonisolated enum HomeVocabulary: String, CaseIterable {
    case intro, interview, dev, data, leader, pm, tasks

    func title(english: Bool) -> String {
        switch self {
        case .intro: english ? "Introducing yourself" : "Giới thiệu bản thân"
        case .interview: english ? "Interviews" : "Phỏng vấn"
        case .dev: "Dev"
        case .data: "Data Scientist"
        case .leader: english ? "Leading a team" : "Dẫn dắt đội nhóm"
        case .pm: english ? "PM: Product and Project" : "PM: Sản phẩm và Dự án"
        case .tasks: english ? "Task management" : "Quản lý công việc"
        }
    }
}

private nonisolated struct SavedLookup: Equatable {
    let query: String
    let depth, limit: Int
}

private nonisolated enum HomeSource: Hashable {
    case all, speaking, songs, savedMedia, film(String)
}

// Frozen public v60 labels from the same bilingual catalog as ReviewCatalog.
nonisolated enum HomeTopicText {
    private static let titles: [String: String] = [
        "Tại quán cà phê": "At a coffee shop",
        "Du lịch & sân bay": "Travel and airports",
        "Công việc": "Work",
        "Mua sắm": "Shopping",
        "Tại nhà hàng": "At a restaurant",
        "Làm quen": "Meeting new people",
        "Đi xe buýt": "Taking the bus",
        "Nhận phòng khách sạn": "Hotel check-in",
        "Đổi lịch hẹn": "Rescheduling",
        "Ở phòng khám": "At a clinic",
        "Hỏi lại bài trên lớp": "Asking for clarification in class",
        "Báo hỏng trong căn hộ": "Reporting a problem at home",
        "Xử lý đơn hàng thất lạc": "Missing orders",
        "Thương lượng kế hoạch đi chơi": "Making plans",
        "Mua trái cây ở chợ": "Fruit at the market",
        "Hẹn nhau ở nhà ga": "Meeting at the station",
        "Khi cuộc gọi bị rè": "A choppy video call",
        "Đổi ca với đồng nghiệp": "Swapping shifts",
        "Đổi hàng đã mua online": "Exchanging an online order",
        "Phỏng vấn vị trí kiểm thử": "A software testing interview",
        "Góp ý với hàng xóm": "Raising a concern with a neighbor",
        "Đề xuất ra mắt từng bước": "Proposing a phased launch",
    ]
    static func label(_ original: String, english: Bool) -> String { english ? titles[original] ?? original : original }
}

private nonisolated struct HomeMatch: Identifiable {
    enum Target: Hashable {
        case media(HomeMediaRoute), sentence(String)
    }
    let target: Target
    let source: HomeSource
    let title: String
    let en: String
    let vi: String
    let terms: String
    var id: Target { target }

    init(_ target: Target, _ source: HomeSource, _ title: String, _ en: String, _ vi: String) {
        self.target = target; self.source = source; self.title = title; self.en = en; self.vi = vi
        let otherTitle = source == .speaking ? HomeTopicText.label(title, english: true) : ""
        terms = Self.fold([title, otherTitle, en, vi].joined(separator: "\n"))
    }

    // Vietnamese đ does not decompose into d. Fold it just as web Library does.
    static func fold(_ text: String) -> String {
        text.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: Locale(identifier: "vi_VN"))
            .lowercased().replacingOccurrences(of: "đ", with: "d")
            .replacingOccurrences(of: "’", with: "'").replacingOccurrences(of: "‘", with: "'")
            .components(separatedBy: CharacterSet.alphanumerics.union(CharacterSet(charactersIn: "'")).inverted)
            .filter { !$0.isEmpty }.joined(separator: " ")
    }

    static func build(_ library: MediaLibrary?, cards: [ReviewCard]) -> [Self] {
        var rows: [Self] = []
        for film in library?.films ?? [] {
            for (i, cue) in film.cues.enumerated() {
                rows.append(Self(.media(.film(film.id, i)), .film(film.id), film.title, cue.text, cue.vi))
            }
        }
        for card in cards {
            rows.append(Self(.sentence(card.id), .speaking, card.source ?? "", card.front, card.back))
        }
        for song in library?.songs ?? [] {
            for (i, lyric) in song.lines.enumerated() {
                rows.append(Self(.media(.song(song.id, i)), .songs, song.title, lyric.en, lyric.vi))
            }
        }
        return rows
    }
}

/// Native rendering of the web's Library: the source switch and word search
/// work offline, with no background network or access to private documents.
public struct SpeaklyLibraryHome<Route: Hashable>: View {
    private let english: Bool
    private let curriculum: PublicSourceSelection?
    private let studio, lessons, reading, interview, sounds, media, documents, track, online, youtube, advanced: Route
    private let searchCards: [ReviewCard]
    private let sentenceRoute: ((String) -> Route)?
    private let vocabularyRoute: ((String) -> Route)?
    private let savedMediaRoute: ((MediaShelfPosition) -> Route)?
    @State private var savedHits: [MediaShelfHit] = []
    @State private var savedQuery = ""
    @Binding private var navigationPath: NavigationPath
    @State private var showVocabulary = false
    private let makeMedia: @MainActor () -> any MediaPracticeService
    private let review: ReviewModel?
    @State private var session: MediaSession?
    @State private var query = ""
    @State private var source: HomeSource = .all
    @State private var pageSize = 30
    @State private var index: [HomeMatch] = []
    @FocusState private var editing: Bool
    @Environment(\.dynamicTypeSize) private var typeSize

    public init(english: Bool, studio: Route, lessons: Route, reading: Route, interview: Route,
                sounds: Route, media: Route, documents: Route, track: Route, online: Route, youtube: Route, advanced: Route,
                searchCards: [ReviewCard] = [], sentenceRoute: ((String) -> Route)? = nil,
                vocabularyRoute: ((String) -> Route)? = nil,
                savedMediaRoute: ((MediaShelfPosition) -> Route)? = nil,
                navigationPath: Binding<NavigationPath>,
                makeMedia: @escaping @MainActor () -> any MediaPracticeService,
                review: ReviewModel? = nil,
                curriculum: PublicSourceSelection? = nil) {
        self.english = english; self.studio = studio; self.lessons = lessons; self.reading = reading
        self.interview = interview; self.sounds = sounds; self.media = media; self.documents = documents
        self.track = track; self.online = online; self.youtube = youtube; self.advanced = advanced; self.makeMedia = makeMedia
        self.searchCards = searchCards; self.sentenceRoute = sentenceRoute; self.vocabularyRoute = vocabularyRoute
        self.savedMediaRoute = savedMediaRoute
        self._navigationPath = navigationPath
        self.review = review
        self.curriculum = curriculum
    }

    private func t(_ vi: String, _ en: String) -> String { english ? en : vi }
    private var library: MediaLibrary? { session?.library }
    private var browsing: Bool { source == .all && HomeMatch.fold(query).isEmpty }

    public var body: some View {
        GeometryReader { bounds in
            page(wide: bounds.size.width > 520 && typeSize < .xxLarge)
        }
        .task {
            let current = session ?? MediaSession(service: makeMedia())
            if session == nil { session = current }
            await current.load()
        }
        // These validated catalogs are immutable and have fixed, disjoint IDs.
        // Rebuild only as each bundled resource arrives, not on every keypress.
        .task(id: "\(library != nil)-\(searchCards.count)-\(sentenceRoute != nil)") {
            index = HomeMatch.build(library, cards: sentenceRoute == nil ? [] : searchCards)
        }
        .task(id: SavedLookup(query: query, depth: navigationPath.count, limit: pageSize)) {
            guard savedMediaRoute != nil, navigationPath.isEmpty else { return }
            let value = query
            do {
                if !value.isEmpty { try await Task.sleep(for: .milliseconds(180)) }
                let found = try await MediaShelf.shared.search(value, limit: pageSize + 1)
                try Task.checkCancellation()
                savedHits = found; savedQuery = value
            } catch is CancellationError {} catch { savedHits = [] }
        }
        .onChange(of: query) { _, new in
            if new.count > 240 { query = String(new.prefix(240)) }
            pageSize = 30
        }
        .onChange(of: source) { _, _ in pageSize = 30 }
        // Navigation keeps the query and filter but must not restore keyboard
        // focus over the filter/results when the learner returns.
        .onDisappear { editing = false }
    }

    private func page(wide: Bool) -> some View {
        ScrollViewReader { proxy in
            ScrollView {
                VStack(spacing: 0) {
                    VStack(alignment: .leading, spacing: 14) {
                        SpeaklyDisplay(t("Kho bài", "Library"), style: .title)
                            .accessibilityAddTraits(.isHeader)
                            .accessibilityIdentifier("library.home.title")
                        searchPanel(wide: wide) {
                            let submitted = query
                            Task { @MainActor in
                                // Release input focus before the result list takes the viewport.
                                await Task.yield()
                                guard !Task.isCancelled, query == submitted, navigationPath.isEmpty else { return }
                                proxy.scrollTo("library.search.results", anchor: .top)
                            }
                        }
                        // While searching or filtering, results follow the field directly.
                        if browsing {
                            importActions
                            sourcePicker(wide: wide)
                            if let vocabularyRoute { vocabulary(vocabularyRoute) }
                        }
                        results
                    }
                    .padding(.horizontal, 14).padding(.top, 18).padding(.bottom, 24)
                    .frame(maxWidth: 760)
                }
                .frame(maxWidth: .infinity)
            }
            .safeAreaInset(edge: .top, spacing: 0) {
                categories
            }
            .scrollDismissesKeyboard(.interactively)
            .speaklyPage()
            .navigationDestination(for: HomeMediaRoute.self) { route in mediaDestination(route) }
        }
    }

    private var categories: some View {
        VStack(spacing: 0) {
            if typeSize.isAccessibilitySize {
                ScrollView(.horizontal) { categoryLinks(scrollable: true) }
                    .scrollIndicators(.visible)
                    .accessibilityIdentifier("library.nav.scroll")
            } else {
                categoryLinks(scrollable: false)
            }
        }
        .padding(.horizontal, 5).buttonStyle(.plain).background(SpeaklyWeb.canvas)
        .overlay(alignment: .bottom) { Divider().allowsHitTesting(false) }
    }

    private func categoryLinks(scrollable: Bool) -> some View {
        // Shortcuts to separate screens, so none is drawn as the selected tab.
        HStack(spacing: scrollable ? 10 : 4) {
            NavigationLink(value: reading) { tabText(t("Luyện đọc", "Reading"), scrollable: scrollable) }
                .accessibilityIdentifier("library.nav.reading")
            mediaTab(.films, t("Theo phim", "Films"), "films", scrollable)
            mediaTab(.songs, t("Bài hát", "Songs"), "songs", scrollable)
            mediaTab(.dictation, t("Nghe chép", "Dictation"), "dictation", scrollable)
        }
    }

    private func tabText(_ title: String, scrollable: Bool) -> some View {
        Text(title).font(.footnote.weight(.medium))
            .foregroundStyle(SpeaklyWeb.ink)
            .multilineTextAlignment(.center)
            .fixedSize(horizontal: scrollable, vertical: true)
            .padding(.horizontal, scrollable ? 8 : 2)
            .frame(minWidth: 44, maxWidth: scrollable ? nil : .infinity, minHeight: 44)
            .background(SpeaklyWeb.surface, in: RoundedRectangle(cornerRadius: SpeaklyWeb.controlRadius))
            .overlay {
                RoundedRectangle(cornerRadius: SpeaklyWeb.controlRadius).strokeBorder(SpeaklyWeb.lineStrong)
                    .allowsHitTesting(false)
            }
            .contentShape(Rectangle())
    }

    private func mediaTab(_ route: HomeMediaRoute, _ label: String, _ id: String, _ scrollable: Bool) -> some View {
        NavigationLink(value: route) { tabText(label, scrollable: scrollable) }
            .disabled(library == nil)
            .accessibilityIdentifier("library.nav." + id)
    }

    private var importActions: some View {
        let layout = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 6)) : AnyLayout(HStackLayout(spacing: 6))
        return layout {
            NavigationLink(value: youtube) {
                HStack {
                    Image(systemName: "play.rectangle.fill").foregroundStyle(SpeaklyWeb.brandFill).accessibilityHidden(true)
                    Text("YouTube")
                }.frame(maxWidth: .infinity)
            }
            .accessibilityIdentifier("library.youtube")
            NavigationLink(value: track) {
                Label(t("Thêm phim", "Add a film"), systemImage: "film").frame(maxWidth: .infinity)
            }
            .accessibilityLabel(t("Thêm phim hoặc tệp nghe và phụ đề", "Add a film or audio with subtitles"))
            .accessibilityIdentifier("library.localTrack")
        }
        .buttonStyle(SpeaklySecondaryButtonStyle())
    }

    private func sourcePicker(wide: Bool) -> some View {
        let layout = wide ? AnyLayout(HStackLayout(spacing: 4))
                          : AnyLayout(VStackLayout(alignment: .leading, spacing: 2))
        return VStack(alignment: .leading, spacing: 10) {
            Text(t("Nguồn bài học", "Lesson source"))
                .font(.headline).accessibilityAddTraits(.isHeader)
                .accessibilityIdentifier("library.home.catalog")
            layout {
                Button {
                    curriculum?.select(.bundled)
                    source = .all; query = ""; editing = false
                } label: {
                    sourceLabel(t("Nội dung có sẵn", "Built-in content"), "book")
                        .foregroundStyle(curriculum?.preferred == .online ? SpeaklyWeb.ink : SpeaklyWeb.canvas)
                        .background(curriculum?.preferred == .online ? Color.clear : SpeaklyWeb.accentDark,
                                    in: RoundedRectangle(cornerRadius: SpeaklyWeb.controlRadius - 3, style: .continuous))
                }
                .accessibilityAddTraits(curriculum?.preferred == .online ? [] : .isSelected)
                .accessibilityIdentifier("library.home.bundled")
                NavigationLink(value: online) {
                    sourceLabel(t("Duyệt kho trực tuyến…", "Browse online lessons…"), "network")
                        .foregroundStyle(curriculum?.preferred == .online ? SpeaklyWeb.canvas : SpeaklyWeb.ink)
                        .background(curriculum?.preferred == .online ? SpeaklyWeb.accentDark : Color.clear,
                                    in: RoundedRectangle(cornerRadius: SpeaklyWeb.controlRadius - 3, style: .continuous))
                }
                .accessibilityAddTraits(curriculum?.preferred == .online ? .isSelected : [])
                .accessibilityIdentifier("library.public")
            }
            .padding(4).background(SpeaklyWeb.surfaceMuted, in: RoundedRectangle(cornerRadius: SpeaklyWeb.controlRadius, style: .continuous))
            Text(curriculumStatus)
                .font(.subheadline).foregroundStyle(SpeaklyWeb.muted).lineSpacing(3)
                .accessibilityIdentifier("library.home.sourceStatus")
        }
        .foregroundStyle(SpeaklyWeb.ink).buttonStyle(.plain)
        .padding(20).frame(maxWidth: .infinity, alignment: .leading).speaklyPanel()
    }

    private var curriculumStatus: String {
        guard let curriculum, curriculum.preferred == .online else {
            return t("Đang dùng bài có sẵn. Chỉ tải bài công khai khi bạn chọn.",
                     "Using bundled lessons. Public lessons download only on request.")
        }
        guard !curriculum.downloads.isEmpty else {
            return t("Đã chọn trực tuyến. Chưa tải nhóm nào; vẫn dùng bài có sẵn.",
                     "Online selected. No categories downloaded; using bundled lessons.")
        }
        return t("Đã tải \(curriculum.downloads.count) nhóm công khai.",
                 "\(curriculum.downloads.count) public categories downloaded.")
    }

    private func sourceLabel(_ title: String, _ icon: String) -> some View {
        HStack(spacing: 8) {
            Image(systemName: icon).accessibilityHidden(true)
            Text(title).multilineTextAlignment(.leading)
        }
        .font(.subheadline.weight(.medium))
        .padding(.horizontal, 10).padding(.vertical, 4)
        .frame(maxWidth: .infinity, alignment: .leading).frame(minHeight: 44)
        .contentShape(Rectangle())
    }

    private func vocabulary(_ route: @escaping (String) -> Route) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Button { showVocabulary.toggle() } label: {
                HStack(spacing: 10) {
                    Image(systemName: "book").foregroundStyle(SpeaklyWeb.accentDark).accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 3) {
                        Text(t("Từ vựng theo chủ đề", "Vocabulary by topic")).font(.subheadline.weight(.semibold))
                        Text(t("Giới thiệu, phỏng vấn, công nghệ và quản lý", "Introductions, interviews, technology and management"))
                            .font(.footnote).foregroundStyle(SpeaklyWeb.muted)
                    }
                    Spacer(minLength: 4)
                    Image(systemName: showVocabulary ? "chevron.up" : "chevron.down")
                        .font(.caption).foregroundStyle(SpeaklyWeb.accentDark).accessibilityHidden(true)
                }
                .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading).contentShape(Rectangle())
            }
            .accessibilityValue(showVocabulary ? t("Đã mở", "Expanded") : t("Đã thu", "Collapsed"))
            .accessibilityIdentifier("library.home.vocabulary")
            if showVocabulary {
                Divider().padding(.vertical, 7)
                ForEach(HomeVocabulary.allCases, id: \.self) { topic in
                    NavigationLink(value: route("vocabulary:" + topic.rawValue)) {
                        HStack {
                            Text(topic.title(english: english)).font(.subheadline)
                            Spacer()
                            Image(systemName: "chevron.right").font(.caption).accessibilityHidden(true)
                        }
                        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading).contentShape(Rectangle())
                    }
                    .accessibilityIdentifier("library.vocabulary." + topic.rawValue)
                }
            }
        }
        .buttonStyle(.plain).multilineTextAlignment(.leading).foregroundStyle(SpeaklyWeb.ink)
        .padding(17).frame(maxWidth: .infinity, alignment: .leading)
        .background(SpeaklyWeb.surfaceMuted, in: RoundedRectangle(cornerRadius: SpeaklyWeb.controlRadius, style: .continuous))
        .overlay { RoundedRectangle(cornerRadius: SpeaklyWeb.controlRadius, style: .continuous).strokeBorder(SpeaklyWeb.line).allowsHitTesting(false) }
    }

    private func searchPanel(wide: Bool, showResults: @escaping () -> Void) -> some View {
        let layout = wide ? AnyLayout(HStackLayout(alignment: .center, spacing: 12))
                          : AnyLayout(VStackLayout(alignment: .leading, spacing: 4))
        return layout {
            HStack(spacing: 10) {
                Image(systemName: "magnifyingglass").foregroundStyle(SpeaklyWeb.muted).accessibilityHidden(true)
                let placeholder = t("Tìm lời Anh, Việt, chủ đề, tên phim hoặc bài hát…",
                                    "Find English or Vietnamese lines, topics, films or songs…")
                TextField(placeholder, text: $query, prompt: Text(placeholder).foregroundColor(SpeaklyWeb.muted))
                    .textFieldStyle(.plain).autocorrectionDisabled().textInputAutocapitalization(.never)
                    .focused($editing).submitLabel(.search).onSubmit {
                        editing = false
                        showResults()
                    }
                    .frame(minHeight: 44)
                    .accessibilityLabel(t("Tìm trong Kho bài", "Search the library"))
                    .accessibilityIdentifier("library.home.search")
                if !query.isEmpty {
                    Button { query = "" } label: {
                        Image(systemName: "xmark.circle.fill").frame(width: 44, height: 44)
                    }
                    .accessibilityLabel(t("Xóa tìm kiếm", "Clear search"))
                    .accessibilityIdentifier("library.home.clear")
                    if !HomeMatch.fold(query).isEmpty {
                        Button {
                            editing = false
                            showResults()
                        } label: {
                            Image(systemName: "arrow.right.circle.fill").frame(width: 44, height: 44)
                        }
                        .accessibilityLabel(t("Xem kết quả tìm kiếm", "Show search results"))
                        .accessibilityIdentifier("library.home.submitSearch")
                    }
                }
            }
            Menu {
                Picker(t("Lọc theo nguồn", "Filter by source"), selection: $source) {
                    Text(t("Tất cả nguồn", "All sources")).tag(HomeSource.all)
                    if sentenceRoute != nil { Text(t("Bài luyện nói", "Speaking lessons")).tag(HomeSource.speaking) }
                    Text(t("Bài hát", "Songs")).tag(HomeSource.songs).accessibilityIdentifier("library.filter.songs")
                    if savedMediaRoute != nil { Text(t("Nguồn đã lưu", "Saved media")).tag(HomeSource.savedMedia) }
                    ForEach(library?.films ?? []) { film in Text(film.title).tag(HomeSource.film(film.id)) }
                }
            } label: {
                HStack {
                    Text(sourceName).multilineTextAlignment(.leading)
                    Spacer()
                    Image(systemName: "chevron.down").font(.caption).accessibilityHidden(true)
                }
                .padding(.horizontal, 10).frame(minHeight: 44)
                .overlay { RoundedRectangle(cornerRadius: 4).strokeBorder(SpeaklyWeb.muted, lineWidth: 1).allowsHitTesting(false) }
                .contentShape(Rectangle())
            }
            .frame(maxWidth: wide ? 220 : .infinity)
            .accessibilityLabel(t("Lọc theo nguồn", "Filter by source"))
            .accessibilityValue(sourceName)
            .accessibilityIdentifier("library.home.filter")
        }
        .font(.subheadline).foregroundStyle(SpeaklyWeb.ink).buttonStyle(.plain)
        .padding(12).speaklyPanel()
        .overlay { RoundedRectangle(cornerRadius: SpeaklyWeb.controlRadius, style: .continuous).strokeBorder(editing ? SpeaklyWeb.accent : SpeaklyWeb.muted).allowsHitTesting(false) }
    }

    private var sourceName: String {
        switch source {
        case .all: t("Tất cả nguồn", "All sources")
        case .speaking: t("Bài luyện nói", "Speaking lessons")
        case .songs: t("Bài hát", "Songs")
        case .savedMedia: t("Nguồn đã lưu", "Saved media")
        case .film(let id): library?.films.first(where: { $0.id == id })?.title ?? t("Phim", "Film")
        }
    }

    @ViewBuilder private var results: some View {
        let needle = HomeMatch.fold(query)
        let hits = (source == .all || source == .savedMedia) && savedQuery == query ? savedHits : []
        if !needle.isEmpty {
            let matches = index.filter { (source == .all || $0.source == source) && $0.terms.contains(needle) }
            let kinds = source == .all ? practiceKinds.filter {
                HomeMatch.fold([$0.title, $0.detail, $0.keywords].joined(separator: " ")).contains(needle)
            } : []
            let count = kinds.count + matches.count + min(hits.count, pageSize)
            let displayCount = String(count) + (hits.count > pageSize ? "+" : "")
            heading(displayCount + t(" kết quả", " results"))
                .id("library.search.results")
                .accessibilityIdentifier("library.home.searchResults")
                .accessibilityValue(t("Từ khóa: ", "Search query: ") + query)
                .privacySensitive()
            ForEach(kinds, id: \.id) { searchResult($0.route, $0.title, $0.detail, $0.icon, $0.id) }
            savedRows(hits)
            ForEach(matches.prefix(pageSize)) { match in matchLink(match) }
            if kinds.isEmpty && matches.isEmpty && hits.isEmpty {
                Text(t("Thử từ ngắn hơn hoặc chọn tất cả nguồn.", "Try a shorter phrase or choose all sources."))
                    .font(.subheadline).foregroundStyle(SpeaklyWeb.muted)
                    .accessibilityIdentifier("library.home.empty")
            }
            if matches.count > pageSize || hits.count > pageSize {
                Button(t("Xem thêm", "Show more")) { pageSize += 30 }
                    .buttonStyle(SpeaklySecondaryButtonStyle())
            }
            if session?.loadFailed == true { mediaStatus }
        } else {
            switch source {
            case .all:
                if let library, !library.songs.isEmpty {
                    mediaRow(.songs, t("Học tiếng Anh qua bài hát", "Learn English through songs"),
                             t("\(library.songs.count) bài · Nghe từng dòng, tự nhớ và điền từ",
                               "\(library.songs.count) songs · Listen line by line, recall and fill the gaps"),
                             "music.note", "library.home.songs")
                }
                personal
                quickRoutes
                if let library { films(library.films) } else { mediaStatus }
            case .songs:
                if let library { songs(library.songs) } else { mediaStatus }
            case .film(let id):
                if let library { films(library.films.filter { $0.id == id }) } else { mediaStatus }
            case .savedMedia:
                if hits.isEmpty {
                    Text(t("Chưa có nguồn. Lưu phụ đề hoặc tệp trên màn hình luyện nghe.",
                           "No saved sources. Save a caption document or media file when practicing."))
                } else { savedRows(hits) }
            case .speaking:
                let firstByTopic = searchCards.filter { $0.id.hasSuffix("-0") }
                if let sentenceRoute {
                    ForEach(firstByTopic) { card in
                        NavigationLink(value: sentenceRoute(card.id)) {
                            shelfRow(HomeTopicText.label(card.source ?? t("Chủ đề", "Topic"), english: english), card.front, "text.bubble")
                        }.buttonStyle(.plain)
                    }
                }
                if firstByTopic.isEmpty { routeRow(lessons, t("Luyện nói và nghe", "Speaking and listening"),
                                                   t("Mở kho chủ đề", "Open topics"), "text.bubble", "library.filtered.lessons") }
            }
        }
    }

    @ViewBuilder private func savedRows(_ hits: [MediaShelfHit]) -> some View {
        if let savedMediaRoute {
            ForEach(hits.prefix(pageSize)) { hit in
                searchResult(savedMediaRoute(hit.id), hit.text,
                             hit.title + (hit.id.resumeSelection ? t(" · Cảnh, từ câu ", " · Scene from line ") : t(" · Câu ", " · Line "))
                                + String(hit.id.line + 1),
                             hit.id.youtube ? "play.rectangle" : "waveform",
                             "library.match.saved." + hit.id.sourceID.uuidString + (hit.id.resumeSelection ? ".scene." : ".") + String(hit.id.line))
                    .privacySensitive()
            }
        }
    }

    @ViewBuilder private func matchLink(_ match: HomeMatch) -> some View {
        let title = match.source == .speaking ? HomeTopicText.label(match.title, english: english) : match.title
        let detail = english ? title : [title, match.vi].filter { !$0.isEmpty }.joined(separator: " · ")
        switch match.target {
        case .media(let target):
            let id: String? = switch target {
            case .film(let film, let i): "library.match.film." + film + "." + String(i)
            case .song(let song, let i): "library.match.song." + song + "." + String(i ?? 0)
            default: nil
            }
            searchResult(target, match.en, detail, "play", id)
        case .sentence(let id):
            if let sentenceRoute {
                searchResult(sentenceRoute(id), match.en, detail, "text.bubble", "library.match.sentence." + id)
            }
        }
    }

    private func searchResult(_ route: some Hashable, _ title: String, _ detail: String,
                              _ icon: String, _ id: String?) -> some View {
        Button {
            // UIKit may remember the current responder for Back as soon as
            // the push starts. Relinquish it before the navigation changes.
            // Keep the query, filter and visible results in the Library root.
            editing = false
            UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
            navigationPath.append(route)
        } label: {
            shelfRow(title, detail, icon)
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier(id ?? "library.match.media")
    }

    private var personal: some View {
        VStack(alignment: .leading, spacing: 9) {
            ViewThatFits(in: .horizontal) {
                HStack { heading(t("Nguồn học của bạn", "Your learning sources")); Spacer(); documentLink }
                VStack(alignment: .leading) { heading(t("Nguồn học của bạn", "Your learning sources")); documentLink }
            }
            HStack(alignment: .top, spacing: 12) {
                Image(systemName: "books.vertical").foregroundStyle(SpeaklyWeb.accent).accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 3) {
                    Text(t("Lưu một lần, luyện nhiều lần", "Save once, practise again")).font(.headline)
                    Text(t("Mở Tài liệu của tôi để xem trước gói bài từ Tệp. Không cần tài khoản; không tải tài liệu lên mạng.",
                           "Open My documents to preview a lesson pack from Files. No account or upload is needed."))
                        .font(.subheadline).foregroundStyle(SpeaklyWeb.muted)
                }
            }
            .padding(14).frame(maxWidth: .infinity, alignment: .leading)
            .background(SpeaklyWeb.surfaceMuted, in: RoundedRectangle(cornerRadius: SpeaklyWeb.controlRadius, style: .continuous))
        }
    }

    private var documentLink: some View {
        NavigationLink(value: documents) { Label(t("Nhập tài liệu", "Import lessons"), systemImage: "folder") }
            .buttonStyle(SpeaklySecondaryButtonStyle())
            .accessibilityIdentifier("library.documents")
    }

    private struct PracticeKind {
        let route: Route
        let title, detail, icon, id: String
        /// Names learners search for that the row itself does not show.
        var keywords = ""
    }

    private var practiceKinds: [PracticeKind] {
        [
            PracticeKind(route: studio, title: t("Tạo bài luyện với AI", "Create an AI exercise"),
                         detail: t("Chọn dạng bài, chủ đề và số lượng.", "Choose a format, topic and size."),
                         icon: "sparkles", id: "library.studio", keywords: "studio"),
            PracticeKind(route: lessons, title: t("Luyện nói và nghe", "Speaking and listening"),
                         detail: t("Chủ đề, hội thoại, luyện đọc và Buổi 5 phút.", "Topics, roleplay, reading and five-minute practice."),
                         icon: "text.bubble", id: "library.lessons", keywords: "nhập vai conversation roleplay từ vựng vocabulary"),
            PracticeKind(route: interview, title: t("Phỏng vấn", "Interview"),
                         detail: t("Luyện trả lời theo từng nhóm câu hỏi.", "Practise a set of interview questions."),
                         icon: "person.2", id: "library.interview", keywords: "star việc job"),
            PracticeKind(route: sounds, title: t("Phát âm", "Pronunciation"),
                         detail: t("IPA, từ dễ nhầm, nhịp câu, trọng âm và nối âm.", "IPA, tricky words, rhythm, stress and linking."),
                         icon: "waveform", id: "library.pronunciation", keywords: "âm cuối final sounds"),
            PracticeKind(route: advanced, title: t("Nâng cao", "Advanced"),
                         detail: t("Nhại giọng, kể lại 4–3–2, nghe chi tiết và hỏi thông tin.",
                                   "Shadowing, 4–3–2 retelling, listening for detail and finding information."),
                         icon: "trophy", id: "library.advanced",
                         keywords: "shadowing echo retell 432 kể chuyện phân biệt âm sound contrasts information gap"),
            PracticeKind(route: media, title: t("Nghe chép, phim và bài hát", "Dictation, films and songs"),
                         detail: t("Bài nghe và các nguồn xem thêm.", "Listening practice and more places to watch."),
                         icon: "headphones", id: "library.media", keywords: "điền từ chính tả music"),
        ]
    }

    private func practiceRows(_ kinds: [PracticeKind]) -> some View {
        ForEach(kinds, id: \.id) { routeRow($0.route, $0.title, $0.detail, $0.icon, $0.id) }
    }

    private var quickRoutes: some View {
        VStack(alignment: .leading, spacing: 7) {
            heading(t("Chọn cách luyện", "Choose a practice"))
            practiceRows(practiceKinds)
        }
    }

    private func routeRow(_ route: Route, _ title: String, _ detail: String, _ icon: String, _ id: String) -> some View {
        NavigationLink(value: route) { shelfRow(title, detail, icon) }
            .buttonStyle(.plain).accessibilityIdentifier(id)
    }

    @ViewBuilder private func mediaRow(_ route: HomeMediaRoute, _ title: String, _ detail: String,
                                      _ icon: String, _ id: String?) -> some View {
        let link = NavigationLink(value: route) { shelfRow(title, detail, icon) }.buttonStyle(.plain)
        if let id { link.accessibilityIdentifier(id) } else { link }
    }

    private func heading(_ title: String) -> some View {
        SpeaklyDisplay(title, style: .title3).accessibilityAddTraits(.isHeader)
    }

    private func shelfRow(_ title: String, _ detail: String, _ icon: String) -> some View {
        HStack(alignment: .center, spacing: 10) {
            let song = icon == "music.note"
            Image(systemName: icon).font(.body).foregroundStyle(song ? SpeaklyWeb.emerald : SpeaklyWeb.accentDark)
                .frame(width: song ? 42 : 38, height: song ? 42 : 38)
                .background(song ? SpeaklyWeb.emeraldSoft : SpeaklyWeb.accentSoft, in: RoundedRectangle(cornerRadius: 4))
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 3) {
                Text(title).font(.subheadline.weight(.semibold)).foregroundStyle(SpeaklyWeb.ink)
                Text(detail).font(.footnote).foregroundStyle(SpeaklyWeb.muted)
            }
            Spacer(minLength: 0)
        }
        .multilineTextAlignment(.leading).padding(12)
        .frame(maxWidth: .infinity, alignment: .leading).contentShape(Rectangle()).speaklyPanel()
    }

    private func films(_ items: [MediaLibrary.Film]) -> some View {
        VStack(alignment: .leading, spacing: 7) {
            heading(t("Phim có sẵn", "Included films"))
            ForEach(items) { film in
                mediaRow(.film(film.id, 0), film.title, "\(String(film.year)) · \(film.cues.count) " + t("câu", "lines"),
                         "film", "library.home.film." + film.id)
            }
        }
    }

    private func songs(_ items: [MediaLibrary.Song]) -> some View {
        VStack(alignment: .leading, spacing: 7) {
            heading(t("Học tiếng Anh qua bài hát", "Learn English through songs"))
            ForEach(items) { song in
                mediaRow(.song(song.id, nil), song.title, "\(song.level) · \(song.lines.count) " + t("dòng", "lines"),
                         "music.note", "library.home.song." + song.id)
            }
        }
    }

    @ViewBuilder private var mediaStatus: some View {
        if session?.loadFailed == true {
            VStack(alignment: .leading) {
                Text(t("Chưa mở được danh mục phim và bài hát.", "Couldn’t open the film and song catalog."))
                Button(t("Thử lại", "Try again")) { Task { await session?.load() } }
                    .buttonStyle(SpeaklySecondaryButtonStyle())
            }
        } else { ProgressView(t("Đang mở kho bài…", "Opening the library…")) }
    }

    @ViewBuilder private func mediaDestination(_ route: HomeMediaRoute) -> some View {
        if let session, let library {
            let selected = library.preferringPublic(curriculum?.downloads ?? [])
            switch route {
            case .films:
                MediaFilmChooser(library: selected, session: session, english: english, review: review)
            case .songs:
                MediaSongChooser(library: selected, session: session, english: english, review: review)
            case .dictation:
                if let savedMediaRoute {
                    MediaDictationScreen(library: selected, session: session, english: english, review: review,
                                         openSavedRetry: { navigationPath.append(savedMediaRoute($0)) })
                } else {
                    MediaDictationScreen(library: selected, session: session, english: english, review: review)
                }
            case .film(let id, let line):
                if let film = library.films.first(where: { $0.id == id }) {
                    MediaFilmScreen(film: film, session: session, english: english, initialLine: line, library: library, review: review)
                }
            case .song(let id, let line):
                if let song = library.songs.first(where: { $0.id == id }) {
                    MediaSongScreen(song: song, session: session, english: english, initialLine: line, review: review)
                }
            }
        } else { mediaStatus }
    }
}
#endif

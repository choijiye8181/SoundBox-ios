import PhotosUI
import SoundBoxCore
import SwiftUI

/// 사용자가 찾기를 누를 때만 애플과 디저에 앨범 커버를 묻는다.
enum CoverSearch {
    static func find(title: String, artist: String) async throws -> [CoverHit] {
        let hits = try await ask([title, artist].filter { !$0.isEmpty }.joined(separator: " "))
        // 유튜브 채널 이름이 가수로 들어 있으면 찾지 못하므로 제목만으로 한 번 더 찾는다.
        return hits.isEmpty && !artist.isEmpty ? try await ask(title) : hits
    }

    /// 한 곳이 막혀도 다른 곳의 결과는 보여 준다.
    private static func ask(_ words: String) async throws -> [CoverHit] {
        async let a = result { try await apple(words) }
        async let d = result { try await deezer(words) }
        let (x, y) = await (a, d)
        if case .failure(let e) = x, case .failure = y { throw e }
        return CoverHits.merge((try? x.get()) ?? [], (try? y.get()) ?? [])
    }

    private static func result(_ body: () async throws -> [CoverHit]) async -> Result<[CoverHit], Error> {
        do { return .success(try await body()) } catch { return .failure(error) }
    }

    /// 애플의 한국 쪽 검색에는 음악이 없다. 미국 쪽은 한국어 제목으로도 한국 노래를 찾는다.
    static func apple(_ words: String) async throws -> [CoverHit] {
        try CoverHits.apple(await get("https://itunes.apple.com/search", ["term": words, "country": "US", "media": "music", "entity": "song", "limit": "40"]))
    }

    static func deezer(_ words: String) async throws -> [CoverHit] {
        try CoverHits.deezer(await get("https://api.deezer.com/search", ["q": words, "limit": "40"]))
    }

    private static func get(_ address: String, _ query: [String: String]) async throws -> Data {
        var c = URLComponents(string: address)!
        c.queryItems = query.map { .init(name: $0, value: $1) }
        c.percentEncodedQuery = c.percentEncodedQuery?.replacingOccurrences(of: "+", with: "%2B")
        return try await get(c.url!)
    }

    static func get(_ url: URL) async throws -> Data {
        let (data, response) = try await URLSession.shared.data(for: URLRequest(url: url, timeoutInterval: 20))
        let code = (response as? HTTPURLResponse)?.statusCode ?? 0
        guard code == 200 else { throw SaveError.http(code) }
        return data
    }
}

/// 커버 바꾸기. 앨범 커버를 찾거나 폰의 사진을 고른다.
struct CoverPage: View {
    @Environment(Nav.self) private var nav
    @Environment(Library.self) private var library
    @Environment(Player.self) private var player
    let id: String
    @State private var title = ""
    @State private var artist = ""
    @State private var hits: [CoverHit]?
    @State private var busy = false
    @State private var taking: CoverHit?
    @State private var problem: String?
    @State private var photo: PhotosPickerItem?

    var body: some View {
        VStack(spacing: 0) {
            PageTop(title: "커버 바꾸기", left: "닫기")
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    HStack(spacing: 16) {
                        Cover(id: id, size: 112, radius: 12)
                        VStack(spacing: 10) {
                            PhotosPicker(selection: $photo, matching: .images) {
                                Label("사진에서 고르기", systemImage: "photo").font(.ui(15, .bold)).frame(maxWidth: .infinity).frame(height: 44)
                                    .foregroundStyle(Color.ink).background(Color.soft, in: Capsule())
                            }
                            .buttonStyle(Press())
                            if Covers.changed(id) {
                                Pill(title: "원래 커버로", symbol: "arrow.uturn.backward") { Covers.restore(id); done("원래 커버로 되돌렸습니다", undo: nil) }
                            }
                        }
                    }
                    Field(title: "제목", text: $title)
                    Field(title: "가수 (비워도 됩니다)", text: $artist)
                    Pill(title: busy ? "찾는 중" : "앨범 커버 찾기", symbol: "magnifyingglass", kind: .main, height: 54, action: find)
                        .disabled(busy || title.trimmingCharacters(in: .whitespaces).isEmpty)
                    Text("찾기를 누르면 제목과 가수가 애플과 디저(Deezer) 서버로 전송됩니다. 앱에서 보이는 커버만 바뀌고 음악 파일은 그대로입니다.").font(.ui(13)).foregroundStyle(Color.sub)
                    if let problem { Text(problem).font(.ui(15)).foregroundStyle(Color.bad) }
                    if let hits {
                        if hits.isEmpty { Text("찾은 커버가 없습니다. 제목을 짧게 줄이거나 가수를 비우고 다시 찾아 보세요.").font(.ui(15)).foregroundStyle(Color.sub) }
                        else {
                            LazyVGrid(columns: [GridItem(.adaptive(minimum: 104), spacing: 12, alignment: .top)], alignment: .leading, spacing: 16) { ForEach(hits) { cell($0) } }
                        }
                    }
                }
                .padding(20)
            }
            .scrollDismissesKeyboard(.interactively)
        }
        .pageSheet()
        .onAppear {
            guard title.isEmpty, let t = library[id] else { return }
            let s = LyricsText.searchTerms(title: t.title, artist: t.artist)
            title = s.title; artist = s.artist
        }
        .onChange(of: photo) { _, p in
            guard let p else { return }
            photo = nil; problem = nil
            Task {
                if let data = try? await p.loadTransferable(type: Data.self), await use(data) { return }
                problem = "이 사진은 읽을 수 없습니다. 다른 사진을 골라 주세요."
            }
        }
    }

    private func cell(_ h: CoverHit) -> some View {
        Button { take(h) } label: {
            VStack(alignment: .leading, spacing: 2) {
                Color.tinted.aspectRatio(1, contentMode: .fit)
                    .overlay { AsyncImage(url: h.small) { $0.resizable().scaledToFill() } placeholder: { Color.clear } }
                    .overlay { if taking == h { Color.black.opacity(0.45); ProgressView().tint(.white) } }
                    .clipShape(RoundedRectangle(cornerRadius: 10))
                Text(h.album).font(.ui(13, .bold)).lineLimit(2).multilineTextAlignment(.leading).padding(.top, 4)
                Text(h.artist).font(.ui(12)).foregroundStyle(Color.sub).lineLimit(1)
            }
        }
        .buttonStyle(Press()).disabled(taking != nil)
        .accessibilityLabel("커버 쓰기, \(h.album), \(h.artist)")
    }

    private func find() {
        hideKeyboard()
        busy = true; problem = nil
        Task {
            do { hits = try await CoverSearch.find(title: title, artist: artist) }
            catch { problem = "커버를 찾지 못했습니다. 인터넷 연결을 확인하고 다시 눌러 주세요." }
            busy = false
        }
    }

    private func take(_ h: CoverHit) {
        taking = h; problem = nil
        Task {
            if let data = try? await CoverSearch.get(h.large), await use(data) { return }
            taking = nil; problem = "이 커버를 받지 못했습니다. 다시 누르거나 다른 커버를 골라 주세요."
        }
    }

    /// 그림을 네모로 잘라 커버로 쓴다. 바꾸기 전 커버로 되돌릴 수 있다.
    private func use(_ data: Data) async -> Bool {
        guard let jpeg = await Task.detached(priority: .userInitiated, operation: { Covers.fit(data) }).value else { return false }
        let id = id, before = Covers.changed(id) ? try? Data(contentsOf: Files.cover(id)) : nil
        guard Covers.replace(jpeg, id) else { return false }
        done("커버를 바꿨습니다") { [player] in
            if let before { Covers.replace(before, id) } else { Covers.restore(id) }
            if player.queue.current == id { player.publish() }
        }
        return true
    }

    private func done(_ s: String, undo: (() -> Void)?) {
        if player.queue.current == id { player.publish() }
        nav.sheet = nil; nav.say(s, undo: undo)
    }
}

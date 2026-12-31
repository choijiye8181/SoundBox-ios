import Foundation

/// 보관함의 곡. `file`은 음악 폴더 안의 파일 이름이다(앱을 다시 설치하면 폴더 주소가 바뀌므로 전체 주소는 담지 않는다).
public struct Track: Codable, Identifiable, Equatable, Sendable {
    public let id: String
    public var title: String
    public var artist: String
    public var file: String
    public var duration: Int
    /// 사용자가 제목을 고쳤을 때만 채워진다.
    public var origTitle: String?
    public var origArtist: String?
    /// 동영상도 받아 둔 곡이면 true. 예전 보관함 파일에는 없는 값이라 비어 있을 수 있다.
    public var video: Bool?

    public init(id: String, title: String, artist: String, file: String, duration: Int, video: Bool? = nil) {
        self.id = id; self.title = title; self.artist = artist; self.file = file; self.duration = duration; self.video = video
    }

    public var edited: Bool { origTitle != nil }
    public var hasVideo: Bool { video == true }
    public var isLocal: Bool { id.hasPrefix("local-") }

    public mutating func rename(_ newTitle: String, _ newArtist: String) {
        let t = origTitle ?? title, a = edited ? origArtist ?? "" : artist
        title = newTitle; artist = newArtist
        let same = newTitle == t && newArtist == a
        origTitle = same ? nil : t; origArtist = same ? nil : a
    }
}

public struct Playlist: Codable, Identifiable, Equatable, Sendable {
    public let id: String
    public var name: String
    /// 사용자가 짜 둔 순서. 다른 정렬을 골라도 이 순서는 그대로 남는다.
    public var tracks: [String]
    /// 고른 정렬. 모르는 값이 들어 있어도 보관함을 읽을 수 있게 글자로 담는다.
    public var sort: String?
    public init(id: String, name: String, tracks: [String] = []) { self.id = id; self.name = name; self.tracks = tracks }
}

/// 저장한 곡과 플레이리스트. 화면과 무관해 따로 시험할 수 있다.
public struct LibraryData: Equatable, Sendable {
    /// 저장한 순서
    public private(set) var order: [String] = []
    private var byID: [String: Track] = [:]
    public var playlists: [Playlist] = []
    private var allSort: String?

    public init() {}

    public var count: Int { order.count }
    public subscript(id: String) -> Track? { byID[id] }
    /// 최근에 저장한 곡부터
    public var recent: [Track] { order.reversed().compactMap { byID[$0] } }
    public func playlist(_ id: String) -> Playlist? { playlists.first { $0.id == id } }

    /// id가 nil이면 전체 곡
    public func tracks(of id: String?) -> [Track] {
        guard let id else { return recent }
        return playlist(id)?.tracks.compactMap { byID[$0] } ?? []
    }

    /// 목록에 고른 정렬. 전체 곡은 손으로 짠 순서가 없어 최근 저장순이 기본이다.
    public func sort(of id: String?) -> TrackSort {
        guard let id else { return allSort.flatMap(TrackSort.init) ?? .recent }
        return playlist(id)?.sort.flatMap(TrackSort.init) ?? .list
    }

    public mutating func setSort(_ s: TrackSort, of id: String?) {
        if let id { if let i = playlists.firstIndex(where: { $0.id == id }) { playlists[i].sort = s == .list ? nil : s.rawValue } }
        else { allSort = s == .recent || s == .list ? nil : s.rawValue }
    }

    /// 고른 정렬대로 놓은 곡. 화면에 보이고 재생되는 순서다.
    public func sorted(of id: String?) -> [Track] {
        let s = sort(of: id), t = tracks(of: id)
        return id == nil && s == .recent ? t : TrackList.sort(t, by: s, recent: s == .recent ? order.reversed() : [])
    }

    public mutating func add(_ t: Track) {
        if byID.updateValue(t, forKey: t.id) == nil { order.append(t.id) }
    }

    public mutating func update(_ id: String, _ change: (inout Track) -> Void) {
        guard var t = byID[id] else { return }
        change(&t); byID[id] = t
    }

    public mutating func remove(_ id: String) {
        byID[id] = nil
        order.removeAll { $0 == id }
        for i in playlists.indices { playlists[i].tracks.removeAll { $0 == id } }
    }

    @discardableResult
    public mutating func add(_ track: String, to playlist: String) -> Bool {
        guard byID[track] != nil, let i = playlists.firstIndex(where: { $0.id == playlist }),
              !playlists[i].tracks.contains(track) else { return false }
        playlists[i].tracks.append(track)
        return true
    }

    public mutating func remove(_ ids: Set<String>, from playlist: String) {
        guard let i = playlists.firstIndex(where: { $0.id == playlist }) else { return }
        playlists[i].tracks.removeAll { ids.contains($0) }
    }

    /// from의 순서대로 to의 맨 뒤에 넣고, remove면 from에서 뺀다. 새로 들어간 곡 수를 돌려준다.
    @discardableResult
    public mutating func transfer(_ ids: Set<String>, from: String?, to: String, remove: Bool) -> Int {
        var added = 0
        for t in tracks(of: from) where ids.contains(t.id) { if add(t.id, to: to) { added += 1 } }
        if remove, let from, from != to { self.remove(ids, from: from) }
        return added
    }

    public func contents(of ids: [String]) -> [String: [String]] {
        Dictionary(uniqueKeysWithValues: Set(ids).compactMap { id in playlist(id).map { (id, $0.tracks) } })
    }

    /// 되돌리는 사이에 새로 들어온 곡과 삭제된 곡은 그대로 반영한다.
    public mutating func restore(_ before: [String: [String]], after: [String: [String]]) {
        for i in playlists.indices {
            guard let old = before[playlists[i].id] else { continue }
            let new = playlists[i].tracks.filter { !(after[playlists[i].id] ?? []).contains($0) && !old.contains($0) }
            playlists[i].tracks = old.filter { byID[$0] != nil } + new
        }
    }

    /// 같은 이름이 있으면 뒤에 (2), (3)을 붙인다.
    public func freeName(_ name: String, except id: String? = nil) -> String {
        let used = Set(playlists.filter { $0.id != id }.map(\.name))
        guard used.contains(name) else { return name }
        return (2...).lazy.map { "\(name) (\($0))" }.first { !used.contains($0) }!
    }
}

extension LibraryData: Codable {
    private enum Key: String, CodingKey { case version, tracks, playlists, sort }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: Key.self)
        for t in try c.decode([Track].self, forKey: .tracks) { add(t) }
        playlists = try c.decode([Playlist].self, forKey: .playlists)
        allSort = try? c.decodeIfPresent(String.self, forKey: .sort)
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: Key.self)
        try c.encode(1, forKey: .version)
        try c.encode(order.compactMap { byID[$0] }, forKey: .tracks)
        try c.encode(playlists, forKey: .playlists)
        try c.encodeIfPresent(allSort, forKey: .sort)
    }
}

public enum TrackSort: String, CaseIterable, Sendable {
    case list, recent, title, artist
    public var label: String {
        switch self { case .list: "사용자 정의"; case .recent: "최근 저장순"; case .title: "제목순"; case .artist: "가수순" }
    }
}

public enum TrackList {
    /// 띄어 쓴 말이 제목이나 가수에 모두 들어 있는 곡
    public static func search(_ tracks: [Track], _ query: String) -> [Track] {
        let words = query.split(whereSeparator: \.isWhitespace)
        guard !words.isEmpty else { return tracks }
        return tracks.filter { t in
            words.allSatisfy { t.title.range(of: $0, options: .caseInsensitive) != nil || t.artist.range(of: $0, options: .caseInsensitive) != nil }
        }
    }

    /// recent는 최근 저장한 순서의 곡 ID
    public static func sort(_ tracks: [Track], by: TrackSort, recent: [String]) -> [Track] {
        let ko = Locale(identifier: "ko_KR")
        func compare(_ a: String, _ b: String) -> ComparisonResult { a.compare(b, options: [.caseInsensitive, .numeric], locale: ko) }
        switch by {
        case .list: return tracks
        case .recent:
            let at = Dictionary(recent.enumerated().map { ($1, $0) }, uniquingKeysWith: { a, _ in a })
            return tracks.sorted { at[$0.id] ?? .max < at[$1.id] ?? .max }
        case .title: return tracks.sorted { compare($0.title, $1.title) == .orderedAscending }
        case .artist:
            // 가수를 모르는 곡은 맨 뒤에 둔다.
            return tracks.sorted {
                if $0.artist.isEmpty != $1.artist.isEmpty { return $1.artist.isEmpty }
                let r = compare($0.artist, $1.artist)
                return (r == .orderedSame ? compare($0.title, $1.title) : r) == .orderedAscending
            }
        }
    }
}

public enum RepeatMode: String, Codable, Sendable { case off, all, one }

/// 재생 순서. 한 순서 안에 같은 곡은 한 번만 들어간다. 셔플은 순서를 실제로 섞어 보이는 그대로 재생한다.
public struct PlayQueue: Codable, Equatable, Sendable {
    public private(set) var ids: [String] = []
    public private(set) var original: [String] = []
    public private(set) var current: String?
    public private(set) var shuffled = false
    public var mode = RepeatMode.off
    public var name = ""
    /// 어느 목록에서 틀었는지. 전체 곡은 빈 글자, 모르면 nil(예전에 저장한 순서)
    public var source: String?

    public init() {}

    private var at: Int? { current.flatMap { ids.firstIndex(of: $0) } }
    public var upcoming: [String] { at.map { Array(ids[($0 + 1)...]) } ?? [] }

    public mutating func start(_ list: [String], at id: String?, name: String, source: String? = nil, shuffle: Bool) {
        var seen = Set<String>()
        original = list.filter { seen.insert($0).inserted }
        ids = original; self.name = name; self.source = source
        current = id ?? (shuffle ? ids.randomElement() : ids.first)
        shuffled = shuffle
        if shuffle { mix() }
    }

    private mutating func mix() {
        guard let current else { return }
        ids = [current] + ids.filter { $0 != current }.shuffled()
    }

    public mutating func toggleShuffle() {
        shuffled.toggle()
        if shuffled { mix() } else { ids = Self.restored(ids, original) }
    }

    /// 셔플을 끌 때 원래 순서로 되돌린다. 원래 순서에 없는 곡은 지금 바로 앞의 곡 뒤에 둔다.
    static func restored(_ queue: [String], _ original: [String]) -> [String] {
        let inside = Set(queue)
        var out = original.filter { inside.contains($0) }
        var placed = Set(out)
        for (i, id) in queue.enumerated() where placed.insert(id).inserted {
            out.insert(id, at: i == 0 ? 0 : out.firstIndex(of: queue[i - 1])! + 1)
        }
        return out
    }

    /// 지금 곡 바로 뒤(또는 맨 뒤)에 둔다. 이미 있으면 자리를 옮긴다.
    public mutating func insert(_ id: String, end: Bool) {
        guard id != current else { return }
        ids.removeAll { $0 == id }
        ids.insert(id, at: end ? ids.count : (at.map { $0 + 1 } ?? ids.count))
        if current == nil { current = id }
    }

    public mutating func select(_ id: String) { if ids.contains(id) { current = id } }

    /// 다음 곡으로 넘어간다. 더 없으면 false이고 자리는 그대로다. 직접 누른 다음은 한 곡 반복에서도 넘어간다.
    public mutating func advance(auto: Bool) -> Bool {
        guard let at else { return false }
        if auto && mode == .one { return true }
        if at + 1 < ids.count { current = ids[at + 1]; return true }
        guard mode != .off, !ids.isEmpty else { return false }
        current = ids[0]
        return true
    }

    public mutating func back() -> Bool {
        guard let at else { return false }
        if at > 0 { current = ids[at - 1]; return true }
        guard mode != .off, let last = ids.last else { return false }
        current = last
        return true
    }

    /// 다음 곡 목록 안에서 자리를 옮긴다.
    public mutating func moveUpcoming(from: IndexSet, to: Int) {
        guard let at else { return }
        var next = upcoming
        let moving = from.map { next[$0] }
        let target = to - from.filter { $0 < to }.count
        for i in from.sorted(by: >) { next.remove(at: i) }
        next.insert(contentsOf: moving, at: target)
        ids = Array(ids[...at]) + next
    }

    /// 순서에서 뺀다. 지금 곡이 빠지면 뒤의 곡을(없으면 앞의 곡을) 지금 곡으로 한다.
    public mutating func remove(_ gone: Set<String>) {
        if let at, let current, gone.contains(current) {
            self.current = ids[at...].first { !gone.contains($0) } ?? ids[..<at].last { !gone.contains($0) }
        }
        ids.removeAll { gone.contains($0) }
        original.removeAll { gone.contains($0) }
    }
}

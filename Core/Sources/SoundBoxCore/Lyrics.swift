import Foundation

/// ms가 음수면 시간 정보가 없는 줄이다.
public struct LyricLine: Codable, Equatable, Sendable {
    public var ms: Int
    public var text: String
    /// 한국어 번역. 없는 줄은 비어 있다.
    public var ko: String?
    public init(ms: Int, text: String, ko: String? = nil) { self.ms = ms; self.text = text; self.ko = ko }
}

/// 안드로이드 앱과 같은 모양으로 저장한다.
public struct Lyrics: Codable, Equatable, Sendable {
    public enum Source: String, Codable, Sendable { case caption, auto, lrclib, edited }
    public var source: Source
    public var confirmed: Bool
    public var lines: [LyricLine]
    public init(source: Source, confirmed: Bool, lines: [LyricLine]) { self.source = source; self.confirmed = confirmed; self.lines = lines }

    public var timed: Bool { !lines.isEmpty && lines.allSatisfy { $0.ms >= 0 } }

    public var translated: Bool { lines.contains { $0.ko != nil } }

    /// 가사를 바꿔도 글이 같은 줄의 번역은 남긴다.
    public func keeping(_ old: Lyrics?) -> Lyrics {
        var l = self
        l.lines = Translation.carry(old?.lines ?? [], to: lines)
        return l
    }

    public func index(at ms: Int) -> Int? { timed ? lines.lastIndex { $0.ms <= ms } : nil }

    public var label: String {
        switch source {
        case .caption: "유튜브 자막"
        case .auto: "유튜브 자동 자막"
        case .lrclib: "LRCLIB"
        case .edited: "직접 고친 가사"
        }
    }
}

public enum LyricsText {
    private static func ms(_ m: Substring, _ s: Substring, _ f: Substring?) -> Int {
        let frac = f.map { String($0).padding(toLength: 3, withPad: "0", startingAt: 0) } ?? "0"
        return Int(m)! * 60000 + Int(s)! * 1000 + Int(frac)!
    }

    /// 1:02.5 같은 입력을 읽는다. 잘못된 값이면 nil
    public static func parseTime(_ s: String) -> Int? {
        guard let m = s.trimmingCharacters(in: .whitespaces).wholeMatch(of: #/(\d{1,3}):(\d{1,2})(?:\.(\d{1,3}))?/#),
              Int(m.output.2)! < 60 else { return nil }
        return ms(m.output.1, m.output.2, m.output.3)
    }

    private static func two(_ n: Int) -> String { n < 10 ? "0\(n)" : "\(n)" }
    public static func time(_ ms: Int) -> String { "\(two(ms / 60000)):\(two(ms / 1000 % 60)).\(two(ms % 1000 / 10))" }

    public static func text(_ lines: [LyricLine]) -> String {
        lines.map { $0.ms >= 0 ? "[\(time($0.ms))]\($0.text)" : $0.text }.joined(separator: "\n")
    }

    /// LRC와 일반 글을 모두 읽는다. 시간이 붙은 줄이 하나라도 있으면 그 줄만 쓴다.
    public static func parse(_ text: String) -> [LyricLine] {
        var timed: [LyricLine] = [], plain: [LyricLine] = []
        let stamp = #/\[(\d{1,3}):(\d{1,2})(?:[.:](\d{1,3}))?\]/#
        for raw in text.split(whereSeparator: \.isNewline) {
            let line = raw.trimmingCharacters(in: .whitespaces)
            if line.wholeMatch(of: #/\[[a-zA-Z]+:.*\]/#) != nil { continue }
            let stamps = line.matches(of: stamp)
            let body = line.replacing(stamp, with: "").trimmingCharacters(in: .whitespaces)
            for s in stamps { timed.append(.init(ms: ms(s.output.1, s.output.2, s.output.3), text: body)) }
            if stamps.isEmpty && !body.isEmpty { plain.append(.init(ms: -1, text: body)) }
        }
        return timed.isEmpty ? plain : sorted(timed)
    }

    /// 같은 시각의 줄은 원래 순서를 지킨다.
    public static func sorted(_ lines: [LyricLine]) -> [LyricLine] {
        lines.enumerated().sorted { ($0.element.ms, $0.offset) < ($1.element.ms, $1.offset) }.map(\.element)
    }

    /// 시간 없는 글을 붙여넣어도 줄 수가 같으면 기존 시간을 유지한다.
    public static func replace(_ old: [LyricLine], with text: String) -> [LyricLine] {
        let new = parse(text)
        guard new.count == old.count, new.allSatisfy({ $0.ms < 0 }) else { return new }
        return Translation.carry(old, to: zip(old, new).map { .init(ms: $0.ms, text: $1.text) })
    }

    public static func shift(_ lines: [LyricLine], by delta: Int) -> [LyricLine] {
        lines.map { $0.ms < 0 ? $0 : .init(ms: max(0, $0.ms + delta), text: $0.text, ko: $0.ko) }
    }

    /// 유튜브 json3 자막
    public static func parseJson3(_ data: Data) throws -> [LyricLine] {
        struct File: Decodable {
            struct Event: Decodable { struct Seg: Decodable { let utf8: String? }; let tStartMs: Int?; let segs: [Seg]? }
            let events: [Event]?
        }
        var out: [LyricLine] = []
        for e in try JSONDecoder().decode(File.self, from: data).events ?? [] {
            guard let segs = e.segs else { continue }
            let text = segs.compactMap(\.utf8).joined().replacing(#/[♪♫♬\s\u{200B}]+/#, with: " ").trimmingCharacters(in: .whitespaces)
            if text.isEmpty || text.wholeMatch(of: #/[\[(（][^\])）]*[\])）]/#) != nil { continue }
            let ms = e.tStartMs ?? 0
            if let last = out.last, last.text == text, ms - last.ms < 300 { continue }
            out.append(.init(ms: ms, text: text))
        }
        return sorted(out)
    }

    /// 유튜브 제목에서 검색에 방해되는 말을 빼고 (제목, 가수)를 추정한다.
    public static func searchTerms(title: String, artist: String) -> (title: String, artist: String) {
        let t = cleaned(title)
        var a = artist
        if a.hasSuffix(" - Topic") { a.removeLast(8) }
        a = a.trimmingCharacters(in: .whitespaces)
        if let m = t.firstMatch(of: #/\s+[-–—]\s+/#), m.range.lowerBound > t.startIndex {
            return (String(t[m.range.upperBound...]).trimmingCharacters(in: .whitespaces), String(t[..<m.range.lowerBound]).trimmingCharacters(in: .whitespaces))
        }
        return (t.isEmpty ? title : t, a)
    }

    /// (Official Audio), [MV] 같은 말을 지운다.
    public static func cleaned(_ title: String) -> String {
        let extra = #/[(\[【（][^)\]】）]*(?:m/?v|official|lyric|audio|video|live|라이브|가사|자막|뮤직비디오|teaser|4k|hd|visualizer|performance)[^)\]】）]*[)\]】）]/#.ignoresCase()
        let tail = #/\s*(?:official\s+(?:music\s+)?(?:video|audio|mv)|music\s+video|뮤직비디오|\bm/?v\b)\s*/#.ignoresCase()
        return title.replacing(extra, with: " ").replacing(tail, with: " ").replacing(#/\s+/#, with: " ")
            .trimmingCharacters(in: CharacterSet(charactersIn: "-| "))
    }
}

/// 유튜브 자막 목록에서 쓸 것을 고른다.
public struct CaptionList: Decodable, Sendable {
    public struct Item: Decodable, Sendable {
        public let baseUrl: String
        public let languageCode: String
        public let kind: String?
        public var auto: Bool { kind == "asr" }
    }
    public let captionTracks: [Item]?

    /// 사람이 만든 자막이 먼저다. 자동 자막은 영상의 원래 언어로만 만들어지고, 자동 번역 자막은 쓰지 않는다.
    public var best: Item? {
        let all = captionTracks ?? []
        let made = all.filter { !$0.auto }
        for lang in [spoken, "ko", "en"].compactMap({ $0 }) {
            if let hit = made.first(where: { Self.same($0.languageCode, lang) }) { return hit }
        }
        return made.first ?? all.first(where: \.auto)
    }

    /// 외국어 노래에 사람이 만들어 붙인 한국어 자막
    public var korean: Item? {
        guard !Self.same(spoken ?? "", "ko") else { return nil }
        return (captionTracks ?? []).first { !$0.auto && Self.same($0.languageCode, "ko") }
    }

    /// 자동 자막의 언어가 곧 노래의 언어다.
    private var spoken: String? { captionTracks?.first(where: \.auto)?.languageCode }
    private static func same(_ a: String, _ b: String) -> Bool { a.prefix { $0 != "-" }.lowercased() == b.prefix { $0 != "-" }.lowercased() }
}

import Foundation

/// 번역 자막. 가사 전체를 AI에게 맡길 글을 만들고, 받은 답을 줄 번호로 원래 줄에 붙인다.
public enum Translation {
    private static func clean(_ s: some StringProtocol) -> String { s.trimmingCharacters(in: .whitespaces) }
    /// 글이 있는 줄의 자리. 부탁하는 글의 번호는 이 순서다.
    private static func filled(_ lines: [LyricLine]) -> [Int] { lines.indices.filter { !clean(lines[$0].text).isEmpty } }

    public static func request(title: String, artist: String, lines: [LyricLine]) -> String {
        let body = filled(lines).enumerated().map { "\($0 + 1). \(clean(lines[$1].text))" }.joined(separator: "\n")
        return """
        아래는 노래 ‘\(title)’\(artist.isEmpty ? "" : "(\(artist))")의 가사입니다. 한국어로 옮겨 주세요.
        - 한 줄씩 직역하지 말고, 노래 전체의 이야기와 감정을 먼저 이해한 뒤 한국어 노랫말처럼 자연스럽게 옮겨 주세요.
        - 말투는 처음부터 끝까지 하나로 맞춰 주세요.
        - 줄 번호와 줄 수를 그대로 지켜 주세요. 줄을 합치거나 나누거나 빼지 마세요.
        - 이미 한국어인 줄은 그대로 적어 주세요.
        - 원문이나 설명 없이 ‘번호. 번역’만 한 줄에 하나씩 적어 주세요.

        \(body)
        """
    }

    public struct Result: Equatable, Sendable {
        public var lines: [LyricLine]
        /// 짝을 찾은 줄 수와 원문과 다른 글이 들어온 줄 수
        public var matched: Int
        public var changed: Int
        public let total: Int
    }

    /// 받은 답을 붙인다. 번호가 없어도 줄 수가 같으면 차례대로 붙인다. 짝을 찾지 못한 줄은 그대로 둔다.
    public static func apply(_ answer: String, to lines: [LyricLine]) -> Result {
        let at = filled(lines)
        var r = Result(lines: lines, matched: 0, changed: 0, total: at.count)
        let rows = answer.split(whereSeparator: \.isNewline).map { clean($0) }.filter { !$0.isEmpty && !$0.hasPrefix("```") }
        let number = #/^[\s*>•\-]*(?:[\[(](\d{1,4})[\])]|(\d{1,4})\s*[.):：])[*\s]*(.*)$/#
        var found: [Int: String] = [:]
        for row in rows {
            guard let m = row.firstMatch(of: number), let n = Int(m.output.1 ?? m.output.2 ?? ""), (1...max(1, at.count)).contains(n) else { continue }
            let t = strip(String(m.output.3))
            if !t.isEmpty, found[n - 1] == nil { found[n - 1] = t }
        }
        if found.isEmpty, rows.count == at.count { for (i, row) in rows.enumerated() { found[i] = strip(row) } }
        for (i, t) in found where i < at.count {
            r.matched += 1
            // 이미 한국어인 줄은 같은 글을 두 번 보여 주지 않는다.
            let same = t == clean(lines[at[i]].text)
            r.lines[at[i]].ko = same ? nil : t
            if !same { r.changed += 1 }
        }
        return r
    }

    private static func strip(_ s: String) -> String { s.trimmingCharacters(in: CharacterSet(charactersIn: "* ")) }

    /// 시간이 있는 한국어 자막을 가장 가까운 줄에 붙인다. 두 줄이 한 줄에 오면 이어 적는다.
    public static func merge(_ ko: [LyricLine], into lines: [LyricLine]) -> Result {
        let at = filled(lines)
        var r = Result(lines: lines, matched: 0, changed: 0, total: at.count)
        guard !at.isEmpty, at.allSatisfy({ lines[$0].ms >= 0 }) else { return r }
        var found: [Int: [String]] = [:]
        for k in ko where k.ms >= 0 && !clean(k.text).isEmpty {
            let near = at.min { abs(lines[$0].ms - k.ms) < abs(lines[$1].ms - k.ms) }!
            // 시작이 많이 어긋나면 그때 부르고 있는 줄에 붙인다.
            guard let i = abs(lines[near].ms - k.ms) <= 1500 ? near : at.last(where: { lines[$0].ms <= k.ms }) else { continue }
            found[i, default: []].append(clean(k.text))
        }
        for (i, t) in found {
            let text = t.joined(separator: " ")
            r.matched += 1
            if text != clean(lines[i].text) { r.lines[i].ko = text; r.changed += 1 }
        }
        return r
    }

    static func carry(_ old: [LyricLine], to new: [LyricLine]) -> [LyricLine] {
        let known = Dictionary(old.compactMap { l in l.ko.map { (clean(l.text), $0) } }, uniquingKeysWith: { a, _ in a })
        guard !known.isEmpty else { return new }
        return new.map { l in var l = l; if l.ko == nil { l.ko = known[clean(l.text)] }; return l }
    }
}

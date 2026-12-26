import Foundation

public enum VideoURL {
    /// 붙여넣은 글 안의 링크에서 유튜브 영상 ID를 찾는다.
    public static func videoID(in text: String) -> String? {
        text.matches(of: #/https?://\S+/#.ignoresCase()).lazy.compactMap { id(of: String($0.output)) }.first
    }

    private static func id(of url: String) -> String? {
        let host = #/^https?://(?:[\w\-]+\.)*(?:youtube\.com|youtu\.be|youtube-nocookie\.com)//#.ignoresCase()
        guard url.firstMatch(of: host) != nil else { return nil }
        let id = #/(?:[?&]v=|youtu\.be/|/shorts/|/live/|/embed/)([A-Za-z0-9_\-]{11})(?![A-Za-z0-9_\-])/#.ignoresCase()
        return url.firstMatch(of: id).map { String($0.output.1) }
    }

    /// 파일 이름에 쓸 수 없는 글자를 바꾸고 80자로 줄인다.
    public static func safeFileName(_ title: String) -> String {
        let bad = CharacterSet(charactersIn: "\\/:*?\"<>|").union(.controlCharacters)
        let clean = title.unicodeScalars.map { bad.contains($0) ? "_" : String($0) }.joined()
        let trim = CharacterSet.whitespaces.union(CharacterSet(charactersIn: "."))
        let name = String(clean.trimmingCharacters(in: trim).prefix(80)).trimmingCharacters(in: trim)
        return name.isEmpty ? "audio" : name
    }
}

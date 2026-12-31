import Foundation

/// 커버 찾기 결과 하나. 작은 그림은 고를 때, 큰 그림은 저장할 때 쓴다.
public struct CoverHit: Identifiable, Hashable, Sendable {
    public let album: String
    public let artist: String
    public let small: URL
    public let large: URL
    public var id: URL { large }
}

/// 애플(iTunes)과 디저의 검색 답을 읽는다.
public enum CoverHits {
    private struct Apple: Decodable {
        struct Song: Decodable { let collectionName: String?; let trackName: String?; let artistName: String?; let artworkUrl100: String? }
        let results: [Song]
    }
    private struct Deezer: Decodable {
        struct Song: Decodable {
            struct Album: Decodable { let title: String?; let cover_medium: String?; let cover_xl: String? }
            struct Artist: Decodable { let name: String? }
            let album: Album?
            let artist: Artist?
        }
        let data: [Song]
    }

    public static func apple(_ data: Data) throws -> [CoverHit] {
        try JSONDecoder().decode(Apple.self, from: data).results.compactMap { s in
            // 주소 끝의 크기만 바꾸면 같은 그림을 원하는 크기로 준다.
            guard let u = s.artworkUrl100, let small = URL(string: u.replacingOccurrences(of: "100x100", with: "300x300")),
                  let large = URL(string: u.replacingOccurrences(of: "100x100", with: "1000x1000")) else { return nil }
            return CoverHit(album: s.collectionName ?? s.trackName ?? "", artist: s.artistName ?? "", small: small, large: large)
        }
    }

    public static func deezer(_ data: Data) throws -> [CoverHit] {
        try JSONDecoder().decode(Deezer.self, from: data).data.compactMap { s in
            guard let a = s.album, let small = a.cover_medium.flatMap(URL.init), let large = a.cover_xl.flatMap(URL.init) else { return nil }
            return CoverHit(album: a.title ?? "", artist: s.artist?.name ?? "", small: small, large: large)
        }
    }

    /// 두 곳의 결과를 번갈아 놓고 같은 앨범은 한 번만 보여 준다.
    public static func merge(_ a: [CoverHit], _ b: [CoverHit]) -> [CoverHit] {
        var seen = Set<String>(), out: [CoverHit] = []
        for i in 0..<max(a.count, b.count) {
            for l in [a, b] where i < l.count {
                if seen.insert((l[i].album + "|" + l[i].artist).lowercased()).inserted { out.append(l[i]) }
            }
        }
        return out
    }
}

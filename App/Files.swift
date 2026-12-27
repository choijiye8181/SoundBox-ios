import CryptoKit
import ImageIO
import SoundBoxCore
import UIKit

/// 음악은 파일 앱에서도 보이는 문서 폴더에, 나머지는 앱 안쪽 폴더에 둔다.
enum Files {
    /// 화면 시험에서만 바뀐다.
    nonisolated(unsafe) static var root: URL?

    static var music: URL { root?.appending(path: "music") ?? .documentsDirectory }
    static var data: URL { root ?? .applicationSupportDirectory.appending(path: "SoundBox") }
    static var library: URL { data.appending(path: "library.json") }
    static var sound: URL { data.appending(path: "sound.json") }
    static var queue: URL { data.appending(path: "queue.json") }
    static var downloads: URL { data.appending(path: "downloads.json") }
    static func cover(_ id: String) -> URL { data.appending(path: "covers/\(id).jpg") }
    static func video(_ id: String) -> URL { data.appending(path: "videos/\(id).mp4") }
    static func lyrics(_ id: String) -> URL { data.appending(path: "lyrics/\(id).json") }
    static func file(_ t: Track) -> URL { music.appending(path: t.file) }

    static func prepare() {
        for d in [music, data, data.appending(path: "covers"), data.appending(path: "lyrics"), data.appending(path: "videos")] {
            try? FileManager.default.createDirectory(at: d, withIntermediateDirectories: true)
        }
        // 동영상은 크고 다시 받을 수 있으므로 아이클라우드 백업에 넣지 않는다.
        var films = data.appending(path: "videos"), v = URLResourceValues()
        v.isExcludedFromBackup = true
        try? films.setResourceValues(v)
    }

    private static let line = DispatchQueue(label: "files")

    /// 화면이 멈추지 않게 뒤에서 순서대로 쓴다.
    static func write<T: Encodable & Sendable>(_ value: T, to url: URL) {
        line.async { try? JSONEncoder().encode(value).write(to: url, options: .atomic) }
    }

    static func flush() { line.sync {} }

    static func read<T: Decodable>(_ type: T.Type, _ url: URL) -> T? {
        (try? Data(contentsOf: url)).flatMap { try? JSONDecoder().decode(type, from: $0) }
    }

    static func size(_ url: URL) -> Int {
        let all = FileManager.default.enumerator(at: url, includingPropertiesForKeys: [.fileSizeKey, .isRegularFileKey])
        return all?.reduce(0) { sum, u in
            let v = try? (u as? URL)?.resourceValues(forKeys: [.fileSizeKey, .isRegularFileKey])
            return sum + (v?.isRegularFile == true ? v?.fileSize ?? 0 : 0)
        } ?? 0
    }

    static func localID(_ data: Data) -> String {
        "local-" + Insecure.SHA1.hash(data: data).map { String(format: "%02x", $0) }.joined()
    }
}

extension Track {
    var detail: String { [artist, duration > 0 ? clock(Double(duration)) : ""].filter { !$0.isEmpty }.joined(separator: " · ") }
}

/// 커버를 보일 크기로 줄여 읽고 기억해 둔다.
enum Covers {
    private static let cache: NSCache<NSString, UIImage> = { let c = NSCache<NSString, UIImage>(); c.countLimit = 300; return c }()
    private static func key(_ id: String, _ px: CGFloat) -> NSString { "\(id)@\(Int(px))" as NSString }

    static func cached(_ id: String, _ px: CGFloat) -> UIImage? { cache.object(forKey: key(id, px)) }

    static func load(_ id: String, _ px: CGFloat) async -> UIImage? {
        if let hit = cached(id, px) { return hit }
        return await Task.detached(priority: .userInitiated) { read(id, px) }.value
    }

    static func read(_ id: String, _ px: CGFloat) -> UIImage? {
        guard let source = CGImageSourceCreateWithURL(Files.cover(id) as CFURL, nil),
              let small = CGImageSourceCreateThumbnailAtIndex(source, 0, [
                kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceShouldCacheImmediately: true,
                kCGImageSourceCreateThumbnailWithTransform: true, kCGImageSourceThumbnailMaxPixelSize: Int(px)] as CFDictionary) else { return nil }
        let image = UIImage(cgImage: small)
        cache.setObject(image, forKey: key(id, px))
        return image
    }

    static func save(_ jpeg: Data, _ id: String) {
        try? jpeg.write(to: Files.cover(id), options: .atomic)
        cache.removeAllObjects()
    }
}

import AVFoundation
import SoundBoxCore
import SwiftUI

/// 보관함. 바꾼 내용은 바로 파일에 저장한다.
@MainActor @Observable
final class Library {
    private(set) var data = LibraryData() { didSet { sorted = [:] } }
    /// 정렬한 목록. 화면을 그릴 때마다 다시 정렬하지 않게 담아 둔다.
    @ObservationIgnored private var sorted: [String: [Track]] = [:]
    /// 곡마다 직접 더한 소리 값(-6...6)
    private(set) var adjust: [String: Int] = [:]
    private(set) var measured: [String: Measured] = [:]
    private(set) var lyrics: [String: Lyrics] = [:]
    @ObservationIgnored private var noLyrics = Set<String>()
    @ObservationIgnored private var measuring = Set<String>()

    private struct Sound: Codable { var adjust: [String: Int]; var measured: [String: Measured] }

    init() {
        Files.prepare()
        if let d = Files.read(LibraryData.self, Files.library) { data = d }
        else if FileManager.default.fileExists(atPath: Files.library.path) {
            // 읽지 못한 파일을 덮어쓰지 않도록 옆에 남겨 둔다.
            try? FileManager.default.moveItem(at: Files.library, to: Files.data.appending(path: "library-\(Int(Date().timeIntervalSince1970)).json"))
        }
        if let s = Files.read(Sound.self, Files.sound) { adjust = s.adjust; measured = s.measured }
    }

    subscript(id: String?) -> Track? { id.flatMap { data[$0] } }
    var playlists: [Playlist] { data.playlists }
    /// 고른 정렬대로 놓은 곡
    func tracks(_ list: String?) -> [Track] {
        let d = data
        if let s = sorted[list ?? ""] { return s }
        let s = d.sorted(of: list)
        sorted[list ?? ""] = s
        return s
    }
    func name(_ list: String?) -> String { list == nil ? "전체 곡" : data.playlist(list!)?.name ?? "" }
    private func saveData() { Files.write(data, to: Files.library) }
    private func saveSound() { Files.write(Sound(adjust: adjust, measured: measured), to: Files.sound) }

    /// 여러 변경을 한 번에 하고 저장한다.
    @discardableResult
    func change<T>(_ body: (inout LibraryData) -> T) -> T { let r = body(&data); saveData(); return r }

    // MARK: 플레이리스트

    @discardableResult
    func create(_ name: String) -> String {
        let p = Playlist(id: UUID().uuidString, name: data.freeName(name))
        change { $0.playlists.append(p) }
        return p.id
    }

    func rename(list id: String, _ name: String) {
        change { d in
            let free = d.freeName(name, except: id)
            if let i = d.playlists.firstIndex(where: { $0.id == id }) { d.playlists[i].name = free }
        }
    }

    /// 옮기거나 뺀 뒤 되돌리는 동작을 돌려준다.
    func undoable(_ lists: [String], _ body: (inout LibraryData) -> Void) -> () -> Void {
        let before = data.contents(of: lists)
        change(body)
        let after = data.contents(of: lists)
        return { [weak self] in self?.change { $0.restore(before, after: after) } }
    }

    // MARK: 곡

    func add(_ t: Track, to list: String?) {
        change { d in
            d.add(t)
            if let list { d.add(t.id, to: list) }
        }
    }

    /// 영상만 지운다. 음악과 가사, 목록은 그대로다.
    func dropVideo(_ id: String) {
        change { $0.update(id) { $0.video = nil } }
        try? FileManager.default.removeItem(at: Files.video(id))
    }

    /// 곡과 파일을 모두 지운다.
    func delete(_ ids: Set<String>) {
        for id in ids {
            guard let t = data[id] else { continue }
            for u in [Files.file(t), Files.cover(id), Files.firstCover(id), Files.lyrics(id), Files.video(id)] { try? FileManager.default.removeItem(at: u) }
            adjust[id] = nil; measured[id] = nil; lyrics[id] = nil
        }
        change { d in ids.forEach { d.remove($0) } }
        saveSound()
    }

    /// 파일 앱에서 고른 음악을 복사해 넣는다. 넣은 곡 수를 돌려준다.
    func importFiles(_ urls: [URL], to list: String?) async -> Int {
        var added = 0
        for url in urls {
            let open = url.startAccessingSecurityScopedResource()
            defer { if open { url.stopAccessingSecurityScopedResource() } }
            guard let made = await Task.detached(priority: .userInitiated, operation: { try? await Self.copyIn(url) }).value else { continue }
            add(made, to: list); added += 1
            measure(made.id)
        }
        return added
    }

    private nonisolated static func copyIn(_ url: URL) async throws -> Track {
        // 재생할 수 없는 파일은 여기서 걸러진다.
        let seconds = try AVAudioFile(forReading: url).seconds
        let id = Files.localID(try Data(contentsOf: url, options: .mappedIfSafe))
        let name = VideoURL.safeFileName(url.deletingPathExtension().lastPathComponent)
        let file = "\(name) [\(id.suffix(8))].\(url.pathExtension)"
        let target = Files.music.appending(path: file)
        if !FileManager.default.fileExists(atPath: target.path) { try FileManager.default.copyItem(at: url, to: target) }
        return await read(target, id: id, seconds: seconds, fallback: name)
    }

    /// 파일 안의 제목, 가수, 커버를 읽는다.
    nonisolated static func read(_ url: URL, id: String, seconds: Double, fallback: String) async -> Track {
        var title = fallback, artist = ""
        for item in (try? await AVURLAsset(url: url).load(.commonMetadata)) ?? [] {
            switch item.commonKey {
            case .commonKeyTitle: if let v = try? await item.load(.stringValue), !v.isEmpty { title = fixKorean(v) }
            case .commonKeyArtist: artist = fixKorean((try? await item.load(.stringValue)) ?? "")
            case .commonKeyArtwork:
                if let v = try? await item.load(.dataValue), let jpeg = AudioSaver.square(v) { Covers.save(jpeg, id) }
            default: break
            }
        }
        return Track(id: id, title: title, artist: artist, file: url.lastPathComponent, duration: Int(seconds.rounded()))
    }

    /// 오래된 MP3의 EUC-KR 글자가 서유럽 글자로 깨져 읽힌 경우 한글로 되돌린다.
    nonisolated static func fixKorean(_ s: String) -> String {
        guard s.unicodeScalars.contains(where: { $0.value >= 0x80 }), let raw = s.data(using: .isoLatin1),
              let fixed = String(data: raw, encoding: .init(rawValue: CFStringConvertEncodingToNSStringEncoding(CFStringEncoding(CFStringEncodings.dosKorean.rawValue)))),
              fixed.unicodeScalars.allSatisfy({ $0.value < 0x80 || (0xAC00...0xD7A3).contains($0.value) }) else { return s }
        return fixed
    }

    /// 시험 앱에서 저장했거나 목록에서 사라진 곡을 음악 폴더에서 찾아 넣는다.
    func adopt() async {
        // 폰을 바꿔 동영상 파일이 없어진 곡은 다시 받을 수 있게 표시를 지운다.
        let lost = data.recent.filter { $0.hasVideo && !FileManager.default.fileExists(atPath: Files.video($0.id).path) }.map(\.id)
        if !lost.isEmpty { change { d in lost.forEach { d.update($0) { $0.video = nil } } } }
        let known = Set(data.recent.map(\.file))
        let files = ((try? FileManager.default.contentsOfDirectory(at: Files.music, includingPropertiesForKeys: [.creationDateKey])) ?? [])
            .filter { $0.pathExtension == "m4a" && !known.contains($0.lastPathComponent) }
        func date(_ u: URL) -> Date { (try? u.resourceValues(forKeys: [.creationDateKey]).creationDate) ?? .distantPast }
        for u in files.sorted(by: { date($0) < date($1) }) {
            let name = u.deletingPathExtension().lastPathComponent
            guard let m = name.wholeMatch(of: #/(.*) \[([A-Za-z0-9_\-]{11})\]/#), data[String(m.output.2)] == nil,
                  let seconds = try? AVAudioFile(forReading: u).seconds else { continue }
            let id = String(m.output.2)
            var t = await Self.read(u, id: id, seconds: seconds, fallback: String(m.output.1))
            if FileManager.default.fileExists(atPath: Files.video(id).path) { t.video = true }
            add(t, to: nil)
            measure(id)
        }
    }

    // MARK: 소리

    func setAdjust(_ db: Int, _ ids: [String]) {
        for id in ids { adjust[id] = db == 0 ? nil : db }
        saveSound()
    }

    func clearAdjust() { adjust = [:]; saveSound() }

    /// 아직 재지 않은 곡의 소리 크기를 뒤에서 잰다.
    func measure(_ id: String) {
        guard measured[id] == nil, let t = data[id], measuring.insert(id).inserted else { return }
        let url = Files.file(t)
        Task {
            let m = await Task.detached(priority: .utility) { AudioSaver.measure(url) }.value
            measuring.remove(id)
            if let m { measured[id] = m; saveSound() }
        }
    }

    // MARK: 가사

    func loadLyrics(_ id: String) {
        guard lyrics[id] == nil, !noLyrics.contains(id) else { return }
        if let l = Files.read(Lyrics.self, Files.lyrics(id)) { lyrics[id] = l } else { noLyrics.insert(id) }
    }

    func setLyrics(_ l: Lyrics?, _ id: String) {
        lyrics[id] = l
        if let l { noLyrics.remove(id); Files.write(l, to: Files.lyrics(id)) }
        else { noLyrics.insert(id); try? FileManager.default.removeItem(at: Files.lyrics(id)) }
    }
}

extension AVAudioFile {
    var seconds: Double { Double(length) / processingFormat.sampleRate }
}

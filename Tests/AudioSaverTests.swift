import AVFoundation
import SoundBoxCore
import XCTest
@testable import SoundBox

/// 유튜브와 같은 조각난 M4A를 넣어, 정리한 파일이 보관함에 들어가고 제대로 재생되는지 본다.
@MainActor
final class AudioSaverTests: XCTestCase {
    private var settings: AppSettings!

    override func setUp() async throws {
        Files.root = .temporaryDirectory.appending(path: UUID().uuidString)
        Files.prepare()
        UserDefaults().removePersistentDomain(forName: "test")
        settings = AppSettings(UserDefaults(suiteName: "test")!)
    }

    private func save(_ id: String, _ title: String) async throws -> URL {
        let raw = try XCTUnwrap(Bundle(for: Self.self).url(forResource: "fragmented", withExtension: "m4a"))
        let target = Files.music.appending(path: "\(title) [\(id)].m4a")
        let cover = UIGraphicsImageRenderer(size: .init(width: 40, height: 40)).jpegData(withCompressionQuality: 0.9) {
            UIColor.orange.setFill(); $0.fill(.init(x: 0, y: 0, width: 40, height: 40))
        }
        let s = try await AudioSaver.finish(raw, info: .init(title: title, artist: "가수"), cover: cover, duration: 5, to: target)
        XCTAssertEqual(s, 5, accuracy: 0.15)
        return target
    }

    /// 시험 앱에서 저장한 곡이 그대로 보관함에 들어오고, 순서와 위치가 다시 켜도 남는다.
    func testSavedFilesAreAdoptedAndPlay() async throws {
        _ = try await save("abcdefghij1", "첫 곡")
        _ = try await save("abcdefghij1", "첫 곡") // 같은 이름의 파일을 바꾸는 경우
        try await Task.sleep(for: .milliseconds(1100))
        _ = try await save("abcdefghij2", "둘째 곡")

        let library = Library()
        await library.adopt()
        XCTAssertEqual(library.tracks(nil).map(\.title), ["둘째 곡", "첫 곡"])
        XCTAssertEqual(library["abcdefghij1"]?.artist, "가수")
        XCTAssertEqual(library["abcdefghij1"]?.duration, 5)
        XCTAssertNotNil(Covers.read("abcdefghij1", 40))
        await library.adopt()
        XCTAssertEqual(library.data.count, 2)

        let player = Player(library: library, settings: settings)
        player.play(library.tracks(nil).map(\.id), from: ListRef(id: nil))
        XCTAssertNil(player.problem)
        XCTAssertTrue(player.playing)
        XCTAssertEqual(player.duration, 5, accuracy: 0.15)
        // 소리 장치는 뒤에서 켜진다. 켜진 뒤에는 실제 시간만큼 나아가야 한다.
        for _ in 0..<50 where player.time < 0.3 { try await Task.sleep(for: .milliseconds(100)) }
        XCTAssertGreaterThan(player.time, 0.2, "5초 안에 소리가 시작되어야 한다")
        let before = player.time
        try await Task.sleep(for: .seconds(1.5))
        XCTAssertEqual(player.time - before, 1.5, accuracy: 0.5)
        player.seek(4)
        try await Task.sleep(for: .seconds(2.2))
        XCTAssertEqual(player.track?.title, "첫 곡", "끝나면 다음 곡으로 넘어가야 한다")
        XCTAssertTrue(player.playing)
        player.seek(2)
        player.pause()
        XCTAssertFalse(player.playing)
        try await Task.sleep(for: .milliseconds(400))
        XCTAssertEqual(player.time, 2, accuracy: 0.4)

        Files.flush()
        let again = Player(library: Library(), settings: settings)
        XCTAssertEqual(again.track?.title, "첫 곡")
        XCTAssertEqual(again.time, player.time, accuracy: 0.1)
        XCTAssertFalse(again.playing, "앱을 켰을 때 저절로 재생하지 않는다")
        XCTAssertEqual(again.queue.ids.count, 2)

        XCTAssertNotNil(AudioSaver.measure(Files.file(library["abcdefghij1"]!)))
        player.remove(["abcdefghij1"]); library.delete(["abcdefghij1"])
        XCTAssertEqual(player.track?.title, "둘째 곡")
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: Files.music.path).count, 1)
    }

    /// 유튜브와 같은 조각난 영상을 정리해 곡에 붙이고, 영상이 음악의 시간을 따라가는지 본다.
    func testVideoFollowsMusic() async throws {
        _ = try await save("abcdefghij1", "첫 곡")
        let raw = try XCTUnwrap(Bundle(for: Self.self).url(forResource: "film", withExtension: "mp4")), target = Files.video("abcdefghij1")
        try await AudioSaver.finishVideo(raw, duration: 30, to: target)
        try await AudioSaver.finishVideo(raw, duration: 30, to: target) // 다시 받아 바꾸는 경우
        let asset = AVURLAsset(url: target), length = try await asset.load(.duration).seconds
        XCTAssertEqual(length, 30, accuracy: 0.2)
        let sounds = try await asset.loadTracks(withMediaType: .audio)
        XCTAssertTrue(sounds.isEmpty)

        let library = Library()
        await library.adopt()
        XCTAssertEqual(library["abcdefghij1"]?.hasVideo, true)

        let film = Film(target)
        var ready = false
        film.ready = { ready = true }
        for _ in 0..<100 where !ready { try await Task.sleep(for: .milliseconds(50)) }
        XCTAssertTrue(ready)
        film.follow(12, playing: false)
        try await Task.sleep(for: .seconds(1.5))
        XCTAssertEqual(film.player.currentTime().seconds, 12, accuracy: 0.15, "멈춘 자리의 장면이 나와야 한다")
        // 음악 시계를 흉내 내어 3초 동안 따라가게 한다.
        let began = Date()
        while case let t = -began.timeIntervalSinceNow, t < 3 { film.follow(20 + t, playing: true); try await Task.sleep(for: .milliseconds(250)) }
        XCTAssertEqual(film.player.currentTime().seconds, 20 - began.timeIntervalSinceNow, accuracy: 0.25, "영상이 음악과 맞아야 한다")
        film.follow(31, playing: true)
        XCTAssertEqual(film.player.rate, 0, "영상이 먼저 끝나면 멈춰 있어야 한다")
        film.close()

        library.dropVideo("abcdefghij1")
        XCTAssertEqual(library["abcdefghij1"]?.hasVideo, false)
        XCTAssertFalse(FileManager.default.fileExists(atPath: target.path), "되돌리면 영상을 지워야 한다")
        XCTAssertTrue(FileManager.default.fileExists(atPath: Files.file(library["abcdefghij1"]!).path), "음악은 남아야 한다")

        try await AudioSaver.finishVideo(raw, duration: 30, to: target)
        library.delete(["abcdefghij1"])
        XCTAssertFalse(FileManager.default.fileExists(atPath: target.path), "곡을 지우면 동영상도 지워야 한다")
    }

    /// 폰을 바꿔 동영상 파일만 없어졌으면 다시 받을 수 있어야 한다.
    func testLostVideoCanBeSavedAgain() async throws {
        _ = try await save("abcdefghij1", "첫 곡")
        let library = Library()
        await library.adopt()
        library.change { $0.update("abcdefghij1") { $0.video = true } }
        await library.adopt()
        XCTAssertEqual(library["abcdefghij1"]?.hasVideo, false)
        XCTAssertEqual(library.data.count, 1)
    }

    func testSleepAtTrackEndStops() async throws {
        _ = try await save("abcdefghij1", "첫 곡")
        _ = try await save("abcdefghij2", "둘째 곡")
        let library = Library()
        await library.adopt()
        let player = Player(library: library, settings: settings)
        player.play(["abcdefghij1", "abcdefghij2"], from: ListRef(id: nil))
        player.setSleep(.trackEnd)
        player.seek(4.2)
        try await Task.sleep(for: .seconds(2))
        XCTAssertFalse(player.playing)
        XCTAssertEqual(player.track?.title, "첫 곡")
        XCTAssertNil(player.sleep)
    }

    func testBrokenKoreanTag() {
        let broken = String(data: Data([0xC7, 0xD1, 0xB1, 0xDB]), encoding: .isoLatin1)!
        XCTAssertEqual(Library.fixKorean(broken), "한글")
        XCTAssertEqual(Library.fixKorean("Beyoncé"), "Beyoncé")
        XCTAssertEqual(Library.fixKorean("한글"), "한글")
    }

    /// 바꾼 커버는 다시 받아도 지켜지고, 원래 커버로 돌아갈 수 있다.
    func testCoverChangeAndBack() throws {
        let old = Files.root
        Files.root = .temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: Files.root!); Files.root = old }
        Files.prepare()
        func picture(_ w: CGFloat, _ h: CGFloat, _ c: UIColor) -> Data {
            let f = UIGraphicsImageRendererFormat(); f.scale = 1
            return UIGraphicsImageRenderer(size: .init(width: w, height: h), format: f).jpegData(withCompressionQuality: 0.9) { x in c.setFill(); x.fill(.init(x: 0, y: 0, width: w, height: h)) }
        }
        func now() -> Data? { try? Data(contentsOf: Files.cover("a")) }
        let first = picture(200, 200, .red), mine = try XCTUnwrap(Covers.fit(picture(3000, 2000, .blue)))
        let size = try XCTUnwrap(UIImage(data: mine)?.cgImage)
        XCTAssertEqual(size.width, size.height); XCTAssertLessThanOrEqual(size.width, 1600); XCTAssertGreaterThan(size.width, 1000)
        XCTAssertNil(Covers.fit(Data("그림 아님".utf8)))
        Covers.save(first, "a"); XCTAssertFalse(Covers.changed("a"))
        XCTAssertTrue(Covers.replace(mine, "a")); XCTAssertEqual(now(), mine)
        let again = picture(200, 200, .green)
        Covers.save(again, "a"); XCTAssertEqual(now(), mine, "다시 받아도 바꾼 커버가 남아야 한다")
        Covers.restore("a"); XCTAssertEqual(now(), again); XCTAssertFalse(Covers.changed("a"))
        // 커버가 없던 곡
        XCTAssertTrue(Covers.replace(mine, "b")); Covers.restore("b")
        XCTAssertFalse(FileManager.default.fileExists(atPath: Files.cover("b").path))
    }
}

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
        player.play(library.tracks(nil).map(\.id), name: "전체 곡")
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

    func testSleepAtTrackEndStops() async throws {
        _ = try await save("abcdefghij1", "첫 곡")
        _ = try await save("abcdefghij2", "둘째 곡")
        let library = Library()
        await library.adopt()
        let player = Player(library: library, settings: settings)
        player.play(["abcdefghij1", "abcdefghij2"], name: "전체 곡")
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
}

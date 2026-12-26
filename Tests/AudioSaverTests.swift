import AVFoundation
import XCTest
@testable import SoundBox

/// 유튜브와 같은 조각난 M4A를 넣어, 정리한 파일이 제대로 재생되는지 본다.
final class AudioSaverTests: XCTestCase {
    @MainActor
    func testFinishMakesPlayableFile() async throws {
        let raw = try XCTUnwrap(Bundle(for: Self.self).url(forResource: "fragmented", withExtension: "m4a"))
        let target = URL.temporaryDirectory.appending(path: "result.m4a")
        try? FileManager.default.removeItem(at: target)
        let cover = UIGraphicsImageRenderer(size: .init(width: 40, height: 40)).jpegData(withCompressionQuality: 0.9) {
            UIColor.orange.setFill(); $0.fill(.init(x: 0, y: 0, width: 40, height: 40))
        }
        // 두 번 저장해 같은 이름의 파일을 바꾸는 경우도 확인한다.
        for _ in 0..<2 {
            let s = try await AudioSaver.finish(raw, info: .init(title: "제목", artist: "가수"), cover: cover, duration: 5, to: target)
            XCTAssertEqual(s, 5, accuracy: 0.15)
        }
        let player = Player()
        await player.load(target)
        XCTAssertNil(player.problem)
        XCTAssertEqual(player.title, "제목")
        XCTAssertEqual(player.artist, "가수")
        XCTAssertNotNil(player.cover)
        XCTAssertEqual(player.duration, 5, accuracy: 0.15)
        player.play()
        XCTAssertTrue(player.playing)
        player.stop()
    }
}

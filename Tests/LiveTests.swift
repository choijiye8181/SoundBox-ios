import SoundBoxCore
import XCTest
@testable import SoundBox

/// 실제 유튜브에 한 번 접속해 본다. 빌드할 때 따로 켤 때만 돈다.
@MainActor
final class LiveTests: XCTestCase {
    private let id = "jNQXAC9IVRw"

    func testCaptions() async throws {
        try XCTSkipUnless(ProcessInfo.processInfo.environment["LIVE"] == "1")
        let l = try await Captions.fetch(id) { print("LIVE \($0)") }
        print("LIVE 자막 \(l?.lines.count ?? 0)줄")
        XCTAssertNotNil(l)
    }

    func testAudio() async throws {
        try XCTSkipUnless(ProcessInfo.processInfo.environment["LIVE"] == "1")
        let s = try await AudioSaver.findAudio(id: id) { print("LIVE \($0)") }
        print("LIVE 소리 \(s.averageBitrate ?? 0)")
    }

    func testLyricsSearch() async throws {
        try XCTSkipUnless(ProcessInfo.processInfo.environment["LIVE"] == "1")
        let hits = try await LyricsSearch.find(title: "Yesterday", artist: "The Beatles", duration: 125)
        print("LIVE 가사 찾기 \(hits.count)개, 첫 결과 길이 \(hits.first?.duration ?? 0)")
        XCTAssertFalse(hits.isEmpty)
    }
}

import SoundBoxCore
import XCTest
@testable import SoundBox

/// 실제 유튜브에 한 번 접속해 본다. 빌드할 때 따로 켤 때만 돈다.
@MainActor
final class LiveTests: XCTestCase {
    private let id = "jNQXAC9IVRw"

    func testCaptions() async throws {
        try XCTSkipUnless(ProcessInfo.processInfo.environment["LIVE"] == "1")
        do { print("LIVE 자막 \(try await Captions.fetch(id) { print("LIVE \($0)") }?.lines.count ?? 0)줄") }
        catch { print("LIVE 자막 실패 \(Downloads.detail(error))") }
    }

    func testAudio() async throws {
        try XCTSkipUnless(ProcessInfo.processInfo.environment["LIVE"] == "1")
        do {
            let all = try await AudioSaver.streams(id: id) { print("LIVE \($0)") }
            _ = try await AudioSaver.audio(in: all) { print("LIVE \($0)") }
            _ = try await AudioSaver.video(in: all) { print("LIVE \($0)") }
        }
        catch { print("LIVE 소리 실패 \(Downloads.detail(error))") }
    }

    func testCoverSearch() async throws {
        try XCTSkipUnless(ProcessInfo.processInfo.environment["LIVE"] == "1")
        for words in ["Yesterday The Beatles", "밤편지 아이유", "사건의 지평선 윤하", "벚꽃 엔딩"] {
            for (name, ask) in [("애플", CoverSearch.apple), ("디저", CoverSearch.deezer)] {
                do {
                    let hits = try await ask(words)
                    var size = 0
                    if let h = hits.first { size = Covers.fit(try await CoverSearch.get(h.large)).flatMap(UIImage.init)?.cgImage?.width ?? 0 }
                    print("LIVE 커버 \(name) \(words): \(hits.count)개, \(hits.first.map { $0.artist + " / " + $0.album } ?? "-"), 크기 \(size)")
                } catch { print("LIVE 커버 \(name) \(words) 실패 \(Downloads.detail(error))") }
            }
        }
    }

    func testLyricsSearch() async throws {
        try XCTSkipUnless(ProcessInfo.processInfo.environment["LIVE"] == "1")
        do {
            let hits = try await LyricsSearch.find(title: "Yesterday", artist: "The Beatles", duration: 125)
            print("LIVE 가사 찾기 \(hits.count)개, 첫 결과 길이 \(hits.first?.duration ?? 0)")
        } catch { print("LIVE 가사 찾기 실패 \(Downloads.detail(error))") }
    }
}

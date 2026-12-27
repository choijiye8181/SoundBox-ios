import XCTest
@testable import SoundBoxCore

final class LyricsTests: XCTestCase {
    func testParse() {
        let l = LyricsText.parse("[ar:가수]\n[01:02.5][00:10]함께\n[00:20.123]둘\n그냥 줄")
        XCTAssertEqual(l, [.init(ms: 10000, text: "함께"), .init(ms: 20123, text: "둘"), .init(ms: 62500, text: "함께")])
        XCTAssertEqual(LyricsText.parse("하나\n\n둘").map(\.ms), [-1, -1])
        XCTAssertEqual(LyricsText.text(l).split(separator: "\n").last, "[01:02.50]함께")
    }

    func testTime() {
        XCTAssertEqual(LyricsText.parseTime(" 1:02.5 "), 62500)
        for bad in ["1:60", "abc", "", "1", "1:2:3"] { XCTAssertNil(LyricsText.parseTime(bad), bad) }
        XCTAssertEqual(LyricsText.time(3_661_230), "61:01.23")
    }

    func testReplaceAndShift() {
        let old = [LyricLine(ms: 100, text: "가"), LyricLine(ms: 900, text: "나")]
        XCTAssertEqual(LyricsText.replace(old, with: "다\n라").map(\.ms), [100, 900])
        XCTAssertEqual(LyricsText.replace(old, with: "다").map(\.ms), [-1])
        XCTAssertEqual(LyricsText.shift(old, by: -500).map(\.ms), [0, 400])
    }

    func testCurrentLine() {
        let l = Lyrics(source: .caption, confirmed: false, lines: [.init(ms: 1000, text: "가"), .init(ms: 2000, text: "나")])
        XCTAssertNil(l.index(at: 500)); XCTAssertEqual(l.index(at: 1000), 0); XCTAssertEqual(l.index(at: 9999), 1)
    }

    func testJson3() throws {
        let j = #"{"events":[{"tStartMs":0,"id":1},{"tStartMs":1000,"segs":[{"utf8":"♪ 안녕"},{"utf8":" 하세요 ♪"}]},{"tStartMs":1100,"segs":[{"utf8":"안녕 하세요"}]},{"tStartMs":2000,"segs":[{"utf8":"[음악]"}]},{"tStartMs":3000,"segs":[{"utf8":"\n"}]}]}"#
        XCTAssertEqual(try LyricsText.parseJson3(Data(j.utf8)), [.init(ms: 1000, text: "안녕 하세요")])
    }

    func testCaptionChoice() throws {
        func pick(_ s: [(String, Bool)]) throws -> String? {
            let items = s.map { #"{"baseUrl":"u","languageCode":"\#($0.0)"\#($0.1 ? #","kind":"asr""# : "")}"# }.joined(separator: ",")
            let b = try JSONDecoder().decode(CaptionList.self, from: Data("{\"captionTracks\":[\(items)]}".utf8)).best
            return b.map { $0.languageCode + ($0.auto ? "*" : "") }
        }
        XCTAssertEqual(try pick([("en", false), ("ko", false), ("en", true)]), "en")
        XCTAssertEqual(try pick([("fr", false), ("ko-KR", false)]), "ko-KR")
        XCTAssertEqual(try pick([("ja", true)]), "ja*")
        XCTAssertNil(try pick([]))
    }

    func testSearchTerms() {
        let a = LyricsText.searchTerms(title: "네온거리 - 달리기 좋은 밤 (Official Audio)", artist: "네온거리 Official")
        XCTAssertEqual(a.title, "달리기 좋은 밤"); XCTAssertEqual(a.artist, "네온거리")
        let b = LyricsText.searchTerms(title: "[MV] 첫차", artist: "정류장 - Topic")
        XCTAssertEqual(b.title, "첫차"); XCTAssertEqual(b.artist, "정류장")
    }
}

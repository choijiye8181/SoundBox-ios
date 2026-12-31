import XCTest
@testable import SoundBoxCore

final class TranslationTests: XCTestCase {
    private let song: [LyricLine] = [.init(ms: 1000, text: "Hello"), .init(ms: 3000, text: ""), .init(ms: 5000, text: "안녕"), .init(ms: 8000, text: "Goodbye")]

    func testRequestNumbersOnlyFilledLines() {
        let t = Translation.request(title: "인사", artist: "", lines: song)
        XCTAssertTrue(t.hasSuffix("1. Hello\n2. 안녕\n3. Goodbye")); XCTAssertTrue(t.contains("‘인사’의 가사"))
        // 번역하지 않고 그대로 붙여 넣으면 바뀐 줄이 없다.
        let r = Translation.apply(t, to: song)
        XCTAssertEqual(r.changed, 0); XCTAssertEqual(r.matched, 3); XCTAssertEqual(r.lines, song)
    }

    func testAnswerShapes() {
        for a in ["1. 반가워\n2. 안녕\n3. 잘 가", "네, 옮겼습니다.\n\n**1.** 반가워\n**2.** 안녕\n**3.** 잘 가\n\n더 필요하면 말해 주세요.", "[1] 반가워\n[2] 안녕\n[3] 잘 가", "1) 반가워\r\n2) 안녕\r\n3) 잘 가", "반가워\n안녕\n\n잘 가"] {
            let r = Translation.apply(a, to: song)
            XCTAssertEqual(r.lines.map(\.ko), ["반가워", nil, nil, "잘 가"], a)
            XCTAssertEqual([r.matched, r.changed, r.total], [3, 2, 3], a)
            XCTAssertEqual(r.lines.map(\.ms), [1000, 3000, 5000, 8000])
        }
        let part = Translation.apply("3. 1월의 작별\n9. 없는 줄", to: song)
        XCTAssertEqual(part.lines.map(\.ko), [nil, nil, nil, "1월의 작별"]); XCTAssertEqual(part.matched, 1)
        XCTAssertEqual(Translation.apply("아무 글\n둘", to: song).matched, 0)
        XCTAssertEqual(Translation.apply("1. 글", to: []).matched, 0)
    }

    func testMergeCaptions() {
        let r = Translation.merge([.init(ms: 1200, text: "반가워"), .init(ms: 2600, text: "정말"), .init(ms: 7900, text: "잘 가")], into: song)
        XCTAssertEqual(r.lines.map(\.ko), ["반가워 정말", nil, nil, "잘 가"])
        XCTAssertEqual(Translation.merge([.init(ms: 0, text: "글")], into: [.init(ms: -1, text: "a")]).matched, 0)
    }

    func testTranslationSurvivesEditing() throws {
        let l = Lyrics(source: .caption, confirmed: false, lines: [.init(ms: 1000, text: "Hello", ko: "반가워"), .init(ms: 5000, text: "Goodbye", ko: "잘 가")])
        XCTAssertEqual(LyricsText.shift(l.lines, by: 500).map(\.ko), ["반가워", "잘 가"])
        XCTAssertEqual(LyricsText.replace(l.lines, with: "Hello\nBye").map(\.ko), ["반가워", nil])
        let new = Lyrics(source: .lrclib, confirmed: true, lines: [.init(ms: 900, text: "Goodbye "), .init(ms: 950, text: "New")]).keeping(l)
        XCTAssertEqual(new.lines.map(\.ko), ["잘 가", nil])
        XCTAssertEqual(try JSONDecoder().decode(Lyrics.self, from: JSONEncoder().encode(l)), l)
        XCTAssertFalse(try JSONDecoder().decode(Lyrics.self, from: Data(#"{"source":"caption","confirmed":false,"lines":[{"ms":1,"text":"a"}]}"#.utf8)).translated)
    }

    func testKoreanCaption() throws {
        func ko(_ s: String) throws -> Bool { try JSONDecoder().decode(CaptionList.self, from: Data("{\"captionTracks\":[\(s)]}".utf8)).korean != nil }
        let made = #"{"baseUrl":"u","languageCode":"ko"}"#
        XCTAssertTrue(try ko(made + #",{"baseUrl":"u","languageCode":"en","kind":"asr"}"#))
        XCTAssertFalse(try ko(made + #",{"baseUrl":"u","languageCode":"ko","kind":"asr"}"#))
        XCTAssertFalse(try ko(#"{"baseUrl":"u","languageCode":"en"}"#))
    }
}

import XCTest
@testable import SoundBoxCore

final class CoreTests: XCTestCase {
    let id = "AbC_123-xyZ"

    func testVideoID() {
        for s in ["https://www.youtube.com/watch?v=\(id)", "https://youtu.be/\(id)?si=abc", "https://m.youtube.com/watch?app=m&v=\(id)&t=10",
                  "https://youtube.com/shorts/\(id)", "https://music.youtube.com/watch?v=\(id)&list=RD1", "HTTPS://YouTu.be/\(id)",
                  "이 노래 들어봐 https://youtu.be/\(id) 좋아", "https://example.com/a https://youtu.be/\(id)"] {
            XCTAssertEqual(VideoURL.videoID(in: s), id, s)
        }
        for s in ["", id, "https://example.com/watch?v=\(id)", "https://notyoutube.com/watch?v=\(id)", "https://youtu.be/short",
                  "https://youtu.be/\(id)X", "https://www.youtube.com/playlist?list=PL123", "https://youtube.com.evil.com/watch?v=\(id)"] {
            XCTAssertNil(VideoURL.videoID(in: s), s)
        }
    }

    func testFileName() {
        XCTAssertEqual(VideoURL.safeFileName("가수 - 제목 / 라이브?"), "가수 - 제목 _ 라이브_")
        XCTAssertEqual(VideoURL.safeFileName(" ...숨김. "), "숨김")
        XCTAssertEqual(VideoURL.safeFileName("..."), "audio")
        XCTAssertEqual(VideoURL.safeFileName(String(repeating: "가", count: 200)).count, 80)
    }

    func testTransfer() {
        XCTAssertEqual(Transfer.rangeHeader(from: 0), "bytes=0-1048575")
        XCTAssertEqual(Transfer.rangeHeader(from: 1048576), "bytes=1048576-2097151")
        XCTAssertEqual(Transfer.total(contentRange: "bytes 0-1048575/3300000"), 3300000)
        XCTAssertNil(Transfer.total(contentRange: "bytes 0-1048575/*"))
        XCTAssertNil(Transfer.total(contentRange: nil))
        XCTAssertEqual(Transfer.duration(of: URL(string: "https://a.b/videoplayback?itag=140&dur=204.567&x=1")!), 204.567)
        XCTAssertNil(Transfer.duration(of: URL(string: "https://a.b/videoplayback?dur=0.000")!))
    }

    func testClock() {
        XCTAssertEqual(clock(0), "0:00")
        XCTAssertEqual(clock(204.9), "3:24")
        XCTAssertEqual(clock(.nan), "0:00")
    }
}

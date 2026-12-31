import XCTest
@testable import SoundBoxCore

final class CoverTests: XCTestCase {
    func testReadAndMerge() throws {
        let apple = try CoverHits.apple(Data(#"{"resultCount":3,"results":[{"collectionName":"Help!","artistName":"The Beatles","artworkUrl100":"https://a.example/x/100x100bb.jpg"},{"trackName":"그림 없음"},{"collectionName":"1","artistName":"The Beatles","artworkUrl100":"https://a.example/y/100x100bb.jpg"}]}"#.utf8))
        XCTAssertEqual(apple.map(\.album), ["Help!", "1"])
        XCTAssertEqual(apple[0].large.absoluteString, "https://a.example/x/1000x1000bb.jpg")
        let deezer = try CoverHits.deezer(Data(#"{"data":[{"title":"Yesterday","artist":{"name":"the beatles"},"album":{"title":"HELP!","cover_medium":"https://b.example/s.jpg","cover_xl":"https://b.example/l.jpg"}},{"album":{"title":"Love","cover_medium":"https://b.example/s2.jpg","cover_xl":"https://b.example/l2.jpg"}},{"album":{"title":"없음","cover_medium":null}}]}"#.utf8))
        XCTAssertEqual(deezer.count, 2)
        XCTAssertEqual(CoverHits.merge(apple, deezer).map(\.album), ["Help!", "1", "Love"])
        XCTAssertThrowsError(try CoverHits.apple(Data("막힘".utf8)))
    }
}

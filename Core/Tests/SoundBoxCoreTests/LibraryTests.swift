import XCTest
@testable import SoundBoxCore

final class LibraryTests: XCTestCase {
    private func library() -> LibraryData {
        var d = LibraryData()
        for (id, t, a) in [("a", "나비", "가수 B"), ("b", "Apple", ""), ("c", "가을", "가수 A"), ("d", "다리", "가수 A")] {
            d.add(Track(id: id, title: t, artist: a, file: id + ".m4a", duration: 60))
        }
        d.playlists = [Playlist(id: "p", name: "운동", tracks: ["a", "b", "c"]), Playlist(id: "q", name: "밤", tracks: ["b"])]
        return d
    }

    func testTransferKeepsOrderAndSkipsDuplicates() {
        var d = library()
        XCTAssertEqual(d.transfer(["c", "b", "a"], from: "p", to: "q", remove: true), 2)
        XCTAssertEqual(d.playlist("q")?.tracks, ["b", "a", "c"])
        XCTAssertEqual(d.playlist("p")?.tracks, [])
        XCTAssertEqual(d.count, 4)
        XCTAssertFalse(d.add("없음", to: "q"))
    }

    /// 되돌리는 사이에 새로 들어온 곡과 삭제된 곡은 그대로 반영한다.
    func testUndo() {
        var d = library()
        let before = d.contents(of: ["p", "q"])
        d.transfer(["a", "c"], from: "p", to: "q", remove: true)
        let after = d.contents(of: ["p", "q"])
        d.add("d", to: "p"); d.remove("c")
        d.restore(before, after: after)
        XCTAssertEqual(d.playlist("p")?.tracks, ["a", "b", "d"])
        XCTAssertEqual(d.playlist("q")?.tracks, ["b"])
    }

    func testRemoveTrackEverywhereAndSavedFile() throws {
        var d = library()
        d.remove("b")
        XCTAssertEqual(d.playlist("p")?.tracks, ["a", "c"])
        XCTAssertEqual(d.recent.map(\.id), ["d", "c", "a"])
        XCTAssertEqual(try JSONDecoder().decode(LibraryData.self, from: JSONEncoder().encode(d)), d)
    }

    func testRenameAndBack() {
        var t = Track(id: "a", title: "원래", artist: "가수", file: "", duration: 1)
        t.rename("새 이름", "가수"); XCTAssertTrue(t.edited)
        t.rename("또 새 이름", ""); XCTAssertEqual(t.origTitle, "원래"); XCTAssertEqual(t.origArtist, "가수")
        t.rename("원래", "가수"); XCTAssertFalse(t.edited)
    }

    func testNames() {
        let d = library()
        XCTAssertEqual(d.freeName("운동"), "운동 (2)")
        XCTAssertEqual(d.freeName("운동", except: "p"), "운동")
    }

    func testSearchAndSort() {
        let d = library(), all = d.tracks(of: nil), recent = all.map(\.id)
        XCTAssertEqual(TrackList.search(all, " 가수  a 다").map(\.id), ["d"])
        XCTAssertEqual(TrackList.search(all, "").count, 4)
        XCTAssertEqual(TrackList.sort(all, by: .title, recent: recent).map(\.title).filter { $0 != "Apple" }, ["가을", "나비", "다리"])
        XCTAssertEqual(TrackList.sort(all, by: .artist, recent: recent).map(\.id), ["c", "d", "a", "b"])
        XCTAssertEqual(TrackList.sort(d.tracks(of: "p"), by: .recent, recent: recent).map(\.id), ["c", "b", "a"])
    }

    /// 다른 정렬을 골라도 사용자가 짠 순서는 남고, 고른 정렬은 파일에 저장된다.
    func testSortIsRemembered() throws {
        var d = library()
        d.playlists[0].tracks = ["c", "a", "b"]
        XCTAssertEqual(d.sorted(of: "p").map(\.id), ["c", "a", "b"])
        d.setSort(.recent, of: "p"); d.setSort(.artist, of: nil)
        XCTAssertEqual(d.sorted(of: "p").map(\.id), ["c", "b", "a"])
        XCTAssertEqual(d.sorted(of: nil).map(\.id), ["c", "d", "a", "b"])
        var back = try JSONDecoder().decode(LibraryData.self, from: JSONEncoder().encode(d))
        XCTAssertEqual(back, d); XCTAssertEqual(back.sort(of: "p"), .recent)
        back.setSort(.list, of: "p"); back.setSort(.recent, of: nil)
        XCTAssertEqual(back.sorted(of: "p").map(\.id), ["c", "a", "b"]); XCTAssertEqual(back.sorted(of: nil), back.recent)
        XCTAssertEqual(back.sort(of: "없음"), .list)
    }

    /// 0.3.0까지 저장한 보관함과 재생 순서도 그대로 읽는다.
    func testOldFiles() throws {
        let old = #"{"version":1,"tracks":[{"id":"a","title":"가","artist":"","file":"a.m4a","duration":1}],"playlists":[{"id":"p","name":"운동","tracks":["a"]}]}"#
        let d = try JSONDecoder().decode(LibraryData.self, from: Data(old.utf8))
        XCTAssertEqual(d.sorted(of: "p").map(\.id), ["a"]); XCTAssertEqual(d.sort(of: nil), .recent)
        let strange = old.replacingOccurrences(of: #""name":"운동""#, with: #""name":"운동","sort":"새 정렬""#)
        XCTAssertEqual(try JSONDecoder().decode(LibraryData.self, from: Data(strange.utf8)).sort(of: "p"), .list)
        let q = try JSONDecoder().decode(PlayQueue.self, from: Data(#"{"ids":["a"],"original":["a"],"current":"a","shuffled":false,"mode":"off","name":"운동"}"#.utf8))
        XCTAssertNil(q.source); XCTAssertEqual(q.current, "a")
    }

    func testQueue() {
        var q = PlayQueue()
        q.start(["a", "b", "c", "d"], at: "b", name: "운동", source: "p", shuffle: false)
        XCTAssertEqual(q.source, "p")
        XCTAssertEqual(q.upcoming, ["c", "d"])
        q.insert("d", end: false); XCTAssertEqual(q.ids, ["a", "b", "d", "c"])
        q.insert("x", end: true); XCTAssertEqual(q.ids, ["a", "b", "d", "c", "x"])
        q.moveUpcoming(from: [2], to: 0); XCTAssertEqual(q.ids, ["a", "b", "x", "d", "c"])
        q.moveUpcoming(from: [0], to: 3); XCTAssertEqual(q.ids, ["a", "b", "d", "c", "x"])
        q.remove(["b"]); XCTAssertEqual(q.current, "d")
        q.remove(["d", "c", "x"]); XCTAssertEqual(q.current, "a")
        q.remove(["a"]); XCTAssertNil(q.current); XCTAssertFalse(q.advance(auto: true)); XCTAssertEqual(q.upcoming, [])
    }

    func testRepeat() {
        var q = PlayQueue()
        q.start(["a", "b"], at: "b", name: "", shuffle: false)
        XCTAssertFalse(q.advance(auto: true)); XCTAssertEqual(q.current, "b")
        q.mode = .one
        XCTAssertTrue(q.advance(auto: true)); XCTAssertEqual(q.current, "b")
        XCTAssertTrue(q.advance(auto: false)); XCTAssertEqual(q.current, "a")
        q.mode = .all
        XCTAssertTrue(q.back()); XCTAssertEqual(q.current, "b")
    }

    func testShuffleKeepsCurrentFirstAndRestores() {
        let list = (0..<50).map(String.init)
        var q = PlayQueue()
        q.start(list, at: "7", name: "", shuffle: true)
        XCTAssertEqual(q.ids.first, "7"); XCTAssertEqual(Set(q.ids), Set(list)); XCTAssertNotEqual(q.ids, list)
        q.insert("새 곡", end: false)
        q.toggleShuffle()
        XCTAssertEqual(q.ids.filter { $0 != "새 곡" }, list)
        XCTAssertEqual(q.ids[8], "새 곡"); XCTAssertEqual(q.current, "7")
    }
}

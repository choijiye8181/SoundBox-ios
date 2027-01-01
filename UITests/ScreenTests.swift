import XCTest

@MainActor
final class ScreenTests: XCTestCase {
    private let app = XCUIApplication()

    override func setUp() async throws {
        continueAfterFailure = true
        XCUIDevice.shared.orientation = .portrait
        try? FileManager.default.createDirectory(atPath: "/tmp/shots", withIntermediateDirectories: true)
        // 앱이 동영상으로 저장한 곡처럼 쓸 영상
        if let u = Bundle(for: Self.self).url(forResource: "film", withExtension: "mp4") { try? FileManager.default.copyItem(at: u, to: URL(filePath: "/tmp/shots/film.mp4")) }
    }

    private func start(_ more: String...) {
        app.launchArguments = ["-demo", "-AppleLanguages", "(ko)", "-AppleLocale", "ko_KR"] + more
        app.launch()
        need(app.buttons["tab-library"].waitForExistence(timeout: 20), "있어야 할 것이 없다")
    }

    private func shot(_ name: String) {
        Thread.sleep(forTimeInterval: 0.7)
        try? XCUIScreen.main.screenshot().pngRepresentation.write(to: URL(filePath: "/tmp/shots/\(name).png"))
    }

    private func tab(_ name: String) { app.buttons["tab-\(name)"].tap() }
    private func button(_ start: String) -> XCUIElement { app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", start)).firstMatch }
    private func close() { button("닫기").tap(); Thread.sleep(forTimeInterval: 0.6) }

    /// 메뉴 표시와 실제로 보이는 화면이 같은지 본다.
    private func check(_ t: String, _ when: String) {
        Thread.sleep(forTimeInterval: 0.6)
        need(app.buttons["tab-\(t)"].isSelected, "\(when): \(t) 메뉴가 켜져 있어야 한다")
        let page = t == "browse" ? app.textFields.firstMatch : app.staticTexts["page-\(t)"].firstMatch
        let there = page.waitForExistence(timeout: 3), width = app.windows.firstMatch.frame.width
        need(there && page.isHittable && page.frame.minX >= 0 && page.frame.maxX <= width, "\(when): \(t) 화면이 보여야 한다. 있음 \(there), 자리 \(there ? "\(page.frame)" : "-")")
    }

    private var failures = 0
    /// 틀리면 그 순간의 화면도 남긴다.
    private func need(_ ok: Bool, _ what: String, line: UInt = #line) {
        guard !ok else { return }
        failures += 1
        if failures < 6 {
            let file = "fail-\(name.filter(\.isLetter).suffix(8))-\(failures)"
            try? XCUIScreen.main.screenshot().pngRepresentation.write(to: URL(filePath: "/tmp/shots/\(file).png"))
        }
        XCTFail(what, line: line)
    }

    // MARK: 화면 둘러보기

    func testTour() {
        start()
        shot("01-library")
        button("운동할 때").tap(); shot("02-list")
        button("플레이리스트 더보기").tap(); shot("03-list-menu")
        button("검색").tap(); Thread.sleep(forTimeInterval: 1); shot("04-search")
        button("검색 닫기").tap()
        button("플레이리스트 더보기").tap(); button("여러 곡 선택").tap(); Thread.sleep(forTimeInterval: 0.6)
        button("늦은 버스, ").tap(); button("파도 소리만, ").tap()
        need(app.staticTexts["2곡 선택"].exists, "있어야 할 것이 없다")
        shot("05-select")
        button("완료").tap()
        button("옥상의 여름, ").tap(); Thread.sleep(forTimeInterval: 1)
        app.buttons["circle"].tap()
        need(app.buttons["open-player"].waitForExistence(timeout: 3), "원을 누르면 재생 바가 나와야 한다")
        shot("06-bar")
        app.buttons["open-player"].tap(); Thread.sleep(forTimeInterval: 1); shot("07-player")
        need(app.buttons["play"].exists, "있어야 할 것이 없다")
        button("재생 순서").tap(); shot("08-queue"); close()
        button("취침 타이머").tap(); shot("09-sleep"); button("타이머 시작").tap(); Thread.sleep(forTimeInterval: 1)
        need(button("취침 타이머, 30분 남음").waitForExistence(timeout: 3), "남은 시간이 보여야 한다")
        button("소리 맞추기").tap(); shot("10-sound"); close()
        shot("09-sleep-on")
        button("편집").tap(); shot("11-lyrics-menu")
        need(!button("이 가사가 맞아요").exists, "가사 확인 줄은 없어야 한다")
        button("가사 직접 편집").tap(); Thread.sleep(forTimeInterval: 0.8); shot("12-lyrics-edit")
        button("0.5초 느리게").tap(); button("저장").tap(); Thread.sleep(forTimeInterval: 0.8)
        words("가사 켜짐"); cover.tap(); words("가사 꺼짐"); shot("13-player-cover")
        // 위쪽 아이콘으로도 켜고 끈다.
        app.buttons["lyrics"].tap(); words("가사 켜짐"); app.buttons["lyrics"].tap(); words("가사 꺼짐")
        cover.tap(); words("가사 켜짐")
        cover.swipeUp(velocity: .slow); words("가사 켜짐")
        button("편집").tap(); button("곡 메뉴").tap(); Thread.sleep(forTimeInterval: 0.6); shot("14-track-menu")
        button("제목과 가수 고치기").tap(); Thread.sleep(forTimeInterval: 0.6); shot("15-edit"); button("취소").tap(); Thread.sleep(forTimeInterval: 0.6)
        pullPlayer()
        need(!app.buttons["play"].exists, "쓸어내리면 재생 화면이 작아져야 한다")
        tab("settings"); check("settings", "둘러보기"); shot("16-settings"); button("동영상").tap(); app.swipeUp(); shot("16-settings2")
        need(!app.buttons["back"].exists, "다른 메뉴로 가면 목록에서 나와야 한다")
        tab("downloads"); check("downloads", "둘러보기"); shot("17-downloads")
        tab("browse"); check("browse", "둘러보기"); Thread.sleep(forTimeInterval: 12); shot("18-browse")
        search("Me at the zoo")
        shot("19-browse-video")
        button("저장 방식과 목록 고르기").tap(); Thread.sleep(forTimeInterval: 0.6)
        need(button("동영상").isSelected, "설정에서 고른 저장 방식이 켜져 있어야 한다")
        shot("19-save-video"); button("음악 파일").tap()
        need(app.staticTexts["재생 화면에서 앨범 커버가 나옵니다 (약 4MB)."].exists, "방식을 바꾸면 설명도 바뀌어야 한다")
        shot("19-save-music"); close()
    }

    private var cover: XCUIElement { app.descendants(matching: .any)["cover"].firstMatch }
    private func words(_ state: String, line: UInt = #line) {
        Thread.sleep(forTimeInterval: 0.6)
        need((cover.value as? String) == state, "\(state)이어야 한다. 지금 \(cover.value ?? "-")", line: line)
    }

    /// 원을 쓸어 올린다. 손을 천천히 움직이고 잠시 멈췄다 뗀다.
    private func lift(_ dx: CGFloat, _ dy: CGFloat) {
        let at = app.buttons["circle"].coordinate(withNormalizedOffset: .init(dx: 0.5, dy: 0.5))
        at.press(forDuration: 0.05, thenDragTo: at.withOffset(.init(dx: dx, dy: dy)), withVelocity: .slow, thenHoldForDuration: 0.3)
        Thread.sleep(forTimeInterval: 0.8)
    }

    /// 원을 쓸어 올리면 어느 메뉴에서나 재생 화면이 열리고, 조금만 올리면 제자리로 돌아간다. 한 번 누르면 재생 바만 나온다.
    func testCircle() {
        start()
        button("옥상의 여름, ").tap()
        for t in ["library", "browse", "downloads", "settings"] {
            tab(t); Thread.sleep(forTimeInterval: 0.6)
            lift(0, -40); need(!app.buttons["play"].exists && !app.buttons["open-player"].exists, "\(t): 조금 올리면 그대로여야 한다")
            lift(0, -320); need(app.buttons["play"].exists, "\(t): 쓸어 올리면 재생 화면이 열려야 한다")
            if t == "library" { shot("50-lifted") }
            pullPlayer(); need(!app.buttons["play"].exists, "\(t): 쓸어내리면 작아져야 한다")
            need(app.buttons["back"].exists, "\(t): 작아지면 재생 중인 목록이 보여야 한다")
            tab(t); Thread.sleep(forTimeInterval: 0.6)
            app.buttons["circle"].tap(); need(app.buttons["open-player"].waitForExistence(timeout: 2), "\(t): 누르면 재생 바가 나와야 한다")
            app.buttons["circle"].tap(); Thread.sleep(forTimeInterval: 0.6); check(t, "원 쓸기 뒤")
        }
        XCUIDevice.shared.orientation = .landscapeLeft; Thread.sleep(forTimeInterval: 1.5)
        lift(0, 200); need(app.buttons["play"].exists, "가로에서도 쓸면 열려야 한다")
        button("작게 보기").tap(); Thread.sleep(forTimeInterval: 0.8)
        lift(200, 0); need(app.buttons["play"].exists, "가로에서 옆으로 쓸어도 열려야 한다")
    }

    /// 동영상으로 저장한 곡은 커버 자리에 영상이 나온다. 긴 제목은 옆으로 흐른다.
    func testVideoAndLongTitle() {
        start("-dark")
        button("운동할 때").tap(); Thread.sleep(forTimeInterval: 0.6)
        button("유리창 너머, ").tap(); Thread.sleep(forTimeInterval: 1)
        lift(0, -320); Thread.sleep(forTimeInterval: 6)
        need(cover.label == "동영상", "영상이 나와야 한다"); shot("51-video")
        cover.tap(); words("가사 꺼짐"); shot("52-video-only")
        app.buttons["play"].tap(); Thread.sleep(forTimeInterval: 1); shot("53-video-paused")
        app.buttons["play"].tap(); cover.tap()
        XCUIDevice.shared.orientation = .landscapeLeft; Thread.sleep(forTimeInterval: 2.5); shot("54-video-wide")
        cover.tap(); words("가사 꺼짐"); shot("55-video-wide-only"); cover.tap()
        XCUIDevice.shared.orientation = .portrait; Thread.sleep(forTimeInterval: 1.5)
        button("작게 보기").tap(); Thread.sleep(forTimeInterval: 0.8)
        tab("library"); Thread.sleep(forTimeInterval: 0.6)
        app.swipeUp(); button("아주 긴 제목").tap(); Thread.sleep(forTimeInterval: 1)
        lift(0, -320); need(cover.label == "앨범 커버", "음악만 저장한 곡은 커버가 나와야 한다")
        shot("56-long-title"); Thread.sleep(forTimeInterval: 2); shot("57-long-title-later")
    }

    /// 곡 메뉴에서 동영상과 음악 파일을 오간다.
    func testSwapVideo() {
        start()
        button("운동할 때").tap(); Thread.sleep(forTimeInterval: 0.6)
        button("유리창 너머 더보기").tap(); Thread.sleep(forTimeInterval: 0.6)
        need(!button("동영상으로 바꾸기").exists, "이미 동영상인 곡이다"); shot("59-menu-video")
        button("음악 파일로 되돌리기").tap(); need(button("되돌리기").waitForExistence(timeout: 3), "먼저 물어봐야 한다"); button("되돌리기").tap()
        Thread.sleep(forTimeInterval: 3)
        button("유리창 너머 더보기").tap(); Thread.sleep(forTimeInterval: 0.6)
        need(button("동영상으로 바꾸기").exists, "음악 파일이 된 곡은 바꿀 수 있어야 한다"); shot("60-menu-music")
        button("동영상으로 바꾸기").tap(); Thread.sleep(forTimeInterval: 0.6)
        tab("downloads"); Thread.sleep(forTimeInterval: 0.6)
        need(button("유리창 너머 취소").exists || button("유리창 너머 지우기").exists, "다운로드에 나와야 한다"); shot("61-swap-download")
    }

    /// 재생 화면을 줄이면 재생 중인 플레이리스트가 나오고, 제목을 쓸어 올려도 볼 수 있다.
    func testNowPlayingList() {
        start("-many")
        func row(_ s: String) -> XCUIElement { app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH %@ AND value == %@", s, "재생 중")).firstMatch }
        // 보관함에서 보관함을 다시 누르면 맨 위로 간다.
        let head = app.staticTexts["page-library"].firstMatch
        app.swipeUp(); Thread.sleep(forTimeInterval: 0.6)
        need(!head.isHittable, "먼저 아래로 내려가 있어야 한다")
        tab("library"); Thread.sleep(forTimeInterval: 0.8)
        need(head.isHittable, "보관함을 다시 누르면 맨 위로 가야 한다")
        // 화면 가운데쯤 있는 곡을 튼다.
        button("출퇴근").tap(); Thread.sleep(forTimeInterval: 0.6); app.buttons["back"].tap(); Thread.sleep(forTimeInterval: 0.6)
        button("운동할 때").tap(); Thread.sleep(forTimeInterval: 0.6)
        button("유리창 너머, ").tap(); Thread.sleep(forTimeInterval: 0.8)
        need(row("유리창 너머").exists, "튼 곡에 재생 중 표시가 있어야 한다")
        app.buttons["back"].tap(); Thread.sleep(forTimeInterval: 0.6)
        need(row("운동할 때").exists, "보관함에서 재생 중인 목록이 보여야 한다"); need(!row("전체 곡").exists, "튼 목록에만 표시가 있어야 한다")
        shot("62-library-now")
        // 다른 메뉴에서 열었다 줄여도 재생 중인 목록이 나온다.
        tab("settings"); Thread.sleep(forTimeInterval: 0.6); lift(0, -320)
        button("작게 보기").tap(); Thread.sleep(forTimeInterval: 1)
        need(row("유리창 너머").exists, "재생 중인 곡이 보여야 한다")
        let y = row("유리창 너머").frame.midY, h = app.windows.firstMatch.frame.height
        need(y < h * 0.3, "재생 중인 곡이 위쪽에 있어야 한다. \(y) / \(h)")
        need(app.staticTexts["운동할 때"].exists, "목록 이름이 보여야 한다")
        shot("63-shrunk")
        // 제목을 쓸어 올린다.
        lift(0, -320)
        let title = app.descendants(matching: .any)["player-title"].firstMatch.coordinate(withNormalizedOffset: .init(dx: 0.4, dy: 0.5))
        title.press(forDuration: 0.05, thenDragTo: title.withOffset(.init(dx: 0, dy: -140))); Thread.sleep(forTimeInterval: 1.2)
        need(app.staticTexts["now-list"].exists, "제목을 쓸어 올리면 지금 플레이리스트가 나와야 한다")
        need(row("유리창 너머").exists, "그 안에서도 재생 중인 곡이 보여야 한다"); shot("64-now-list")
        // 뒤에 깔린 목록에도 같은 곡이 있으므로 앞에 보이는 것을 누른다.
        let next = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "첫눈 오는 골목, ")).allElementsBoundByIndex.first { $0.isHittable }
        need(next != nil, "다음 곡이 보여야 한다"); next?.tap(); Thread.sleep(forTimeInterval: 0.8)
        need(row("첫눈 오는 골목").exists, "누른 곡으로 바뀌어야 한다"); close()
        title.press(forDuration: 0.05, thenDragTo: title.withOffset(.init(dx: 0, dy: 200))); Thread.sleep(forTimeInterval: 1)
        need(!app.buttons["play"].exists && app.buttons["back"].exists, "제목을 쓸어내리면 작아져야 한다")
        app.buttons["circle"].tap(); shot("65-now-bar"); app.buttons["circle"].tap()
        XCUIDevice.shared.orientation = .landscapeLeft; Thread.sleep(forTimeInterval: 1.5); shot("66-now-wide")
    }

    /// 순서 정렬과 여러 곡 삭제
    func testSortAndDelete() {
        start()
        button("운동할 때").tap(); Thread.sleep(forTimeInterval: 0.6)
        func above(_ a: String, _ b: String, _ why: String) {
            Thread.sleep(forTimeInterval: 0.8)
            need(button(a + ", ").frame.minY < button(b + ", ").frame.minY, why)
        }
        above("옥상의 여름", "늦은 버스", "처음에는 짜 둔 순서여야 한다")
        button("순서 정렬, 사용자 정의").tap(); Thread.sleep(forTimeInterval: 0.6); shot("67-sort")
        button("제목순").tap(); above("늦은 버스", "옥상의 여름", "제목순이어야 한다"); shot("68-sorted")
        button("순서 정렬, 제목순").tap(); Thread.sleep(forTimeInterval: 0.6); button("사용자 정의").tap()
        above("옥상의 여름", "늦은 버스", "짜 둔 순서로 돌아와야 한다")
        button("늦은 버스 더보기").tap(); Thread.sleep(forTimeInterval: 0.6); shot("69-song-menu")
        button("곡 삭제").tap(); need(app.alerts.buttons["삭제"].waitForExistence(timeout: 3), "먼저 물어봐야 한다"); app.alerts.buttons["취소"].tap()
        Thread.sleep(forTimeInterval: 0.6)
        button("여러 곡 선택").tap(); Thread.sleep(forTimeInterval: 0.6)
        button("늦은 버스, ").tap(); button("파도 소리만, ").tap(); shot("70-select")
        button("곡 삭제").tap(); need(app.alerts.buttons["삭제"].waitForExistence(timeout: 3), "먼저 물어봐야 한다"); app.alerts.buttons["삭제"].tap()
        need(app.staticTexts["5곡 · 5분"].waitForExistence(timeout: 3), "두 곡이 지워져야 한다")
        app.buttons["back"].tap(); need(button("전체 곡, 6곡").waitForExistence(timeout: 3), "전체 곡에서도 지워져야 한다")
        need(button("출퇴근, 2곡").exists, "다른 목록에서도 빠져야 한다")
    }

    /// 커버를 찾아 바꾸고 되돌린다. 실제 검색이라 빌드 서버가 막히면 결과 없이 끝날 수 있어, 그때는 찾은 뒤의 것만 보지 않는다.
    func testCover() {
        start()
        button("운동할 때").tap(); Thread.sleep(forTimeInterval: 0.6)
        button("늦은 버스 더보기").tap(); Thread.sleep(forTimeInterval: 0.6); button("커버 바꾸기").tap(); Thread.sleep(forTimeInterval: 0.8)
        need(button("사진에서 고르기").exists, "사진을 고를 수 있어야 한다"); need(!button("원래 커버로").exists, "아직 바꾸지 않은 곡이다")
        shot("71-cover")
        for (name, text) in [("제목", "Yesterday"), ("가수 (비워도 됩니다)", "The Beatles")] {
            let f = app.textFields[name]
            f.coordinate(withNormalizedOffset: .init(dx: 0.95, dy: 0.5)).tap()
            f.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: 12) + text)
        }
        button("앨범 커버 찾기").tap()
        let hit = button("커버 쓰기, ")
        guard hit.waitForExistence(timeout: 25) else { print("LIVE 커버 화면: 결과 없음"); shot("72-cover-none"); return }
        Thread.sleep(forTimeInterval: 4); shot("72-cover-hits")
        hit.tap()
        need(app.staticTexts["커버를 바꿨습니다"].waitForExistence(timeout: 20), "커버가 바뀌어야 한다"); shot("73-cover-done")
        button("늦은 버스 더보기").tap(); Thread.sleep(forTimeInterval: 0.6); button("커버 바꾸기").tap(); Thread.sleep(forTimeInterval: 0.8); shot("74-cover-again")
        button("원래 커버로").tap(); Thread.sleep(forTimeInterval: 1); shot("75-cover-back")
    }

    /// 번역 부탁을 복사하고, 받은 답을 붙여 넣어 가사 아래에 번역이 나오는지 본다.
    func testTranslate() {
        start()
        button("옥상의 여름, ").tap(); Thread.sleep(forTimeInterval: 0.6); lift(0, -320)
        button("편집").tap(); Thread.sleep(forTimeInterval: 0.6); shot("80-edit-menu")
        button("번역 자막").tap(); Thread.sleep(forTimeInterval: 0.8)
        button("번역 부탁 복사").tap(); Thread.sleep(forTimeInterval: 0.6); shot("81-translate")
        UIPasteboard.general.string = (1...9).map { "\($0). 옮긴 노랫말 \($0)번째 줄" }.joined(separator: "\n")
        let paste = app.descendants(matching: .any)["paste"].firstMatch
        need(paste.exists, "붙여넣기 버튼이 있어야 한다"); paste.tap()
        need(app.staticTexts["9줄에 번역을 모두 넣었습니다."].waitForExistence(timeout: 5), "번역이 들어가야 한다. 지금 \(app.staticTexts["translate-message"].firstMatch.label)")
        shot("82-translated"); close(); shot("83-lyrics-both")
        need(app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH %@", "옮긴 노랫말")).firstMatch.exists, "가사 아래에 번역이 보여야 한다")
        button("편집").tap(); Thread.sleep(forTimeInterval: 0.6); button("번역 자막").tap(); Thread.sleep(forTimeInterval: 0.6)
        button("번역만").tap(); close(); shot("84-lyrics-korean")
        app.buttons["play"].tap()
        XCUIDevice.shared.orientation = .landscapeLeft; Thread.sleep(forTimeInterval: 1.5)
        button("편집").tap(); Thread.sleep(forTimeInterval: 0.6); button("번역 자막").tap(); Thread.sleep(forTimeInterval: 0.6); button("함께").tap(); close(); Thread.sleep(forTimeInterval: 1); shot("85-lyrics-wide")
        XCUIDevice.shared.orientation = .portrait; Thread.sleep(forTimeInterval: 2); shot("86-lyrics-tall")
        let line = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH %@", "옮긴 노랫말 9")).firstMatch
        need(line.exists && cover.frame.insetBy(dx: 0, dy: 60).contains(line.frame), "돌린 뒤에도 지금 줄이 가운데쯤 있어야 한다. \(line.frame) / \(cover.frame)")
    }

    /// AI 앱에 다녀와도 붙여넣기 버튼이 켜진 모양이어야 한다.
    func testPasteAfterLeaving() {
        start()
        button("옥상의 여름, ").tap(); Thread.sleep(forTimeInterval: 0.6); lift(0, -320)
        button("편집").tap(); Thread.sleep(forTimeInterval: 0.6); button("번역 자막").tap(); Thread.sleep(forTimeInterval: 0.8)
        button("번역 부탁 복사").tap(); Thread.sleep(forTimeInterval: 0.6); shot("87-paste-before")
        let paste = app.descendants(matching: .any)["paste"].firstMatch
        print("TEST 붙여넣기 나가기 전 \(paste.isEnabled)")
        for (n, wait) in [4.0, 20.0].enumerated() {
            XCUIDevice.shared.press(.home); Thread.sleep(forTimeInterval: 2)
            UIPasteboard.general.string = (1...9).map { "\($0). \(n + 1)번 다녀온 \($0)번째 줄" }.joined(separator: "\n")
            Thread.sleep(forTimeInterval: wait)
            app.activate(); Thread.sleep(forTimeInterval: 2); shot("88-paste-back-\(n + 1)")
            print("TEST 붙여넣기 \(n + 1)번 다녀온 뒤 \(paste.isEnabled)")
            need(paste.isEnabled, "다녀온 뒤에도 붙여넣기 버튼이 켜져 있어야 한다")
            paste.tap()
            need(app.staticTexts["9줄에 번역을 모두 넣었습니다."].waitForExistence(timeout: 5), "다녀온 뒤 붙여넣기가 되어야 한다")
            shot("89-pasted-\(n + 1)")
        }
    }

    func testRise() { start("-rise"); Thread.sleep(forTimeInterval: 4); shot("58-rising") }

    private func pullPlayer() {
        let at = app.windows.firstMatch.coordinate(withNormalizedOffset: .init(dx: 0.5, dy: 0.09))
        at.press(forDuration: 0.05, thenDragTo: at.withOffset(.init(dx: 0, dy: 240)))
        Thread.sleep(forTimeInterval: 0.8)
    }

    private func search(_ s: String) {
        let f = app.textFields["유튜브 검색 또는 링크 붙여넣기"]
        f.tap(); f.typeText("https://youtu.be/jNQXAC9IVRw\n"); Thread.sleep(forTimeInterval: 10)
        need(button("‘운동할 때’에 저장").exists, "영상을 열면 저장 버튼이 나와야 한다")
    }

    func testDark() {
        start("-dark")
        shot("20-dark-library")
        button("달리기 좋은 밤, ").tap(); app.buttons["circle"].tap(); shot("21-dark-bar")
        app.buttons["open-player"].tap(); Thread.sleep(forTimeInterval: 1); shot("22-dark-player")
        button("작게 보기").tap(); Thread.sleep(forTimeInterval: 0.6)
        tab("settings"); shot("23-dark-settings")
    }

    func testWide() {
        start()
        button("옥상의 여름, ").tap()
        XCUIDevice.shared.orientation = .landscapeLeft; Thread.sleep(forTimeInterval: 1.5)
        shot("30-wide-library")
        button("운동할 때").tap(); shot("31-wide-list")
        app.buttons["circle"].tap(); shot("32-wide-bar")
        app.buttons["open-player"].tap(); Thread.sleep(forTimeInterval: 1); shot("33-wide-player")
        let at = app.windows.firstMatch.coordinate(withNormalizedOffset: .init(dx: 0.65, dy: 0.12))
        at.press(forDuration: 0.05, thenDragTo: at.withOffset(.init(dx: 0, dy: 200))); Thread.sleep(forTimeInterval: 0.8)
        need(!app.buttons["play"].exists, "가로에서도 제목을 쓸어내리면 작아져야 한다")
        for t in ["browse", "downloads", "settings"] { tab(t); check(t, "가로") }
        shot("34-wide-settings")
        XCUIDevice.shared.orientation = .portrait; Thread.sleep(forTimeInterval: 1.5)
        check("settings", "세로로 돌린 뒤")
        shot("35-back-to-tall")
    }

    // MARK: 기능

    func testListEditing() {
        start()
        button("운동할 때").tap(); Thread.sleep(forTimeInterval: 0.6)
        need(app.staticTexts["7곡 · 7분"].exists, "있어야 할 것이 없다")
        button("달리기 좋은 밤, ").swipeLeft(); shot("40-swipe")
        button("빼기").tap()
        need(app.staticTexts["6곡 · 6분"].waitForExistence(timeout: 3), "있어야 할 것이 없다")
        shot("41-undo")
        button("되돌리기").tap()
        need(app.staticTexts["7곡 · 7분"].waitForExistence(timeout: 3), "있어야 할 것이 없다")
        button("달리기 좋은 밤, ").swipeLeft(); button("옮기기").tap(); Thread.sleep(forTimeInterval: 0.6); shot("42-move")
        button("잠들기 전").tap()
        need(app.staticTexts["6곡 · 6분"].waitForExistence(timeout: 3), "있어야 할 것이 없다")
        // 왼쪽 끝에서 밀어 보관함으로
        let edge = app.windows.firstMatch.coordinate(withNormalizedOffset: .init(dx: 0.01, dy: 0.5))
        edge.press(forDuration: 0.05, thenDragTo: edge.withOffset(.init(dx: 280, dy: 0))); Thread.sleep(forTimeInterval: 0.8)
        need(app.staticTexts["page-library"].firstMatch.isHittable, "있어야 할 것이 없다")
        need(button("잠들기 전, 4곡").waitForExistence(timeout: 3), "옮긴 곡이 세어져야 한다")
        app.swipeUp(); Thread.sleep(forTimeInterval: 0.6); shot("43-library-end")
        button("새 플레이리스트").tap(); need(app.textFields.firstMatch.waitForExistence(timeout: 3), "있어야 할 것이 없다"); shot("44-new")
        app.textFields.firstMatch.typeText("드라이브"); button("확인").tap()
        app.swipeDown(); need(button("드라이브").waitForExistence(timeout: 3), "있어야 할 것이 없다"); shot("45-made")
    }

    // MARK: 메뉴 이동

    /// 곡이 300개일 때 메뉴를 쉬지 않고 오가며, 엉뚱한 화면에 멈추거나 끊기는지 본다.
    func testMenusKeepUp() {
        start("-many", "-frames")
        let order = ["library", "browse", "downloads", "settings"]
        func at(_ t: String, _ when: String) { check(t, when) }
        func report(_ name: String) {
            Thread.sleep(forTimeInterval: 0.7)
            print("MENU \(name): \(app.buttons["frames"].label)")
            app.buttons["frames"].tap()
        }
        button("옥상의 여름, ").tap()
        // 유튜브를 처음 불러오는 때는 따로 잰다.
        app.buttons["frames"].tap()
        tab("browse"); Thread.sleep(forTimeInterval: 10); at("browse", "처음 열기"); report("유튜브 처음 열기")

        for _ in 0..<5 { for t in order { tab(t) } }
        at("settings", "눌러서 이동"); report("눌러서 20번")
        for t in ["library", "settings", "browse", "library", "downloads", "library"] { tab(t) }
        at("library", "건너뛰어 이동"); report("건너뛰기 6번")

        for _ in 0..<4 {
            for _ in 0..<3 { sweep(-1) }
            at("settings", "왼쪽으로 쓸기")
            for _ in 0..<3 { sweep(1) }
            at("library", "오른쪽으로 쓸기")
        }
        report("쓸어서 24번")
        // 한 번 쓸면 꼭 한 칸만 가야 한다.
        for t in ["browse", "downloads", "settings"] { sweep(-1); check(t, "한 칸씩 왼쪽") }
        for t in ["downloads", "browse", "library"] { sweep(1); check(t, "한 칸씩 오른쪽") }
        sweep(1); at("library", "끝에서 더 쓸기")

        // 쓸어 넘기는 도중에 다른 메뉴를 누른다.
        for _ in 0..<5 { sweep(-1); tab("settings"); sweep(1); tab("library") }
        at("library", "쓸기와 누르기 섞기"); report("섞어서 20번")

        // 목록을 열고 닫고, 재생 바와 재생 화면을 여닫는다.
        for _ in 0..<5 {
            need(button("운동할 때").waitForExistence(timeout: 3), "보관함에 목록이 보여야 한다")
            button("운동할 때").tap()
            need(app.buttons["back"].waitForExistence(timeout: 3), "목록이 열려야 한다")
            app.buttons["back"].tap()
        }
        at("library", "목록 여닫기"); report("목록 여닫기 5번")
        button("운동할 때").tap(); app.swipeUp(velocity: .fast); app.swipeUp(velocity: .fast); app.swipeDown(velocity: .fast); report("200곡 목록 넘기기")
        tab("downloads"); at("downloads", "목록에서 바로 다른 메뉴로")
        for _ in 0..<4 {
            app.buttons["circle"].tap()
            need(app.buttons["open-player"].waitForExistence(timeout: 2), "원을 누르면 재생 바가 나와야 한다")
            app.buttons["open-player"].tap()
            need(app.buttons["play"].waitForExistence(timeout: 2), "재생 화면이 나와야 한다")
            button("작게 보기").tap()
        }
        need(app.buttons["back"].exists, "재생 화면을 줄이면 재생 중인 목록이 보여야 한다")
        tab("downloads"); at("downloads", "재생 화면 여닫기"); report("재생 화면 여닫기 4번")
        // 화면을 돌리면서 옮긴다.
        for (o, t) in [(UIDeviceOrientation.landscapeLeft, "library"), (.portrait, "browse"), (.landscapeRight, "settings"), (.portrait, "downloads")] {
            XCUIDevice.shared.orientation = o; tab(t); Thread.sleep(forTimeInterval: 1); at(t, "돌리면서 이동")
        }
        report("돌리며 이동 4번")
        XCTAssertEqual(app.state, .runningForeground)
    }

    /// 앱이 스스로 메뉴와 목록, 재생 화면을 오가게 두고 멈춤을 잰다. 그동안 시험 도구는 화면을 건드리지 않는다.
    func testMenusAlone() {
        start("-many", "-frames", "-march")
        Thread.sleep(forTimeInterval: 55)
        let mark = app.buttons["frames"]
        for _ in 0..<20 where !((mark.value as? String) ?? "").contains("끝") { Thread.sleep(forTimeInterval: 2) }
        let log = (mark.value as? String) ?? ""
        for l in log.components(separatedBy: " / ") { print("MENU 혼자 \(l)") }
        need(log.contains("끝 library"), "끝까지 돌고 보관함에 있어야 한다")
        // 유튜브를 처음 불러오는 때를 빼고는 0.5초 넘게 멈추면 안 된다.
        for l in log.components(separatedBy: " / ") where !l.hasPrefix("유튜브") {
            guard let a = l.range(of: "stalls=["), let b = l.range(of: "]", range: a.upperBound..<l.endIndex) else { continue }
            let worst = l[a.upperBound..<b.lowerBound].split(separator: ",").compactMap { Int($0.trimmingCharacters(in: .whitespaces)) }.max() ?? 0
            XCTAssertLessThan(worst, 500, l)
        }
        check("library", "혼자 돈 뒤")
    }

    /// 화면 가운데를 좌우로 빠르게 쓴다. 탐색에서는 영상 목록 위를 쓰는 것과 같다.
    private func sweep(_ way: CGFloat) {
        let w = app.windows.firstMatch
        w.coordinate(withNormalizedOffset: .init(dx: way < 0 ? 0.8 : 0.2, dy: 0.55))
            .press(forDuration: 0.01, thenDragTo: w.coordinate(withNormalizedOffset: .init(dx: way < 0 ? 0.2 : 0.8, dy: 0.55)), withVelocity: .fast, thenHoldForDuration: 0)
    }
}

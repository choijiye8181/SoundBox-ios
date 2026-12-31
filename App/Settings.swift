import SwiftUI

enum Tab: String, CaseIterable, Identifiable {
    case library, browse, downloads, settings
    // 넘기는 화면의 자리를 이 값으로 찾으므로 글자가 아니라 자기 자신이어야 한다.
    var id: Self { self }
    var title: String {
        switch self { case .library: "보관함"; case .browse: "탐색"; case .downloads: "다운로드"; case .settings: "설정" }
    }
    var symbol: String {
        switch self { case .library: "books.vertical"; case .browse: "magnifyingglass"; case .downloads: "arrow.down.to.line"; case .settings: "gearshape" }
    }
}

/// 번역이 있는 가사를 보이는 방법
enum LyricsShow: String { case original, both, korean }

@MainActor @Observable
final class AppSettings {
    var wifiOnly: Bool { didSet { put(wifiOnly, "wifiOnly") } }
    /// 저장할 플레이리스트. 비어 있으면 전체 곡에만 넣는다.
    var saveTo: String { didSet { put(saveTo, "saveTo") } }
    /// 저장할 때 동영상도 함께 받는다.
    var saveVideo: Bool { didSet { put(saveVideo, "saveVideo") } }
    var loudOn: Bool { didSet { put(loudOn, "loudOn") } }
    /// 기준 크기(LUFS). 작게 -18, 보통 -14, 크게 -11
    var loudTarget: Double { didSet { put(loudTarget, "loudTarget") } }
    var remember: Bool { didSet { put(remember, "remember") } }
    var sleepMinutes: Int { didSet { put(sleepMinutes, "sleepMinutes") } }
    var startTab: Tab { didSet { put(startTab.rawValue, "startTab") } }
    var lyricsOn: Bool { didSet { put(lyricsOn, "lyricsOn") } }
    var lyricsShow: LyricsShow { didSet { put(lyricsShow.rawValue, "lyricsShow") } }
    var lyricsScale: Double { didSet { put(lyricsScale, "lyricsScale") } }

    /// 재생 화면의 가사 아이콘과 커버가 함께 쓴다.
    func flipLyrics() { withAnimation(.easeInOut(duration: 0.25)) { lyricsOn.toggle() } }

    @ObservationIgnored private let store: UserDefaults
    private func put(_ v: Any, _ k: String) { store.set(v, forKey: k) }

    init(_ store: UserDefaults = .standard) {
        self.store = store
        store.register(defaults: ["wifiOnly": true, "loudOn": true, "loudTarget": -14.0, "remember": true, "sleepMinutes": 30, "lyricsOn": true, "lyricsScale": 1.0])
        wifiOnly = store.bool(forKey: "wifiOnly")
        saveTo = store.string(forKey: "saveTo") ?? ""
        saveVideo = store.bool(forKey: "saveVideo")
        loudOn = store.bool(forKey: "loudOn")
        loudTarget = store.double(forKey: "loudTarget")
        remember = store.bool(forKey: "remember")
        sleepMinutes = store.integer(forKey: "sleepMinutes")
        startTab = Tab(rawValue: store.string(forKey: "startTab") ?? "") ?? .browse
        lyricsOn = store.bool(forKey: "lyricsOn")
        lyricsShow = LyricsShow(rawValue: store.string(forKey: "lyricsShow") ?? "") ?? .both
        lyricsScale = store.double(forKey: "lyricsScale")
    }

    static let targets: [(Double, String)] = [(-18, "작게"), (-14, "보통"), (-11, "크게")]
    static let minutes = [15, 30, 45, 60, 90]
}

import SwiftUI

@main
struct SoundBoxApp: App {
    @State private var model = AppModel()
    @Environment(\.scenePhase) private var phase

    var body: some Scene {
        WindowGroup {
            RootView().modifier(DemoLook())
                .environment(model.settings).environment(model.library).environment(model.player)
                .environment(model.downloads).environment(model.browser).environment(model.nav).environment(model)
                .task { await model.begin() }
                .onChange(of: phase) { _, p in
                    if p == .background { model.player.save(); Files.flush() }
                    if p == .active { model.downloads.start() }
                }
        }
    }
}

/// 앱의 부품을 한 번만 만들어 이어 준다.
@MainActor @Observable
final class AppModel {
    let settings: AppSettings
    let library: Library
    let player: Player
    let downloads: Downloads
    let browser = Browser()
    let nav: Nav

    init() {
        #if DEBUG
        settings = Demo.prepare() ?? AppSettings()
        #else
        settings = AppSettings()
        #endif
        library = Library()
        player = Player(library: library, settings: settings)
        downloads = Downloads(library: library)
        nav = Nav(tab: settings.startTab)
        browser.onScroll = { [nav] in nav.closeBar() }
        browser.onLongPress = { [nav] id, title in
            guard nav.tab == .browse, nav.sheet == nil else { return }
            UIImpactFeedbackGenerator(style: .medium).impactOccurred()
            nav.sheet = .longPress(Video(id: id, title: title))
        }
        // 유튜브 영상과 앱의 음악이 겹쳐 나오지 않게 한쪽을 멈춘다.
        browser.onVideoSound = { [player] in player.pause() }
        player.onPlay = { [browser] in browser.pauseVideo() }
    }

    func begin() async {
        // 목록을 처음 열 때 아이콘을 저장소에서 읽느라 멈추지 않도록 미리 읽어 둔다.
        Task.detached(priority: .utility) {
            for s in ["ellipsis", "chevron.left", "play.fill", "pause.fill", "shuffle", "plus", "arrow.up.arrow.down", "checkmark.circle", "speaker.wave.2.fill", "chevron.down", "moon", "quote.bubble", "slider.horizontal.3", "square.and.pencil", "backward.end", "forward.end", "repeat", "xmark"] {
                _ = UIImage(systemName: s)
            }
        }
        await library.adopt()
        downloads.start()
    }

    /// 저장하기 전에 와이파이인지 확인한다.
    func save(_ v: Video, to list: String?, video: Bool) {
        let fetch = library[v.id].map { video && !$0.hasVideo && !$0.isLocal } ?? true
        let go = { [self] in
            downloads.add(v.id, title: v.title, to: list, video: video)
            nav.say(fetch ? library[v.id] != nil ? "동영상을 받기 시작했습니다" : "저장을 시작했습니다" : "보관함에 있던 곡을 넣었습니다")
        }
        if settings.wifiOnly && downloads.cellular && fetch {
            nav.after { [nav] in
                nav.asking = .init(title: "모바일 데이터로 저장할까요?", message: "지금 와이파이에 연결되어 있지 않습니다. 한 곡에 \(video ? "25MB 안팎을" : "3~5MB쯤") 씁니다.", button: "저장", done: go)
            }
        } else { nav.sheet = nil; go() }
    }
}

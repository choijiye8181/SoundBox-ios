import SoundBoxCore
import SwiftUI

struct RootView: View {
    @Environment(Nav.self) private var nav
    @Environment(AppSettings.self) private var settings
    @Environment(Player.self) private var player
    @Environment(Library.self) private var library
    @State private var edge: CGFloat = 0

    var body: some View {
        @Bindable var nav = nav
        GeometryReader { g in
            let wide = g.size.width > g.size.height
            let inset = g.safeAreaInsets
            ZStack(alignment: .topLeading) {
                // 옆 메뉴가 화면 끝에 비치지 않게 한 칸을 화면 전체 너비로 잡는다.
                Pager(wide: wide, width: g.size.width + inset.leading + inset.trailing, left: inset.leading + (wide ? 96 : 0), right: inset.trailing)
                    .accessibilityHidden(nav.playerOpen || (nav.open != nil && !wide))
                if let list = nav.open, !wide {
                    ListScreen(list: list.id).id(list)
                        .background(Color.page.ignoresSafeArea())
                        .overlay(alignment: .leading) { backEdge(g.size.width) }
                        .offset(x: edge)
                        .transition(.move(edge: .trailing))
                        .accessibilityHidden(nav.playerOpen)
                }
                Dock(wide: wide).accessibilityHidden(nav.playerOpen)
                if nav.playerOpen || nav.rise > 0 {
                    let whole = CGSize(width: g.size.width + inset.leading + inset.trailing, height: g.size.height + inset.top + inset.bottom)
                    // 원이 있는 자리로 작아지며 들어간다.
                    let to = wide ? UnitPoint(x: (inset.leading + 44) / whole.width, y: 0.14) : UnitPoint(x: 47 / whole.width, y: (whole.height - 60) / whole.height)
                    let p = min(1, nav.pull / 420), out = !nav.playerOpen
                    let scale = out ? 0.18 + 0.82 * min(1, nav.rise / (wide ? 300 : 480)) : 1 - 0.55 * p
                    let loose = out || p > 0
                    PlayerScreen(wide: wide)
                        .background {
                            RoundedRectangle(cornerRadius: loose ? 40 : 0).fill(Color.page)
                                .stroke(Color.line, lineWidth: loose ? 1.5 : 0)
                                .shadow(color: .black.opacity(loose ? 0.35 : 0), radius: 24, y: 8)
                                .ignoresSafeArea()
                        }
                        .scaleEffect(scale, anchor: to)
                        .allowsHitTesting(!out).accessibilityHidden(out)
                        .transition(.scale(scale: 0.08, anchor: to).combined(with: .opacity))
                        .zIndex(2)
                }
                if let t = nav.toast { ToastBar(toast: t, wide: wide).zIndex(3) }
            }
        }
        .ignoresSafeArea(.keyboard)
        .background(Color.page.ignoresSafeArea())
        .foregroundStyle(Color.ink).tint(Color.accent)
        .sheet(item: $nav.sheet) { SheetView(sheet: $0) }
        .nameAlert($nav.naming)
        .alert(nav.asking?.title ?? "", isPresented: Binding(get: { nav.asking != nil }, set: { if !$0 { nav.asking = nil } }), presenting: nav.asking) { a in
            Button("취소", role: .cancel) {}
            Button(a.button, role: a.bad ? .destructive : nil) { a.done() }
        } message: { Text($0.message) }
        .fileImporter(isPresented: $nav.importing, allowedContentTypes: [.audio], allowsMultipleSelection: true) { r in
            let list = nav.importTo
            guard let urls = try? r.get(), !urls.isEmpty else { return }
            Task {
                let n = await library.importFiles(urls, to: list)
                nav.say(n == urls.count ? "\(n)곡을 넣었습니다" : "\(n)곡을 넣었습니다. \(urls.count - n)곡은 재생할 수 없는 파일입니다")
            }
        }
        .onChange(of: player.problem) { _, p in if let p { nav.say(p); player.problem = nil } }
        .onChange(of: library.measured) { player.applyGain() }
        .onChange(of: library.adjust) { player.applyGain() }
        .onChange(of: settings.loudOn) { player.applyGain() }
        .onChange(of: settings.loudTarget) { player.applyGain() }
        .overlay(alignment: .topLeading) { FrameWatchView() }
    }

    /// 왼쪽 끝에서 밀어 보관함으로 돌아간다.
    private func backEdge(_ width: CGFloat) -> some View {
        Color.clear.frame(width: 18).contentShape(Rectangle())
            .highPriorityGesture(DragGesture(minimumDistance: 8, coordinateSpace: .global)
                .onChanged { edge = max(0, $0.translation.width) }
                .onEnded { d in
                    if d.predictedEndTranslation.width > 160 { nav.close() }
                    withAnimation(.easeOut(duration: 0.25)) { edge = 0 }
                })
            .accessibilityHidden(true)
    }
}

/// 네 메뉴를 한 줄로 이어 좌우로 쓸어 넘긴다.
private struct Pager: View {
    @Environment(Nav.self) private var nav
    @Environment(Browser.self) private var browser
    let wide: Bool
    let width: CGFloat
    let left: CGFloat
    let right: CGFloat
    @State private var at: Tab?

    var body: some View {
        ScrollView(.horizontal) {
            HStack(spacing: 0) {
                ForEach(Tab.allCases) { tab in
                    Group {
                        switch tab {
                        case .library: if wide { WideLibrary() } else { LibraryPage() }
                        case .browse: BrowsePage()
                        case .downloads: DownloadsPage()
                        case .settings: SettingsPage()
                        }
                    }
                    .padding(.leading, left).padding(.trailing, right)
                    .frame(width: width).frame(maxHeight: .infinity, alignment: .top).clipped()
                    .accessibilityHidden(tab != nav.tab)
                }
            }
            .scrollTargetLayout()
        }
        .scrollTargetBehavior(.paging)
        .scrollPosition(id: $at)
        .scrollIndicators(.hidden)
        .scrollDisabled(nav.open != nil && !wide)
        .ignoresSafeArea(.container, edges: [.bottom, .horizontal])
        .onAppear { at = nav.tab; if nav.tab == .browse { browser.start() } }
        .onChange(of: at) { _, t in if let t, t != nav.tab { nav.tab = t } }
        .onChange(of: nav.tab) { _, t in
            if at != t { withAnimation(.easeInOut(duration: 0.28)) { at = t } }
            // 넘어가는 움직임이 끊기지 않게 다 넘어간 뒤에 유튜브를 불러온다.
            if t == .browse, browser.web == nil { Task { try? await Task.sleep(for: .milliseconds(350)); browser.start() } }
        }
        // 화면을 돌리면 너비가 바뀌므로 보던 메뉴로 다시 맞춘다.
        .onChange(of: width) { let t = nav.tab; at = nil; Task { at = t } }
    }
}

private struct ToastBar: View {
    @Environment(Nav.self) private var nav
    let toast: Nav.Toast
    let wide: Bool
    var body: some View {
        HStack(spacing: 12) {
            Text(toast.text).font(.ui(15, .medium)).lineLimit(3)
            if let undo = toast.undo {
                Spacer(minLength: 0)
                Button("되돌리기") { undo(); nav.hideToast() }.font(.ui(15, .bold)).foregroundStyle(Color.deepFill).frame(minHeight: 44)
            }
        }
        .foregroundStyle(Color.light).padding(.horizontal, 18).padding(.vertical, toast.undo == nil ? 13 : 3)
        .background(Color.deep, in: RoundedRectangle(cornerRadius: 18)).shadow(color: .black.opacity(0.25), radius: 10, y: 4)
        .padding(.horizontal, 16).padding(.bottom, wide ? 16 : 84)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
        .transition(.opacity.combined(with: .move(edge: .bottom))).id(toast.id)
        .accessibilityAddTraits(.isStaticText)
        .onAppear { AccessibilityNotification.Announcement(toast.text).post() }
    }
}

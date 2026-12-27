import SoundBoxCore
import SwiftUI

/// 모든 화면에 같은 모양으로 나오는 재생 원과 메뉴. 원을 누르면 재생 바가 나타났다 사라진다.
struct Dock: View {
    @Environment(Nav.self) private var nav
    let wide: Bool

    var body: some View {
        if wide {
            ZStack(alignment: .bottomTrailing) {
                VStack(spacing: 10) {
                    PlayCircle(wide: true)
                    VStack(spacing: 0) { items }
                        .frame(width: 72).background(Color.surface, in: Capsule()).modifier(Lift())
                }
                .padding(.leading, 6).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
                VStack(alignment: .trailing, spacing: 10) { extras }.padding(.leading, 104).padding(.trailing, 8).padding(.bottom, 6)
            }
        } else {
            VStack(alignment: .trailing, spacing: 10) {
                extras
                HStack(spacing: 8) {
                    PlayCircle(wide: false)
                    HStack(spacing: 0) { items }
                        .frame(height: 70).background(Color.surface, in: Capsule()).modifier(Lift())
                }
            }
            .padding(.horizontal, 12).padding(.bottom, 24)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
            .ignoresSafeArea(.container, edges: .bottom)
        }
    }

    @ViewBuilder private var extras: some View {
        if nav.tab == .browse && nav.open == nil { SaveButton() }
        if nav.barOpen {
            PlayBar().frame(maxWidth: 560)
                .transition(.scale(scale: 0.3, anchor: .bottomLeading).combined(with: .opacity))
        }
    }

    @ViewBuilder private var items: some View {
        if let picked = nav.picked {
            PickedItem(title: "옮기기", symbol: "folder", wide: wide, off: picked.isEmpty || nav.open?.id == nil) {
                nav.sheet = .pick(picked, from: nav.open?.id, move: true)
            }
            PickedItem(title: "목록에 추가", symbol: "plus", wide: wide, off: picked.isEmpty) { nav.sheet = .pick(picked, from: nav.open?.id, move: false) }
            RemovePicked(picked: picked, wide: wide)
        } else {
            ForEach(Tab.allCases) { tab in
                let on = nav.tab == tab
                Button {
                    // 보관함을 한 번 더 누르면 목록에서 나온다.
                    if nav.open != nil { nav.close() }
                    nav.tab = tab
                } label: { DockLabel(title: tab.title, symbol: tab.symbol, wide: wide, on: on) }
                    .buttonStyle(Press()).accessibilityAddTraits(on ? .isSelected : [])
                    .accessibilityIdentifier("tab-\(tab.rawValue)")
            }
        }
    }
}

private struct Lift: ViewModifier {
    func body(content: Content) -> some View {
        content.overlay(Capsule().stroke(Color.line.opacity(0.7), lineWidth: 0.5)).shadow(color: .black.opacity(0.16), radius: 9, y: 4)
    }
}

private struct DockLabel: View {
    let title: String
    let symbol: String
    let wide: Bool
    var on = false
    var body: some View {
        VStack(spacing: 4) {
            Image(systemName: symbol).font(.ui(19, .medium)).frame(height: 22)
            Text(title).font(.ui(12, .bold)).lineLimit(1).minimumScaleFactor(0.8)
        }
        .foregroundStyle(on ? Color.accent : .ink)
        .frame(maxWidth: .infinity).frame(height: 60)
        .background(on ? Color.tinted : .clear, in: Capsule()).padding(wide ? 4 : 5).padding(.vertical, wide ? -1 : 0)
    }
}

private struct PickedItem: View {
    let title: String
    let symbol: String
    let wide: Bool
    let off: Bool
    let action: () -> Void
    var body: some View {
        Button(action: action) { DockLabel(title: title, symbol: symbol, wide: wide) }
            .buttonStyle(Press()).disabled(off).opacity(off ? 0.4 : 1)
    }
}

private struct RemovePicked: View {
    @Environment(Nav.self) private var nav
    @Environment(Library.self) private var library
    @Environment(Player.self) private var player
    let picked: Set<String>
    let wide: Bool
    var body: some View {
        let list = nav.open?.id
        PickedItem(title: list == nil ? "삭제" : "빼기", symbol: list == nil ? "trash" : "minus.circle", wide: wide, off: picked.isEmpty) {
            if let list {
                let undo = library.undoable([list]) { $0.remove(picked, from: list) }
                nav.picked = nil
                nav.say("\(picked.count)곡을 목록에서 뺐습니다", undo: undo)
            } else { nav.askDelete(picked, library, player) }
        }
        .foregroundStyle(Color.bad)
    }
}

extension Nav {
    func askDelete(_ ids: Set<String>, _ library: Library, _ player: Player) {
        let name = ids.count == 1 ? "‘\(library[ids.first]?.title ?? "")’" : "\(ids.count)곡"
        after { [self] in
            asking = Ask(title: "\(name) 삭제할까요?", message: "음악 파일까지 지우며 되돌릴 수 없습니다. 모든 플레이리스트에서도 빠집니다.", button: "삭제", bad: true) { [self] in
                player.remove(ids); library.delete(ids)
                picked = nil
                say("삭제했습니다")
            }
        }
    }
}

private struct PlayCircle: View {
    @Environment(Nav.self) private var nav
    @Environment(Player.self) private var player
    let wide: Bool
    @GestureState private var held = false

    /// 위로 쓸어 올리면 재생 화면이 손을 따라 커진다. 가로에서는 원이 위에 있어 아래나 옆으로 쓸어도 된다.
    private var lift: some Gesture {
        DragGesture(minimumDistance: 8, coordinateSpace: .global)
            .updating($held) { _, on, _ in on = true }
            .onChanged { d in if player.track != nil { nav.rise = far(d.translation) } }
            .onEnded { d in
                guard player.track != nil else { return }
                if far(d.translation) > 70 || far(d.predictedEndTranslation) > 260 { nav.show(player: true) } else { drop() }
            }
    }
    private func far(_ t: CGSize) -> CGFloat { max(0, wide ? max(abs(t.height), t.width) : -t.height) }
    private func drop() { withAnimation(.spring(duration: 0.3)) { nav.rise = 0 } }

    var body: some View {
        Button { nav.toggleBar() } label: {
            ZStack {
                if let t = player.track { Cover(id: t.id, size: 70, radius: 35).id(t.id) }
                Circle().fill(Color.black.opacity(player.track == nil ? 0 : 0.55)).background(player.track == nil ? Color.deep : .clear, in: Circle())
                Ring()
                if player.track == nil { Image(systemName: "music.note").font(.ui(22, .semibold)) }
                else {
                    VStack(spacing: 1) {
                        Image(systemName: player.playing ? "pause.fill" : "play.fill").font(.ui(13, .bold)).frame(height: 15)
                        Text(clock(player.time.rounded(.down))).font(.ui(16, .bold)).monospacedDigit().minimumScaleFactor(0.7).lineLimit(1)
                    }
                    .padding(.horizontal, 8)
                }
            }
            .foregroundStyle(Color.light).frame(width: 70, height: 70).clipShape(Circle())
            .shadow(color: .black.opacity(0.2), radius: 8, y: 4)
        }
        .buttonStyle(Press())
        .highPriorityGesture(lift)
        // 전화 등으로 손짓이 끊기면 제자리로 돌린다.
        .onChange(of: held) { _, on in if !on, nav.rise > 0, !nav.playerOpen { drop() } }
        .accessibilityAction(named: "재생 화면 열기") { if player.track != nil { nav.show(player: true) } }
        .accessibilityLabel((player.track.map { $0.title + (player.playing ? ", 재생 중" : ", 멈춤") } ?? "재생 중인 곡 없음") + (nav.barOpen ? ", 재생 바 접기" : ", 재생 바 펼치기"))
        .accessibilityIdentifier("circle")
    }
}

private struct Ring: View {
    @Environment(Player.self) private var player
    var body: some View {
        ZStack {
            Circle().inset(by: 2.5).stroke(Color.deepTrack, lineWidth: 5)
            Circle().inset(by: 2.5).trim(from: 0, to: player.duration > 0 ? player.time / player.duration : 0)
                .stroke(Color.deepFill, style: .init(lineWidth: 5)).rotationEffect(.degrees(-90))
        }
    }
}

private struct PlayBar: View {
    @Environment(Nav.self) private var nav
    @Environment(Player.self) private var player
    var body: some View {
        VStack(spacing: 0) {
            if let t = player.track {
                HStack(spacing: 10) {
                    Button { nav.show(player: true) } label: {
                        HStack(spacing: 10) {
                            Cover(id: t.id, size: 44, radius: 8)
                            VStack(alignment: .leading, spacing: 1) {
                                Marquee(text: t.title, font: .ui(15, .bold), gap: 32)
                                Text(t.artist.isEmpty ? player.queue.name : t.artist).font(.ui(13)).foregroundStyle(Color.deepText).lineLimit(1)
                            }
                            Spacer(minLength: 0)
                        }
                    }
                    .accessibilityLabel("재생 화면 열기, \(t.title)").accessibilityIdentifier("open-player")
                    IconButton(symbol: player.playing ? "pause.fill" : "play.fill", label: player.playing ? "일시정지" : "재생", size: 21) { player.toggle() }
                    IconButton(symbol: "forward.end.fill", label: "다음 곡", size: 18) { player.next() }
                }
                TimeSlide().padding(.horizontal, 2).padding(.vertical, -6)
            } else {
                Text("재생 중인 곡이 없습니다").font(.ui(15)).foregroundStyle(Color.deepText).frame(maxWidth: .infinity).frame(height: 56)
            }
        }
        .buttonStyle(Press())
        .padding(.horizontal, 10).padding(.top, 8).padding(.bottom, 4)
        .foregroundStyle(Color.light).background(Color.deep, in: RoundedRectangle(cornerRadius: 20))
        .shadow(color: .black.opacity(0.22), radius: 10, y: 4)
        .accessibilityElement(children: .contain).accessibilityIdentifier("play-bar")
    }
}

struct TimeSlide: View {
    @Environment(Player.self) private var player
    var dark = true
    var changing: ((Double?) -> Void)?
    var body: some View {
        Slide(value: player.time, range: 0...max(1, player.duration), dark: dark, label: "재생 위치", spoken: clock(player.time),
              changing: { changing?($0) }) { player.seek($0); changing?(nil) }
    }
}

/// 영상을 보고 있을 때만 나오는 저장 버튼
private struct SaveButton: View {
    @Environment(Browser.self) private var browser
    @Environment(Library.self) private var library
    @Environment(AppSettings.self) private var settings
    @Environment(Downloads.self) private var downloads
    @Environment(Nav.self) private var nav
    @Environment(AppModel.self) private var model

    var body: some View {
        if let id = browser.video {
            let list = library.data.playlist(settings.saveTo)
            let here = library[id].map { !settings.saveVideo || $0.hasVideo } ?? false && (list == nil || list!.tracks.contains(id))
            let busy = downloads.jobs.contains { $0.id == id && $0.active }
            HStack(spacing: 0) {
                Button { model.save(Video(id: id, title: browser.title), to: list?.id, video: settings.saveVideo) } label: {
                    HStack(spacing: 9) {
                        Image(systemName: here ? "checkmark" : "arrow.down.to.line").font(.ui(16, .semibold))
                        Text(busy ? "저장하는 중" : here ? "저장된 곡" : list.map { "‘\($0.name)’에 저장" } ?? "저장").font(.ui(16, .bold)).lineLimit(1)
                    }
                    .padding(.leading, 20).padding(.trailing, 14).frame(height: 54)
                }
                .disabled(here || busy)
                Rectangle().fill(Color.light.opacity(0.35)).frame(width: 1, height: 54)
                Button { nav.sheet = .saveVideo(Video(id: id, title: browser.title)) } label: {
                    Image(systemName: "chevron.down").font(.ui(14, .bold)).frame(width: 48, height: 54)
                }
                .accessibilityLabel("저장 방식과 목록 고르기")
            }
            .buttonStyle(Press()).foregroundStyle(Color.light).background(Color.action, in: Capsule())
            .shadow(color: .black.opacity(0.22), radius: 9, y: 4)
        }
    }
}

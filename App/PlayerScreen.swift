import SoundBoxCore
import SwiftUI

/// 큰 재생 화면. 위쪽이나 제목을 아래로 쓸어내리면 원으로 작아진다.
struct PlayerScreen: View {
    @Environment(Nav.self) private var nav
    @Environment(Player.self) private var player
    @Environment(Library.self) private var library
    @Environment(AppSettings.self) private var settings
    let wide: Bool

    var body: some View {
        GeometryReader { g in
            if wide { landscape(g.size) } else { portrait(g.size) }
        }
        .foregroundStyle(Color.light)
        .accessibilityElement(children: .contain).accessibilityIdentifier("player")
        .accessibilityAction(.escape) { nav.show(player: false) }
    }

    private var pull: some Gesture {
        DragGesture(minimumDistance: 6, coordinateSpace: .global)
            .onChanged { nav.pull = max(0, $0.translation.height) }
            .onEnded { d in
                if d.translation.height > 70 || d.predictedEndTranslation.height > 260 { nav.show(player: false) }
                else { withAnimation(.spring(duration: 0.3)) { nav.pull = 0 } }
            }
    }

    private var grip: some View { Capsule().fill(Color.deepTrack).frame(width: 40, height: 5) }

    private func portrait(_ size: CGSize) -> some View {
        // 작은 아이폰에서도 아래 버튼까지 한 화면에 들어오게 커버를 줄인다.
        let cover = max(160, min(size.width - 48, size.height - 440))
        return VStack(spacing: 0) {
            VStack(spacing: 4) {
                grip.padding(.top, 4)
                HStack {
                    IconButton(symbol: "chevron.down", label: "작게 보기") { nav.show(player: false) }
                    Spacer()
                    Text(player.queue.name).font(.ui(14)).foregroundStyle(Color.deepText).lineLimit(1)
                    Spacer()
                    IconButton(symbol: "ellipsis", label: "곡 메뉴") { if let t = player.track { nav.sheet = .track(t.id, list: nil) } }
                }
            }
            .contentShape(Rectangle()).gesture(pull).padding(.horizontal, -10)
            Spacer(minLength: 6).frame(maxHeight: 20)
            CoverLyrics(size: cover)
            tools.padding(.top, 16)
            Spacer(minLength: 0)
            title.frame(maxWidth: .infinity, alignment: .leading).contentShape(Rectangle()).gesture(pull)
            times.padding(.top, 8)
            buttons.padding(.top, 6)
            Spacer(minLength: 0)
            HStack(spacing: 10) {
                Pill(title: "재생 순서", symbol: "text.line.last.and.arrowtriangle.forward", kind: .deep) { nav.sheet = .queue }
                SleepPill()
            }
            .padding(.bottom, 8)
        }
        .padding(.horizontal, 24)
    }

    private func landscape(_ size: CGSize) -> some View {
        let cover = min(size.height - 24, size.width * 0.42)
        return HStack(spacing: 36) {
            CoverLyrics(size: cover)
            VStack(spacing: 0) {
                VStack(spacing: 0) {
                    grip.padding(.bottom, 4)
                    HStack(alignment: .top) {
                        title
                        Spacer(minLength: 8)
                        IconButton(symbol: "chevron.down", label: "작게 보기") { nav.show(player: false) }
                    }
                }
                .contentShape(Rectangle()).gesture(pull)
                Spacer(minLength: 0)
                times
                buttons
                Spacer(minLength: 0)
                HStack(spacing: 8) { tools }
            }
            .padding(.vertical, 8)
        }
        .padding(.horizontal, 20).frame(width: size.width, height: size.height)
    }

    private var title: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(player.track?.title ?? "재생 중인 곡 없음").font(.ui(24, .heavy)).lineLimit(2).minimumScaleFactor(0.8)
            Text(player.track?.artist ?? "").font(.ui(16)).foregroundStyle(Color.deepText).lineLimit(1)
        }
    }

    private var times: some View { TimeLine() }

    private var buttons: some View {
        HStack {
            IconButton(symbol: "shuffle", label: player.queue.shuffled ? "셔플 켜짐" : "셔플 꺼짐") { player.toggleShuffle() }
                .foregroundStyle(player.queue.shuffled ? Color.deepFill : .light).overlay(alignment: .bottom) { dot(player.queue.shuffled) }
            Spacer()
            IconButton(symbol: "backward.end.fill", label: "이전 곡", size: 24) { player.previous() }
            Spacer()
            Button { player.toggle() } label: {
                Image(systemName: player.playing ? "pause.fill" : "play.fill").font(.ui(28)).frame(width: 72, height: 72)
                    .foregroundStyle(Color(red: 0.17, green: 0.24, blue: 0.29)).background(Color.light, in: Circle())
            }
            .buttonStyle(Press()).accessibilityLabel(player.playing ? "일시정지" : "재생").accessibilityIdentifier("play")
            Spacer()
            IconButton(symbol: "forward.end.fill", label: "다음 곡", size: 24) { player.next() }
            Spacer()
            let mode = player.queue.mode
            IconButton(symbol: mode == .one ? "repeat.1" : "repeat", label: mode == .off ? "반복 꺼짐" : mode == .all ? "전체 반복" : "한 곡 반복") { player.cycleRepeat() }
                .foregroundStyle(mode == .off ? Color.light : .deepFill).overlay(alignment: .bottom) { dot(mode != .off) }
        }
        .padding(.horizontal, -6)
    }

    private func dot(_ on: Bool) -> some View { Circle().fill(Color.deepFill).frame(width: 5, height: 5).opacity(on ? 1 : 0) }

    private func editLyrics() { if let t = player.track { nav.sheet = .lyrics(t.id) } }

    private var tools: some View {
        HStack(spacing: 8) {
            Pill(title: settings.lyricsOn ? "가사 켜짐" : "가사 꺼짐", kind: .deep, wide: false) { settings.lyricsOn.toggle() }
            if wide { IconButton(symbol: "pencil", label: "가사 수정", size: 17, action: editLyrics).background(Color.deepButton, in: Circle()) }
            else { Pill(title: "가사 수정", symbol: "pencil", kind: .deep, wide: false, action: editLyrics) }
            Spacer(minLength: 0)
            if wide {
                IconButton(symbol: "text.line.last.and.arrowtriangle.forward", label: "재생 순서", size: 17) { nav.sheet = .queue }.background(Color.deepButton, in: Circle())
                IconButton(symbol: "moon", label: "취침 타이머", size: 17) { nav.sheet = .sleep }.background(Color.deepButton, in: Circle())
            }
            IconButton(symbol: "slider.horizontal.3", label: "소리 맞추기", size: 17) { nav.sheet = .sound }.background(Color.deepButton, in: Circle())
        }
    }
}

private struct TimeLine: View {
    @Environment(Player.self) private var player
    @State private var drag: Double?
    var body: some View {
        VStack(spacing: -4) {
            TimeSlide { drag = $0 }
            HStack { Text(clock(drag ?? player.time)); Spacer(); Text(clock(player.duration)) }
                .font(.ui(13)).monospacedDigit().foregroundStyle(Color.deepText).accessibilityHidden(true)
        }
    }
}

private struct SleepPill: View {
    @Environment(Nav.self) private var nav
    @Environment(Player.self) private var player
    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { c in
            Pill(title: text(c.date), symbol: player.sleep == nil ? "moon" : "moon.fill", kind: .deep) { nav.sheet = .sleep }.monospacedDigit()
        }
        .frame(height: 44)
    }
    private func text(_ now: Date) -> String {
        switch player.sleep {
        case nil: "취침 타이머"
        case .trackEnd: "이 곡까지만"
        case .at(let end): "\(clock(max(0, end.timeIntervalSince(now)))) 남음"
        }
    }
}

/// 커버와 그 위에 겹치는 가사
private struct CoverLyrics: View {
    @Environment(Player.self) private var player
    @Environment(Library.self) private var library
    @Environment(AppSettings.self) private var settings
    @Environment(Downloads.self) private var downloads
    @Environment(Nav.self) private var nav
    let size: CGFloat
    @State private var fetching = false

    var body: some View {
        let t = player.track
        ZStack {
            Cover(id: t?.id, size: size, radius: 16).id(t?.id)
            if settings.lyricsOn, let t {
                Color.black.opacity(0.58)
                if let l = library.lyrics[t.id], !l.lines.isEmpty {
                    LyricsView(lyrics: l, scale: settings.lyricsScale).id(t.id)
                        .mask(LinearGradient(stops: [.init(color: .clear, location: 0), .init(color: .black, location: 0.14), .init(color: .black, location: 0.9), .init(color: .clear, location: 1)], startPoint: .top, endPoint: .bottom))
                    if !l.confirmed {
                        Text(l.label + " · 확인 전").font(.ui(13)).padding(.horizontal, 10).frame(height: 26)
                            .background(Color.deep, in: Capsule()).padding(12).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                    }
                } else { none(t) }
            }
        }
        .frame(width: size, height: size).clipShape(RoundedRectangle(cornerRadius: 16))
        .contentShape(Rectangle())
        .onTapGesture { settings.lyricsOn.toggle() }
    }

    private func none(_ t: Track) -> some View {
        VStack(spacing: 10) {
            Text(fetching ? "자막을 받는 중입니다" : "가사가 없습니다").font(.ui(18, .bold)).padding(.bottom, 4)
            if fetching { ProgressView().tint(.white) }
            else {
                if !t.isLocal {
                    choice("유튜브 자막 받기") {
                        fetching = true
                        Task {
                            let ok = await downloads.captions(t.id)
                            fetching = false
                            if !ok { nav.say("이 영상에서 쓸 수 있는 자막을 찾지 못했습니다") }
                        }
                    }
                }
                choice("가사 찾기") { nav.sheet = .lyricsFind(t.id) }
                choice("직접 입력") { nav.sheet = .lyricsEdit(t.id) }
            }
        }
    }

    private func choice(_ s: String, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(s).font(.ui(15, .bold)).foregroundStyle(Color(red: 0.17, green: 0.24, blue: 0.29)).frame(width: 220, height: 44).background(Color.light, in: Capsule())
        }
        .buttonStyle(Press())
    }
}

/// 지금 부르는 줄이 크고 굵게 가운데로 온다. 손으로 넘기면 손을 뗀 뒤 1초 후 돌아온다.
private struct LyricsView: View {
    @Environment(Player.self) private var player
    let lyrics: Lyrics
    let scale: Double
    @State private var held = false
    @State private var back: Task<Void, Never>?

    var body: some View {
        let now = lyrics.index(at: Int(player.time * 1000) + 150)
        GeometryReader { g in
            ScrollViewReader { reader in
                ScrollView {
                    VStack(spacing: 0) {
                        ForEach(Array(lyrics.lines.enumerated()), id: \.offset) { i, line in
                            Text(line.text.isEmpty ? " " : line.text)
                                .font(.ui((i == now ? 24 : 16) * scale, i == now ? .bold : .regular))
                                .foregroundStyle(.white.opacity(i == now || !lyrics.timed ? 1 : 0.78))
                                .multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
                                .frame(maxWidth: .infinity).padding(.vertical, 7).id(i)
                        }
                    }
                    .padding(.horizontal, 16)
                    // 첫 줄과 마지막 줄도 가운데까지 올 수 있게 여백을 둔다.
                    .padding(.vertical, lyrics.timed ? g.size.height / 2 - 20 : 50)
                }
                .scrollIndicators(.hidden)
                .onScrollPhaseChange { old, phase in
                    if phase == .interacting { held = true; back?.cancel() }
                    else if phase == .idle, held {
                        back?.cancel()
                        back = Task {
                            try? await Task.sleep(for: .seconds(1))
                            guard !Task.isCancelled else { return }
                            held = false
                            withAnimation(.easeOut(duration: 0.35)) { reader.scrollTo(now ?? 0, anchor: .center) }
                        }
                    }
                }
                .onChange(of: now) { _, i in
                    guard !held, let i else { return }
                    withAnimation(.easeOut(duration: 0.35)) { reader.scrollTo(i, anchor: .center) }
                }
                .onAppear { if let now { reader.scrollTo(now, anchor: .center) } }
            }
        }
    }
}

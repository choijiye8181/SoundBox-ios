import SoundBoxCore
import SwiftUI

/// 큰 재생 화면. 위쪽이나 제목을 아래로 쓸어내리면 원으로 작아진다.
struct PlayerScreen: View {
    @Environment(Nav.self) private var nav
    @Environment(Player.self) private var player
    @Environment(AppSettings.self) private var settings
    let wide: Bool

    var body: some View {
        GeometryReader { g in
            if wide { landscape(g.size, side: max(0, 20 - g.safeAreaInsets.leading)) } else { portrait(g.size) }
        }
        .foregroundStyle(Color.ink)
        .accessibilityElement(children: .contain).accessibilityIdentifier("player")
        .accessibilityAction(.escape) { nav.shrink(player) }
    }

    /// 쓸어내리면 작아진다. 제목에서는 쓸어 올려 지금 플레이리스트를 꺼낸다.
    private func pull(up: Bool) -> some Gesture {
        DragGesture(minimumDistance: 6, coordinateSpace: .global)
            .onChanged { d in
                // 뒤에 비치는 화면도 재생 중인 플레이리스트여야 한다.
                if nav.pull == 0, d.translation.height > 0 { nav.reveal(player) }
                nav.pull = max(0, d.translation.height)
            }
            .onEnded { d in
                if d.translation.height > 70 || d.predictedEndTranslation.height > 260 { nav.shrink(player); return }
                withAnimation(.spring(duration: 0.3)) { nav.pull = 0 }
                if up, d.translation.height < -40 || d.predictedEndTranslation.height < -160 { showList() }
            }
    }
    private func showList() { if player.track != nil { nav.sheet = .nowList } }

    private func portrait(_ size: CGSize) -> some View {
        // 아래 버튼까지 한 화면에 들어오도록 남는 높이만 커버에 쓴다.
        let cover = CGSize(width: size.width - 40, height: max(160, min((size.width - 40) * 1.45, size.height - 268)))
        return VStack(spacing: 0) {
            top(size.width - 20).padding(.horizontal, -10).padding(.bottom, 4)
            CoverLyrics(size: cover, wide: false)
            Spacer(minLength: 0)
            title
            Spacer(minLength: 0)
            TimeLine()
            Spacer(minLength: 0)
            buttons.padding(.bottom, 8)
        }
        .padding(.horizontal, 20)
    }

    private func landscape(_ size: CGSize, side: CGFloat) -> some View {
        let room = size.width - side * 2 - 28
        return HStack(spacing: 28) {
            CoverLyrics(size: CGSize(width: room * 0.565, height: size.height - 16), wide: true)
            VStack(spacing: 0) {
                Color.clear.contentShape(Rectangle()).gesture(pull(up: false))
                top(room * 0.435 + 20).padding(.horizontal, -10)
                title.padding(.top, 12)
                TimeLine().padding(.vertical, 6)
                buttons
                Color.clear
            }
        }
        .padding(.horizontal, side).frame(width: size.width, height: size.height)
    }

    /// 아이콘 여섯 개와 남은 시간이 한 줄에 들어오도록 좁은 화면에서는 간격을 줄인다.
    private func top(_ width: CGFloat) -> some View {
        let each = min(46, (width - 76) / 6)
        return HStack(spacing: 0) {
            ThinIcon(symbol: "chevron.down", label: "작게 보기", width: each) { nav.shrink(player) }
            Spacer(minLength: 0)
            SleepButton(width: each)
            ThinIcon(symbol: "quote.bubble", label: settings.lyricsOn ? "가사 켜짐" : "가사 꺼짐", width: each) { settings.flipLyrics() }
                .foregroundStyle(settings.lyricsOn ? Color.ink : .off).accessibilityIdentifier("lyrics")
            ThinIcon(symbol: "music.note.list", label: "재생 순서", width: each) { nav.sheet = .queue }
            ThinIcon(symbol: "slider.horizontal.3", label: "소리 맞추기", width: each) { nav.sheet = .sound }
            ThinIcon(symbol: "square.and.pencil", label: "편집", width: each) { if let t = player.track { nav.sheet = .song(t.id) } }
        }
        // 버튼 위에서 시작해도 쓸어내리는 것이 먼저다.
        .contentShape(Rectangle()).highPriorityGesture(pull(up: false))
    }

    private var title: some View {
        VStack(alignment: .leading, spacing: 2) {
            Marquee(text: player.track?.title ?? "재생 중인 곡 없음", font: .ui(24, .semibold)).accessibilityAddTraits(.isHeader)
            Text(player.track?.artist ?? "").font(.ui(16)).foregroundStyle(Color.sub).lineLimit(1)
        }
        .frame(maxWidth: .infinity, alignment: .leading).contentShape(Rectangle()).gesture(pull(up: true))
        .accessibilityElement(children: .contain).accessibilityIdentifier("player-title")
        .accessibilityAction(named: "지금 플레이리스트 보기") { showList() }
    }

    private var buttons: some View {
        HStack {
            ThinIcon(symbol: "shuffle", label: player.queue.shuffled ? "셔플 켜짐" : "셔플 꺼짐", size: 20) { player.toggleShuffle() }
                .foregroundStyle(player.queue.shuffled ? Color.ink : .off)
            Spacer()
            ThinIcon(symbol: "backward.end", label: "이전 곡", size: 25) { player.previous() }
            Spacer()
            ThinIcon(symbol: player.playing ? "pause" : "play", label: player.playing ? "일시정지" : "재생", size: 29) { player.toggle() }
                .accessibilityIdentifier("play")
            Spacer()
            ThinIcon(symbol: "forward.end", label: "다음 곡", size: 25) { player.next() }
            Spacer()
            let mode = player.queue.mode
            ThinIcon(symbol: mode == .one ? "repeat.1" : "repeat", label: mode == .off ? "반복 꺼짐" : mode == .all ? "전체 반복" : "한 곡 반복", size: 20) { player.cycleRepeat() }
                .foregroundStyle(mode == .off ? Color.off : .ink)
        }
    }
}

/// 테두리로만 그린 버튼
private struct ThinIcon: View {
    let symbol: String
    let label: String
    var size: CGFloat = 20
    var width: CGFloat = 46
    let action: () -> Void
    var body: some View {
        Button(action: action) { Image(systemName: symbol).font(.ui(size)).frame(width: width, height: 48) }
            .buttonStyle(Press()).accessibilityLabel(label)
    }
}

private struct TimeLine: View {
    @Environment(Player.self) private var player
    @State private var drag: Double?
    var body: some View {
        VStack(spacing: -4) {
            TimeSlide(dark: false) { drag = $0 }
            HStack { Text(clock(drag ?? player.time)); Spacer(); Text(clock(player.duration)) }
                .font(.ui(14)).monospacedDigit().accessibilityHidden(true)
        }
        .padding(.horizontal, 6)
    }
}

/// 달 아이콘. 타이머가 도는 동안에만 남은 시간이 옆에 나온다.
private struct SleepButton: View {
    @Environment(Nav.self) private var nav
    @Environment(Player.self) private var player
    let width: CGFloat
    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { c in
            let left = text(c.date)
            Button { nav.sheet = .sleep } label: {
                HStack(spacing: 0) {
                    if let left { Text(left).font(.ui(14)).monospacedDigit().lineLimit(1).fixedSize() }
                    Image(systemName: "moon").font(.ui(20)).frame(width: width, height: 48)
                }
            }
            .buttonStyle(Press()).accessibilityLabel("취침 타이머" + (left.map { ", " + $0 } ?? ""))
        }
        .frame(height: 48)
    }
    private func text(_ now: Date) -> String? {
        switch player.sleep {
        case nil: return nil
        case .trackEnd: return "이 곡까지만"
        case .at(let end):
            let s = max(0, end.timeIntervalSince(now))
            return s > 60 ? "\(Int((s / 60).rounded(.up)))분 남음" : "\(Int(s))초 남음"
        }
    }
}

/// 커버 자리. 음악 파일로 저장한 곡은 앨범 커버, 동영상으로 저장한 곡은 영상이 나온다. 누르면 가사가 켜지고 꺼진다.
private struct CoverLyrics: View {
    @Environment(Player.self) private var player
    @Environment(Library.self) private var library
    @Environment(AppSettings.self) private var settings
    @Environment(Downloads.self) private var downloads
    @Environment(Nav.self) private var nav
    let size: CGSize
    let wide: Bool
    @State private var fetching = false

    var body: some View {
        let t = player.track
        let film = t.map { $0.hasVideo && FileManager.default.fileExists(atPath: Files.video($0.id).path) } ?? false
        let words = t.flatMap { library.lyrics[$0.id] }.flatMap { $0.lines.isEmpty ? nil : $0 }
        // 가로에서 가사가 없는 동영상은 영상만 가운데에 둔다.
        let on = settings.lyricsOn && t != nil && !(film && wide && words == nil)
        ZStack(alignment: .top) {
            Cover(id: t?.id, size: max(size.width, size.height), radius: 0).id(t?.id)
                .blur(radius: film ? 24 : 0, opaque: true)
                .frame(width: size.width, height: size.height).clipped()
            if film || on { Color.veil.opacity(film ? 0.55 : 0.7) }
            let low = size.width * 9 / 16, gap: CGFloat = wide ? 0 : 36
            if film, let t {
                TrackVideo(id: t.id).id(t.id)
                    .frame(width: size.width, height: on ? low : size.height).offset(y: on ? gap : 0)
            }
            if on, let t {
                Group {
                    if let words { LyricsView(lyrics: words, scale: settings.lyricsScale * (film && wide ? 0.82 : 1), reach: film && wide ? 1 : 2).id(t.id) }
                    else { none(t).frame(maxWidth: .infinity, maxHeight: .infinity) }
                }
                .padding(.top, film ? gap + low : 0)
            }
        }
        .foregroundStyle(Color.light)
        .frame(width: size.width, height: size.height).clipShape(RoundedRectangle(cornerRadius: 10))
        .contentShape(Rectangle())
        .onTapGesture { settings.flipLyrics() }
        .accessibilityElement(children: .contain).accessibilityIdentifier("cover")
        .accessibilityLabel(film ? "동영상" : "앨범 커버").accessibilityValue(on ? "가사 켜짐" : "가사 꺼짐")
        .accessibilityAction(named: on ? "가사 끄기" : "가사 켜기") { settings.flipLyrics() }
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

/// 지금 부르는 줄이 크게 가운데로 오고 위아래로 몇 줄만 보인다. 손으로 넘기면 모두 보이고, 손을 뗀 뒤 1초 후 돌아온다.
private struct LyricsView: View {
    @Environment(Player.self) private var player
    @Environment(AppSettings.self) private var settings
    let lyrics: Lyrics
    let scale: Double
    let reach: Int
    @State private var held = false
    @State private var back: Task<Void, Never>?
    private struct Shape: Equatable { let size: CGSize; let show: LyricsShow; let lyrics: Lyrics }

    var body: some View {
        let now = lyrics.index(at: Int(player.time * 1000) + 150)
        GeometryReader { g in
            ScrollViewReader { reader in
                ScrollView {
                    VStack(spacing: 0) {
                        ForEach(Array(lyrics.lines.enumerated()), id: \.offset) { i, line in
                            let show = settings.lyricsShow, main = show == .korean ? line.ko ?? line.text : line.text
                            VStack(spacing: 3 * scale) {
                                Text(main.isEmpty ? " " : main).font(.ui((i == now ? 26 : 17) * scale, i == now ? .semibold : .regular))
                                if show == .both, let ko = line.ko { Text(ko).font(.ui((i == now ? 18 : 14) * scale, i == now ? .medium : .regular)).opacity(0.85) }
                            }
                                .opacity(i == now || !lyrics.timed ? 1 : held || abs(i - (now ?? 0)) <= reach ? 0.8 : 0)
                                .multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
                                .frame(maxWidth: .infinity).padding(.vertical, 8 * scale).id(i)
                        }
                    }
                    .padding(.horizontal, 16)
                    // 첫 줄과 마지막 줄도 가운데까지 올 수 있게 여백을 둔다.
                    .padding(.vertical, lyrics.timed ? g.size.height / 2 - 20 : 50)
                }
                .scrollIndicators(.hidden)
                .onScrollPhaseChange { old, phase in
                    if phase == .interacting { withAnimation(.easeOut(duration: 0.2)) { held = true }; back?.cancel() }
                    else if phase == .idle, held {
                        back?.cancel()
                        back = Task {
                            try? await Task.sleep(for: .seconds(1))
                            guard !Task.isCancelled else { return }
                            withAnimation(.easeOut(duration: 0.35)) { held = false; if lyrics.timed { reader.scrollTo(now ?? 0, anchor: .center) } }
                        }
                    }
                }
                .onChange(of: now) { _, i in
                    guard !held, let i else { return }
                    withAnimation(.easeOut(duration: 0.35)) { reader.scrollTo(i, anchor: .center) }
                }
                .onAppear { if let now { reader.scrollTo(now, anchor: .center) } }
                // 화면을 돌리거나 번역을 켜고 끄면 줄 높이가 바뀌므로 자리가 정해진 뒤 다시 가운데로 맞춘다.
                .task(id: Shape(size: g.size, show: settings.lyricsShow, lyrics: lyrics)) {
                    for wait in [50, 400] {
                        try? await Task.sleep(for: .milliseconds(wait))
                        guard !Task.isCancelled, !held, let i = lyrics.index(at: Int(player.time * 1000) + 150) else { return }
                        reader.scrollTo(i, anchor: .center)
                    }
                }
            }
        }
        .mask(LinearGradient(stops: [.init(color: .clear, location: 0), .init(color: .black, location: 0.1), .init(color: .black, location: 0.92), .init(color: .clear, location: 1)], startPoint: .top, endPoint: .bottom))
    }
}

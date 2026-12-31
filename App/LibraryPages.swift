import SoundBoxCore
import SwiftUI

struct LibraryPage: View {
    @Environment(Library.self) private var library
    @Environment(Player.self) private var player
    @Environment(Nav.self) private var nav
    @State private var moving: String?
    @State private var place = ScrollPosition()

    var body: some View {
        GeometryReader { g in
            let size = (g.size.width - 54) / 2
            let all = library.data.recent
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    HStack(spacing: 0) {
                        Text("보관함").font(.ui(32, .heavy)).accessibilityAddTraits(.isHeader).accessibilityIdentifier("page-library")
                        Spacer()
                        IconButton(symbol: "plus", label: "추가") { nav.sheet = .add }
                        IconButton(symbol: "slider.horizontal.3", label: "소리 맞추기") { nav.sheet = .sound }.padding(.trailing, -10)
                    }
                    .padding(.top, 6).padding(.bottom, 12)
                    LazyVGrid(columns: [GridItem(.fixed(size), spacing: 14), GridItem(.fixed(size))], alignment: .leading, spacing: 12) {
                        tile(nil, all, size, mosaic: true) { nav.enter(nil) }
                        ForEach(library.playlists) { p in
                            tile(p.id, library.tracks(p.id), size) { nav.enter(p.id) }
                                .opacity(moving == p.id ? 0.35 : 1)
                                .onDrag { moving = p.id; return NSItemProvider(object: p.id as NSString) }
                                .onDrop(of: [.text], delegate: TileDrop(target: p.id, moving: $moving, library: library))
                                .accessibilityAction(named: "앞으로 옮기기") { shift(p.id, -1) }
                                .accessibilityAction(named: "뒤로 옮기기") { shift(p.id, 1) }
                        }
                    }
                    if all.isEmpty {
                        VStack(alignment: .leading, spacing: 12) {
                            Text("아직 저장한 곡이 없습니다").font(.ui(18, .bold))
                            Text("탐색에서 유튜브 영상을 열고 저장을 누르거나, 영상 목록에서 길게 누르면 여기에 들어옵니다.").font(.ui(15)).foregroundStyle(Color.sub)
                            Pill(title: "탐색으로 가기", symbol: "magnifyingglass", kind: .main) { nav.tab = .browse }
                        }
                        .padding(.top, 24)
                    } else {
                        Text("최근 저장한 곡").font(.ui(20, .bold)).padding(.top, 22).padding(.bottom, 4).accessibilityAddTraits(.isHeader)
                        ForEach(all.prefix(10)) { t in
                            let state = player.state(t.id, in: nil)
                            TrackRow(track: t, now: player.queue.current == t.id, state: state) {
                                IconButton(symbol: "ellipsis", label: "\(t.title) 더보기", size: 17) { nav.sheet = .track(t.id, list: nil) }.foregroundStyle(Color.sub).padding(.trailing, -10)
                            }
                            .frame(height: 64).background { if state != nil { NowFrame().padding(.horizontal, -10) } }
                            .onTapGesture { player.play(library.tracks(nil).map(\.id), at: t.id, from: ListRef(id: nil)) }
                            .accessibilityAddTraits(.isButton)
                        }
                    }
                    Pill(title: "새 플레이리스트", symbol: "plus") { nav.newList(library) }.padding(.top, 16)
                }
                .padding(.horizontal, 20).padding(.bottom, 120)
            }
            .scrollPosition($place)
            .onChange(of: nav.topTaps) { withAnimation(.easeOut(duration: 0.3)) { place.scrollTo(edge: .top) } }
            .closesBar(nav)
            .onDrop(of: [.text], isTargeted: nil) { _ in moving = nil; return true }
        }
    }

    private func shift(_ id: String, _ by: Int) {
        library.change { d in
            guard let i = d.playlists.firstIndex(where: { $0.id == id }), d.playlists.indices.contains(i + by) else { return }
            d.playlists.swapAt(i, i + by)
        }
    }

    private func tile(_ id: String?, _ tracks: [Track], _ size: CGFloat, mosaic: Bool = false, action: @escaping () -> Void) -> some View {
        let on = player.track != nil && player.source.id == id
        return Button(action: action) {
            VStack(alignment: .leading, spacing: 0) {
                ListCover(tracks: Array(tracks.prefix(4)), mosaic: mosaic, size: size)
                    .overlay(alignment: .bottomLeading) { if on { NowBadge(playing: player.playing).padding(9) } }
                    .overlay { if on { RoundedRectangle(cornerRadius: 14).strokeBorder(Color.accent, lineWidth: 3).accessibilityHidden(true) } }
                Text(library.name(id)).font(.ui(16, .bold)).foregroundStyle(on ? Color.accent : .ink).lineLimit(1).padding(.top, 8)
                Text("\(tracks.count)곡").font(.ui(14)).foregroundStyle(Color.sub)
            }
            .frame(width: size, alignment: .leading)
        }
        .buttonStyle(Press()).accessibilityValue(on ? player.playing ? "재생 중" : "멈춤" : "")
    }
}

/// 플레이리스트를 길게 눌러 끌면 지나가는 자리로 바로 옮긴다.
private struct TileDrop: DropDelegate {
    let target: String
    @Binding var moving: String?
    let library: Library
    func dropEntered(info: DropInfo) {
        guard let m = moving, m != target else { return }
        withAnimation(.easeOut(duration: 0.2)) {
            library.change { d in
                guard let a = d.playlists.firstIndex(where: { $0.id == m }), let b = d.playlists.firstIndex(where: { $0.id == target }) else { return }
                d.playlists.insert(d.playlists.remove(at: a), at: b)
            }
        }
    }
    func dropUpdated(info: DropInfo) -> DropProposal? { DropProposal(operation: .move) }
    func performDrop(info: DropInfo) -> Bool { moving = nil; return true }
}

extension Nav {
    func enter(_ list: String?) { withAnimation(.easeOut(duration: 0.28)) { open = ListRef(id: list) } }

    func newList(_ library: Library, then: ((String) -> Void)? = nil) {
        after { [self] in
            naming = Naming(title: "새 플레이리스트", text: "") { name in
                let id = library.create(name)
                then?(id)
            }
        }
    }
}

/// 가로 화면: 왼쪽에 목록, 오른쪽에 곡
struct WideLibrary: View {
    @Environment(Library.self) private var library
    @Environment(Player.self) private var player
    @State private var place = ScrollPosition()
    @Environment(Nav.self) private var nav
    var body: some View {
        let now = nav.open?.id
        HStack(spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: 4) {
                    HStack {
                        Text("보관함").font(.ui(24, .heavy)).accessibilityAddTraits(.isHeader).accessibilityIdentifier("page-library")
                        Spacer()
                        IconButton(symbol: "plus", label: "추가", size: 18) { nav.sheet = .add }
                    }
                    .padding(.leading, 8)
                    row(nil, "전체 곡", now == nil)
                    ForEach(library.playlists) { row($0.id, $0.name, now == $0.id) }
                }
                .padding(.top, 8).padding(.trailing, 10).padding(.bottom, 20)
            }
            .scrollPosition($place)
            .onChange(of: nav.topTaps) { withAnimation(.easeOut(duration: 0.3)) { place.scrollTo(edge: .top) } }
            .frame(width: 222).closesBar(nav)
            Rectangle().fill(Color.line).frame(width: 1).ignoresSafeArea()
            ListScreen(list: now, wide: true).id(now)
        }
    }

    private func row(_ id: String?, _ name: String, _ on: Bool) -> some View {
        let tracks = library.tracks(id)
        return Button { nav.picked = nil; nav.searching = false; nav.open = id.map { ListRef(id: $0) } } label: {
            HStack(spacing: 10) {
                Cover(id: tracks.first?.id, size: 44)
                VStack(alignment: .leading, spacing: 0) {
                    Text(name).font(.ui(15, .bold)).lineLimit(1)
                    Text("\(tracks.count)곡").font(.ui(13)).foregroundStyle(Color.sub)
                }
                Spacer(minLength: 0)
                if player.track != nil && player.source.id == id {
                    Image(systemName: player.playing ? "speaker.wave.2.fill" : "pause.fill").font(.ui(13, .bold)).foregroundStyle(Color.accent).accessibilityLabel(player.playing ? "재생 중" : "멈춤")
                }
            }
            .padding(7).background(on ? Color.tinted : .clear, in: RoundedRectangle(cornerRadius: 12))
        }
        .buttonStyle(Press()).accessibilityAddTraits(on ? .isSelected : [])
    }
}

/// 플레이리스트 또는 전체 곡
struct ListScreen: View {
    @Environment(Library.self) private var library
    @Environment(Player.self) private var player
    @Environment(Nav.self) private var nav
    let list: String?
    var wide = false
    @State private var query = ""
    /// 큰 제목이 위로 넘어가 보이지 않는다.
    @State private var past = false
    @FocusState private var typing: Bool

    private var searching: Bool { nav.searching }
    private var all: [Track] { library.tracks(list) }
    private var shown: [Track] { searching ? TrackList.search(all, query) : all }
    /// 손으로 짠 순서를 보고 있을 때만 끌어서 옮길 수 있다.
    private var movable: Bool { list != nil && !searching && nav.picked == nil && library.data.sort(of: list) == .list }

    var body: some View {
        let tracks = shown
        VStack(spacing: 0) {
            top(tracks)
            ScrollViewReader { reader in
                List {
                    if !searching && nav.picked == nil {
                        VStack(spacing: 0) { if !wide { header }; tools }
                            .listRowInsets(EdgeInsets()).listRowSeparator(.hidden).listRowBackground(Color.page)
                    }
                    ForEach(tracks) { t in row(t, tracks) }
                        .onMove(perform: movable ? move : nil)
                    if tracks.isEmpty {
                        Text(searching && !query.isEmpty ? "찾는 곡이 이 목록에 없습니다." : "아직 곡이 없습니다.")
                            .font(.ui(15)).foregroundStyle(Color.sub).padding(.vertical, 20)
                            .listRowSeparator(.hidden).listRowBackground(Color.clear)
                    }
                }
                .listStyle(.plain).scrollContentBackground(.hidden).environment(\.defaultMinListRowHeight, 1)
                .contentMargins(.bottom, wide ? 20 : 120, for: .scrollContent)
                .scrollDismissesKeyboard(.immediately)
                .onScrollGeometryChange(for: Bool.self) { $0.contentOffset.y + $0.contentInsets.top > 140 } action: { _, on in withAnimation(.easeOut(duration: 0.15)) { past = on } }
                .closesBar(nav)
                .ignoresSafeArea(.container, edges: .bottom)
                .task(id: nav.focus) {
                    // 재생 화면을 줄였을 때 재생 중인 곡을 위쪽에 둔다. 막 만들어진 목록은 자리가 정해진 뒤에 한 번 더 맞춘다.
                    guard let id = nav.focus, player.source.id == list else { return }
                    reader.scrollTo(id, anchor: .top)
                    try? await Task.sleep(for: .milliseconds(80))
                    guard !Task.isCancelled else { return }
                    reader.scrollTo(id, anchor: .top)
                    nav.focus = nil
                }
            }
        }
        .onChange(of: nav.picked == nil) { _, none in if none == false { typing = false } }
        .onChange(of: searching) { _, on in if on { typing = true } else { query = "" } }
    }

    // MARK: 위쪽

    @ViewBuilder private func top(_ tracks: [Track]) -> some View {
        if let picked = nav.picked {
            HStack(spacing: 4) {
                Text("\(picked.count)곡 선택").font(.ui(24, .heavy)).monospacedDigit()
                Spacer()
                Button(picked.count == tracks.count ? "모두 해제" : "모두 선택") { nav.picked = picked.count == tracks.count ? [] : Set(tracks.map(\.id)) }
                    .foregroundStyle(Color.accent).padding(.horizontal, 10).frame(height: 44)
                Button("완료") { nav.picked = nil }.padding(.horizontal, 10).frame(height: 44)
            }
            .font(.ui(15, .bold)).padding(.leading, 20).padding(.trailing, 10).padding(.vertical, 6)
        } else if searching {
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 4) {
                    IconButton(symbol: "chevron.left", label: "검색 닫기") { nav.searching = false; query = "" }
                    HStack(spacing: 8) {
                        Image(systemName: "magnifyingglass").foregroundStyle(Color.sub)
                        TextField("제목이나 가수 검색", text: $query).focused($typing).submitLabel(.done).autocorrectionDisabled()
                    }
                    .font(.ui(16)).padding(.horizontal, 16).frame(height: 48).background(Color.soft, in: Capsule())
                }
                .padding(.leading, -12)
                Text("‘\(library.name(list))’ \(tracks.count)곡").font(.ui(14)).foregroundStyle(Color.sub)
            }
            .padding(.horizontal, 20).padding(.vertical, 6)
        } else if wide {
            HStack(spacing: 8) {
                Text(library.name(list)).font(.ui(20, .heavy)).lineLimit(1)
                Spacer(minLength: 4)
                Pill(title: "재생", symbol: "play.fill", kind: .main, wide: false) { play(tracks, false) }
                Pill(title: "셔플", symbol: "shuffle", wide: false) { play(tracks, true) }
                more
            }
            .padding(.leading, 20).padding(.trailing, 6).padding(.vertical, 8)
        } else {
            HStack {
                IconButton(symbol: "chevron.left", label: "보관함으로") { nav.close() }.accessibilityIdentifier("back")
                HStack(spacing: 7) {
                    if player.track != nil && player.source.id == list { Image(systemName: player.playing ? "speaker.wave.2.fill" : "pause.fill").font(.ui(13, .bold)).foregroundStyle(Color.deepFill) }
                    Text(library.name(list)).font(.ui(18, .bold)).lineLimit(1)
                }
                .frame(maxWidth: .infinity).opacity(past ? 1 : 0).accessibilityHidden(!past)
                more
            }
            .padding(.horizontal, 8).foregroundStyle(Color.light).background(Color.deep.ignoresSafeArea(edges: .top))
        }
    }

    private var more: some View { IconButton(symbol: "ellipsis", label: "플레이리스트 더보기") { nav.sheet = .listMenu(list ?? "") } }

    private var header: some View {
        VStack(spacing: 0) {
            HStack(alignment: .bottom, spacing: 16) {
                ListCover(tracks: Array(all.prefix(4)), mosaic: list == nil, size: 132)
                VStack(alignment: .leading, spacing: 2) {
                    Text(library.name(list)).font(.ui(28, .heavy)).lineLimit(3).minimumScaleFactor(0.7).accessibilityAddTraits(.isHeader)
                    Text("\(all.count)곡 · \(all.reduce(0) { $0 + $1.duration } / 60)분").font(.ui(14)).foregroundStyle(Color.deepText)
                }
                Spacer(minLength: 0)
            }
            .foregroundStyle(Color.light).padding(.horizontal, 20).padding(.top, 8).padding(.bottom, 18)
            .background(alignment: .bottom) { Color.deep.frame(height: 900) }
            HStack(spacing: 10) {
                Pill(title: "재생", symbol: "play.fill", kind: .main) { play(all, false) }
                Pill(title: "셔플", symbol: "shuffle") { play(all, true) }
                if let list {
                    IconButton(symbol: "plus", label: "곡 추가") { nav.sheet = .addSongs(list) }.background(Color.soft, in: Circle())
                }
            }
            .padding(.horizontal, 20).padding(.top, 14)
        }
    }

    /// 순서 정렬과 여러 곡 선택
    private var tools: some View {
        HStack(spacing: 0) {
            let s = library.data.sort(of: list)
            tool(s.label, "arrow.up.arrow.down") { nav.sheet = .sort(list ?? "") }.accessibilityLabel("순서 정렬, \(s.label)")
            Spacer()
            tool("선택", "checkmark.circle") { nav.picked = [] }.accessibilityLabel("여러 곡 선택")
        }
        .padding(.horizontal, 20).padding(.top, 4)
    }

    private func tool(_ t: String, _ symbol: String, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 6) { Image(systemName: symbol).font(.ui(13, .semibold)); Text(t).font(.ui(14, .bold)) }
                .foregroundStyle(Color.sub).frame(minWidth: 44, minHeight: 44)
        }
        .buttonStyle(Press())
    }

    // MARK: 곡

    @ViewBuilder private func row(_ t: Track, _ tracks: [Track]) -> some View {
        let on = nav.picked?.contains(t.id), state = on == nil ? player.state(t.id, in: list) : nil
        HStack(spacing: 10) {
            if let on {
                Image(systemName: on ? "checkmark.square.fill" : "square").font(.ui(23)).foregroundStyle(on ? Color.accent : .sub).frame(width: 30).accessibilityHidden(true)
            }
            TrackRow(track: t, now: player.queue.current == t.id, state: state) {
                if on == nil {
                    IconButton(symbol: "ellipsis", label: "\(t.title) 더보기", size: 17) { nav.sheet = .track(t.id, list: list) }
                        .foregroundStyle(Color.sub).padding(.trailing, -10)
                }
            }
        }
        .padding(.vertical, 6)
        .contentShape(Rectangle())
        .onTapGesture {
            if let on { if on { nav.picked?.remove(t.id) } else { nav.picked?.insert(t.id) } }
            else { typing = false; player.play(tracks.map(\.id), at: t.id, from: ListRef(id: list)) }
        }
        .accessibilityAddTraits(on == true ? [.isButton, .isSelected] : .isButton)
        .listRowInsets(EdgeInsets(top: 0, leading: 20, bottom: 0, trailing: 20)).listRowSeparator(.hidden)
        .listRowBackground(ZStack {
            Color.page
            if on == true { RoundedRectangle(cornerRadius: 14).fill(Color.tinted).padding(.horizontal, 10).padding(.vertical, 1) }
            if state != nil { NowFrame().padding(.horizontal, 10).padding(.vertical, 1) }
        })
        .swipeActions(edge: .trailing, allowsFullSwipe: false) {
            if on == nil {
                if let list {
                    Button { remove(t.id, list) } label: { Label("빼기", systemImage: "minus.circle") }.tint(Color.badFill)
                    Button { nav.sheet = .pick([t.id], from: list, move: true) } label: { Label("옮기기", systemImage: "folder") }.tint(Color.action)
                } else {
                    Button { nav.askDelete([t.id], library, player) } label: { Label("삭제", systemImage: "trash") }.tint(Color.badFill)
                    Button { nav.sheet = .pick([t.id], from: nil, move: false) } label: { Label("추가", systemImage: "plus") }.tint(Color.action)
                }
            }
        }
    }

    private func play(_ tracks: [Track], _ shuffle: Bool) { player.play(tracks.map(\.id), from: ListRef(id: list), shuffle: shuffle) }

    private func remove(_ id: String, _ list: String) {
        let undo = library.undoable([list]) { $0.remove([id], from: list) }
        nav.say("목록에서 뺐습니다", undo: undo)
    }

    private func move(_ from: IndexSet, _ to: Int) {
        guard let list else { return }
        library.change { d in
            guard let i = d.playlists.firstIndex(where: { $0.id == list }) else { return }
            // 파일이 사라져 보이지 않는 곡이 섞여 있어도 순서가 어긋나지 않게 보이는 곡 기준으로 옮긴다.
            var ids = d.tracks(of: list).map(\.id)
            ids.move(fromOffsets: from, toOffset: to)
            d.playlists[i].tracks = ids
        }
    }
}

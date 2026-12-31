import SoundBoxCore
import SwiftUI

struct SheetView: View {
    let sheet: Sheet
    var body: some View {
        Group {
            switch sheet {
            case .add: AddSheet()
            case .saveTarget: TargetSheet(video: nil)
            case .saveVideo(let v): TargetSheet(video: v)
            case .longPress(let v): LongPressSheet(video: v)
            case .listMenu(let id): ListMenu(list: id.isEmpty ? nil : id)
            case .sort(let id): SortSheet(list: id.isEmpty ? nil : id)
            case .nowList: NowList()
            case .track(let id, let list): TrackMenu(id: id, list: list)
            case .pick(let ids, let from, let move): PickSheet(ids: ids, from: from, move: move)
            case .bulkSound(let id): BulkSound(list: id)
            case .sleep: SleepSheet()
            case .sleepDefault: SleepDefault()
            case .sound: SoundPage()
            case .song(let id): LyricsMenu(id: id, song: true)
            case .lyrics(let id): LyricsMenu(id: id, song: false)
            case .lyricsFind(let id): LyricsFind(id: id)
            case .lyricsEdit(let id): LyricsEdit(id: id)
            case .translate(let id): TranslatePage(id: id)
            case .queue: QueuePage()
            case .edit(let id): EditTitle(id: id)
            case .cover(let id): CoverPage(id: id)
            case .addSongs(let id): AddSongs(list: id)
            case .licenses: Licenses()
            }
        }
        .foregroundStyle(Color.ink).tint(Color.accent)
    }
}

/// 화면 가득 올라오는 창의 바탕
private struct PageSheet: ViewModifier {
    func body(content: Content) -> some View {
        content.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top).background(Color.page.ignoresSafeArea())
            .presentationDetents([.large]).presentationCornerRadius(28).presentationBackground(Color.page)
    }
}
extension View { func pageSheet() -> some View { modifier(PageSheet()) } }

// MARK: 추가와 저장

private struct AddSheet: View {
    @Environment(Nav.self) private var nav
    @Environment(Library.self) private var library
    var body: some View {
        SheetFrame(title: "추가") {
            MenuRow(symbol: "music.note", title: "음악 파일 추가", sub: "파일 앱에 있는 음악을 보관함에 넣기") { nav.pickFiles(to: nil) }
            MenuRow(symbol: "plus", title: "새 플레이리스트") { nav.newList(library) }
        }
    }
}

private struct Choice: View {
    let tracks: [Track]
    let title: String
    let sub: String
    var on: Bool?
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            HStack(spacing: 14) {
                Cover(id: tracks.first?.id, size: 48)
                VStack(alignment: .leading, spacing: 0) {
                    Text(title).font(.ui(16, .bold)).lineLimit(1)
                    Text(sub).font(.ui(14)).foregroundStyle(Color.sub)
                }
                Spacer(minLength: 0)
                if let on { Image(systemName: on ? "largecircle.fill.circle" : "circle").font(.ui(24, .light)).foregroundStyle(on ? Color.accent : .sub) }
            }
            .frame(minHeight: 64)
        }
        .buttonStyle(Press()).accessibilityAddTraits(on == true ? .isSelected : [])
    }
}

/// 저장 방식과 목록을 고른다. 고른 대로 다음부터 한 번에 저장된다.
private struct TargetSheet: View {
    @Environment(Library.self) private var library
    @Environment(AppSettings.self) private var settings
    @Environment(Nav.self) private var nav
    @Environment(AppModel.self) private var model
    let video: Video?
    @State private var picked = ""
    @State private var film = false
    @State private var naming: Nav.Naming?

    var body: some View {
        SheetFrame(title: video == nil ? "저장할 플레이리스트" : "어떻게 저장할까요?") {
            if video != nil {
                part("저장 방식")
                Segments(items: [(false, "음악 파일"), (true, "동영상")], value: $film).padding(.vertical, 8)
                Text(film ? "재생 화면에서 커버 대신 영상이 나옵니다 (약 25MB)." : "재생 화면에서 앨범 커버가 나옵니다 (약 4MB).").font(.ui(13)).foregroundStyle(Color.sub).padding(.bottom, 14)
                part("저장할 목록")
            }
            ForEach(library.playlists) { p in
                let t = library.tracks(p.id)
                Choice(tracks: t, title: p.name, sub: "\(t.count)곡", on: picked == p.id) { picked = p.id }
            }
            Choice(tracks: [], title: "플레이리스트 없이 저장", sub: "전체 곡에만 들어갑니다", on: picked.isEmpty) { picked = "" }
            Button { naming = .init(title: "새 플레이리스트", text: "") { picked = library.create($0) } } label: {
                Label("새 플레이리스트", systemImage: "plus").font(.ui(15, .bold)).foregroundStyle(Color.accent).frame(minHeight: 48)
            }
            .buttonStyle(Press())
            Pill(title: video == nil ? "정하기" : "저장", kind: .main, height: 54) {
                settings.saveTo = picked
                if let video { settings.saveVideo = film; model.save(video, to: picked.isEmpty ? nil : picked, video: film) } else { nav.sheet = nil }
            }
            .padding(.top, 6)
            Text(video == nil ? "다음부터는 고른 목록에 한 번에 저장됩니다." : "다음부터는 고른 방식과 목록으로 한 번에 저장됩니다.").font(.ui(14)).foregroundStyle(Color.sub).frame(maxWidth: .infinity).padding(.top, 12)
        }
        .onAppear { picked = library.data.playlist(settings.saveTo)?.id ?? ""; film = settings.saveVideo }
        .nameAlert($naming)
    }
    private func part(_ s: String) -> some View { Text(s).font(.ui(14, .bold)).foregroundStyle(Color.sub).accessibilityAddTraits(.isHeader) }
}

private struct LongPressSheet: View {
    @Environment(Library.self) private var library
    @Environment(AppSettings.self) private var settings
    @Environment(Nav.self) private var nav
    @Environment(AppModel.self) private var model
    let video: Video
    var body: some View {
        let list = library.data.playlist(settings.saveTo)
        SheetFrame(title: video.title) {
            let to = (list.map { "‘\($0.name)’에" } ?? "보관함에") + " · 약 "
            MenuRow(symbol: "music.note", title: "음악 파일로 저장", sub: to + "4MB") { model.save(video, to: list?.id, video: false) }
            MenuRow(symbol: "film", title: "동영상으로 저장", sub: to + "25MB · 커버 대신 영상") { model.save(video, to: list?.id, video: true) }
            MenuRow(symbol: "books.vertical", title: "다른 목록에 저장", sub: "저장 방식과 목록을 고릅니다") { nav.sheet = .saveVideo(video) }
            Text("영상에 들어가지 않아도 저장됩니다. 이미 저장한 곡이면 목록에만 추가합니다.").font(.ui(14)).foregroundStyle(Color.sub).padding(.top, 8)
        }
    }
}

// MARK: 곡과 목록

private struct ListMenu: View {
    @Environment(Nav.self) private var nav
    @Environment(Library.self) private var library
    let list: String?
    var body: some View {
        let count = library.tracks(list).count
        SheetFrame(title: library.name(list)) {
            MenuRow(symbol: "checkmark", title: "여러 곡 선택", sub: list == nil ? "한꺼번에 목록에 넣거나 삭제" : "한꺼번에 옮기거나 빼거나 삭제") { nav.searching = false; nav.picked = []; nav.sheet = nil }
            MenuRow(symbol: "arrow.up.arrow.down", title: "순서 정렬", sub: library.data.sort(of: list).label) { nav.sheet = .sort(list ?? "") }
            MenuRow(symbol: "magnifyingglass", title: "검색") { nav.sheet = nil; nav.searching = true }
            if let list {
                MenuRow(symbol: "slider.horizontal.3", title: "목록 전체 소리 조절", sub: "\(count)곡에 같은 값을 적용") { nav.sheet = .bulkSound(list) }
                MenuRow(symbol: "pencil", title: "이름 바꾸기") {
                    nav.after { nav.naming = .init(title: "이름 바꾸기", text: library.name(list)) { library.rename(list: list, $0) } }
                }
                MenuRow(symbol: "trash", title: "플레이리스트 삭제", sub: "음악 파일은 남습니다", bad: true) {
                    nav.after {
                        nav.asking = .init(title: "‘\(library.name(list))’ 삭제할까요?", message: "목록만 지우고 음악은 전체 곡에 남습니다.", button: "삭제", bad: true) {
                            nav.close()
                            library.change { d in d.playlists.removeAll { $0.id == list } }
                        }
                    }
                }
            }
        }
    }
}

private struct TrackMenu: View {
    @Environment(Nav.self) private var nav
    @Environment(Library.self) private var library
    @Environment(Player.self) private var player
    @Environment(Downloads.self) private var downloads
    @Environment(AppModel.self) private var model
    let id: String
    let list: String?
    var body: some View {
        SheetFrame(title: library[id]?.title ?? "") {
            if player.queue.current != id {
                MenuRow(symbol: "text.line.first.and.arrowtriangle.forward", title: "다음에 재생", sub: "지금 곡이 끝나면 바로") { player.enqueue(id, end: false); done("다음에 재생합니다") }
                MenuRow(symbol: "text.append", title: "재생 순서 맨 뒤에 추가") { player.enqueue(id, end: true); done("재생 순서에 추가했습니다") }
            }
            if list != nil { MenuRow(symbol: "folder", title: "다른 목록으로 옮기기") { nav.sheet = .pick([id], from: list, move: true) } }
            else { MenuRow(symbol: "folder.badge.plus", title: "플레이리스트에 추가") { nav.sheet = .pick([id], from: nil, move: false) } }
            MenuRow(symbol: "pencil", title: "제목과 가수 고치기") { nav.sheet = .edit(id) }
            MenuRow(symbol: "photo", title: "커버 바꾸기") { nav.sheet = .cover(id) }
            MenuRow(symbol: "music.note", title: "가사 수정") { library.loadLyrics(id); nav.sheet = .lyrics(id) }
            MenuRow(symbol: "slider.horizontal.3", title: "소리 맞추기", sub: player.queue.current == id ? "이 곡만 따로 조절할 수 있습니다" : "이 곡을 재생하면 따로 조절할 수 있습니다") { nav.sheet = .sound }
            // 파일 앱에서 넣은 음악은 받을 영상이 없다.
            if let t = library[id], !t.isLocal {
                if t.hasVideo {
                    MenuRow(symbol: "music.note.list", title: "음악 파일로 되돌리기", sub: "영상만 지우고 음악은 남깁니다") {
                        nav.after { nav.asking = .init(title: "음악 파일로 되돌릴까요?", message: "받아 둔 영상만 지웁니다. 음악과 가사, 목록은 그대로 남습니다.", button: "되돌리기") { library.dropVideo(id); nav.say("음악 파일로 되돌렸습니다") } }
                    }
                } else {
                    MenuRow(symbol: "film", title: "동영상으로 바꾸기", sub: "영상만 더 받습니다 · 4분에 약 25MB") {
                        if downloads.jobs.contains(where: { $0.id == id && $0.active }) { done("이미 받는 중입니다") }
                        else { model.save(Video(id: id, title: t.title), to: nil, video: true) }
                    }
                }
            }
            if let list {
                MenuRow(symbol: "minus.circle", title: "이 목록에서 빼기", sub: "음악 파일은 남습니다") {
                    let undo = library.undoable([list]) { $0.remove([id], from: list) }
                    nav.sheet = nil; nav.say("목록에서 뺐습니다", undo: undo)
                }
            }
            MenuRow(symbol: "trash", title: "곡 삭제", sub: list == nil ? "음악 파일도 지웁니다" : "음악 파일도 지우고 모든 목록에서 뺍니다", bad: true) { nav.askDelete([id], library, player) }
        }
    }
    private func done(_ s: String) { nav.sheet = nil; nav.say(s) }
}

/// 목록의 순서. 고른 정렬은 목록마다 기억한다.
private struct SortSheet: View {
    @Environment(Nav.self) private var nav
    @Environment(Library.self) private var library
    let list: String?
    var body: some View {
        let now = library.data.sort(of: list)
        SheetFrame(title: "순서 정렬") {
            // 전체 곡에는 손으로 짠 순서가 없다.
            ForEach(TrackSort.allCases.filter { list != nil || $0 != .list }, id: \.self) { s in
                Button { withAnimation { library.change { $0.setSort(s, of: list) } }; nav.sheet = nil } label: {
                    HStack(spacing: 14) {
                        VStack(alignment: .leading, spacing: 1) {
                            Text(s.label).font(.ui(16, .bold)).foregroundStyle(now == s ? Color.accent : .ink)
                            if s == .list { Text("곡을 길게 눌러 끌어서 짜 둔 순서").font(.ui(13)).foregroundStyle(Color.sub) }
                        }
                        Spacer(minLength: 0)
                        Image(systemName: now == s ? "largecircle.fill.circle" : "circle").font(.ui(24, .light)).foregroundStyle(now == s ? Color.accent : .sub)
                    }
                    .frame(minHeight: 56)
                }
                .buttonStyle(Press()).accessibilityAddTraits(now == s ? .isSelected : [])
            }
            Text((list == nil ? "" : "다른 정렬을 골라도 직접 짜 둔 순서는 지워지지 않습니다. ") + "이 목록에서 곡을 누르면 보이는 순서대로 재생합니다.").font(.ui(14)).foregroundStyle(Color.sub).padding(.top, 8)
        }
    }
}

/// 재생 화면의 제목을 쓸어 올리면 나오는, 지금 재생 중인 플레이리스트
private struct NowList: View {
    @Environment(Player.self) private var player
    @Environment(Library.self) private var library
    var body: some View {
        let list = player.source, tracks = library.tracks(list.id)
        VStack(spacing: 0) {
            PageTop(title: library.name(list.id), left: "닫기")
            Text("지금 재생 중인 플레이리스트 · \(tracks.count)곡").font(.ui(14)).foregroundStyle(Color.sub).padding(.bottom, 8).accessibilityIdentifier("now-list")
            ScrollViewReader { reader in
                List {
                    ForEach(tracks) { t in
                        let state = player.state(t.id, in: list.id)
                        TrackRow(track: t, now: state != nil, state: state) { EmptyView() }
                            .padding(.vertical, 6)
                            .onTapGesture { pick(t.id, tracks, list) }.accessibilityAddTraits(.isButton)
                            .listRowInsets(EdgeInsets(top: 0, leading: 20, bottom: 0, trailing: 20)).listRowSeparator(.hidden)
                            .listRowBackground(ZStack { Color.page; if state != nil { NowFrame().padding(.horizontal, 10).padding(.vertical, 1) } })
                    }
                }
                .listStyle(.plain).scrollContentBackground(.hidden)
                .task {
                    guard let id = player.queue.current else { return }
                    reader.scrollTo(id, anchor: .top)
                    // 목록이 막 만들어진 때는 자리가 정해진 뒤에 한 번 더 맞춘다.
                    try? await Task.sleep(for: .milliseconds(80))
                    reader.scrollTo(id, anchor: .top)
                }
            }
        }
        .pageSheet()
    }

    /// 셔플 중에는 섞인 순서를 그대로 두고 그 곡으로 간다.
    private func pick(_ id: String, _ tracks: [Track], _ list: ListRef) {
        if player.queue.shuffled, player.queue.ids.contains(id) { player.jump(id) }
        else { player.play(tracks.map(\.id), at: id, from: list) }
    }
}

/// 옮기거나 추가할 목록을 고른다.
private struct PickSheet: View {
    @Environment(Nav.self) private var nav
    @Environment(Library.self) private var library
    let ids: Set<String>
    let from: String?
    let move: Bool
    @State private var naming: Nav.Naming?
    var body: some View {
        SheetFrame(title: move ? "어디로 옮길까요?" : "어디에 추가할까요?") {
            ForEach(library.playlists.filter { $0.id != from }) { p in
                let t = library.tracks(p.id)
                Choice(tracks: t, title: p.name, sub: "\(t.count)곡") { put(p.id) }
            }
            MenuRow(symbol: "plus", title: "새 플레이리스트") { naming = .init(title: "새 플레이리스트", text: "") { put(library.create($0)) } }
        }
        .nameAlert($naming)
    }

    private func put(_ to: String) {
        var added = 0
        let undo = library.undoable([from, to].compactMap { $0 }) { added = $0.transfer(ids, from: from, to: to, remove: move) }
        nav.sheet = nil; nav.picked = nil
        let name = library.name(to)
        nav.say(move ? "‘\(name)’으로 \(ids.count)곡을 옮겼습니다" : added == 0 ? "이미 ‘\(name)’에 있는 곡입니다" : "‘\(name)’에 \(added)곡을 추가했습니다", undo: move || added > 0 ? undo : nil)
    }
}

private struct AddSongs: View {
    @Environment(Nav.self) private var nav
    @Environment(Library.self) private var library
    let list: String
    @State private var picked = Set<String>()
    @State private var query = ""
    var body: some View {
        let has = Set(library.data.playlist(list)?.tracks ?? [])
        let rest = library.tracks(nil).filter { !has.contains($0.id) }
        VStack(spacing: 0) {
            PageTop(title: "곡 추가", right: picked.isEmpty ? "추가" : "\(picked.count)곡 추가", off: picked.isEmpty) {
                let undo = library.undoable([list]) { $0.transfer(picked, from: nil, to: list, remove: false) }
                nav.sheet = nil; nav.say("\(picked.count)곡을 추가했습니다", undo: undo)
            }
            HStack(spacing: 8) {
                Image(systemName: "magnifyingglass").foregroundStyle(Color.sub)
                TextField("제목이나 가수 검색", text: $query).autocorrectionDisabled()
            }
            .font(.ui(16)).padding(.horizontal, 16).frame(height: 48).background(Color.soft, in: Capsule()).padding(.horizontal, 20).padding(.bottom, 6)
            ScrollView {
                LazyVStack(spacing: 0) {
                    Button { nav.pickFiles(to: list) } label: {
                        Label("파일 앱에서 음악 가져오기", systemImage: "folder").font(.ui(15, .bold)).foregroundStyle(Color.accent).frame(maxWidth: .infinity, minHeight: 48, alignment: .leading)
                    }
                    .buttonStyle(Press())
                    ForEach(TrackList.search(rest, query)) { t in
                        let on = picked.contains(t.id)
                        Button { if on { picked.remove(t.id) } else { picked.insert(t.id) } } label: {
                            TrackRow(track: t) { Image(systemName: on ? "checkmark.square.fill" : "square").font(.ui(23)).foregroundStyle(on ? Color.accent : .sub) }.frame(height: 64)
                        }
                        .buttonStyle(Press()).accessibilityAddTraits(on ? .isSelected : [])
                    }
                    if rest.isEmpty { Text("보관함의 모든 곡이 이미 들어 있습니다.").font(.ui(15)).foregroundStyle(Color.sub).padding(.top, 20) }
                }
                .padding(.horizontal, 20).padding(.bottom, 30)
            }
        }
        .pageSheet()
    }
}

/// 취소와 저장이 있는 화면의 위쪽
struct PageTop: View {
    @Environment(\.dismiss) private var dismiss
    let title: String
    var left = "취소"
    var right: String?
    var off = false
    var action: () -> Void = {}
    var body: some View {
        ZStack {
            Text(title).font(.ui(18, .bold)).accessibilityAddTraits(.isHeader)
            HStack {
                Button(left) { dismiss() }.foregroundStyle(Color.sub).frame(minWidth: 44, minHeight: 44)
                Spacer()
                if let right { Button(right, action: action).fontWeight(.bold).foregroundStyle(Color.accent).frame(minWidth: 44, minHeight: 44).disabled(off).opacity(off ? 0.4 : 1) }
            }
            .font(.ui(16))
        }
        .padding(.horizontal, 20).padding(.top, 14).padding(.bottom, 6)
    }
}

private struct EditTitle: View {
    @Environment(Nav.self) private var nav
    @Environment(Library.self) private var library
    @Environment(Player.self) private var player
    let id: String
    @State private var title = ""
    @State private var artist = ""
    var body: some View {
        let t = library[id]
        VStack(spacing: 0) {
            PageTop(title: "제목 고치기", right: "저장", off: title.trimmingCharacters(in: .whitespaces).isEmpty) {
                let a = title.trimmingCharacters(in: .whitespaces), b = artist.trimmingCharacters(in: .whitespaces)
                library.change { $0.update(id) { $0.rename(a, b) } }
                if player.queue.current == id { player.publish() }
                nav.sheet = nil
            }
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    Cover(id: id, size: 150, radius: 14).frame(maxWidth: .infinity)
                    Field(title: "제목", text: $title)
                    Field(title: "가수", text: $artist)
                    HStack(spacing: 10) {
                        Pill(title: "불필요한 말 지우기") { let c = LyricsText.searchTerms(title: title, artist: artist); title = c.title; if !c.artist.isEmpty { artist = c.artist } }
                        Pill(title: "원래대로", symbol: "arrow.uturn.backward") { title = t?.origTitle ?? t?.title ?? ""; artist = t?.edited == true ? t?.origArtist ?? "" : t?.artist ?? "" }
                    }
                    Notice(text: "앱에서 보이는 이름만 바뀝니다. 음악 파일은 그대로 두며, 언제든 원래대로 돌릴 수 있습니다.")
                }
                .padding(20)
            }
        }
        .pageSheet()
        .onAppear { title = t?.title ?? ""; artist = t?.artist ?? "" }
    }
}

// MARK: 재생 순서

private struct QueuePage: View {
    @Environment(Player.self) private var player
    @Environment(Library.self) private var library
    var body: some View {
        VStack(spacing: 0) {
            VStack(spacing: 0) {
                PageTop(title: "재생 순서", left: "닫기")
                if let t = player.track {
                    HStack(spacing: 14) {
                        Cover(id: t.id, size: 68, radius: 12)
                        VStack(alignment: .leading, spacing: 1) {
                            Text("지금 재생").font(.ui(13)).foregroundStyle(Color.sub)
                            Text(t.title).font(.ui(18, .bold)).foregroundStyle(Color.accent).lineLimit(1)
                            Text(t.detail).font(.ui(14)).foregroundStyle(Color.sub).lineLimit(1)
                        }
                        Spacer(minLength: 0)
                        IconButton(symbol: player.playing ? "pause.fill" : "play.fill", label: player.playing ? "일시정지" : "재생") { player.toggle() }
                            .foregroundStyle(Color.light).background(Color.action, in: Circle())
                    }
                    .padding(.horizontal, 20).padding(.bottom, 12)
                }
                HStack(spacing: 10) {
                    onOff("셔플", "shuffle", player.queue.shuffled) { player.toggleShuffle() }
                    onOff(player.queue.mode == .one ? "한 곡 반복" : "반복", player.queue.mode == .one ? "repeat.1" : "repeat", player.queue.mode != .off) { player.cycleRepeat() }
                }
                .padding(.horizontal, 20).padding(.bottom, 8)
            }
            List {
                Text("다음 곡").font(.ui(18, .bold)).plainRow()
                ForEach(player.queue.upcoming, id: \.self) { id in
                    if let t = library[id] {
                        HStack(spacing: 0) {
                            TrackRow(track: t, cover: 48) { EmptyView() }.onTapGesture { player.jump(id) }.accessibilityAddTraits(.isButton)
                            IconButton(symbol: "xmark", label: "\(t.title) 빼기", size: 14) { player.remove([id]) }.foregroundStyle(Color.sub)
                            Image(systemName: "line.3.horizontal").font(.ui(16)).foregroundStyle(Color.sub).frame(width: 30, height: 44).accessibilityHidden(true)
                        }
                        .padding(.vertical, 5).plainRow()
                    }
                }
                .onMove { player.moveUpcoming(from: $0, to: $1) }
                Text((player.queue.upcoming.isEmpty ? "다음에 재생할 곡이 없습니다. " : "곡을 길게 눌러 순서를 바꿉니다. ") + "앱을 껐다 켜도 이 순서와 듣던 위치가 남아 있고, 저절로 재생되지는 않습니다.")
                    .font(.ui(14)).foregroundStyle(Color.sub).padding(.vertical, 12).plainRow()
            }
            .listStyle(.plain).scrollContentBackground(.hidden)
        }
        .pageSheet()
    }

    private func onOff(_ t: String, _ symbol: String, _ on: Bool, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Label(t, systemImage: symbol).font(.ui(15, .bold)).frame(maxWidth: .infinity).frame(height: 44)
                .foregroundStyle(on ? Color.accent : .ink).background(on ? Color.tinted : .soft, in: Capsule())
        }
        .buttonStyle(Press()).accessibilityAddTraits(on ? .isSelected : [])
    }
}

private extension View {
    func plainRow() -> some View { listRowInsets(EdgeInsets(top: 0, leading: 20, bottom: 0, trailing: 14)).listRowSeparator(.hidden).listRowBackground(Color.page) }
}

// MARK: 취침 타이머

private struct SleepSheet: View {
    @Environment(Nav.self) private var nav
    @Environment(Player.self) private var player
    @Environment(AppSettings.self) private var settings
    @State private var picked = 30
    var body: some View {
        SheetFrame(title: "취침 타이머") {
            LazyVGrid(columns: Array(repeating: GridItem(spacing: 10), count: 3), spacing: 10) {
                ForEach(AppSettings.minutes, id: \.self) { m in cell("\(m)분", m) }
            }
            cell("이 곡이 끝나면", 0).padding(.top, 10)
            Text(picked == 0 ? "지금 곡이 끝나면 멈춥니다." : "\(picked)분 뒤에 멈춥니다. 마지막 10초 동안 소리를 서서히 줄입니다.").font(.ui(15)).foregroundStyle(Color.sub).padding(.vertical, 14)
            Pill(title: "타이머 시작", kind: .main, height: 54) {
                player.setSleep(picked == 0 ? .trackEnd : .at(Date().addingTimeInterval(Double(picked) * 60)))
                nav.sheet = nil
                nav.say(picked == 0 ? "이 곡이 끝나면 멈춥니다" : "\(picked)분 뒤에 멈춥니다")
            }
            if player.sleep != nil { Pill(title: "타이머 끄기", height: 50) { player.setSleep(nil); nav.sheet = nil }.padding(.top, 10) }
        }
        .onAppear { picked = player.sleep == .trackEnd ? 0 : settings.sleepMinutes }
    }

    private func cell(_ t: String, _ v: Int) -> some View {
        Button { picked = v } label: {
            Text(t).font(.ui(18, .bold)).frame(maxWidth: .infinity).frame(height: 58)
                .foregroundStyle(picked == v ? Color.light : .ink).background(picked == v ? Color.action : .soft, in: RoundedRectangle(cornerRadius: 16))
        }
        .buttonStyle(Press()).accessibilityAddTraits(picked == v ? .isSelected : [])
    }
}

private struct SleepDefault: View {
    @Environment(Nav.self) private var nav
    @Environment(AppSettings.self) private var settings
    var body: some View {
        SheetFrame(title: "취침 타이머 기본 시간") {
            ForEach(AppSettings.minutes, id: \.self) { m in
                Button { settings.sleepMinutes = m; nav.sheet = nil } label: {
                    HStack { Text("\(m)분").font(.ui(17, .medium)); Spacer(); if settings.sleepMinutes == m { Image(systemName: "checkmark").foregroundStyle(Color.accent) } }.frame(minHeight: 52)
                }
                .buttonStyle(Press()).accessibilityAddTraits(settings.sleepMinutes == m ? .isSelected : [])
            }
        }
    }
}

// MARK: 소리 맞추기

private struct SoundPage: View {
    @Environment(Nav.self) private var nav
    @Environment(Player.self) private var player
    @Environment(Library.self) private var library
    @Environment(AppSettings.self) private var settings
    @State private var drag: Double?

    var body: some View {
        @Bindable var settings = settings
        VStack(spacing: 0) {
            PageTop(title: "소리 맞추기", left: "닫기")
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    Toggle(isOn: $settings.loudOn) {
                        Text("곡마다 다른 크기를 일정하게").font(.ui(17, .bold))
                        Text("재생할 때만 적용되고, 음악 파일은 바뀌지 않습니다.").font(.ui(14)).foregroundStyle(Color.sub)
                    }
                    .tint(Color.action).padding(.trailing, 2)
                    chart.padding(.vertical, 20)
                    Text("기준 크기").font(.ui(17, .bold)).padding(.bottom, 10)
                    Segments(items: AppSettings.targets, value: $settings.loudTarget).disabled(!settings.loudOn).opacity(settings.loudOn ? 1 : 0.5)
                    if let t = player.track { one(t).padding(.top, 26) }
                    if !library.adjust.isEmpty {
                        Pill(title: "모든 곡에 직접 더한 값 지우기") {
                            nav.after { nav.asking = .init(title: "직접 더한 값을 모두 지울까요?", message: "\(library.adjust.count)곡에 더한 값이 0으로 돌아갑니다.", button: "지우기", bad: true) { library.clearAdjust() } }
                        }
                        .padding(.top, 16)
                    }
                }
                .padding(20)
            }
        }
        .pageSheet()
    }

    private func one(_ t: Track) -> some View {
        let value = drag ?? Double(library.adjust[t.id] ?? 0)
        return VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 12) {
                Cover(id: t.id, size: 48)
                VStack(alignment: .leading, spacing: 0) {
                    Text("이 곡만 따로").font(.ui(16, .bold))
                    Text(t.title).font(.ui(14)).foregroundStyle(Color.sub).lineLimit(1)
                }
                Spacer(minLength: 0)
                Text(decibel(value, digits: 0)).font(.ui(20, .bold)).monospacedDigit()
            }
            Slide(value: Double(library.adjust[t.id] ?? 0), range: -6...6, step: 1, label: "이 곡만 따로", spoken: decibel(value, digits: 0), changing: { drag = $0 }) {
                library.setAdjust(Int($0), [t.id]); drag = nil
            }
            Text(library.measured[t.id] == nil ? "이 곡의 소리 크기를 재는 중입니다." : "최종 \(decibel(player.gain(t.id))) · 소리가 찌그러지지 않는 선까지만 커집니다.").font(.ui(14)).foregroundStyle(Color.sub)
        }
    }

    /// 재 놓은 곡 넷으로 맞추기 전과 후를 견준다.
    @ViewBuilder private var chart: some View {
        let ids = ([player.queue.current].compactMap { $0 } + player.queue.ids + library.data.order.reversed()).reduce(into: [String]()) { if !$0.contains($1), library.measured[$1] != nil, $0.count < 4 { $0.append($1) } }
        if ids.isEmpty { Notice(text: "곡을 저장하면 소리 크기를 재서 여기에 보여 줍니다.") }
        else {
            // -26 LUFS를 바닥, -6 LUFS를 꼭대기로 그린다.
            let tall = 150.0
            let high = { (lufs: Double) in max(6, min(1, (lufs + 26) / 20) * tall) }
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 16) { key("원래 크기", .mid); key("맞춘 크기", .bar) }
                HStack(alignment: .bottom, spacing: 8) {
                    ForEach(ids, id: \.self) { id in
                        let m = library.measured[id]!, g = player.gain(id)
                        VStack(spacing: 6) {
                            HStack(alignment: .bottom, spacing: 4) {
                                UnevenRoundedRectangle(topLeadingRadius: 5, topTrailingRadius: 5).fill(Color.mid).frame(width: 22, height: high(m.lufs))
                                UnevenRoundedRectangle(topLeadingRadius: 5, topTrailingRadius: 5).fill(Color.bar).frame(width: 22, height: high(m.lufs + g))
                            }
                            .frame(height: tall, alignment: .bottom)
                            Text(decibel(g)).font(.ui(13, .bold)).monospacedDigit()
                            Text(library[id]?.title ?? "").font(.ui(12)).lineLimit(1)
                        }
                        .frame(maxWidth: .infinity).accessibilityElement(children: .combine)
                    }
                }
                .overlay(alignment: .bottom) {
                    if settings.loudOn {
                        Line().stroke(Color.ink, style: .init(lineWidth: 1.5, dash: [5, 4])).frame(height: 1.5).padding(.bottom, high(settings.loudTarget) + 44).accessibilityHidden(true)
                    }
                }
            }
            .padding(14).background(Color.tinted, in: RoundedRectangle(cornerRadius: 20))
        }
    }

    private struct Line: Shape { func path(in r: CGRect) -> Path { Path { $0.move(to: .init(x: 0, y: r.midY)); $0.addLine(to: .init(x: r.maxX, y: r.midY)) } } }
    private func key(_ t: String, _ c: Color) -> some View { HStack(spacing: 6) { RoundedRectangle(cornerRadius: 3).fill(c).frame(width: 12, height: 12); Text(t).font(.ui(13)) } }
}

private struct BulkSound: View {
    @Environment(Nav.self) private var nav
    @Environment(Library.self) private var library
    let list: String
    @State private var value = 0.0
    var body: some View {
        let ids = library.tracks(list).map(\.id)
        SheetFrame(title: "목록 전체 소리 조절") {
            Text("‘\(library.name(list))’의 \(ids.count)곡에 같은 값을 더합니다.").font(.ui(15)).foregroundStyle(Color.sub)
            Text(decibel(value, digits: 0)).font(.ui(44, .bold)).monospacedDigit().frame(maxWidth: .infinity).padding(.top, 14)
            Slide(value: value, range: -6...6, step: 1, label: "더할 값", spoken: decibel(value, digits: 0), changing: { value = $0 }) { value = $0 }
            HStack { Text("−6 dB"); Spacer(); Text("0"); Spacer(); Text("+6 dB") }.font(.ui(14)).foregroundStyle(Color.sub)
            Notice(text: "• 곡마다 따로 정한 값은 이 값으로 바뀝니다.\n• 같은 곡이 다른 목록에 있으면 거기서도 바뀝니다.").padding(.vertical, 16)
            Pill(title: "\(ids.count)곡에 적용", kind: .main, height: 54) { library.setAdjust(Int(value), ids); nav.sheet = nil; nav.say("\(ids.count)곡에 \(decibel(value, digits: 0))을 적용했습니다") }.disabled(ids.isEmpty)
        }
    }
}

// MARK: 가사

private struct LyricsMenu: View {
    @Environment(Nav.self) private var nav
    @Environment(Library.self) private var library
    @Environment(Downloads.self) private var downloads
    let id: String
    /// 재생 화면의 편집 버튼에서 열었다. 곡 메뉴로 가는 줄이 붙는다.
    let song: Bool
    var body: some View {
        let l = library.lyrics[id]
        // 받은 그대로인 자막은 잃을 것이 없으므로 묻지 않는다.
        let mine = l.map { $0.source != .caption && $0.source != .auto || $0.translated } ?? false
        SheetFrame(title: song ? "편집" : "가사 수정") {
            MenuRow(symbol: "magnifyingglass", title: "가사 찾기", sub: "제목과 가수로 LRCLIB에서 검색") { nav.sheet = .lyricsFind(id) }
            MenuRow(symbol: "pencil", title: song ? "가사 직접 편집" : "직접 편집", sub: "붙여넣기, 줄별 수정, 시간 맞추기") { nav.sheet = .lyricsEdit(id) }
            if let l, !l.lines.isEmpty {
                MenuRow(symbol: "character.bubble", title: "번역 자막", sub: l.translated ? "보이는 방법 고르기, 번역 고치기" : "한국어 번역을 가사 아래에 함께 보기") { nav.sheet = .translate(id) }
            }
            if library[id]?.isLocal == false {
                MenuRow(symbol: "arrow.clockwise", title: l == nil ? "유튜브 자막 받기" : "유튜브 자막 다시 받기", sub: l == nil ? "영상에 있는 자막을 가사로 씁니다" : "고친 내용이 있으면 먼저 물어봅니다") {
                    if !mine { nav.sheet = nil; fetch() }
                    else { nav.after { nav.asking = .init(title: "유튜브 자막으로 바꿀까요?", message: "지금 가사는 사라집니다. 글이 같은 줄의 번역은 남고, 자막을 못 받으면 그대로 둡니다.", button: "바꾸기", done: fetch) } }
                }
            }
            if song { MenuRow(symbol: "photo", title: "커버 바꾸기", sub: "앨범 커버 찾기, 사진에서 고르기") { nav.sheet = .cover(id) } }
            if song { MenuRow(symbol: "ellipsis", title: "곡 메뉴", sub: "제목 고치기, 다른 목록으로 옮기기") { nav.sheet = .track(id, list: nil) } }
            if l != nil, !song {
                MenuRow(symbol: "trash", title: "가사 지우기", bad: true) {
                    nav.after { nav.asking = .init(title: "가사를 지울까요?", message: "이 곡의 가사만 지웁니다.", button: "지우기", bad: true) { library.setLyrics(nil, id) } }
                }
            }
        }
    }

    private func fetch() {
        nav.say("유튜브 자막을 받는 중입니다")
        Task { nav.say(await downloads.captions(id) ? "자막을 가사로 넣었습니다" : "이 영상에서 쓸 수 있는 자막을 찾지 못했습니다") }
    }
}

private struct LyricsFind: View {
    @Environment(Nav.self) private var nav
    @Environment(Library.self) private var library
    let id: String
    @State private var title = ""
    @State private var artist = ""
    @State private var hits: [LyricsSearch.Hit]?
    @State private var busy = false
    @State private var problem: String?
    @State private var look: LyricsSearch.Hit?

    var body: some View {
        VStack(spacing: 0) {
            PageTop(title: "가사 찾기", left: "닫기")
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    Field(title: "제목", text: $title)
                    Field(title: "가수 (비워도 됩니다)", text: $artist)
                    Pill(title: busy ? "찾는 중" : "찾기", symbol: "magnifyingglass", kind: .main, height: 54, action: find).disabled(busy || title.trimmingCharacters(in: .whitespaces).isEmpty)
                    Text("찾기를 누르면 제목과 가수가 LRCLIB 서버로 전송됩니다.").font(.ui(13)).foregroundStyle(Color.sub)
                    if let problem { Text(problem).font(.ui(15)).foregroundStyle(Color.bad) }
                    if let hits {
                        if hits.isEmpty { Text("찾은 가사가 없습니다. 제목을 짧게 줄이거나 가수를 비우고 다시 찾아 보세요.").font(.ui(15)).foregroundStyle(Color.sub) }
                        else {
                            Notice(text: "이 곡의 길이는 \(clock(Double(library[id]?.duration ?? 0)))입니다. 길이가 비슷한 가사가 시간이 잘 맞습니다.")
                            LazyVStack(spacing: 0) { ForEach(hits) { row($0) } }
                        }
                    }
                }
                .padding(20)
            }
            .scrollDismissesKeyboard(.interactively)
        }
        .pageSheet()
        .onAppear {
            guard title.isEmpty, let t = library[id] else { return }
            let s = LyricsText.searchTerms(title: t.title, artist: t.artist)
            title = s.title; artist = s.artist
        }
        .sheet(item: $look) { h in
            LyricsLook(hit: h) { library.setLyrics(Lyrics(source: .lrclib, confirmed: true, lines: h.lines).keeping(library.lyrics[id]), id); look = nil; nav.after { nav.say("가사를 바꿨습니다") } }
        }
    }

    private func row(_ h: LyricsSearch.Hit) -> some View {
        HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 1) {
                Text(h.trackName ?? "").font(.ui(16, .bold)).lineLimit(2)
                (Text([h.artistName ?? "", clock(h.duration ?? 0)].joined(separator: " · ") + " · ") + Text(h.timed ? "시간 정보 있음" : "가사만").foregroundStyle(h.timed ? Color.good : .sub).fontWeight(h.timed ? .bold : .regular))
                    .font(.ui(14)).foregroundStyle(Color.sub)
            }
            Spacer(minLength: 0)
            Pill(title: "보기", wide: false) { look = h }.accessibilityLabel("\(h.trackName ?? "") 보기")
        }
        .padding(.vertical, 12).overlay(alignment: .bottom) { Color.line.frame(height: 1) }
    }

    private func find() {
        hideKeyboard()
        busy = true; problem = nil
        Task {
            do { hits = try await LyricsSearch.find(title: title, artist: artist, duration: library[id]?.duration ?? 0) }
            catch { problem = "가사를 찾지 못했습니다. 인터넷 연결을 확인하고 다시 눌러 주세요." }
            busy = false
        }
    }
}

private struct LyricsLook: View {
    let hit: LyricsSearch.Hit
    let use: () -> Void
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(hit.trackName ?? "").font(.ui(22, .bold)).lineLimit(2)
                    Text([hit.artistName ?? "", clock(hit.duration ?? 0), hit.timed ? "시간 정보 있음" : "가사만"].joined(separator: " · ")).font(.ui(14)).foregroundStyle(Color.sub)
                }
                Spacer()
                IconButton(symbol: "xmark", label: "닫기", size: 17) { dismiss() }.foregroundStyle(Color.sub)
            }
            .padding(.top, 20).padding(.bottom, 12)
            Color.line.frame(height: 1)
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    ForEach(Array(hit.lines.enumerated()), id: \.offset) { _, l in
                        HStack(alignment: .top, spacing: 16) {
                            if l.ms >= 0 { Text(clock(Double(l.ms) / 1000)).foregroundStyle(Color.sub).monospacedDigit().frame(width: 44, alignment: .leading) }
                            Text(l.text)
                        }
                        .font(.ui(16))
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading).padding(.vertical, 14)
            }
            Text("지금 가사를 이 가사로 바꿉니다.").font(.ui(14)).foregroundStyle(Color.sub).padding(.vertical, 10)
            Pill(title: "이 가사 쓰기", kind: .main, height: 54, action: use).padding(.bottom, 12)
        }
        .padding(.horizontal, 20).foregroundStyle(Color.ink)
        .presentationDetents([.large]).presentationCornerRadius(28).presentationBackground(Color.surface)
    }
}

private struct LyricsEdit: View {
    @Environment(Nav.self) private var nav
    @Environment(Library.self) private var library
    @Environment(Player.self) private var player
    let id: String
    private struct Row: Identifiable { let id = UUID(); var line: LyricLine }
    @State private var rows: [Row] = []
    @State private var before: [LyricLine] = []
    @State private var moved = 0
    @State private var time: Int?
    @State private var pasting = false
    @State private var leaving = false
    private var lines: [LyricLine] { rows.map(\.line) }

    var body: some View {
        let playingThis = player.queue.current == id
        let now = playingThis && !rows.isEmpty && rows.allSatisfy({ $0.line.ms >= 0 }) ? rows.lastIndex { $0.line.ms <= Int(player.time * 1000) } : nil
        VStack(spacing: 0) {
            ZStack {
                Text("가사 편집").font(.ui(18, .bold))
                HStack {
                    Button("취소") { if lines == before { nav.sheet = nil } else { leaving = true } }.foregroundStyle(Color.sub).frame(minWidth: 44, minHeight: 44)
                    Spacer()
                    Button("저장", action: save).fontWeight(.bold).foregroundStyle(Color.accent).frame(minWidth: 44, minHeight: 44)
                }
                .font(.ui(16))
            }
            .padding(.horizontal, 20).padding(.top, 14)
            HStack(spacing: 8) {
                Pill(title: "전체 붙여넣기", wide: false) { pasting = true }
                Pill(title: "줄 추가", symbol: "plus", wide: false) {
                    let at = (now ?? rows.count - 1) + 1
                    let timed = rows.isEmpty ? playingThis : rows.allSatisfy { $0.line.ms >= 0 }
                    rows.insert(Row(line: .init(ms: timed ? (playingThis ? Int(player.time * 1000) : rows.last?.line.ms ?? 0) : -1, text: "")), at: at)
                }
                Spacer()
            }
            .padding(.horizontal, 20).padding(.vertical, 8)
            Color.line.frame(height: 1)
            ScrollView {
                LazyVStack(spacing: 0) {
                    ForEach(Array(rows.enumerated()), id: \.element.id) { i, r in
                        HStack(spacing: 12) {
                            Button { time = i } label: {
                                Text(r.line.ms >= 0 ? LyricsText.time(r.line.ms) : "시간 없음").font(.ui(15, .bold)).monospacedDigit().foregroundStyle(Color.accent).frame(width: 78, height: 50, alignment: .leading)
                            }
                            .buttonStyle(Press()).accessibilityLabel("시간 \(r.line.ms >= 0 ? LyricsText.time(r.line.ms) : "없음") 고치기")
                            TextField("가사", text: Binding(get: { rows.indices.contains(i) ? rows[i].line.text : "" }, set: { if rows.indices.contains(i) { rows[i].line.text = $0 } })).font(.ui(17, i == now ? .bold : .regular))
                        }
                        .padding(.horizontal, 12).background(i == now ? Color.tinted : .clear, in: RoundedRectangle(cornerRadius: 12)).padding(.horizontal, 8)
                    }
                    if rows.isEmpty { Text("‘전체 붙여넣기’로 가사를 넣거나, ‘줄 추가’로 한 줄씩 적으세요.").font(.ui(15)).foregroundStyle(Color.sub).padding(24) }
                }
                .padding(.vertical, 6)
            }
            .scrollDismissesKeyboard(.interactively)
            Color.line.frame(height: 1)
            HStack {
                Pill(title: "0.5초 빠르게", wide: false) { shift(-500) }
                Spacer()
                Text((moved == 0 ? "" : moved > 0 ? "+" : "−") + String(format: "%.1f초", abs(Double(moved)) / 1000)).font(.ui(17, .bold)).monospacedDigit()
                Spacer()
                Pill(title: "0.5초 느리게", wide: false) { shift(500) }
            }
            .padding(.horizontal, 20).padding(.vertical, 10)
            HStack(spacing: 8) {
                if playingThis {
                    IconButton(symbol: player.playing ? "pause.fill" : "play.fill", label: player.playing ? "일시정지" : "재생") { player.toggle() }
                    TimeSlide()
                    Text(clock(player.time)).font(.ui(14)).monospacedDigit().frame(width: 44)
                } else { Pill(title: "이 곡을 들으며 맞추기", symbol: "play.fill", kind: .deep) { player.play([id], from: ListRef(id: nil)) } }
            }
            .padding(.horizontal, 14).padding(.vertical, 6).foregroundStyle(Color.light).background(Color.deep.ignoresSafeArea(edges: .bottom))
        }
        .pageSheet()
        .interactiveDismissDisabled()
        .onAppear { library.loadLyrics(id); before = library.lyrics[id]?.lines ?? []; rows = before.map { Row(line: $0) } }
        .sheet(isPresented: Binding(get: { time != nil }, set: { if !$0 { time = nil } })) {
            if let i = time, rows.indices.contains(i) {
                TimeSheet(line: rows[i].line, now: playingThis ? player.time : nil) { ms in
                    if let ms { rows[i].line.ms = ms } else { rows.remove(at: i) }
                    time = nil
                }
            }
        }
        .sheet(isPresented: $pasting) {
            PasteSheet(text: LyricsText.text(lines)) { t in rows = LyricsText.replace(lines, with: t).map { Row(line: $0) }; pasting = false }
        }
        .confirmationDialog("고친 내용을 버릴까요?", isPresented: $leaving, titleVisibility: .visible) { Button("버리기", role: .destructive) { nav.sheet = nil } }
    }

    private func shift(_ by: Int) {
        guard rows.contains(where: { $0.line.ms >= 0 }) else { return }
        moved += by
        for (i, l) in LyricsText.shift(lines, by: by).enumerated() { rows[i].line = l }
    }

    private func save() {
        var out = lines.filter { !$0.text.trimmingCharacters(in: .whitespaces).isEmpty }
        if out.allSatisfy({ $0.ms >= 0 }) { out = LyricsText.sorted(out) }
        library.setLyrics(out.isEmpty ? nil : Lyrics(source: .edited, confirmed: true, lines: out), id)
        nav.sheet = nil; nav.say("가사를 저장했습니다")
    }
}

private struct TimeSheet: View {
    let line: LyricLine
    let now: Double?
    /// nil이면 줄을 지운다.
    let done: (Int?) -> Void
    @State private var text = ""
    var body: some View {
        let ms = LyricsText.parseTime(text)
        SheetFrame(title: "이 줄이 시작하는 시간") {
            Text(line.text).font(.ui(16)).foregroundStyle(Color.sub).padding(.bottom, 12)
            TextField("0:00.0", text: $text).font(.ui(32, .bold)).monospacedDigit().multilineTextAlignment(.center).keyboardType(.numbersAndPunctuation)
                .frame(height: 70).overlay(RoundedRectangle(cornerRadius: 14).stroke(ms == nil && !text.isEmpty ? Color.bad : .sub))
            Text(ms == nil && !text.isEmpty ? "1:02.5처럼 적어 주세요." : "1:02.5처럼 분과 초로 입력하세요.").font(.ui(13)).foregroundStyle(ms == nil && !text.isEmpty ? Color.bad : .sub).padding(.vertical, 10)
            if let now { Pill(title: "지금 재생 위치로 맞추기 (\(LyricsText.time(Int(now * 1000))))", height: 50) { text = LyricsText.time(Int(now * 1000)) }.padding(.bottom, 10) }
            HStack(spacing: 10) {
                Pill(title: "줄 삭제", kind: .bad, height: 54, wide: false) { done(nil) }
                Pill(title: "확인", kind: .main, height: 54) { if let ms { done(ms) } }.disabled(ms == nil).opacity(ms == nil ? 0.5 : 1)
            }
        }
        .onAppear { text = line.ms >= 0 ? LyricsText.time(line.ms) : "" }
    }
}

private struct PasteSheet: View {
    @State var text: String
    let done: (String) -> Void
    var body: some View {
        SheetFrame(title: "전체 가사") {
            TextEditor(text: $text).font(.ui(16)).scrollContentBackground(.hidden).padding(10).frame(height: 280)
                .overlay(RoundedRectangle(cornerRadius: 14).stroke(Color.sub)).accessibilityLabel("전체 가사")
            Text("• [00:12.50]처럼 시간이 붙은 가사도 됩니다.\n• 시간 없는 가사도 줄 수가 같으면 지금 시간을 그대로 씁니다.").font(.ui(14)).foregroundStyle(Color.sub).padding(.vertical, 12)
            Pill(title: "적용", kind: .main, height: 54) { done(text) }
        }
    }
}

// MARK: 오픈소스

private struct Licenses: View {
    var body: some View {
        VStack(spacing: 0) {
            PageTop(title: "사용한 오픈소스", left: "닫기")
            ScrollView {
                Text(Self.text).font(.ui(13)).foregroundStyle(Color.sub).textSelection(.enabled).frame(maxWidth: .infinity, alignment: .leading).padding(20)
            }
        }
        .pageSheet()
    }

    private static let mit = """
    Permission is hereby granted, free of charge, to any person obtaining a copy of this software and associated documentation files (the "Software"), to deal in the Software without restriction, including without limitation the rights to use, copy, modify, merge, publish, distribute, sublicense, and/or sell copies of the Software, and to permit persons to whom the Software is furnished to do so, subject to the following conditions:

    The above copyright notice and this permission notice shall be included in all copies or substantial portions of the Software.

    THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM, OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE SOFTWARE.
    """
    private static let text = "YouTubeKit (MIT)\nCopyright (c) 2022 Alexander Eichhorn\n\n\(mit)\n\n———\n\nYouTubeKit에 함께 들어 있는 것\n• yt-dlp/ejs (Unlicense)\n• meriyah (ISC)\n• astring (MIT)\n\n가사 찾기는 LRCLIB(lrclib.net)을 사용합니다."
}

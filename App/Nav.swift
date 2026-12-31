import SoundBoxCore
import SwiftUI

struct ListRef: Hashable { let id: String? }
struct Video: Hashable { let id: String; let title: String }

enum Sheet: Identifiable, Hashable {
    case add, saveTarget, saveVideo(Video), longPress(Video), listMenu(String), sort(String), nowList, track(String, list: String?)
    case pick(Set<String>, from: String?, move: Bool), bulkSound(String), sleep, sleepDefault, sound
    case song(String), lyrics(String), lyricsFind(String), lyricsEdit(String), translate(String), queue, edit(String), cover(String), addSongs(String), licenses
    var id: Self { self }
}

/// 화면 사이의 이동과 열려 있는 창
@MainActor @Observable
final class Nav {
    var tab: Tab { didSet { if tab != oldValue { barOpen = false } } }
    var open: ListRef?
    var sheet: Sheet?
    var barOpen = false
    var playerOpen = false
    /// 재생 화면을 쓸어내린 거리
    var pull: CGFloat = 0
    /// 원을 쓸어 올려 재생 화면을 꺼내는 중인 거리
    var rise: CGFloat = 0
    /// 여러 곡 선택. nil이면 선택 중이 아니다.
    var picked: Set<String>?
    var searching = false
    /// 목록이 열리면 화면 위쪽으로 보여 줄 곡
    var focus: String?
    /// 보관함에서 보관함을 한 번 더 누른 횟수. 바뀌면 맨 위로 올라간다.
    private(set) var topTaps = 0
    var naming: Naming?
    var importing = false
    /// 가져온 음악을 넣을 목록
    @ObservationIgnored private(set) var importTo: String?
    var asking: Ask?
    private(set) var toast: Toast?
    @ObservationIgnored private var toastTask: Task<Void, Never>?

    struct Naming { let title: String; let text: String; let done: (String) -> Void }
    struct Ask { let title: String; let message: String; let button: String; var bad = false; let done: () -> Void }
    struct Toast { let id = UUID(); let text: String; let undo: (() -> Void)? }

    init(tab: Tab) { self.tab = tab }

    func say(_ text: String, undo: (() -> Void)? = nil) {
        let t = Toast(text: text, undo: undo)
        withAnimation(.easeOut(duration: 0.2)) { toast = t }
        toastTask?.cancel()
        toastTask = Task {
            try? await Task.sleep(for: .seconds(undo == nil ? 2.5 : 6))
            if !Task.isCancelled { hideToast() }
        }
    }
    func hideToast() { withAnimation(.easeOut(duration: 0.2)) { toast = nil } }

    /// 열려 있는 창을 닫은 뒤에 다음 일을 한다. 창이 닫히는 중에는 다른 창을 띄울 수 없다.
    func after(_ next: @escaping @MainActor () -> Void) {
        guard sheet != nil else { return next() }
        sheet = nil
        Task { try? await Task.sleep(for: .milliseconds(450)); next() }
    }

    func pickFiles(to list: String?) { after { [self] in importTo = list; importing = true } }

    func show(player: Bool) {
        withAnimation(.spring(duration: 0.38, bounce: 0.08)) { playerOpen = player; if player { barOpen = false; pull = 0 }; rise = 0 }
    }
    /// 재생 화면 뒤에 지금 재생 중인 플레이리스트를 깔아 둔다.
    func reveal(_ player: Player) {
        guard let id = player.queue.current else { return }
        var still = Transaction()
        still.disablesAnimations = true
        withTransaction(still) {
            if picked != nil { picked = nil }
            if searching { searching = false }
            if tab != .library { tab = .library }
            if open != player.source { open = player.source }
            focus = id
        }
    }
    /// 재생 화면을 줄이면 재생 중인 플레이리스트가 먼저 보인다.
    func shrink(_ player: Player) { reveal(player); show(player: false) }

    /// 아래 메뉴를 눌렀을 때. 목록이 열려 있으면 먼저 목록에서 나온다.
    func press(_ t: Tab, wide: Bool) {
        if t == .library, tab == .library, open == nil || wide { topTaps += 1 }
        if open != nil { close() }
        tab = t
    }
    func toggleBar() { withAnimation(.spring(duration: 0.3, bounce: 0.1)) { barOpen.toggle() } }
    func closeBar() { if barOpen { withAnimation(.easeOut(duration: 0.2)) { barOpen = false } } }
    func close() { withAnimation(.easeOut(duration: 0.25)) { open = nil; picked = nil; searching = false } }
}

extension View {
    /// 화면을 움직이면 펼쳐진 재생 바를 접는다.
    func closesBar(_ nav: Nav) -> some View {
        onScrollPhaseChange { _, phase in if phase == .interacting { nav.closeBar() } }
    }

    func nameAlert(_ naming: Binding<Nav.Naming?>) -> some View { modifier(NameAlert(naming: naming)) }
}

private struct NameAlert: ViewModifier {
    @Binding var naming: Nav.Naming?
    @State private var text = ""
    func body(content: Content) -> some View {
        content
            .onChange(of: naming != nil) { if let n = naming { text = n.text } }
            .alert(naming?.title ?? "", isPresented: Binding(get: { naming != nil }, set: { if !$0 { naming = nil } }), presenting: naming) { n in
                TextField("이름", text: $text)
                Button("취소", role: .cancel) {}
                Button("확인") {
                    let t = text.trimmingCharacters(in: .whitespacesAndNewlines)
                    if !t.isEmpty { n.done(t) }
                }
            }
    }
}

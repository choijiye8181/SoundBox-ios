import SoundBoxCore
import SwiftUI

/// 번역 자막. 가사 전체를 AI 앱에 맡기고 받은 답을 붙여 넣거나, 사람이 만든 한국어 자막을 찾는다.
/// 바꾼 내용은 바로 저장한다.
struct TranslatePage: View {
    @Environment(Nav.self) private var nav
    @Environment(Library.self) private var library
    @Environment(Downloads.self) private var downloads
    @Environment(AppSettings.self) private var settings
    let id: String
    @State private var lines: [LyricLine] = []
    @State private var message: String?
    @State private var bad = false
    @State private var busy = false
    @State private var clearing = false
    @State private var returns = 0

    var body: some View {
        @Bindable var settings = settings
        let t = library[id]
        VStack(spacing: 0) {
            PageTop(title: "번역 자막", left: "닫기")
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    Segments(items: [(.original, "원문"), (.both, "함께"), (.korean, "번역만")], value: $settings.lyricsShow)
                    step("1. 부탁하는 글을 복사해 ChatGPT나 Claude 앱에 붙여 넣으세요")
                    Pill(title: "번역 부탁 복사", symbol: "doc.on.doc", kind: .main, height: 50) {
                        UIPasteboard.general.string = Translation.request(lines)
                        say("복사했습니다. AI 앱에 붙여 넣고, 나온 답을 복사해 돌아오세요.")
                    }
                    step("2. AI가 준 답을 복사한 뒤 붙여넣기를 누르세요")
                    PasteButton(payloadType: String.self) { got in
                        let text = got.joined(separator: "\n")
                        Task { @MainActor in paste(text) }
                    }
                    .labelStyle(.titleAndIcon).buttonBorderShape(.capsule).controlSize(.large).tint(Color.action).accessibilityIdentifier("paste")
                    // 다른 앱에 다녀오면 시스템 버튼이 꺼진 모양으로 남으므로 돌아올 때마다 새로 그린다.
                    // 복사한 글이 늦게 잡히는 때가 있어 잠시 뒤 한 번 더 그린다.
                    .id(returns)
                    .onReceive(NotificationCenter.default.publisher(for: UIApplication.didBecomeActiveNotification)) { _ in
                        returns += 1
                        Task { try? await Task.sleep(for: .milliseconds(600)); returns += 1 }
                    }
                    if let message { Text(message).font(.ui(15, .bold)).foregroundStyle(bad ? Color.bad : .good).accessibilityIdentifier("translate-message") }
                    if t?.isLocal == false, lines.contains(where: { $0.ms >= 0 }) {
                        Pill(title: busy ? "찾는 중" : "유튜브 한국어 자막 찾기", symbol: "captions.bubble") { find() }.disabled(busy).padding(.top, 8)
                        Text("사람이 만든 한국어 자막이 있는 영상이면 그것을 번역으로 넣습니다.").font(.ui(13)).foregroundStyle(Color.sub)
                    }
                    Text("줄마다 고치기").font(.ui(18, .bold)).padding(.top, 14).accessibilityAddTraits(.isHeader)
                    LazyVStack(alignment: .leading, spacing: 14) {
                        ForEach(lines.indices, id: \.self) { i in
                            if !lines[i].text.isEmpty {
                                VStack(alignment: .leading, spacing: 4) {
                                    Text(lines[i].text).font(.ui(14)).foregroundStyle(Color.sub)
                                    TextField("번역 없음", text: Binding(get: { lines.indices.contains(i) ? lines[i].ko ?? "" : "" }, set: { if lines.indices.contains(i) { lines[i].ko = $0.isEmpty ? nil : $0 } }), axis: .vertical)
                                        .font(.ui(16)).padding(.horizontal, 12).padding(.vertical, 10)
                                        .background(Color.soft, in: RoundedRectangle(cornerRadius: 10))
                                        .accessibilityLabel("번역, \(lines[i].text)")
                                }
                            }
                        }
                    }
                    if lines.contains(where: { $0.ko != nil }) { Pill(title: "번역 모두 지우기", kind: .bad) { clearing = true }.padding(.top, 10) }
                }
                .padding(20)
            }
            .scrollDismissesKeyboard(.interactively)
        }
        .pageSheet()
        .onAppear { library.loadLyrics(id); lines = library.lyrics[id]?.lines ?? [] }
        .onDisappear(perform: save)
        .confirmationDialog("이 곡의 번역을 모두 지울까요?", isPresented: $clearing, titleVisibility: .visible) {
            Button("지우기", role: .destructive) { for i in lines.indices { lines[i].ko = nil }; save(); say("번역을 지웠습니다") }
        }
    }

    private func step(_ s: String) -> some View { Text(s).font(.ui(15, .bold)).padding(.top, 8).fixedSize(horizontal: false, vertical: true) }
    private func say(_ s: String, bad: Bool = false) { message = s; self.bad = bad }

    private func save() {
        guard var l = library.lyrics[id], l.lines != lines else { return }
        l.lines = lines
        library.setLyrics(l, id)
    }

    private func paste(_ text: String) {
        let r = Translation.apply(text, to: lines)
        if r.matched == 0 { say("가사와 짝이 맞는 줄이 없습니다. AI의 답 전체를 복사했는지 확인해 주세요.", bad: true) }
        else if r.changed == 0 { say("아직 번역되지 않은 글입니다. AI가 준 답을 복사해 주세요.", bad: true) }
        else { take(r) }
    }

    private func take(_ r: Translation.Result) {
        lines = r.lines; save()
        if settings.lyricsShow == .original { settings.lyricsShow = .both }
        say(r.matched == r.total ? "\(r.total)줄에 번역을 모두 넣었습니다." : "\(r.total)줄 중 \(r.matched)줄에 번역을 넣었습니다. 빈 줄은 아래에서 직접 적을 수 있습니다.")
    }

    private func find() {
        busy = true; message = nil
        Task {
            let r = await downloads.korean(id).map { Translation.merge($0, into: lines) }
            busy = false
            if let r, r.changed > 0 { take(r) } else { say("이 영상에서 한국어 자막을 찾지 못했습니다. 위의 방법으로 번역해 주세요.", bad: true) }
        }
    }
}

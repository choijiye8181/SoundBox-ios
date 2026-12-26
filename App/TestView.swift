import SoundBoxCore
import SwiftUI

extension Color {
    static let brand = Color(red: 0.761, green: 0.255, blue: 0.047)
    static let ink = Color(red: 0.106, green: 0.082, blue: 0.071)
    static let sub = Color(red: 0.420, green: 0.373, blue: 0.345)
    static let soft = Color(red: 0.965, green: 0.945, blue: 0.933)
    static let deep = Color(red: 0.169, green: 0.067, blue: 0.039)
    static let okGreen = Color(red: 0.122, green: 0.478, blue: 0.302)
    static let bad = Color(red: 0.706, green: 0.137, blue: 0.094)
}

struct TestView: View {
    @StateObject private var model = SaveModel()
    @StateObject private var player = Player()
    @FocusState private var typing: Bool
    @State private var copied = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                Text("저장 시험").font(.system(size: 32, weight: .heavy))
                Text("유튜브 링크의 소리를 이 아이폰에 저장하고 재생해 봅니다.")
                    .font(.system(size: 15)).foregroundStyle(Color.sub).padding(.top, 4)
                input.padding(.top, 20)
                saveButton.padding(.top, 12)
                Divider().padding(.vertical, 16)
                steps
                if player.ready { PlayerCard(player: player).padding(.top, 20) }
                if let p = player.problem { Text(p).font(.system(size: 14)).foregroundStyle(Color.bad).padding(.top, 12) }
                if !model.log.isEmpty { logView.padding(.top, 16) }
            }
            .padding(20)
        }
        .scrollDismissesKeyboard(.interactively)
        .foregroundStyle(Color.ink)
        .background(Color.white)
        .tint(.brand)
        .task { await player.loadLatest() }
    }

    private var input: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("유튜브 링크").font(.system(size: 14, weight: .bold))
            HStack(spacing: 8) {
                TextField("https://youtu.be/…", text: $model.link)
                    .keyboardType(.URL).textInputAutocapitalization(.never).autocorrectionDisabled()
                    .submitLabel(.done).focused($typing)
                    .accessibilityLabel("유튜브 링크")
                    .padding(.horizontal, 14).frame(height: 52)
                    .overlay(RoundedRectangle(cornerRadius: 14).stroke(Color.sub, lineWidth: 1.5))
                PasteButton(payloadType: String.self) { items in
                    guard let text = items.first else { return }
                    Task { @MainActor in model.link = text.trimmingCharacters(in: .whitespacesAndNewlines) }
                }
                .labelStyle(.titleOnly).buttonBorderShape(.roundedRectangle(radius: 14)).controlSize(.large)
            }
        }
    }

    private var saveButton: some View {
        Button {
            typing = false; copied = false
            model.busy ? model.cancel() : model.start(player: player)
        } label: {
            Label(model.busy ? "취소" : "소리 저장", systemImage: model.busy ? "xmark" : "arrow.down.to.line")
                .font(.system(size: 17, weight: .bold)).frame(maxWidth: .infinity).frame(height: 54)
                .background(model.busy ? Color.soft : Color.brand, in: Capsule())
                .foregroundStyle(model.busy ? Color.ink : Color.white)
        }
        .disabled(!model.busy && model.link.isEmpty)
        .opacity(!model.busy && model.link.isEmpty ? 0.45 : 1)
    }

    // MARK: 진행 단계

    private enum Mark { case wait, now, ok, bad }

    private var steps: some View {
        VStack(alignment: .leading, spacing: 18) {
            let name = model.info.map { [$0.title, $0.artist].filter { !$0.isEmpty }.joined(separator: " · ") }
            switch model.step {
            case .idle:
                row(1, "영상 정보 찾기", "링크를 넣고 소리 저장을 누르세요", .wait)
                row(2, "소리 받기", "M4A 파일로 저장합니다", .wait)
                row(3, "재생 확인", "저장한 소리를 들어 봅니다", .wait)
            case .finding:
                row(1, "영상 정보 찾기", name ?? "찾는 중입니다", .now)
                row(2, "소리 받기", "기다리는 중", .wait)
                row(3, "재생 확인", "기다리는 중", .wait)
            case .waiting(let s):
                row(1, "영상 정보 찾기", name ?? "", .ok)
                row(2, "소리 받기", "유튜브가 파일을 열어 줄 때까지 \(s)초 기다립니다", .now)
                row(3, "재생 확인", "기다리는 중", .wait)
            case .receiving(let p):
                row(1, "영상 정보 찾기", name ?? "", .ok)
                row(2, "소리 받기", "받는 중 \(Int(p * 100))%", .now, progress: p)
                row(3, "재생 확인", "기다리는 중", .wait)
            case .finishing:
                row(1, "영상 정보 찾기", name ?? "", .ok)
                row(2, "소리 받기", "제목과 커버를 넣는 중", .now)
                row(3, "재생 확인", "기다리는 중", .wait)
            case .done:
                row(1, "영상 정보 찾기", name ?? "", .ok)
                row(2, "소리 받기", "M4A 파일로 저장했습니다", .ok)
                row(3, "재생 확인", "아래에서 들어 보고, 화면을 잠가도 이어지는지 확인하세요", .now)
            case .failed(let why):
                row(1, "영상 정보 찾기", model.stage == 0 ? why : name ?? "", model.stage == 0 ? .bad : .ok)
                row(2, "소리 받기", model.stage == 1 ? why : "시작하지 못했습니다", model.stage == 1 ? .bad : .wait)
                row(3, "재생 확인", "시작하지 못했습니다", .wait)
            }
        }
    }

    private func row(_ n: Int, _ title: String, _ detail: String, _ mark: Mark, progress: Double? = nil) -> some View {
        HStack(alignment: .top, spacing: 14) {
            ZStack {
                Circle().fill(mark == .ok ? Color.okGreen : mark == .now ? .brand : mark == .bad ? .bad : .soft)
                switch mark {
                case .ok: Image(systemName: "checkmark").font(.system(size: 14, weight: .bold)).accessibilityLabel("완료")
                case .bad: Image(systemName: "xmark").font(.system(size: 14, weight: .bold)).accessibilityLabel("실패")
                default: Text("\(n)").font(.system(size: 15, weight: .bold))
                }
            }
            .foregroundStyle(mark == .wait ? Color.sub : .white).frame(width: 32, height: 32)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.system(size: 16, weight: .bold))
                Text(detail).font(.system(size: 14)).foregroundStyle(mark == .bad ? Color.bad : .sub)
                if let progress { ProgressView(value: progress).padding(.top, 4) }
            }
        }
        .accessibilityElement(children: .combine)
    }

    // MARK: 기록

    private var logView: some View {
        VStack(alignment: .leading, spacing: 8) {
            Button {
                UIPasteboard.general.string = model.log.joined(separator: "\n"); copied = true
            } label: {
                Label(copied ? "복사했습니다" : "기록 복사", systemImage: copied ? "checkmark" : "doc.on.doc")
                    .font(.system(size: 15, weight: .bold)).frame(maxWidth: .infinity).frame(height: 44)
            }
            Text(model.log.joined(separator: "\n"))
                .font(.system(size: 13)).foregroundStyle(Color.sub).textSelection(.enabled)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(14).background(Color.soft, in: RoundedRectangle(cornerRadius: 14))
        }
    }
}

private struct PlayerCard: View {
    @ObservedObject var player: Player
    @State private var drag: Double?

    var body: some View {
        VStack(spacing: 6) {
            HStack(spacing: 12) {
                Group {
                    if let c = player.cover { Image(uiImage: c).resizable().scaledToFill() }
                    else { ZStack { Color.brand; Image(systemName: "music.note").font(.system(size: 26)) } }
                }
                .frame(width: 64, height: 64).clipShape(RoundedRectangle(cornerRadius: 10)).accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text(player.title).font(.system(size: 17, weight: .bold)).lineLimit(2)
                    if !player.artist.isEmpty { Text(player.artist).font(.system(size: 14)).opacity(0.8).lineLimit(1) }
                }
                Spacer(minLength: 0)
                Button { player.toggle() } label: {
                    Image(systemName: player.playing ? "pause.fill" : "play.fill").font(.system(size: 22))
                        .frame(width: 56, height: 56).background(.white, in: Circle()).foregroundStyle(Color.deep)
                }
                .accessibilityLabel(player.playing ? "일시정지" : "재생")
            }
            bar
            HStack {
                Text(clock(drag ?? player.time)); Spacer(); Text(clock(player.duration))
            }
            .font(.system(size: 13)).monospacedDigit().opacity(0.8)
        }
        .foregroundStyle(.white).padding(16)
        .background(Color.deep, in: RoundedRectangle(cornerRadius: 22))
    }

    /// 막대 10, 손잡이 24, 터치 영역 48
    private var bar: some View {
        GeometryReader { g in
            let width = max(1, g.size.width - 24)
            let at = player.duration > 0 ? (drag ?? player.time) / player.duration : 0
            ZStack(alignment: .leading) {
                Capsule().fill(.white.opacity(0.25)).frame(height: 10)
                Capsule().fill(Color(red: 1, green: 0.604, blue: 0.384)).frame(width: width * at + 12, height: 10)
                Circle().fill(.white).frame(width: 24, height: 24).offset(x: width * at)
            }
            .frame(height: 48).contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 0)
                .onChanged { drag = min(1, max(0, ($0.location.x - 12) / width)) * player.duration }
                .onEnded { _ in if let drag { player.seek(drag) }; drag = nil })
        }
        .frame(height: 48)
        .accessibilityElement().accessibilityLabel("재생 위치").accessibilityValue(clock(player.time))
        .accessibilityAdjustableAction { player.seek(player.time + ($0 == .increment ? 10 : -10)) }
    }
}

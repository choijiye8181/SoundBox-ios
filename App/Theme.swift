import SoundBoxCore
import SwiftUI

/// 밝을 때는 안개 블루, 폰이 다크 모드면 밤
extension Color {
    private static func pair(_ light: UInt32, _ dark: UInt32) -> Color {
        Color(UIColor { t in
            let h = t.userInterfaceStyle == .dark ? dark : light
            return UIColor(red: CGFloat(h >> 16 & 255) / 255, green: CGFloat(h >> 8 & 255) / 255, blue: CGFloat(h & 255) / 255, alpha: 1)
        })
    }
    static let page = pair(0xF2F5F7, 0x1A1D20)
    static let surface = pair(0xFBFCFD, 0x24282C)
    static let soft = pair(0xE4EAEE, 0x30363B)
    static let ink = pair(0x232C33, 0xDDE2E5)
    static let sub = pair(0x56636D, 0xA2ACB3)
    static let line = pair(0xD9E1E6, 0x343A40)
    static let accent = pair(0x336080, 0x9CC0D3)
    static let action = pair(0x3F6B89, 0x42697F)
    static let tinted = pair(0xD6E3EB, 0x2F414C)
    static let tintedText = pair(0x3C4C57, 0xC3D0D8)
    static let mid = pair(0xA3BCCB, 0x6F8D9D)
    static let bar = pair(0x3F6B89, 0x9CC0D3)
    static let segment = pair(0xFFFFFF, 0x4A5963)
    static let picked = pair(0x2C3E4B, 0x42697F)
    /// 재생 바와 재생 화면
    static let deep = pair(0x2C3E4B, 0x2C363D)
    static let deepButton = pair(0x40576A, 0x3E4B54)
    static let deepText = pair(0xC6D5DF, 0xB9C6CE)
    static let deepTrack = pair(0x4B6275, 0x4A5963)
    static let deepFill = pair(0xA5C8DC, 0x9CC0D3)
    static let good = pair(0x3B7356, 0x8CC4A5)
    static let bad = pair(0xA4463D, 0xE59E95)
    static let badFill = Color(red: 0.643, green: 0.275, blue: 0.239)
    static let badTint = pair(0xF3E1DE, 0x46302F)
    /// 꺼진 셔플과 반복
    static let off = pair(0x8794A0, 0x77828A)
    /// 커버 위를 덮어 가사가 읽히게 하는 색
    static let veil = Color(red: 0.10, green: 0.11, blue: 0.13)
    static let light = Color(red: 0.969, green: 0.976, blue: 0.980)
}

extension Font {
    static func ui(_ size: CGFloat, _ weight: Font.Weight = .regular) -> Font { .system(size: size, weight: weight) }
}

/// 누르면 살짝 흐려지는 버튼
struct Press: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.contentShape(Rectangle()).opacity(configuration.isPressed ? 0.6 : 1)
    }
}

struct IconButton: View {
    let symbol: String
    let label: String
    var size: CGFloat = 20
    let action: () -> Void
    var body: some View {
        Button(action: action) { Image(systemName: symbol).font(.ui(size, .semibold)).frame(width: 44, height: 44) }
            .buttonStyle(Press()).accessibilityLabel(label)
    }
}

struct Pill: View {
    enum Kind { case main, soft, deep, bad }
    let title: String
    var symbol: String?
    var kind = Kind.soft
    var height: CGFloat = 44
    var wide = true
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 8) {
                if let symbol { Image(systemName: symbol).font(.ui(height > 50 ? 17 : 14, .semibold)) }
                Text(title).font(.ui(height > 50 ? 17 : 15, .bold)).lineLimit(1).minimumScaleFactor(0.8)
            }
            .padding(.horizontal, 16).frame(maxWidth: wide ? .infinity : nil).frame(height: height)
            .foregroundStyle(kind == .main || kind == .deep ? Color.light : kind == .bad ? .bad : .ink)
            .background(kind == .main ? Color.action : kind == .deep ? .deepButton : kind == .bad ? .badTint : .soft, in: Capsule())
        }
        .buttonStyle(Press())
    }
}

/// 커버. 화면에 맞는 크기로 줄여 읽어 스크롤이 끊기지 않게 한다.
struct Cover: View {
    let id: String?
    let size: CGFloat
    var radius: CGFloat = 8
    @Environment(\.displayScale) private var scale
    @State private var image: UIImage?
    @State private var shown: String?
    private struct Key: Equatable { let id: String?; let count: Int }

    var body: some View {
        let ready = image ?? id.flatMap { Covers.cached($0, size * scale) }
        ZStack {
            if let ready { Image(uiImage: ready).resizable().scaledToFill() }
            else { Color.tinted; Image(systemName: "music.note").font(.ui(size * 0.36)).foregroundStyle(Color.mid) }
        }
        .frame(width: size, height: size).clipShape(RoundedRectangle(cornerRadius: radius)).accessibilityHidden(true)
        .task(id: Key(id: id, count: CoverClock.shared.count)) {
            // 커버만 바뀐 때는 새 커버를 읽을 때까지 앞의 것을 그대로 둔다.
            if shown != id { image = nil; shown = id }
            if let id { image = await Covers.load(id, size * scale) }
        }
    }
}

/// 전체 곡은 최근 네 곡을 모아서, 플레이리스트는 첫 곡의 커버를 보여 준다.
struct ListCover: View {
    let tracks: [Track]
    var mosaic = false
    let size: CGFloat
    var radius: CGFloat = 14

    var body: some View {
        if mosaic && tracks.count >= 4 {
            let half = size / 2
            VStack(spacing: 0) {
                HStack(spacing: 0) { Cover(id: tracks[0].id, size: half, radius: 0); Cover(id: tracks[1].id, size: half, radius: 0) }
                HStack(spacing: 0) { Cover(id: tracks[2].id, size: half, radius: 0); Cover(id: tracks[3].id, size: half, radius: 0) }
            }
            .clipShape(RoundedRectangle(cornerRadius: radius))
        } else { Cover(id: tracks.first?.id, size: size, radius: radius) }
    }
}

/// 굵은 막대. 막대 10, 손잡이 24, 터치 영역 48
struct Slide: View {
    let value: Double
    let range: ClosedRange<Double>
    var step: Double?
    var dark = false
    let label: String
    let spoken: String
    var changing: ((Double) -> Void)?
    let done: (Double) -> Void
    @State private var drag: Double?

    var body: some View {
        GeometryReader { g in
            let width = max(1, g.size.width - 24), span = max(range.upperBound - range.lowerBound, 0.001)
            let at = min(1, max(0, ((drag ?? value) - range.lowerBound) / span))
            ZStack(alignment: .leading) {
                Capsule().fill(dark ? Color.deepTrack : .soft).frame(height: 10)
                Capsule().fill(dark ? Color.deepFill : .bar).frame(width: width * at + 12, height: 10)
                Circle().fill(dark ? Color.light : .bar).frame(width: 24, height: 24)
                    .shadow(color: .black.opacity(0.25), radius: 3, y: 1).offset(x: width * at)
            }
            .frame(height: 48).contentShape(Rectangle())
            // 위아래 스크롤이나 좌우 메뉴 넘기기보다 막대가 먼저다.
            .highPriorityGesture(DragGesture(minimumDistance: 0)
                .onChanged {
                    var v = range.lowerBound + min(1, max(0, ($0.location.x - 12) / width)) * span
                    if let step { v = (v / step).rounded() * step }
                    if v != drag { drag = v; changing?(v) }
                }
                .onEnded { _ in if let drag { done(drag) }; drag = nil })
        }
        .frame(height: 48)
        .accessibilityElement().accessibilityLabel(label).accessibilityValue(spoken)
        .accessibilityAdjustableAction { d in
            let by = step ?? 10
            done(min(range.upperBound, max(range.lowerBound, value + (d == .increment ? by : -by))))
        }
    }
}

struct Segments<T: Hashable>: View {
    let items: [(T, String)]
    @Binding var value: T
    var body: some View {
        HStack(spacing: 4) {
            ForEach(items, id: \.0) { item in
                Button { withAnimation(.easeOut(duration: 0.15)) { value = item.0 } } label: {
                    Text(item.1).font(.ui(15, value == item.0 ? .bold : .medium)).foregroundStyle(Color.ink)
                        .frame(maxWidth: .infinity).frame(height: 44)
                        .background(value == item.0 ? Color.segment : .clear, in: RoundedRectangle(cornerRadius: 12))
                }
                .buttonStyle(Press()).accessibilityAddTraits(value == item.0 ? .isSelected : [])
            }
        }
        .padding(4).background(Color.soft, in: RoundedRectangle(cornerRadius: 16))
    }
}

/// 아래에서 올라오는 창. 내용만큼만 높아진다.
struct SheetFrame<Content: View>: View {
    let title: String
    @ViewBuilder let content: Content
    @Environment(\.dismiss) private var dismiss
    @State private var height: CGFloat = 300

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                HStack {
                    Text(title).font(.ui(22, .bold)).lineLimit(2).accessibilityAddTraits(.isHeader)
                    Spacer()
                    IconButton(symbol: "xmark", label: "닫기", size: 17) { dismiss() }.foregroundStyle(Color.sub).padding(.trailing, -12)
                }
                .padding(.bottom, 8)
                content
            }
            .padding(.horizontal, 20).padding(.top, 22).padding(.bottom, 16)
            .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { height = $0 }
        }
        .scrollBounceBehavior(.basedOnSize)
        .foregroundStyle(Color.ink)
        .presentationDetents([.height(height)])
        .presentationCornerRadius(28).presentationBackground(Color.surface)
    }
}

/// 길면 옆으로 천천히 흐르고, 다 보이면 그대로 있는 한 줄
struct Marquee: View {
    let text: String
    let font: Font
    var gap: CGFloat = 48
    @Environment(\.accessibilityReduceMotion) private var calm
    @State private var room: CGFloat = 0
    @State private var long: CGFloat = 0
    @State private var go = false

    var body: some View {
        let flows = !calm && room > 0 && long > room + 1
        Text(text).font(font).lineLimit(1).opacity(flows ? 0 : 1)
            .frame(maxWidth: .infinity, alignment: .leading)
            .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { room = $0 }
            .background(alignment: .leading) {
                Text(text).font(font).lineLimit(1).fixedSize().hidden().accessibilityHidden(true)
                    .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { long = $0 }
            }
            .overlay(alignment: .leading) {
                if flows {
                    Color.clear.overlay(alignment: .leading) {
                        HStack(spacing: gap) { Text(text); Text(text) }.font(font).lineLimit(1).fixedSize()
                            .offset(x: go ? -(long + gap) : 0)
                            .animation(go ? .linear(duration: (long + gap) / 30).delay(1.5).repeatForever(autoreverses: false) : nil, value: go)
                    }
                    .clipped()
                    .mask(LinearGradient(stops: [.init(color: .black, location: 0.9), .init(color: .clear, location: 1)], startPoint: .leading, endPoint: .trailing))
                    .accessibilityHidden(true)
                    // 화면이 다 열린 뒤에 흐르기 시작한다.
                    .task(id: "\(text) \(long)") { go = false; try? await Task.sleep(for: .milliseconds(700)); if !Task.isCancelled { go = true } }
                }
            }
            .accessibilityElement(children: .ignore).accessibilityLabel(text).accessibilityAddTraits(.isStaticText)
    }
}

struct MenuRow: View {
    let symbol: String
    let title: String
    var sub: String?
    var bad = false
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            HStack(spacing: 14) {
                Image(systemName: symbol).font(.ui(18, .medium)).frame(width: 44, height: 44)
                    .background(Color.soft, in: RoundedRectangle(cornerRadius: 12))
                VStack(alignment: .leading, spacing: 1) {
                    Text(title).font(.ui(16, .semibold))
                    if let sub { Text(sub).font(.ui(13)).foregroundStyle(Color.sub) }
                }
                Spacer(minLength: 0)
            }
            .foregroundStyle(bad ? Color.bad : .ink).frame(minHeight: 60)
        }
        .buttonStyle(Press())
    }
}

/// 재생 중인 곡과 목록에 붙는 표시
struct NowBadge: View {
    let playing: Bool
    var body: some View {
        HStack(spacing: 4) {
            Image(systemName: playing ? "speaker.wave.2.fill" : "pause.fill").font(.ui(10, .bold))
            Text(playing ? "재생 중" : "멈춤").font(.ui(12, .bold))
        }
        .lineLimit(1).fixedSize()
        .foregroundStyle(Color.light).padding(.horizontal, 9).frame(height: 24).background(Color.action, in: Capsule())
        .accessibilityHidden(true)
    }
}

/// 재생 중인 곡을 둘러싸는 색 테두리
struct NowFrame: View {
    var body: some View { RoundedRectangle(cornerRadius: 14).fill(Color.tinted).strokeBorder(Color.accent, lineWidth: 2) }
}

/// 곡 한 줄
struct TrackRow<Trailing: View>: View {
    let track: Track
    var cover: CGFloat = 52
    var now = false
    /// 지금 보는 목록에서 재생 중인 곡이면 재생 중(true)이나 멈춤(false)
    var state: Bool?
    @ViewBuilder let trailing: Trailing
    var body: some View {
        HStack(spacing: 12) {
            Cover(id: track.id, size: cover)
            VStack(alignment: .leading, spacing: 1) {
                Text(track.title).font(.ui(16, now ? .bold : .medium)).foregroundStyle(now ? Color.accent : .ink).lineLimit(1)
                Text(track.detail).font(.ui(13)).foregroundStyle(Color.sub).lineLimit(1)
            }
            .accessibilityElement(children: .combine)
            .accessibilityValue(state.map { $0 ? "재생 중" : "멈춤" } ?? "")
            Spacer(minLength: 0)
            if let state { NowBadge(playing: state) }
            trailing
        }
        .contentShape(Rectangle())
    }
}

/// 결과를 가리지 않게 키보드를 내린다.
@MainActor func hideKeyboard() { UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil) }

struct Field: View {
    let title: String
    @Binding var text: String
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title).font(.ui(14, .bold))
            TextField("", text: $text).font(.ui(16)).padding(.horizontal, 16).frame(height: 50)
                .background(Color.surface, in: RoundedRectangle(cornerRadius: 14))
                .overlay(RoundedRectangle(cornerRadius: 14).stroke(Color.sub.opacity(0.8)))
                .accessibilityLabel(title)
        }
    }
}

struct Notice: View {
    let text: String
    var body: some View {
        Text(text).font(.ui(14)).foregroundStyle(Color.tintedText).frame(maxWidth: .infinity, alignment: .leading)
            .padding(16).background(Color.tinted, in: RoundedRectangle(cornerRadius: 16))
    }
}

func decibel(_ v: Double, digits: Int = 1) -> String {
    let s = String(format: "%.\(digits)f", abs(v))
    return (Double(s) == 0 ? "" : v < 0 ? "−" : "+") + s + " dB"
}

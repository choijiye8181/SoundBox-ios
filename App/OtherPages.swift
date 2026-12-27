import SoundBoxCore
import SwiftUI

struct DownloadsPage: View {
    @Environment(Downloads.self) private var downloads
    @Environment(Nav.self) private var nav

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                HStack {
                    Text("다운로드").font(.ui(32, .heavy)).accessibilityAddTraits(.isHeader).accessibilityIdentifier("page-downloads")
                    Spacer()
                    if downloads.jobs.contains(where: { !$0.active }) {
                        Button("끝난 항목 지우기") { withAnimation { downloads.clearFinished() } }.font(.ui(14, .bold)).foregroundStyle(Color.accent).frame(minHeight: 44)
                    }
                }
                .padding(.top, 6)
                Text(downloads.jobs.isEmpty ? "저장한 곡이 여기에 차례로 나타납니다." : "저장이 끝나면 보관함에 바로 나타납니다.").font(.ui(14)).foregroundStyle(Color.sub).padding(.bottom, 14)
                ForEach(downloads.jobs.sorted { $0.active && !$1.active }) { JobRow(job: $0) }
                if downloads.jobs.isEmpty { Pill(title: "탐색으로 가기", symbol: "magnifyingglass", kind: .main) { nav.tab = .browse } }
            }
            .padding(.horizontal, 20).padding(.bottom, 120)
        }
        .closesBar(nav)
    }
}

private struct JobRow: View {
    @Environment(Downloads.self) private var downloads
    let job: Downloads.Job

    var body: some View {
        HStack(spacing: 12) {
            Group {
                if case .done = job.state { Cover(id: job.id, size: 56) }
                else {
                    AsyncImage(url: URL(string: "https://i.ytimg.com/vi/\(job.id)/mqdefault.jpg")) { $0.resizable().scaledToFill() } placeholder: { Color.tinted }
                        .frame(width: 56, height: 56).clipShape(RoundedRectangle(cornerRadius: 8)).accessibilityHidden(true)
                }
            }
            VStack(alignment: .leading, spacing: 2) {
                Text(job.title).font(.ui(16, .medium)).lineLimit(1)
                Text(text.0).font(.ui(13)).foregroundStyle(text.1).monospacedDigit()
                if case .receiving(let p) = job.state { ProgressView(value: p).tint(Color.bar).padding(.top, 4) }
            }
            Spacer(minLength: 0)
            switch job.state {
            case .done: Image(systemName: "checkmark").font(.ui(17, .semibold)).foregroundStyle(Color.good).frame(width: 44).accessibilityLabel("완료")
            case .failed:
                Pill(title: "다시 시도", wide: false) { downloads.retry(job.id) }
                IconButton(symbol: "xmark", label: "\(job.title) 지우기", size: 15) { downloads.cancel(job.id) }.foregroundStyle(Color.sub).padding(.horizontal, -8)
            default: IconButton(symbol: "xmark", label: "\(job.title) 취소", size: 16) { downloads.cancel(job.id) }.foregroundStyle(Color.sub)
            }
        }
        .padding(.vertical, 12).overlay(alignment: .bottom) { Color.line.frame(height: 1) }
    }

    private var text: (String, Color) {
        let kind = job.video == true ? "동영상 · " : "음악 파일 · "
        return switch job.state {
        case .waiting: (kind + "대기 중", .sub)
        case .finding: (kind + "찾는 중 · 15초쯤 걸립니다", .accent)
        case .opening(let s): (kind + "유튜브가 열어 줄 때까지 \(s)초", .accent)
        case .receiving(let p): (kind + "받는 중 \(Int(p * 100))%", .accent)
        case .finishing: (kind + "마무리하는 중", .accent)
        case .done(let s): (kind + s, .sub)
        case .failed(let s): (s, .bad)
        }
    }
}

struct SettingsPage: View {
    @Environment(AppSettings.self) private var settings
    @Environment(Library.self) private var library
    @Environment(Downloads.self) private var downloads
    @Environment(Nav.self) private var nav
    @State private var used = 0
    @State private var temp = 0

    var body: some View {
        @Bindable var settings = settings
        let films = library.data.recent.filter(\.hasVideo).count
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                Text("설정").font(.ui(32, .heavy)).padding(.top, 6).accessibilityAddTraits(.isHeader).accessibilityIdentifier("page-settings")
                head("저장", first: true)
                toggle("와이파이에서만 저장", "모바일 데이터일 때는 저장 전에 물어봅니다", $settings.wifiOnly)
                go("저장할 플레이리스트", value: library.data.playlist(settings.saveTo)?.name ?? "전체 곡만") { nav.sheet = .saveTarget }
                choice("저장 방식") {
                    Segments(items: [(false, "음악 파일"), (true, "동영상")], value: $settings.saveVideo)
                    Text("동영상은 재생 화면에서 커버 대신 영상이 나옵니다. 4분 곡 기준 음악 파일은 약 4MB, 동영상은 약 25MB입니다.").font(.ui(13)).foregroundStyle(Color.sub)
                }
                head("재생과 소리")
                go("소리 맞추기", "곡마다 다른 소리 크기를 일정하게", value: settings.loudOn ? AppSettings.targets.first { $0.0 == settings.loudTarget }?.1 ?? "" : "꺼짐") { nav.sheet = .sound }
                toggle("듣던 곡 기억하기", "앱을 다시 켜면 듣던 위치부터", $settings.remember)
                go("취침 타이머 기본 시간", value: "\(settings.sleepMinutes)분") { nav.sheet = .sleepDefault }
                head("화면과 가사")
                choice("시작 화면") { Segments(items: [(Tab.browse, "탐색"), (Tab.library, "보관함")], value: $settings.startTab) }
                toggle("커버 위 가사 표시", nil, $settings.lyricsOn)
                choice("가사 글자 크기") { Segments(items: [(0.85, "작게"), (1.0, "보통"), (1.2, "크게")], value: $settings.lyricsScale) }
                head("앱 관리")
                plain("저장 공간", "음악 \(library.data.count - films)곡, 동영상 \(films)곡") { Text(size(used)).foregroundStyle(Color.sub) }
                plain("임시 파일 비우기", nil) {
                    Pill(title: "\(size(temp)) 비우기", wide: false) {
                        guard downloads.activeCount == 0 else { return nav.say("저장이 끝난 뒤에 비울 수 있습니다") }
                        for u in (try? FileManager.default.contentsOfDirectory(at: .temporaryDirectory, includingPropertiesForKeys: nil)) ?? [] { try? FileManager.default.removeItem(at: u) }
                        count()
                    }
                }
                go("저장 기록 복사", "저장이 안 될 때 복사해서 알려 주세요", value: "") {
                    let v = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "?"
                    UIPasteboard.general.string = (["SoundBox \(v), iOS \(UIDevice.current.systemVersion)"] + downloads.log).joined(separator: "\n")
                    nav.say("저장 기록을 복사했습니다")
                }
                plain("앱 버전", "유튜브 저장이 막히면 새 버전을 설치해 주세요") {
                    Text(Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "").foregroundStyle(Color.sub)
                }
                go("사용한 오픈소스", value: "") { nav.sheet = .licenses }
            }
            .padding(.horizontal, 20).padding(.bottom, 130)
        }
        .closesBar(nav)
        .onChange(of: nav.tab, initial: true) { if nav.tab == .settings { count() } }
    }

    private func count() {
        Task {
            let (a, b) = await Task.detached { (Files.size(Files.music) + Files.size(Files.data), Files.size(.temporaryDirectory)) }.value
            used = a; temp = b
        }
    }
    private func size(_ b: Int) -> String { ByteCountFormatter.string(fromByteCount: Int64(b), countStyle: .file) }

    private func head(_ t: String, first: Bool = false) -> some View {
        Text(t).font(.ui(14, .bold)).foregroundStyle(Color.accent).padding(.top, first ? 16 : 26).padding(.bottom, 4).accessibilityAddTraits(.isHeader)
    }

    private func plain<V: View>(_ t: String, _ sub: String?, @ViewBuilder _ right: () -> V) -> some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 0) {
                Text(t).font(.ui(16, .medium))
                if let sub { Text(sub).font(.ui(13)).foregroundStyle(Color.sub) }
            }
            Spacer(minLength: 0)
            right().font(.ui(15))
        }
        .frame(minHeight: 58).contentShape(Rectangle()).overlay(alignment: .bottom) { Color.line.frame(height: 1) }
    }

    private func go(_ t: String, _ sub: String? = nil, value: String, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            plain(t, sub) {
                HStack(spacing: 10) { Text(value).lineLimit(1); Image(systemName: "chevron.right").font(.ui(14, .semibold)) }.foregroundStyle(Color.sub)
            }
        }
        .buttonStyle(Press())
    }

    private func toggle(_ t: String, _ sub: String?, _ on: Binding<Bool>) -> some View {
        Toggle(isOn: on) {
            VStack(alignment: .leading, spacing: 0) {
                Text(t).font(.ui(16, .medium))
                if let sub { Text(sub).font(.ui(13)).foregroundStyle(Color.sub) }
            }
        }
        .tint(Color.action).frame(minHeight: 58).padding(.trailing, 2).overlay(alignment: .bottom) { Color.line.frame(height: 1) }
    }

    private func choice<V: View>(_ t: String, @ViewBuilder _ v: () -> V) -> some View {
        VStack(alignment: .leading, spacing: 8) { Text(t).font(.ui(16, .medium)); v() }
            .padding(.top, 10).padding(.bottom, 12).overlay(alignment: .bottom) { Color.line.frame(height: 1) }
    }
}

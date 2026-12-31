import SoundBoxCore
import SwiftUI

/// 화면이 얼마나 자주 멈추는지 센다. 시험할 때만 켜진다.
struct FrameWatchView: View {
    var body: some View {
        #if DEBUG
        if ProcessInfo.processInfo.arguments.contains("-frames") { FrameLabel() }
        if ProcessInfo.processInfo.arguments.contains("-rise") { HalfRisen() }
        #endif
    }
}

/// 화면 시험에서 어두운 화면을 켠다. 평소에는 폰의 설정을 따른다.
struct DemoLook: ViewModifier {
    func body(content: Content) -> some View {
        #if DEBUG
        content.preferredColorScheme(ProcessInfo.processInfo.arguments.contains("-dark") ? .dark : nil)
        #else
        content
        #endif
    }
}

#if DEBUG
import AVFoundation

/// 화면 시험용 자료. 실제 보관함과 다른 폴더를 쓴다.
@MainActor
enum Demo {
    private static let songs = [("옥상의 여름", "모래시계", 0xC97B63), ("달리기 좋은 밤", "네온거리", 0x363B5E), ("늦은 버스", "정류장", 0xC8AE6E), ("파도 소리만", "남쪽바다", 0x6F9C9E),
                                ("유리창 너머", "오후세시", 0x76877A), ("첫눈 오는 골목", "겨울우체국", 0x99A2B5), ("해안도로", "정류장", 0x5E8C96), ("아주 긴 제목이 들어 있는 노래 (Official Audio) [Remastered 2026]", "이름이 긴 가수와 친구들", 0xA06070)]

    static func prepare() -> AppSettings? {
        let args = ProcessInfo.processInfo.arguments
        guard args.contains("-demo") else { return nil }
        let root = URL.temporaryDirectory.appending(path: "demo")
        try? FileManager.default.removeItem(at: root)
        Files.root = root
        Files.prepare()
        let store = UserDefaults(suiteName: "demo")!
        store.removePersistentDomain(forName: "demo")
        let settings = AppSettings(store)
        settings.startTab = .library
        guard !args.contains("-empty") else { return settings }

        let count = args.contains("-many") ? 300 : songs.count
        var d = LibraryData()
        let tone = root.appending(path: "tone.m4a")
        makeTone(tone)
        for i in (0..<count).reversed() {
            let s = songs[i % songs.count], id = "demo" + String(format: "%07d", i)
            try? FileManager.default.linkItem(at: tone, to: Files.music.appending(path: id + ".m4a"))
            // 시험 도구가 놓아 둔 짧은 영상을 ‘유리창 너머’에 붙인다.
            let film = i == 4 && (try? FileManager.default.copyItem(at: URL(filePath: "/tmp/shots/film.mp4"), to: Files.video(id))) != nil
            d.add(Track(id: id, title: i < songs.count ? s.0 : "\(s.0) \(i)", artist: s.1, file: id + ".m4a", duration: 60, video: film ? true : nil))
            try? cover(s.2, i % songs.count).write(to: Files.cover(id))
        }
        let ids = d.recent.map(\.id)
        d.playlists = [Playlist(id: "run", name: "운동할 때", tracks: Array(ids.prefix(count > 8 ? 200 : 7))), Playlist(id: "bus", name: "출퇴근", tracks: Array(ids.dropFirst(2).prefix(4))), Playlist(id: "zzz", name: "잠들기 전", tracks: Array(ids.dropFirst(5).prefix(3)))]
        try? JSONEncoder().encode(d).write(to: Files.library)
        let words = ["난간에 기대어 본 하늘", "천천히 물들어 가던 오후", "네가 건넨 얼음컵 소리", "그 여름은 옥상에 있어", "바람이 불면 다시 떠올라", "우리가 웃던 그 자리에", "아직 노을이 남아 있어", "계단을 오르던 발소리", "조금씩 가까워지던 밤"]
        let l = Lyrics(source: .caption, confirmed: false, lines: words.enumerated().map { .init(ms: $0 * 3000, text: $1) })
        for i in [0, 1, 4] { try? JSONEncoder().encode(l).write(to: Files.lyrics(ids[i])) }
        if !args.contains("-frames") {
            let jobs = [Downloads.Job(id: ids[4], title: "유리창 너머", list: "run", video: true, state: .done("저장 완료 · 가사 있음")),
                        .init(id: ids[2], title: "늦은 버스", list: "run", video: false, state: .done("저장 완료")),
                        .init(id: ids[1], title: "달리기 좋은 밤", list: "run", video: true, state: .failed(SaveError.videoFailed.message))]
            try? JSONEncoder().encode(jobs).write(to: Files.downloads)
        }
        settings.saveTo = "run"
        return settings
    }

    private static func cover(_ rgb: Int, _ n: Int) -> Data {
        UIGraphicsImageRenderer(size: .init(width: 720, height: 720)).jpegData(withCompressionQuality: 0.9) { c in
            UIColor(red: CGFloat(rgb >> 16) / 255, green: CGFloat(rgb >> 8 & 255) / 255, blue: CGFloat(rgb & 255) / 255, alpha: 1).setFill()
            c.fill(.init(x: 0, y: 0, width: 720, height: 720))
            UIColor.white.withAlphaComponent(0.35).setFill()
            c.cgContext.fillEllipse(in: .init(x: 80 + n * 50, y: 120, width: 240, height: 240))
            UIColor.black.withAlphaComponent(0.25).setFill()
            c.fill(.init(x: 0, y: 480, width: 720, height: 240))
        }
    }

    /// 60초짜리 작은 소리
    private static func makeTone(_ url: URL) {
        let format = AVAudioFormat(standardFormatWithSampleRate: 44100, channels: 2)!
        guard let file = try? AVAudioFile(forWriting: url, settings: [AVFormatIDKey: kAudioFormatMPEG4AAC, AVSampleRateKey: 44100, AVNumberOfChannelsKey: 2]),
              let b = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: 44100) else { return }
        b.frameLength = 44100
        for c in 0..<2 { for i in 0..<44100 { b.floatChannelData![c][i] = 0.05 * sin(Float(i) * 0.0627) } }
        for _ in 0..<60 { try? file.write(from: b) }
    }
}

/// 원을 쓸어 올리는 중의 모습을 세워 두고 찍는다.
private struct HalfRisen: View {
    @Environment(Nav.self) private var nav
    @Environment(Player.self) private var player
    @Environment(Library.self) private var library
    var body: some View {
        Color.clear.frame(width: 1, height: 1).task {
            player.play(library.tracks(nil).map(\.id), from: ListRef(id: nil))
            try? await Task.sleep(for: .seconds(2))
            nav.rise = 270
        }
    }
}

private struct FrameLabel: View {
    @Environment(Nav.self) private var nav
    @Environment(Player.self) private var player
    @Environment(Library.self) private var library
    @State private var meter = FrameMeter()
    @State private var marching = "-"
    var body: some View {
        Button { meter.reset() } label: { Text(meter.text).lineLimit(1).font(.system(size: 6)).foregroundStyle(.gray.opacity(0.4)).frame(width: 60, height: 12) }
            .accessibilityIdentifier("frames")
            .accessibilityValue(marching)
            .onAppear { meter.start() }
            .task { if ProcessInfo.processInfo.arguments.contains("-march") { await march() } }
    }

    /// 시험 도구 없이 앱이 스스로 메뉴를 옮겨 다닌다. 도구가 화면을 읽느라 생기는 멈춤이 섞이지 않는다.
    private func march() async {
        func rest(_ ms: Int) async { try? await Task.sleep(for: .milliseconds(ms)) }
        var log = ""
        func phase(_ name: String, _ body: () async -> Void) async {
            meter.reset(); await body(); await rest(600)
            log += "\(name): \(meter.now) / "
        }
        await rest(3000)
        player.play(library.tracks(nil).map(\.id), from: ListRef(id: nil))
        await phase("유튜브 처음 열기") { nav.tab = .browse; await rest(9000) }
        await phase("메뉴 40번") { for _ in 0..<10 { for t in Tab.allCases { nav.tab = t; await rest(330) } } }
        await phase("움직이는 중에 바꾸기 24번") { for _ in 0..<8 { for t in [Tab.library, .settings, .browse] { nav.tab = t; await rest(120) } } }
        nav.tab = .library; await rest(600)
        await phase("200곡 목록 8번") {
            for _ in 0..<8 {
                withAnimation(.easeOut(duration: 0.25)) { nav.open = ListRef(id: "run") }
                await rest(450); nav.close(); await rest(400)
            }
        }
        await phase("재생 화면 8번") {
            for _ in 0..<8 { nav.toggleBar(); await rest(350); nav.show(player: true); await rest(500); nav.shrink(player); await rest(450) }
        }
        nav.close(); await rest(400)
        marching = log + "끝 \(nav.tab)"
    }
}

/// 0.5초마다 글자를 바꾸고, 그 사이에 늦은 프레임을 센다.
@MainActor @Observable
private final class FrameMeter: NSObject {
    private(set) var text = "-"
    @ObservationIgnored private var link: CADisplayLink?
    @ObservationIgnored private var last = 0.0
    @ObservationIgnored private var shown = 0.0
    @ObservationIgnored private var total = 0
    @ObservationIgnored private var late = 0

    func start() {
        guard link == nil else { return }
        link = CADisplayLink(target: self, selector: #selector(step))
        link?.add(to: .main, forMode: .common)
        StallTrace.start()
    }
    func reset() { total = 0; late = 0; last = 0; StallTrace.reset() }

    @objc private func step(_ l: CADisplayLink) {
        let now = CACurrentMediaTime()
        defer { last = now }
        guard last > 0 else { return }
        total += 1
        if now - last > 0.034 { late += 1 }
        if now - shown > 0.5 { shown = now; text = self.now }
    }
    var now: String { "frames=\(total) late=\(late) " + StallTrace.summary }
}

/// 화면이 0.25초 넘게 멈추면 길이와 그때 하던 일을 /tmp/shots/stall.txt에 적는다.
/// 화면 스레드가 신호에도 답하지 못하는 때가 있어, 다른 스레드에서 잠깐 세우고 직접 읽는다.
private enum StallTrace {
    nonisolated(unsafe) private static var beat = CACurrentMediaTime()
    /// 화면 스레드가 지금까지 실제로 일한 시간
    nonisolated(unsafe) private static var work = 0.0
    /// 앱 때문에 멈춘 것과, 앱은 일하지 않았는데 컴퓨터가 메모리나 순서를 늦게 내준 것
    nonisolated(unsafe) private static var stalls: [Int] = []
    nonisolated(unsafe) private static var machine: [Int] = []
    private static let pcs = UnsafeMutablePointer<UnsafeMutableRawPointer?>.allocate(capacity: 80)
    private static let lock = NSLock()

    static func reset() { lock.withLock { stalls = []; machine = [] } }
    static var summary: String { lock.withLock { "stalls=\(stalls)ms machine=\(machine)ms" } }

    private static func basic(_ port: thread_t) -> (state: Int, cpu: Double) {
        var info = thread_basic_info(), size = mach_msg_type_number_t(MemoryLayout<thread_basic_info>.size / 4)
        _ = withUnsafeMutablePointer(to: &info) { $0.withMemoryRebound(to: integer_t.self, capacity: Int(size)) { thread_info(port, thread_flavor_t(THREAD_BASIC_INFO), $0, &size) } }
        return (Int(info.run_state), Double(info.user_time.seconds + info.system_time.seconds) + Double(info.user_time.microseconds + info.system_time.microseconds) / 1e6)
    }

    /// 스레드가 지금 하는 일. 세워 둔 동안에는 메모리를 새로 잡지 않는다.
    private static func sample(_ port: thread_t, _ low: UInt, _ high: UInt) -> String {
        let info = basic(port)
        var use = rusage(); getrusage(RUSAGE_SELF, &use)
        var n = 0
        #if arch(arm64)
        var state = arm_thread_state64_t(), count = mach_msg_type_number_t(MemoryLayout<arm_thread_state64_t>.size / 4)
        thread_suspend(port)
        let got = withUnsafeMutablePointer(to: &state) { $0.withMemoryRebound(to: natural_t.self, capacity: Int(count)) { thread_get_state(port, ARM_THREAD_STATE64, $0, &count) } }
        if got == KERN_SUCCESS {
            let mask: UInt = 0x7f_ffff_ffff
            pcs[0] = UnsafeMutableRawPointer(bitPattern: UInt(state.__pc) & mask)
            pcs[1] = UnsafeMutableRawPointer(bitPattern: UInt(state.__lr) & mask)
            n = 2
            var fp = UInt(state.__fp)
            while n < 60, fp >= low, fp + 16 <= high, fp % 8 == 0 {
                let p = UnsafePointer<UInt>(bitPattern: fp)!
                pcs[n] = UnsafeMutableRawPointer(bitPattern: p[1] & mask); n += 1
                if p[0] <= fp { break }
                fp = p[0]
            }
        }
        thread_resume(port)
        #endif
        let states = [1: "도는 중", 2: "세워짐", 3: "기다림", 4: "커널에서 기다림", 5: "멈춤"]
        var text = "-- 상태 \(states[info.state] ?? "?"), 쓴 CPU \(String(format: "%.2f", info.cpu))s, 디스크에서 읽은 쪽 \(use.ru_majflt)\n"
        if n > 0, let names = backtrace_symbols(pcs, Int32(n)) {
            for i in 0..<n { if let s = names[i] { text += String(cString: s) + "\n" } }
            free(names)
        }
        return text
    }

    static func start() {
        let me = pthread_self(), port = pthread_mach_thread_np(me)
        let high = UInt(bitPattern: pthread_get_stackaddr_np(me)), low = high - UInt(pthread_get_stacksize_np(me))
        let t = Timer(timeInterval: 0.02, repeats: true) { _ in work = basic(port).cpu; beat = CACurrentMediaTime() }
        RunLoop.main.add(t, forMode: .common)
        let watcher = Thread {
            try? FileManager.default.createDirectory(atPath: "/tmp/shots", withIntermediateDirectories: true)
            let path = "/tmp/shots/stall.txt"
            if !FileManager.default.fileExists(atPath: path) { FileManager.default.createFile(atPath: path, contents: nil) }
            let out = FileHandle(forWritingAtPath: path)
            var began: Double?, before = 0.0, asked = false, text = "", count = 0, next = 0.0
            while true {
                usleep(20_000)
                let now = CACurrentMediaTime()
                if now - beat > 0.25 {
                    if began == nil { began = beat; before = work; count = 0; next = 0; asked = false }
                    // 오래 멈추면 띄엄띄엄 여러 번 본다.
                    guard now >= next, count < 6 else { continue }
                    let one = sample(port, low, high)
                    text += one; count += 1
                    // 시스템에 무언가를 부탁하고 기다리는 중이면 앱이 그렇게 시킨 것이다.
                    if one.split(separator: "\n").dropFirst().first?.contains("libsystem_kernel") == true { asked = true }
                    next = CACurrentMediaTime() + Double(count * count) * 0.5
                } else {
                    if let b = began {
                        let long = beat - b, tool = text.contains("XCTAutomation")
                        let busy = work - before, ours = !tool && (busy > 0.25 || asked)
                        lock.withLock { if ours { stalls.append(Int(long * 1000)) } else if !tool { machine.append(Int(long * 1000)) } }
                        let head = "STALL \(String(format: "%.2f", long))s \(Date().formatted(.iso8601)) 일한 시간 \(String(format: "%.2f", busy))s \(tool ? "시험도구" : ours ? "앱" : "컴퓨터")\n"
                        try? out?.seekToEnd(); try? out?.write(contentsOf: Data((head + text).utf8))
                        began = nil; text = ""
                    }
                }
            }
        }
        watcher.qualityOfService = .userInteractive
        watcher.start()
    }
}
#endif

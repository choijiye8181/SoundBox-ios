import SoundBoxCore
import SwiftUI

/// 화면이 얼마나 자주 멈추는지 센다. 시험할 때만 켜진다.
struct FrameWatchView: View {
    var body: some View {
        #if DEBUG
        if ProcessInfo.processInfo.arguments.contains("-frames") { FrameLabel() }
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
            d.add(Track(id: id, title: i < songs.count ? s.0 : "\(s.0) \(i)", artist: s.1, file: id + ".m4a", duration: 60))
            try? cover(s.2, i % songs.count).write(to: Files.cover(id))
        }
        let ids = d.recent.map(\.id)
        d.playlists = [Playlist(id: "run", name: "운동할 때", tracks: Array(ids.prefix(count > 8 ? 200 : 7))), Playlist(id: "bus", name: "출퇴근", tracks: Array(ids.dropFirst(2).prefix(4))), Playlist(id: "zzz", name: "잠들기 전", tracks: Array(ids.dropFirst(5).prefix(3)))]
        try? JSONEncoder().encode(d).write(to: Files.library)
        let words = ["난간에 기대어 본 하늘", "천천히 물들어 가던 오후", "네가 건넨 얼음컵 소리", "그 여름은 옥상에 있어", "바람이 불면 다시 떠올라", "우리가 웃던 그 자리에", "아직 노을이 남아 있어", "계단을 오르던 발소리", "조금씩 가까워지던 밤"]
        let l = Lyrics(source: .caption, confirmed: false, lines: words.enumerated().map { .init(ms: $0 * 3000, text: $1) })
        try? JSONEncoder().encode(l).write(to: Files.lyrics(ids[0]))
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

private struct FrameLabel: View {
    @State private var meter = FrameMeter()
    var body: some View {
        Button { meter.reset() } label: { Text(meter.text).font(.system(size: 6)).foregroundStyle(.gray.opacity(0.4)).frame(width: 60, height: 12) }
            .accessibilityIdentifier("frames").onAppear { meter.start() }
    }
}

/// 0.5초마다 글자를 바꾸고, 그 사이에 늦은 프레임을 센다. 시험 컴퓨터가 느려진 때는 뺀다.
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
        if now - shown > 0.5 { shown = now; text = "frames=\(total) late=\(late) " + StallTrace.summary }
    }
}

/// 화면이 0.25초 넘게 멈추면 길이와 그때 하던 일을 /tmp/shots/stall.txt에 적는다.
/// 지켜보는 쪽까지 함께 늦어졌으면 앱이 아니라 시험 컴퓨터가 멈춘 것으로 따로 센다.
private enum StallTrace {
    nonisolated(unsafe) private static var beat = CACurrentMediaTime()
    nonisolated(unsafe) private static var frames = UnsafeMutablePointer<UnsafeMutableRawPointer?>.allocate(capacity: 80)
    nonisolated(unsafe) private static var depth: Int32 = 0
    nonisolated(unsafe) private static var stalls: [Int] = []
    nonisolated(unsafe) private static var machine = 0.0
    private static let lock = NSLock()

    static func reset() { lock.withLock { stalls = []; machine = 0 } }
    static var summary: String { lock.withLock { "stalls=\(stalls)ms machine=\(Int(machine * 1000))ms" } }

    static func start() {
        let main = pthread_self()
        _ = backtrace(frames, 1)
        signal(SIGUSR2) { _ in StallTrace.depth = backtrace(StallTrace.frames, 80) }
        let t = Timer(timeInterval: 0.02, repeats: true) { _ in beat = CACurrentMediaTime() }
        RunLoop.main.add(t, forMode: .common)
        let watcher = Thread {
            let out = FileHandle(forWritingAtPath: "/tmp/shots/stall.txt") ?? {
                FileManager.default.createFile(atPath: "/tmp/shots/stall.txt", contents: nil)
                return FileHandle(forWritingAtPath: "/tmp/shots/stall.txt")
            }()
            var began: Double?, slow = 0.0, stack: [String] = [], last = CACurrentMediaTime()
            while true {
                usleep(20_000)
                let now = CACurrentMediaTime(), over = now - last - 0.03
                last = now
                if over > 0.02 { slow += over; lock.withLock { machine += over } }
                if now - beat > 0.25 {
                    guard began == nil else { continue }
                    began = beat; depth = 0
                    pthread_kill(main, SIGUSR2)
                    usleep(20_000)
                    let n = depth
                    if n > 0, let names = backtrace_symbols(frames, n) {
                        stack = (0..<Int(n)).map { names[$0].map { String(cString: $0) } ?? "" }
                        free(names)
                    }
                    // 이름을 찾는 데 걸린 시간은 컴퓨터가 느린 것으로 세지 않는다.
                    last = CACurrentMediaTime()
                } else {
                    if let b = began {
                        let long = beat - b
                        let tool = stack.contains { $0.contains("XCTAutomation") }
                        if !tool && slow < long / 3 { lock.withLock { stalls.append(Int(long * 1000)) } }
                        let head = "STALL \(String(format: "%.2f", long))s 컴퓨터 \(String(format: "%.2f", slow))s\(tool ? " 시험도구" : "")\n"
                        try? out?.seekToEnd(); try? out?.write(contentsOf: Data((head + stack.joined(separator: "\n") + "\n").utf8))
                        began = nil; stack = []
                    }
                    slow = 0
                }
            }
        }
        watcher.qualityOfService = .userInteractive
        watcher.start()
    }
}
#endif

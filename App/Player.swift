import AVFoundation
import MediaPlayer
import SoundBoxCore
import SwiftUI

/// 재생. 소리를 키우고 줄일 수 있도록 오디오 엔진을 쓴다. 화면을 잠가도 이어지고 잠금화면에서 조작할 수 있다.
@MainActor @Observable
final class Player {
    enum Sleep: Equatable { case at(Date), trackEnd }

    private(set) var queue = PlayQueue()
    private(set) var playing = false
    private(set) var time = 0.0
    private(set) var duration = 0.0
    private(set) var sleep: Sleep?
    var problem: String?

    let library: Library
    let settings: AppSettings
    var track: Track? { library[queue.current] }
    /// 지금 재생 중인 플레이리스트. 전체 곡에서 틀었거나 그 목록이 지워졌으면 전체 곡이다.
    var source: ListRef { ListRef(id: queue.source.flatMap { library.data.playlist($0)?.id }) }
    /// 이 목록에서 튼 바로 그 곡이면 재생 중인지 멈췄는지, 아니면 nil
    func state(_ id: String, in list: String?) -> Bool? { queue.current == id && source.id == list ? playing : nil }

    @ObservationIgnored private let output = Output()
    @ObservationIgnored private var file: AVAudioFile?
    /// 예전에 건 재생에서 늦게 온 답을 가려낸다.
    @ObservationIgnored private var token = 0
    @ObservationIgnored private var timer: Timer?
    @ObservationIgnored private var resume = false
    @ObservationIgnored private var saved = Date.distantPast
    /// 앱이 소리를 낼 때 유튜브 영상을 멈추게 한다.
    @ObservationIgnored var onPlay: (() -> Void)?

    private struct Session: Codable { var queue: PlayQueue; var time: Double }

    init(library: Library, settings: AppSettings) {
        self.library = library; self.settings = settings
        commands()
        notices()
        if settings.remember, let s = Files.read(Session.self, Files.queue) {
            queue = s.queue
            queue.remove(Set(s.queue.ids.filter { library[$0] == nil }))
            // 예전에 저장한 순서에는 목록 이름만 있다.
            if queue.source == nil { queue.source = library.playlists.first { $0.name == queue.name }?.id }
            if track != nil, open(), queue.current == s.queue.current { time = min(s.time, max(0, duration - 1)) }
        }
    }

    // MARK: 조작

    /// list는 곡을 튼 플레이리스트. 전체 곡이면 id가 nil이다.
    func play(_ ids: [String], at id: String? = nil, from list: ListRef, shuffle: Bool = false) {
        guard !ids.isEmpty else { return }
        let mode = queue.mode
        queue.start(ids, at: id, name: library.name(list.id), source: list.id ?? "", shuffle: shuffle)
        queue.mode = mode
        startCurrent()
    }

    func jump(_ id: String) { queue.select(id); startCurrent() }
    func toggle() { playing ? pause() : play() }

    func next(auto: Bool = false) {
        if auto, sleep == .trackEnd { sleep = nil; stopAt(0); return }
        if queue.advance(auto: auto) { startCurrent() } else { stopAt(0) }
    }

    func previous() {
        if time > 3 || !queue.back() { seek(0) } else { startCurrent() }
    }

    func toggleShuffle() { queue.toggleShuffle(); save() }
    func cycleRepeat() { queue.mode = queue.mode == .off ? .all : queue.mode == .all ? .one : .off; save() }
    func setRepeat(_ on: Bool) { queue.mode = on ? .all : .off; save() }
    func moveUpcoming(from: IndexSet, to: Int) { queue.moveUpcoming(from: from, to: to); save() }

    func enqueue(_ id: String, end: Bool) {
        let empty = queue.current == nil
        if empty { queue.start([id], at: id, name: library[id]?.title ?? "", shuffle: false); _ = open() }
        else { queue.insert(id, end: end) }
        save()
    }

    /// 순서에서 뺀다. 지금 곡이 빠지면 다음 곡으로 넘어간다.
    func remove(_ ids: Set<String>) {
        let was = queue.current, on = playing
        queue.remove(ids)
        guard queue.current != was else { save(); return }
        halt(); time = 0; file = nil; duration = 0
        if queue.current != nil { if on { startCurrent() } else { _ = open() } }
        save(); publish()
    }

    /// 소리 장치는 켜 둔 채 곡만 바꿔 끊김을 줄인다.
    private func startCurrent() {
        time = 0; problem = nil
        if open() { play() } else { halt() }
        save()
    }

    /// 지금 곡의 파일을 연다.
    private func open() -> Bool {
        file = nil; duration = 0
        guard let track else { return false }
        do {
            let f = try AVAudioFile(forReading: Files.file(track))
            file = f; duration = f.seconds
        } catch { problem = "‘\(track.title)’ 파일을 열 수 없습니다."; publish(); return false }
        library.measure(track.id)
        library.loadLyrics(track.id)
        publish()
        return true
    }

    func play() {
        guard let file = self.file ?? (open() ? self.file : nil) else { return }
        if time >= duration - 0.2 { time = 0 }
        // 이미 재생 중이었다면 유튜브 영상은 멈춰 있다.
        let fresh = !playing
        playing = true; problem = nil
        token += 1
        let mine = token
        output.start(file, at: time, gain: gain(queue.current)) { [weak self] in
            Task { @MainActor in if let self, self.token == mine, self.playing { self.next(auto: true) } }
        } failed: { [weak self] in
            Task { @MainActor in
                guard let self, self.token == mine else { return }
                self.halt(); self.publish()
                self.problem = "소리를 켤 수 없습니다. 다른 앱의 통화나 녹음이 끝난 뒤 다시 눌러 주세요."
            }
        }
        startTimer(); publish()
        if fresh { onPlay?() }
    }

    func pause() {
        guard playing else { return }
        halt(keep: true); save(); publish()
    }

    private func stopAt(_ t: Double) { halt(); time = t; save(); publish() }

    /// 소리를 멈춘다. keep이면 멈춘 자리를 정확히 받아 둔다.
    private func halt(keep: Bool = false) {
        token += 1; playing = false
        timer?.invalidate(); timer = nil
        guard keep else { output.stop(); return }
        let mine = token
        output.stop { [weak self] t in
            Task { @MainActor in
                guard let self, self.token == mine else { return }
                self.time = min(self.duration, t); self.save(); self.publish()
            }
        }
    }

    func seek(_ to: Double) {
        time = min(max(0, to), max(0, duration - 0.3))
        if playing { play() }
        save(); publish()
    }

    // MARK: 시간과 취침 타이머

    private func startTimer() {
        timer?.invalidate()
        let t = Timer(timeInterval: 0.25, repeats: true) { [weak self] _ in MainActor.assumeIsolated { self?.tick() } }
        t.tolerance = 0.05
        RunLoop.main.add(t, forMode: .common)
        timer = t
    }

    private func tick() {
        guard playing else { return }
        let mine = token
        output.position { [weak self] t in
            Task { @MainActor in if let self, self.token == mine { self.time = min(self.duration, t) } }
        }
        if case .at(let end) = sleep {
            let left = end.timeIntervalSinceNow
            if left <= 0 { sleep = nil; halt(); save(); publish(); return }
            if left < 10 { output.fade(left / 10) }
        }
        if -saved.timeIntervalSinceNow > 10 { save() }
    }

    func setSleep(_ s: Sleep?) { sleep = s; output.fade(1) }

    // MARK: 소리 맞추기

    func gain(_ id: String?) -> Double {
        guard let id else { return 0 }
        let more = Double(library.adjust[id] ?? 0)
        let m = library.measured[id]
        // 꺼 두었을 때도 직접 더한 값은 찌그러지지 않는 만큼 적용한다.
        return settings.loudOn ? Gain.total(m, target: settings.loudTarget, adjust: more) : min(more, max(0, -1 - (m?.peakDb ?? 0)))
    }

    func applyGain() { output.set(gain: gain(queue.current)) }

    // MARK: 기억하기

    func save() {
        saved = Date()
        Files.write(Session(queue: queue, time: time), to: Files.queue)
    }

    // MARK: 잠금화면

    func publish() {
        guard let track else { MPNowPlayingInfoCenter.default().nowPlayingInfo = nil; return }
        var i: [String: Any] = [MPMediaItemPropertyTitle: track.title, MPMediaItemPropertyArtist: track.artist,
                                MPMediaItemPropertyPlaybackDuration: duration,
                                MPNowPlayingInfoPropertyElapsedPlaybackTime: time,
                                MPNowPlayingInfoPropertyPlaybackRate: playing ? 1.0 : 0.0]
        if let cover = Covers.cached(track.id, 600) { i[MPMediaItemPropertyArtwork] = Self.artwork(cover) }
        else {
            let id = track.id
            Task { if await Covers.load(id, 600) != nil, queue.current == id { publish() } }
        }
        MPNowPlayingInfoCenter.default().nowPlayingInfo = i
    }

    /// 그림은 다른 스레드에서 요청되므로 화면 스레드에 묶이지 않은 곳에서 만든다.
    private nonisolated static func artwork(_ image: UIImage) -> MPMediaItemArtwork {
        MPMediaItemArtwork(boundsSize: image.size) { _ in image }
    }

    private func commands() {
        let c = MPRemoteCommandCenter.shared()
        func on(_ command: MPRemoteCommand, _ action: @escaping @MainActor (Player) -> Void) {
            command.addTarget(handler: Self.handler(self, action))
        }
        on(c.playCommand) { $0.play() }
        on(c.pauseCommand) { $0.pause() }
        on(c.togglePlayPauseCommand) { $0.toggle() }
        on(c.nextTrackCommand) { $0.next() }
        on(c.previousTrackCommand) { $0.previous() }
        c.changePlaybackPositionCommand.addTarget(handler: Self.seekHandler(self))
    }

    private nonisolated static func handler(_ p: Player, _ action: @escaping @MainActor (Player) -> Void) -> (MPRemoteCommandEvent) -> MPRemoteCommandHandlerStatus {
        { [weak p] _ in Task { @MainActor in if let p { action(p) } }; return .success }
    }

    private nonisolated static func seekHandler(_ p: Player) -> (MPRemoteCommandEvent) -> MPRemoteCommandHandlerStatus {
        { [weak p] e in
            guard let to = (e as? MPChangePlaybackPositionCommandEvent)?.positionTime else { return .commandFailed }
            Task { @MainActor in p?.seek(to) }
            return .success
        }
    }

    // MARK: 전화, 이어폰

    private func notices() {
        let c = NotificationCenter.default
        c.addObserver(forName: AVAudioSession.interruptionNotification, object: nil, queue: .main) { [weak self] n in
            let type = (n.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt).flatMap(AVAudioSession.InterruptionType.init(rawValue:))
            let again = (n.userInfo?[AVAudioSessionInterruptionOptionKey] as? UInt)
                .map { AVAudioSession.InterruptionOptions(rawValue: $0).contains(.shouldResume) } ?? false
            MainActor.assumeIsolated {
                guard let self else { return }
                if type == .began { self.resume = self.playing; self.pause() }
                else if type == .ended, self.resume, again { self.resume = false; self.play() }
            }
        }
        // 이어폰이 빠지면 스피커로 울리지 않게 멈춘다.
        c.addObserver(forName: AVAudioSession.routeChangeNotification, object: nil, queue: .main) { [weak self] n in
            guard (n.userInfo?[AVAudioSessionRouteChangeReasonKey] as? UInt) == AVAudioSession.RouteChangeReason.oldDeviceUnavailable.rawValue else { return }
            MainActor.assumeIsolated { self?.pause() }
        }
        // 블루투스 등으로 소리 장치가 바뀌면 엔진이 멈추므로 같은 자리에서 다시 건다.
        c.addObserver(forName: .AVAudioEngineConfigurationChange, object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor in
                try? await Task.sleep(for: .milliseconds(200))
                guard let self, self.playing else { return }
                let mine = self.token
                self.output.checkStopped { [weak self] in
                    Task { @MainActor in if let self, self.token == mine, self.playing { self.play() } }
                }
            }
        }
        c.addObserver(forName: AVAudioSession.mediaServicesWereResetNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self else { return }
                let on = self.playing
                self.halt(); self.output.rebuild()
                if on { self.play() }
            }
        }
    }
}

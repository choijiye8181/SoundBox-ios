import AVFoundation
import MediaPlayer
import SwiftUI

/// 저장한 파일을 재생한다. 화면을 잠가도 이어지고 잠금화면에서 조작할 수 있다.
@MainActor
final class Player: NSObject, ObservableObject {
    @Published private(set) var title = ""
    @Published private(set) var artist = ""
    @Published private(set) var cover: UIImage?
    @Published private(set) var playing = false
    @Published private(set) var time = 0.0
    @Published private(set) var problem: String?
    private var audio: AVAudioPlayer?
    private var timer: Timer?
    private var resume = false

    var ready: Bool { audio != nil }
    var duration: Double { audio?.duration ?? 0 }

    override init() {
        super.init()
        let center = MPRemoteCommandCenter.shared()
        center.playCommand.addTarget { [weak self] _ in self?.onMain { $0.play() } ?? .commandFailed }
        center.pauseCommand.addTarget { [weak self] _ in self?.onMain { $0.pause() } ?? .commandFailed }
        center.togglePlayPauseCommand.addTarget { [weak self] _ in self?.onMain { $0.toggle() } ?? .commandFailed }
        center.changePlaybackPositionCommand.addTarget { [weak self] event in
            guard let to = (event as? MPChangePlaybackPositionCommandEvent)?.positionTime else { return .commandFailed }
            return self?.onMain { $0.seek(to) } ?? .commandFailed
        }
        NotificationCenter.default.addObserver(self, selector: #selector(interrupted), name: AVAudioSession.interruptionNotification, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(routeChanged), name: AVAudioSession.routeChangeNotification, object: nil)
    }

    /// 앱을 다시 열었을 때 마지막으로 저장한 곡을 보여준다.
    func loadLatest() async {
        guard audio == nil else { return }
        let files = (try? FileManager.default.contentsOfDirectory(at: AudioSaver.folder, includingPropertiesForKeys: [.contentModificationDateKey])) ?? []
        func date(_ u: URL) -> Date { (try? u.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast }
        if let last = files.filter({ $0.pathExtension == "m4a" }).max(by: { date($0) < date($1) }) { await load(last) }
    }

    func load(_ file: URL) async {
        stop()
        do {
            let a = try AVAudioPlayer(contentsOf: file)
            a.delegate = self
            a.prepareToPlay()
            title = file.deletingPathExtension().lastPathComponent; artist = ""; cover = nil; problem = nil
            for item in (try? await AVURLAsset(url: file).load(.commonMetadata)) ?? [] {
                switch item.commonKey {
                case .commonKeyTitle: title = (try? await item.load(.stringValue)) ?? title
                case .commonKeyArtist: artist = (try? await item.load(.stringValue)) ?? ""
                case .commonKeyArtwork: cover = (try? await item.load(.dataValue)).flatMap { UIImage(data: $0) }
                default: break
                }
            }
            audio = a; time = 0
        } catch { problem = "재생할 수 없습니다: \(error.localizedDescription)" }
    }

    func toggle() { playing ? pause() : play() }

    func play() {
        guard let audio else { return }
        do {
            try AVAudioSession.sharedInstance().setCategory(.playback, mode: .default)
            try AVAudioSession.sharedInstance().setActive(true)
        } catch { problem = "소리를 켤 수 없습니다: \(error.localizedDescription)"; return }
        playing = audio.play()
        problem = playing ? nil : "재생을 시작하지 못했습니다."
        timer?.invalidate()
        timer = Timer.scheduledTimer(withTimeInterval: 0.5, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { if let self, let a = self.audio { self.time = a.currentTime } }
        }
        publish()
    }

    func pause() {
        audio?.pause(); playing = false; timer?.invalidate(); publish()
    }

    func seek(_ to: Double) {
        guard let audio else { return }
        audio.currentTime = min(max(0, to), audio.duration); time = audio.currentTime; publish()
    }

    func stop() {
        audio?.stop(); audio = nil; playing = false; time = 0; timer?.invalidate()
        MPNowPlayingInfoCenter.default().nowPlayingInfo = nil
    }

    private func publish() {
        guard let audio else { return }
        var i: [String: Any] = [MPMediaItemPropertyTitle: title, MPMediaItemPropertyArtist: artist,
                                MPMediaItemPropertyPlaybackDuration: audio.duration,
                                MPNowPlayingInfoPropertyElapsedPlaybackTime: audio.currentTime,
                                MPNowPlayingInfoPropertyPlaybackRate: playing ? 1.0 : 0.0]
        if let cover { i[MPMediaItemPropertyArtwork] = Self.artwork(cover) }
        MPNowPlayingInfoCenter.default().nowPlayingInfo = i
    }

    /// 그림은 다른 스레드에서 요청되므로 화면 스레드에 묶이지 않은 곳에서 만든다.
    private nonisolated static func artwork(_ image: UIImage) -> MPMediaItemArtwork {
        MPMediaItemArtwork(boundsSize: image.size) { _ in image }
    }

    private nonisolated func onMain(_ action: @escaping @MainActor @Sendable (Player) -> Void) -> MPRemoteCommandHandlerStatus {
        Task { @MainActor in action(self) }
        return .success
    }

    /// 전화 등으로 끊기면 멈추고, 끝나면 이어서 재생한다.
    @objc private nonisolated func interrupted(_ note: Notification) {
        let type = (note.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt).flatMap(AVAudioSession.InterruptionType.init(rawValue:))
        let again = (note.userInfo?[AVAudioSessionInterruptionOptionKey] as? UInt)
            .map { AVAudioSession.InterruptionOptions(rawValue: $0).contains(.shouldResume) } ?? false
        Task { @MainActor in
            if type == .began { self.resume = self.playing; self.pause() }
            else if type == .ended, self.resume, again { self.play() }
        }
    }

    /// 이어폰이 빠지면 스피커로 울리지 않게 멈춘다.
    @objc private nonisolated func routeChanged(_ note: Notification) {
        guard (note.userInfo?[AVAudioSessionRouteChangeReasonKey] as? UInt) == AVAudioSession.RouteChangeReason.oldDeviceUnavailable.rawValue else { return }
        Task { @MainActor in self.pause() }
    }
}

extension Player: AVAudioPlayerDelegate {
    nonisolated func audioPlayerDidFinishPlaying(_ player: AVAudioPlayer, successfully flag: Bool) {
        Task { @MainActor in self.seek(0); self.pause() }
    }
}

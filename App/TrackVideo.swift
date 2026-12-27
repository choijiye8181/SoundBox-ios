import AVFoundation
import SoundBoxCore
import SwiftUI

/// 소리 없는 영상을 지금 나오는 음악의 시간에 맞춰 보여 준다. 소리는 언제나 Player가 낸다.
struct TrackVideo: View {
    @Environment(Player.self) private var player
    @Environment(\.scenePhase) private var phase
    let id: String
    @State private var film: Film?

    var body: some View {
        Screen(player: film?.player)
            .allowsHitTesting(false).accessibilityHidden(true)
            .onAppear { let f = Film(Files.video(id)); f.ready = { follow() }; film = f }
            .onDisappear { film?.close(); film = nil }
            .onChange(of: player.time) { follow() }
            .onChange(of: player.playing) { follow() }
            .onChange(of: phase) { follow() }
    }

    /// 화면을 잠그거나 앱을 벗어나면 영상만 쉬고 소리는 이어진다.
    private func follow() { film?.follow(player.time, playing: player.playing && phase != .background) }

    private struct Screen: UIViewRepresentable {
        let player: AVPlayer?
        func makeUIView(context: Context) -> Layer { Layer() }
        func updateUIView(_ v: Layer, context: Context) { if v.film.player !== player { v.film.player = player } }

        final class Layer: UIView {
            override class var layerClass: AnyClass { AVPlayerLayer.self }
            var film: AVPlayerLayer { layer as! AVPlayerLayer }
        }
    }
}

@MainActor
final class Film {
    let player: AVPlayer
    private var seeking = false
    private var watch: NSKeyValueObservation?
    /// 파일을 다 읽어 보여 줄 수 있게 된 때. 멈춘 상태에서도 그 자리의 장면이 나오게 한다.
    var ready: (() -> Void)?

    init(_ url: URL) {
        player = AVPlayer(url: url)
        player.isMuted = true
        player.allowsExternalPlayback = false
        player.automaticallyWaitsToMinimizeStalling = false
        player.audiovisualBackgroundPlaybackPolicy = .pauses
        player.actionAtItemEnd = .pause
        watch = player.currentItem?.observe(\.status, options: [.initial, .new]) { [weak self] i, _ in
            guard i.status == .readyToPlay else { return }
            Task { @MainActor in self?.ready?() }
        }
    }

    /// 조금 어긋나면 빠르기를 살짝 바꿔 따라가고, 많이 어긋나면 그 자리로 옮긴다.
    func follow(_ time: Double, playing: Bool) {
        guard let item = player.currentItem, item.status == .readyToPlay, !seeking else { return }
        let end = item.duration.seconds, off = player.currentTime().seconds - time
        // 영상이 음악보다 짧으면 마지막 장면에서 멈춰 있는다.
        guard !(end.isFinite && time > end - 0.1) else { return player.pause() }
        if !playing { player.pause() }
        if abs(off) > (playing ? 0.35 : 0.08) {
            seeking = true
            let fine = CMTime(seconds: 0.04, preferredTimescale: 600)
            player.seek(to: CMTime(seconds: time + (playing ? 0.05 : 0), preferredTimescale: 600), toleranceBefore: fine, toleranceAfter: fine) { [weak self] _ in
                Task { @MainActor in self?.seeking = false }
            }
        }
        if playing { player.rate = abs(off) > 0.35 || abs(off) < 0.05 ? 1 : Float(1 - off * 0.4) }
    }

    func close() { ready = nil; watch = nil; player.pause(); player.replaceCurrentItem(with: nil) }
}

import AVFoundation

/// 소리 장치. 켜는 데 시간이 걸릴 수 있어(특히 블루투스) 화면과 다른 줄에서 차례로 처리한다.
final class Output: @unchecked Sendable {
    private let line = DispatchQueue(label: "audio", qos: .userInitiated)
    private var engine = AVAudioEngine()
    private var node = AVAudioPlayerNode()
    private var eq = AVAudioUnitEQ(numberOfBands: 1)
    private var format: AVAudioFormat?
    private var from = 0.0
    private var volume: Float = 1

    private let lock = NSLock()
    private var latest = 0
    /// 새 요청 번호. 곡을 빠르게 넘기면 지나간 요청은 처리하지 않고 건너뛴다.
    private func issue() -> Int { lock.withLock { latest += 1; return latest } }
    private func stale(_ n: Int) -> Bool { lock.withLock { latest != n } }

    init() { line.async { self.build() } }

    private func build() {
        engine = AVAudioEngine(); node = AVAudioPlayerNode(); eq = AVAudioUnitEQ(numberOfBands: 1)
        eq.bands[0].bypass = true
        engine.attach(node); engine.attach(eq)
        format = nil; volume = 1
    }

    /// 장치가 초기화되었을 때 처음부터 다시 만든다.
    func rebuild() { _ = issue(); line.async { self.build() } }

    /// time초부터 재생한다. 끝까지 재생하면 done, 켜지 못하면 failed를 부른다.
    func start(_ file: AVAudioFile, at time: Double, gain: Double, done: @escaping @Sendable () -> Void, failed: @escaping @Sendable () -> Void) {
        let n = issue()
        line.async { [self] in
            guard !stale(n) else { return }
            node.stop()
            do {
                try AVAudioSession.sharedInstance().setCategory(.playback, mode: .default)
                try AVAudioSession.sharedInstance().setActive(true)
                if !engine.isRunning || format != file.processingFormat {
                    engine.stop()
                    guard engine.outputNode.outputFormat(forBus: 0).sampleRate > 0 else { throw CocoaError(.featureUnsupported) }
                    engine.connect(node, to: eq, format: file.processingFormat)
                    engine.connect(eq, to: engine.mainMixerNode, format: file.processingFormat)
                    format = file.processingFormat
                    engine.prepare()
                    try engine.start()
                }
            } catch { failed(); return }
            guard !stale(n) else { return }
            set(volume: 1)
            eq.globalGain = Float(gain)
            let rate = file.processingFormat.sampleRate
            let first = min(max(0, AVAudioFramePosition(time * rate)), max(0, file.length - 1))
            from = Double(first) / rate
            node.scheduleSegment(file, startingFrame: first, frameCount: AVAudioFrameCount(file.length - first), at: nil,
                                 completionCallbackType: .dataPlayedBack) { [weak self] _ in
                if let self, !self.stale(n) { done() }
            }
            node.play()
        }
    }

    /// 멈추고, 멈춘 자리를 알려 준다.
    func stop(_ reply: (@Sendable (Double) -> Void)? = nil) {
        _ = issue()
        line.async { [self] in
            if let reply, let t = now { reply(t) }
            node.stop(); engine.stop()
        }
    }

    private var now: Double? {
        guard engine.isRunning, node.isPlaying, let r = node.lastRenderTime, r.isSampleTimeValid, let p = node.playerTime(forNodeTime: r) else { return nil }
        return max(from, from + Double(p.sampleTime) / p.sampleRate)
    }

    /// 지금 재생 중인 자리
    func position(_ reply: @escaping @Sendable (Double) -> Void) {
        let n = lock.withLock { latest }
        line.async { [self] in if let t = now, !stale(n) { reply(t) } }
    }

    func set(gain: Double) { line.async { self.eq.globalGain = Float(gain) } }
    func fade(_ v: Double) { line.async { self.set(volume: Float(v)) } }

    private func set(volume v: Float) {
        guard v != volume else { return }
        volume = v; engine.mainMixerNode.outputVolume = v
    }

    /// 이어폰 등이 바뀌어 엔진이 스스로 멈췄는지 본다.
    func checkStopped(_ reply: @escaping @Sendable () -> Void) { line.async { if !self.engine.isRunning { reply() } } }
}

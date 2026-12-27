import Foundation

/// 귀에 들리는 평균 소리 크기(ITU-R BS.1770, LUFS)를 잰다.
public struct LoudnessMeter {
    private struct Biquad {
        let b0, b1, b2, a1, a2: Double
        var z1 = 0.0, z2 = 0.0
        @inline(__always) mutating func run(_ x: Double) -> Double {
            let y = b0 * x + z1
            z1 = b1 * x - a1 * y + z2
            z2 = b2 * x - a2 * y
            return y
        }
        static func shelf(_ rate: Double) -> Biquad {
            let k = tan(.pi * 1681.974450955533 / rate), q = 0.7071752369554196
            let vh = pow(10, 3.999843853973347 / 20), vb = pow(vh, 0.4996667741545416)
            let a0 = 1 + k / q + k * k
            return .init(b0: (vh + vb * k / q + k * k) / a0, b1: 2 * (k * k - vh) / a0, b2: (vh - vb * k / q + k * k) / a0,
                         a1: 2 * (k * k - 1) / a0, a2: (1 - k / q + k * k) / a0)
        }
        static func highPass(_ rate: Double) -> Biquad {
            let k = tan(.pi * 38.13547087602444 / rate), q = 0.5003270373238773
            let a0 = 1 + k / q + k * k
            return .init(b0: 1, b1: -2, b2: 1, a1: 2 * (k * k - 1) / a0, a2: (1 - k / q + k * k) / a0)
        }
    }

    private let channels: Int
    private let step: Int
    private var pre: [Biquad]
    private var high: [Biquad]
    private var steps: [Double] = [] // 100ms마다의 에너지
    private var sums: [Double]
    private var frames = 0
    public private(set) var peak = 0.0

    public init(rate: Double, channels: Int) {
        self.channels = channels; step = Int(rate / 10)
        pre = Array(repeating: .shelf(rate), count: channels)
        high = Array(repeating: .highPass(rate), count: channels)
        sums = Array(repeating: 0, count: channels)
    }

    /// 채널마다 따로 담긴 표본을 넣는다(-1...1).
    public mutating func add(_ data: [UnsafeBufferPointer<Float>]) {
        guard data.count == channels, let total = data.first?.count else { return }
        var from = 0
        while from < total {
            let n = min(total - from, step - frames)
            for c in 0..<channels {
                var p = pre[c], h = high[c], sum = sums[c], top = peak
                for i in from..<from + n {
                    let x = Double(data[c][i])
                    top = max(top, abs(x))
                    let y = h.run(p.run(x))
                    sum += y * y
                }
                pre[c] = p; high[c] = h; sums[c] = sum; peak = top
            }
            from += n; frames += n
            if frames == step {
                // 모노는 양쪽 귀로 똑같이 들리므로 두 채널로 센다.
                steps.append(sums.reduce(0, +) * (channels == 1 ? 2 : 1) / Double(step))
                for c in 0..<channels { sums[c] = 0 }
                frames = 0
            }
        }
    }

    /// 너무 짧거나 조용해서 잴 수 없으면 nil
    public var measured: Measured? {
        guard steps.count > 3 else { return nil }
        let blocks: [Double] = (3..<steps.count).map { (i: Int) -> Double in steps[(i - 3)...i].reduce(0, +) / 4 }
        func db(_ e: Double) -> Double { -0.691 + 10 * log10(max(e, 1e-12)) }
        func mean(_ v: [Double]) -> Double { v.reduce(0, +) / Double(v.count) }
        let loud = blocks.filter { db($0) > -70 }
        guard !loud.isEmpty else { return nil }
        let gate = db(mean(loud)) - 10
        return Measured(lufs: db(mean(loud.filter { db($0) > gate })), peakDb: 20 * log10(max(peak, 1e-6)))
    }
}

public struct Measured: Codable, Equatable, Sendable {
    public let lufs: Double
    public let peakDb: Double
    public init(lufs: Double, peakDb: Double) { self.lufs = lufs; self.peakDb = peakDb }
}

public enum Gain {
    /// 큰 곡은 줄이고 작은 곡은 키우되, 가장 큰 순간이 찌그러지지 않는 선(-1dB)에서 멈춘다.
    public static func total(_ m: Measured?, target: Double, adjust: Double) -> Double {
        guard let m else { return min(adjust, 0) }
        return max(-30, min(target - m.lufs + adjust, max(0, -1 - m.peakDb)))
    }
}

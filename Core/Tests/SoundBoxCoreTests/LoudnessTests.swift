import XCTest
@testable import SoundBoxCore

final class LoudnessTests: XCTestCase {
    private func sine(_ db: Double, seconds: Double = 5, channels: Int = 2, rate: Double = 48000) -> Measured? {
        let amp = pow(10, db / 20)
        let s = (0..<Int(rate * seconds)).map { Float(amp * sin(2 * .pi * 997 * Double($0) / rate)) }
        var m = LoudnessMeter(rate: rate, channels: channels)
        s.withUnsafeBufferPointer { all in
            // 크기가 다른 조각으로 나눠 넣어도 같아야 한다.
            var at = 0, size = 1000
            while at < all.count {
                let part = UnsafeBufferPointer(rebasing: all[at..<min(all.count, at + size)])
                m.add(Array(repeating: part, count: channels))
                at += size; size = size % 7000 + 777
            }
        }
        return m.measured
    }

    /// 표준의 기준값: 양쪽 채널에 997Hz, -23dBFS를 넣으면 -23 LUFS
    func testReference() throws {
        XCTAssertEqual(try XCTUnwrap(sine(-23)).lufs, -23, accuracy: 0.1)
        XCTAssertEqual(try XCTUnwrap(sine(-23, rate: 44100)).lufs, -23, accuracy: 0.1)
        XCTAssertEqual(try XCTUnwrap(sine(-23, channels: 1)).lufs, -23, accuracy: 0.1)
        XCTAssertEqual(try XCTUnwrap(sine(-6)).peakDb, -6, accuracy: 0.05)
        XCTAssertNil(sine(-23, seconds: 0.2)); XCTAssertNil(sine(-90))
    }

    func testGain() {
        XCTAssertEqual(Gain.total(.init(lufs: -9, peakDb: 0), target: -14, adjust: 0), -5)
        XCTAssertEqual(Gain.total(.init(lufs: -20, peakDb: -4), target: -14, adjust: 0), 3)
        XCTAssertEqual(Gain.total(.init(lufs: -9, peakDb: 0), target: -14, adjust: 2), -3)
        XCTAssertEqual(Gain.total(nil, target: -14, adjust: 3), 0)
        XCTAssertEqual(Gain.total(nil, target: -14, adjust: -3), -3)
    }
}

import Foundation

/// 유튜브는 파일을 통째로 요청하면 아주 느리게 주므로 나눠서 받는다.
public enum Transfer {
    public static let chunk = 1 << 20

    public static func rangeHeader(from offset: Int) -> String { "bytes=\(offset)-\(offset + chunk - 1)" }

    /// "bytes 0-1048575/3300000" 에서 전체 크기를 읽는다.
    public static func total(contentRange: String?) -> Int? {
        contentRange?.split(separator: "/").last.flatMap { Int($0) }
    }

    /// 유튜브 소리 주소에 적힌 실제 길이(초)
    public static func duration(of url: URL) -> Double? {
        URLComponents(url: url, resolvingAgainstBaseURL: false)?
            .queryItems?.first { $0.name == "dur" }?.value.flatMap(Double.init).flatMap { $0 > 0 ? $0 : nil }
    }
}

/// 유튜브가 주는 동영상 가운데 받을 것을 고른다.
public struct VideoOption: Equatable, Sendable {
    public let height: Int
    /// 모든 아이폰에서 가볍게 재생되는 형식
    public let h264: Bool
    /// 소리는 따로 받으므로 소리 없는 것이 작다.
    public let silent: Bool
    public init(height: Int, h264: Bool, silent: Bool) { self.height = height; self.h264 = h264; self.silent = silent }

    public static let target = 480

    /// 480p에 가장 가까운 것. 그보다 큰 것뿐이면 그중 가장 작은 것
    public static func best(_ all: [VideoOption]) -> Int? {
        func rank(_ o: VideoOption) -> (Int, Int, Int) {
            (o.h264 ? 1 : 0, o.height <= target ? o.height : -o.height, o.silent ? 1 : 0)
        }
        return all.indices.filter { all[$0].height > 0 }.max { rank(all[$0]) < rank(all[$1]) }
    }
}

public enum SaveError: Error, Equatable {
    case badLink, noAudio, noVideo, videoFailed, http(Int), incomplete(got: Int, expected: Int), notPlayable

    public var message: String {
        switch self {
        case .badLink: "유튜브 영상 링크가 아닙니다."
        case .noAudio: "아이폰에서 재생할 수 있는 소리(M4A)를 찾지 못했습니다."
        case .noVideo: "소리는 저장했습니다. 이 영상에는 아이폰에서 볼 수 있는 동영상이 없습니다."
        case .videoFailed: "소리는 저장했습니다. 동영상은 받지 못했으니 다시 시도해 주세요."
        case .http(403), .http(429): "유튜브가 요청을 거부했습니다. 계속 시도하지 말고 시간을 두고 다시 해 주세요."
        case .http(let code): "소리를 받지 못했습니다. (서버 응답 \(code))"
        case .incomplete: "소리를 끝까지 받지 못했습니다."
        case .notPlayable: "받은 파일을 재생할 수 없습니다."
        }
    }
}

public func clock(_ seconds: Double) -> String {
    let s = Int(max(0, seconds.isFinite ? seconds : 0))
    return "\(s / 60):" + (s % 60 < 10 ? "0" : "") + "\(s % 60)"
}

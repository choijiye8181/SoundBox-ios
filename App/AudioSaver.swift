import AVFoundation
import SoundBoxCore
import UIKit
import YouTubeKit

struct VideoInfo {
    var title: String
    var artist: String
}

/// 유튜브 소리를 찾아 받고, 아이폰에서 재생되는 M4A로 정리한다.
enum AudioSaver {
    typealias Log = @Sendable (String) async -> Void

    // MARK: 찾기

    static func info(id: String) async throws -> VideoInfo {
        struct Answer: Decodable { let title: String; let author_name: String }
        var c = URLComponents(string: "https://www.youtube.com/oembed")!
        c.queryItems = [.init(name: "url", value: "https://www.youtube.com/watch?v=\(id)"), .init(name: "format", value: "json")]
        let (data, response) = try await URLSession.shared.data(from: c.url!)
        try check(response)
        let a = try JSONDecoder().decode(Answer.self, from: data)
        return VideoInfo(title: a.title, artist: a.author_name)
    }

    static func streams(id: String, log: Log) async throws -> [YouTubeKit.Stream] {
        // 라이브러리 제작자의 서버는 쓰지 않고 아이폰 안에서만 찾는다.
        let streams = try await YouTube(videoID: id, methods: [.local]).streams
        await log("찾은 형식: " + streams.map { "\(number($0))(\($0.fileExtension.rawValue))" }.joined(separator: " "))
        return streams
    }

    static func audio(in streams: [YouTubeKit.Stream], log: Log) async throws -> YouTubeKit.Stream {
        guard let best = streams.filterAudioOnly().filter({ $0.fileExtension == .m4a && $0.isNativelyPlayable }).highestAudioBitrateStream() else {
            throw SaveError.noAudio
        }
        await log("고른 형식: \(number(best)), \((best.averageBitrate ?? best.bitrate ?? 0) / 1000)kbps")
        return best
    }

    static func video(in streams: [YouTubeKit.Stream], log: Log) async throws -> YouTubeKit.Stream {
        let all = streams.filter { $0.includesVideoTrack && $0.fileExtension == .mp4 && $0.isNativelyPlayable }
        guard let i = VideoOption.best(all.map { .init(height: $0.videoResolution ?? 0, h264: $0.videoCodec == .avc1, silent: !$0.includesAudioTrack) }) else {
            throw SaveError.noVideo
        }
        await log("고른 동영상: \(number(all[i])), \(all[i].videoResolution ?? 0)p")
        return all[i]
    }

    /// 기록에 남길 유튜브 형식 번호. 주소에서 이 값만 꺼낸다.
    private static func number(_ stream: YouTubeKit.Stream) -> String {
        URLComponents(url: stream.url, resolvingAgainstBaseURL: false)?.queryItems?.first { $0.name == "itag" }?.value ?? "?"
    }

    // MARK: 받기

    /// 이어서 요청해 임시 파일에 쌓는다. 주소에는 접속 정보가 들어 있어 기록에 남기지 않는다.
    static func download(_ url: URL, progress: @Sendable (Double) async -> Void) async throws -> URL {
        let file = URL.temporaryDirectory.appending(path: UUID().uuidString + ".m4a")
        guard FileManager.default.createFile(atPath: file.path, contents: nil) else { throw CocoaError(.fileWriteUnknown) }
        do {
            let out = try FileHandle(forWritingTo: file)
            defer { try? out.close() }
            var got = 0
            var total: Int?
            repeat {
                try Task.checkCancellation()
                var request = URLRequest(url: url, timeoutInterval: 30)
                request.setValue(Transfer.rangeHeader(from: got), forHTTPHeaderField: "Range")
                let (data, response) = try await URLSession.shared.data(for: request)
                let http = try check(response)
                // 나눠 받기를 지원하지 않으면 처음에 전체가 온다.
                let whole = http.statusCode == 200
                if whole && got > 0 { throw SaveError.incomplete(got: got, expected: total ?? 0) }
                total = whole ? data.count : Transfer.total(contentRange: http.value(forHTTPHeaderField: "Content-Range"))
                guard let total, !data.isEmpty else { throw SaveError.incomplete(got: got, expected: total ?? 0) }
                try out.write(contentsOf: data)
                got += data.count
                await progress(min(1, Double(got) / Double(total)))
            } while got < total ?? 0
            return file
        } catch {
            try? FileManager.default.removeItem(at: file)
            throw error
        }
    }

    // MARK: 정리

    /// 유튜브의 M4A는 조각난 형식이라 길이가 잘못 읽힐 수 있다. 음질 변화 없이 보통 M4A로 다시 담고 제목과 커버를 넣는다.
    static func finish(_ raw: URL, info: VideoInfo, cover: Data?, duration: Double?, to target: URL) async throws -> Double {
        let asset = AVURLAsset(url: raw)
        guard try await !asset.loadTracks(withMediaType: .audio).isEmpty,
              let export = AVAssetExportSession(asset: asset, presetName: AVAssetExportPresetPassthrough) else { throw SaveError.notPlayable }
        let read = try await asset.load(.duration)
        if let duration {
            export.timeRange = CMTimeRange(start: .zero, duration: min(read, CMTime(seconds: duration, preferredTimescale: 44100)))
        }
        export.metadata = metadata(info, cover)
        let temp = URL.temporaryDirectory.appending(path: UUID().uuidString + ".m4a")
        defer { try? FileManager.default.removeItem(at: temp) }
        try await export.export(to: temp, as: .m4a)

        let result = AVURLAsset(url: temp)
        guard try await result.load(.isPlayable) else { throw SaveError.notPlayable }
        let seconds = try await result.load(.duration).seconds
        guard seconds > 0 else { throw SaveError.notPlayable }
        if FileManager.default.fileExists(atPath: target.path) {
            _ = try FileManager.default.replaceItemAt(target, withItemAt: temp)
        } else {
            try FileManager.default.moveItem(at: temp, to: target)
        }
        return seconds
    }

    /// 화질 변화 없이 영상만 보통 MP4로 다시 담는다. 소리는 따로 저장한 M4A를 쓴다.
    static func finishVideo(_ raw: URL, duration: Double?, to target: URL) async throws {
        let asset = AVURLAsset(url: raw), silent = AVMutableComposition()
        guard let from = try await asset.loadTracks(withMediaType: .video).first,
              let into = silent.addMutableTrack(withMediaType: .video, preferredTrackID: kCMPersistentTrackID_Invalid) else { throw SaveError.videoFailed }
        let (whole, turn) = try await from.load(.timeRange, .preferredTransform)
        let length = duration.map { min(whole.duration, CMTime(seconds: $0, preferredTimescale: 90000)) } ?? whole.duration
        try into.insertTimeRange(CMTimeRange(start: whole.start, duration: length), of: from, at: .zero)
        into.preferredTransform = turn
        guard let export = AVAssetExportSession(asset: silent, presetName: AVAssetExportPresetPassthrough) else { throw SaveError.videoFailed }
        let temp = URL.temporaryDirectory.appending(path: UUID().uuidString + ".mp4")
        defer { try? FileManager.default.removeItem(at: temp) }
        try await export.export(to: temp, as: .mp4)
        guard try await AVURLAsset(url: temp).load(.isPlayable) else { throw SaveError.videoFailed }
        try? FileManager.default.removeItem(at: target)
        try FileManager.default.moveItem(at: temp, to: target)
    }

    private static func metadata(_ info: VideoInfo, _ cover: Data?) -> [AVMetadataItem] {
        func item(_ id: AVMetadataIdentifier, _ value: any NSCopying & NSObjectProtocol) -> AVMutableMetadataItem {
            let m = AVMutableMetadataItem()
            m.identifier = id
            m.value = value
            m.extendedLanguageTag = "und"
            return m
        }
        var items = [item(.commonIdentifierTitle, info.title as NSString), item(.commonIdentifierArtist, info.artist as NSString)]
        if let cover {
            let art = item(.commonIdentifierArtwork, cover as NSData)
            art.dataType = kCMMetadataBaseDataType_JPEG as String
            items.append(art)
        }
        return items
    }

    /// 영상 그림의 가운데를 정사각형으로 자른다. 없으면 nil이고 저장은 계속한다.
    static func cover(id: String) async -> Data? {
        for name in ["maxresdefault", "mqdefault"] {
            guard let url = URL(string: "https://i.ytimg.com/vi/\(id)/\(name).jpg"),
                  let (data, response) = try? await URLSession.shared.data(from: url),
                  (response as? HTTPURLResponse)?.statusCode == 200, let image = UIImage(data: data)?.cgImage else { continue }
            if let cut = square(image) { return cut }
        }
        return nil
    }

    static func square(_ data: Data) -> Data? { UIImage(data: data)?.cgImage.flatMap(square) }

    private static func square(_ image: CGImage) -> Data? {
        let side = min(image.width, image.height)
        let box = CGRect(x: (image.width - side) / 2, y: (image.height - side) / 2, width: side, height: side)
        return image.cropping(to: box).flatMap { UIImage(cgImage: $0).jpegData(compressionQuality: 0.9) }
    }

    // MARK: 소리 크기

    static func measure(_ url: URL) -> Measured? {
        guard let file = try? AVAudioFile(forReading: url),
              let buffer = AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: 65536) else { return nil }
        let channels = Int(file.processingFormat.channelCount)
        var meter = LoudnessMeter(rate: file.processingFormat.sampleRate, channels: channels)
        while file.framePosition < file.length, (try? file.read(into: buffer)) != nil, buffer.frameLength > 0, let d = buffer.floatChannelData {
            meter.add((0..<channels).map { UnsafeBufferPointer(start: d[$0], count: Int(buffer.frameLength)) })
        }
        return meter.measured
    }

    @discardableResult
    private static func check(_ response: URLResponse) throws -> HTTPURLResponse {
        guard let http = response as? HTTPURLResponse else { throw URLError(.badServerResponse) }
        guard http.statusCode == 200 || http.statusCode == 206 else { throw SaveError.http(http.statusCode) }
        return http
    }
}

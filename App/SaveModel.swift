import SoundBoxCore
import SwiftUI
import YouTubeKit

@MainActor
final class SaveModel: ObservableObject {
    enum Step { case idle, finding, waiting(Int), receiving(Double), finishing, done, failed(String) }

    @Published var link = ""
    @Published private(set) var step = Step.idle
    /// 실패했을 때 어느 단계였는지. 0 찾기, 1 받기
    @Published private(set) var stage = 0
    @Published private(set) var info: VideoInfo?
    @Published private(set) var log: [String] = []
    private var task: Task<Void, Never>?
    private var background = UIBackgroundTaskIdentifier.invalid

    var busy: Bool {
        switch step { case .finding, .waiting, .receiving, .finishing: true; default: false }
    }

    func start(player: Player) {
        guard !busy else { return }
        log = []; info = nil; stage = 0
        note("앱 \(Bundle.main.infoDictionary?["CFBundleShortVersionString"] ?? "?"), iOS \(UIDevice.current.systemVersion)")
        guard let id = VideoURL.videoID(in: link) else { return fail(SaveError.badLink) }
        step = .finding
        // 화면을 벗어나도 잠시 더 받을 시간을 얻는다.
        background = UIApplication.shared.beginBackgroundTask { [weak self] in self?.endBackground() }
        task = Task {
            do { try await run(id: id, player: player) } catch { fail(error) }
            endBackground()
        }
    }

    func cancel() { task?.cancel() }

    private func endBackground() {
        guard background != .invalid else { return }
        UIApplication.shared.endBackgroundTask(background); background = .invalid
    }

    private func run(id: String, player: Player) async throws {
        note("영상 \(id)")
        var found = VideoInfo(title: id, artist: "")
        do { found = try await AudioSaver.info(id: id) } catch { note("제목을 읽지 못함: \(detail(error))") }
        info = found
        let stream = try await AudioSaver.findAudio(id: id) { [weak self] in await self?.note($0) }
        // 유튜브가 주소를 열어 주는 시각 전에 요청하면 그 주소는 계속 403으로 거부될 수 있다.
        try await stream.waitUntilAvailable()

        stage = 1
        while case let left = stream.availableAt.timeIntervalSinceNow, left > 0 {
            step = .waiting(Int(left.rounded(.up)))
            try await Task.sleep(for: .seconds(min(1, left)))
        }
        step = .receiving(0)
        let began = Date()
        let raw = try await AudioSaver.download(stream.url) { [weak self] in await self?.received($0) }
        defer { try? FileManager.default.removeItem(at: raw) }
        let size = (try? raw.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0
        note("받기 완료: \(size / 1024)KB, \(String(format: "%.1f", Date().timeIntervalSince(began)))초")

        step = .finishing
        let cover = await AudioSaver.cover(id: id)
        if cover == nil { note("커버를 받지 못함") }
        let target = AudioSaver.folder.appending(path: VideoURL.safeFileName(found.title) + " [\(id)].m4a")
        let expected = Transfer.duration(of: stream.url)
        try Task.checkCancellation()
        player.stop()
        let seconds = try await AudioSaver.finish(raw, info: found, cover: cover, duration: expected, to: target)
        note("저장 완료: 길이 \(clock(seconds)), 유튜브 길이 \(expected.map(clock) ?? "모름")")
        await player.load(target)
        step = .done
    }

    private func received(_ p: Double) { if case .receiving = step { step = .receiving(p) } }

    func note(_ line: String) { log.append(Date().formatted(date: .omitted, time: .standard) + " " + line) }

    private func fail(_ error: Error) {
        if error is CancellationError || (error as? URLError)?.code == .cancelled {
            note("취소함"); step = .idle; return
        }
        note("실패: " + detail(error))
        step = .failed(message(error))
    }

    private func detail(_ error: Error) -> String {
        if let e = error as? SaveError { return "\(e)" }
        if let e = error as? YouTubeKitError { return "YouTubeKit \(e.rawValue)" }
        let e = error as NSError
        return "\(e.domain) \(e.code) \(e.localizedDescription)"
    }

    private func message(_ error: Error) -> String {
        switch error {
        case let e as SaveError: e.message
        case let e as YouTubeKitError:
            switch e {
            case .videoAgeRestricted: "나이 확인이 필요한 영상입니다."
            case .videoUnavailable, .videoPrivate, .membersOnly, .videoRegionBlocked, .recordingUnavailable: "삭제되었거나 볼 수 없는 영상입니다."
            case .liveStreamError: "실시간 방송은 저장할 수 없습니다."
            default: "유튜브에서 소리 주소를 찾지 못했습니다."
            }
        case is URLError: "인터넷 연결이 끊겼습니다. 연결을 확인하고 다시 시도해 주세요."
        default: "저장하지 못했습니다. 실패 기록을 복사해 알려 주세요."
        }
    }
}

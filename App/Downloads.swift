import Network
import SoundBoxCore
import SwiftUI
import YouTubeKit

/// 저장 순서. 한 곡씩 받고, 앱을 다시 켜면 남은 곡부터 이어받는다.
@MainActor @Observable
final class Downloads {
    struct Job: Codable, Identifiable, Equatable {
        enum State: Codable, Equatable { case waiting, finding, opening(Int), receiving(Double), finishing, done(String), failed(String) }
        let id: String
        var title: String
        var list: String?
        /// 동영상도 받는다. 예전에 적어 둔 목록에는 없는 값이다.
        var video: Bool?
        var state = State.waiting
        var active: Bool { switch state { case .done, .failed: false; default: true } }
    }

    private(set) var jobs: [Job] = []
    private(set) var log: [String] = []
    /// 와이파이가 아닐 때
    private(set) var cellular = false
    private(set) var online = true
    let library: Library
    @ObservationIgnored private var worker: Task<Void, Never>?
    @ObservationIgnored private var background = UIBackgroundTaskIdentifier.invalid
    @ObservationIgnored private let monitor = NWPathMonitor()

    init(library: Library) {
        self.library = library
        jobs = (Files.read([Job].self, Files.downloads) ?? []).map { j in var j = j; if j.active { j.state = .waiting }; return j }
        monitor.pathUpdateHandler = { [weak self] p in
            let cell = p.usesInterfaceType(.cellular), on = p.status == .satisfied
            Task { @MainActor in self?.cellular = cell; self?.online = on }
        }
        monitor.start(queue: .global(qos: .utility))
    }

    var activeCount: Int { jobs.filter(\.active).count }

    func add(_ id: String, title: String, to list: String?, video: Bool) {
        jobs.removeAll { $0.id == id && !$0.active }
        if let i = jobs.firstIndex(where: { $0.id == id }) { jobs[i].list = list; jobs[i].video = video }
        else { jobs.append(Job(id: id, title: title, list: list, video: video)) }
        save(); start()
    }

    func retry(_ id: String) {
        guard let j = jobs.first(where: { $0.id == id }) else { return }
        add(id, title: j.title, to: j.list, video: j.video == true)
    }

    func cancel(_ id: String) {
        let running = jobs.first { $0.id == id }.map { $0.active && $0.state != .waiting } ?? false
        jobs.removeAll { $0.id == id }
        save()
        if running { worker?.cancel(); worker = nil; start() }
    }

    func clearFinished() { jobs.removeAll { !$0.active }; save() }

    private func save() { Files.write(jobs, to: Files.downloads) }
    private func set(_ id: String, _ s: Job.State) {
        guard let i = jobs.firstIndex(where: { $0.id == id }), jobs[i].state != s else { return }
        jobs[i].state = s
    }

    /// 남은 곡이 있으면 받기 시작한다.
    func start() {
        guard worker == nil, jobs.contains(where: { $0.state == .waiting }) else { return }
        // 화면을 벗어나도 잠시 더 받을 시간을 얻는다. 음악을 재생하는 동안에는 계속 받는다.
        if background == .invalid { background = UIApplication.shared.beginBackgroundTask { [weak self] in self?.endBackground() } }
        worker = Task { [weak self] in
            var first = true
            while let self, !Task.isCancelled, let job = self.jobs.first(where: { $0.state == .waiting }) {
                if !first { try? await Task.sleep(for: .seconds(3)); if Task.isCancelled { return } }
                first = false
                guard self.jobs.contains(where: { $0.id == job.id }) else { continue }
                if await self.run(job) == false { break }
            }
            guard let self, !Task.isCancelled else { return }
            self.worker = nil; self.endBackground()
        }
    }

    private func endBackground() {
        guard background != .invalid else { return }
        UIApplication.shared.endBackgroundTask(background); background = .invalid
    }

    func note(_ line: String) {
        log.append(Date().formatted(date: .omitted, time: .standard) + " " + line)
        if log.count > 300 { log.removeFirst(log.count - 300) }
    }

    /// 유튜브가 막아 멈춰야 하면 false
    private func run(_ job: Job) async -> Bool {
        let id = job.id
        note("영상 \(id)")
        do {
            let said = try await save(job)
            set(id, .done(said))
        } catch {
            if Task.isCancelled || error is CancellationError { note("취소함"); return true }
            note("실패: " + Self.detail(error))
            set(id, .failed(Self.message(error)))
            save()
            if case SaveError.http(429) = error {
                for j in jobs where j.state == .waiting { set(j.id, .failed("유튜브가 잠시 막아 멈췄습니다. 몇 시간 뒤에 다시 시도해 주세요.")) }
                save()
                return false
            }
        }
        save()
        return true
    }

    private func save(_ job: Job) async throws -> String {
        let id = job.id
        // 이미 있는 곡이면 목록에만 넣고, 없는 동영상만 더 받는다.
        if let t = library[id] {
            library.change { d in if let l = job.list { d.add(id, to: l) } }
            guard job.video == true, !t.hasVideo, !t.isLocal else { return "보관함에 있던 곡입니다" }
            set(id, .finding)
            try await saveVideo(id, in: try await AudioSaver.streams(id: id) { [weak self] in await self?.note($0) }, from: 0)
            return "저장 완료"
        }
        set(id, .finding)
        var found = VideoInfo(title: job.title, artist: "")
        do { found = try await AudioSaver.info(id: id) } catch { try Task.checkCancellation(); note("제목을 읽지 못함: \(Self.detail(error))") }
        if let i = jobs.firstIndex(where: { $0.id == id }) { jobs[i].title = found.title }
        let streams = try await AudioSaver.streams(id: id) { [weak self] in await self?.note($0) }
        let stream = try await AudioSaver.audio(in: streams) { [weak self] in await self?.note($0) }
        // 동영상이 훨씬 크므로 소리는 앞의 15%로 센다.
        let share = job.video == true ? 0.15 : 1.0
        let raw = try await receive(stream, id, 0...share)
        defer { try? FileManager.default.removeItem(at: raw) }

        if share == 1 { set(id, .finishing) }
        let cover = await AudioSaver.cover(id: id)
        let file = VideoURL.safeFileName(found.title) + " [\(id)].m4a"
        let seconds = try await AudioSaver.finish(raw, info: found, cover: cover, duration: Transfer.duration(of: stream.url), to: Files.music.appending(path: file))
        try Task.checkCancellation()
        if let cover { Covers.save(cover, id) }
        let artist = found.artist.hasSuffix(" - Topic") ? String(found.artist.dropLast(8)) : found.artist
        library.add(Track(id: id, title: found.title, artist: artist, file: file, duration: Int(seconds.rounded())), to: job.list)
        library.measure(id)
        // 소리는 이미 저장했으므로 자막을 못 받아도 성공이다.
        let words = await captions(id)
        note("저장 완료: 길이 \(clock(seconds))")
        if jobs.first(where: { $0.id == id })?.video == true { try await saveVideo(id, in: streams, from: share < 1 ? share : 0) }
        return "저장 완료" + (cover == nil ? " · 커버 없음" : "") + (words ? " · 가사 있음" : "")
    }

    /// 유튜브가 주소를 열 때까지 기다렸다가 임시 파일로 받는다.
    private func receive(_ stream: YouTubeKit.Stream, _ id: String, _ part: ClosedRange<Double>) async throws -> URL {
        while case let left = stream.availableAt.timeIntervalSinceNow, left > 0 {
            set(id, .opening(Int(left.rounded(.up))))
            try await Task.sleep(for: .seconds(min(1, left)))
        }
        set(id, .receiving(part.lowerBound))
        let began = Date()
        let raw = try await AudioSaver.download(stream.url) { [weak self] p in
            await self?.set(id, .receiving(((part.lowerBound + p * (part.upperBound - part.lowerBound)) * 100).rounded() / 100))
        }
        note("받기 완료: \(((try? raw.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0) / 1024)KB, \(String(format: "%.1f", Date().timeIntervalSince(began)))초")
        return raw
    }

    /// 소리를 저장한 곡에 동영상을 더한다. 실패해도 소리는 보관함에 남고, 다시 시도하면 동영상만 받는다.
    private func saveVideo(_ id: String, in streams: [YouTubeKit.Stream], from: Double) async throws {
        do {
            let stream = try await AudioSaver.video(in: streams) { [weak self] in await self?.note($0) }
            let raw = try await receive(stream, id, from...1)
            defer { try? FileManager.default.removeItem(at: raw) }
            set(id, .finishing)
            try await AudioSaver.finishVideo(raw, duration: Transfer.duration(of: stream.url), to: Files.video(id))
            try Task.checkCancellation()
            // 받는 사이에 곡을 지웠으면 동영상도 남기지 않는다.
            guard library[id] != nil else { try? FileManager.default.removeItem(at: Files.video(id)); return }
            library.change { $0.update(id) { $0.video = true } }
            note("동영상 저장 완료")
        } catch {
            if Task.isCancelled || error is CancellationError { throw CancellationError() }
            // 유튜브가 막은 것과 볼 수 있는 동영상이 없는 것은 그대로 알린다.
            if let e = error as? SaveError, e == .http(429) || e == .noVideo { throw e }
            note("동영상 실패: " + Self.detail(error))
            throw SaveError.videoFailed
        }
    }

    /// 유튜브 자막을 가사로 받는다.
    @discardableResult
    func captions(_ id: String) async -> Bool {
        guard let l = try? await Captions.fetch(id, log: { [weak self] in await self?.note($0) }) else { return false }
        library.loadLyrics(id)
        library.setLyrics(l.keeping(library.lyrics[id]), id)
        return true
    }

    /// 사람이 만든 한국어 자막. 받지 못했거나 없으면 nil
    func korean(_ id: String) async -> [LyricLine]? { try? await Captions.korean(id, log: { [weak self] in await self?.note($0) }) }

    static func detail(_ error: Error) -> String {
        if let e = error as? SaveError { return "\(e)" }
        if let e = error as? YouTubeKitError { return "YouTubeKit \(e.rawValue)" }
        let e = error as NSError
        return "\(e.domain) \(e.code) \(e.localizedDescription)"
    }

    static func message(_ error: Error) -> String {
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
        case let e as CocoaError where e.code == .fileWriteOutOfSpace: "아이폰 저장 공간이 부족합니다."
        default: "저장하지 못했습니다. 설정에서 저장 기록을 복사해 알려 주세요."
        }
    }
}

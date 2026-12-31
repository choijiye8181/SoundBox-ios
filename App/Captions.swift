import Foundation
import SoundBoxCore

/// 유튜브 자막을 가사로 받는다. 자막만 요청하며, 막히면 우회하지 않고 가사 없이 끝낸다.
enum Captions {
    private struct Client {
        let name, version, number, agent: String
        var extra: [String: Any] = [:]
    }

    private static let clients = [
        Client(name: "ANDROID_VR", version: "1.65.10", number: "28",
               agent: "com.google.android.apps.youtube.vr.oculus/1.65.10 (Linux; U; Android 12L; eureka-user Build/SQ3A.220605.009.A1) gzip",
               extra: ["androidSdkVersion": 32, "deviceMake": "Oculus", "deviceModel": "Quest 3", "osName": "Android", "osVersion": "12L"]),
        Client(name: "VISIONOS", version: "1.02", number: "101",
               agent: "Mozilla/5.0 (Macintosh; Intel Mac OS X 15_7_3) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/26.0 Safari/605.1.15",
               extra: ["deviceMake": "Apple", "deviceModel": "RealityDevice17,1", "osName": "visionOS", "osVersion": "26.5.23O471"]),
    ]

    private struct Answer: Decodable {
        struct Status: Decodable { let status: String? }
        let playabilityStatus: Status?
        struct Captions: Decodable { let playerCaptionsTracklistRenderer: CaptionList? }
        let captions: Captions?
    }

    /// 자막이 없는 영상이면 nil
    static func fetch(_ id: String, log: AudioSaver.Log) async throws -> Lyrics? {
        try await each(id, log: log) { list, c in
            guard let item = list.best else { return nil }
            await log("자막: \(item.languageCode)\(item.auto ? " 자동" : ""), \(c.name)")
            var lines = try await read(item, c)
            guard !lines.isEmpty else { await log("자막이 비어 있음"); return nil }
            // 외국어 노래에 사람이 만든 한국어 자막이 있으면 번역으로 함께 넣는다.
            if let k = list.korean, k.languageCode != item.languageCode, let ko = try? await read(k, c) {
                let r = Translation.merge(ko, into: lines)
                lines = r.lines
                await log("한국어 자막: \(r.changed)줄")
            }
            return Lyrics(source: item.auto ? .auto : .caption, confirmed: false, lines: lines)
        }
    }

    /// 사람이 만든 한국어 자막만 받는다. 없으면 nil
    static func korean(_ id: String, log: AudioSaver.Log) async throws -> [LyricLine]? {
        try await each(id, log: log) { list, c in
            guard let k = list.korean else { return nil }
            let lines = try await read(k, c)
            return lines.isEmpty ? nil : lines
        }
    }

    /// 자막 목록을 얻어 body에 넘긴다. 쓸 것이 없으면 다른 방법으로 한 번 더 묻는다.
    private static func each<T>(_ id: String, log: AudioSaver.Log, _ body: (CaptionList, Client) async throws -> T?) async throws -> T? {
        var page = URLRequest(url: URL(string: "https://www.youtube.com/watch?v=\(id)&hl=ko")!, timeoutInterval: 20)
        page.setValue(clients[1].agent, forHTTPHeaderField: "User-Agent")
        let html = String(decoding: try await URLSession.shared.data(for: page).0, as: UTF8.self)
        let visitor = html.firstMatch(of: #/"visitorData":"([^"]+)"/#).map { String($0.output.1) }

        var problem: Error?
        for c in clients {
            do {
                let answer = try await ask(id, c, visitor)
                guard let list = answer.captions?.playerCaptionsTracklistRenderer, list.best != nil else {
                    await log("자막 없음: \(c.name) \(answer.playabilityStatus?.status ?? "?")"); continue
                }
                if let made = try await body(list, c) { return made }
            } catch is CancellationError { throw CancellationError() }
            catch { problem = error; await log("자막 실패: \(Downloads.detail(error))") }
        }
        if let problem { throw problem }
        return nil
    }

    private static func read(_ item: CaptionList.Item, _ c: Client) async throws -> [LyricLine] {
        // 서명이 바뀌지 않게 주소는 받은 그대로 두고 형식만 덧붙인다.
        let base = (item.baseUrl.hasPrefix("/") ? "https://www.youtube.com" : "") + item.baseUrl.replacing(#/&fmt=[^&]*/#, with: "")
        guard let u = URL(string: base + "&fmt=json3") else { return [] }
        var r = URLRequest(url: u, timeoutInterval: 20)
        r.setValue(c.agent, forHTTPHeaderField: "User-Agent")
        let (data, response) = try await URLSession.shared.data(for: r)
        let code = (response as? HTTPURLResponse)?.statusCode ?? 0
        guard code == 200 else { throw SaveError.http(code) }
        return data.isEmpty ? [] : try LyricsText.parseJson3(data)
    }

    private static func ask(_ id: String, _ c: Client, _ visitor: String?) async throws -> Answer {
        var r = URLRequest(url: URL(string: "https://www.youtube.com/youtubei/v1/player?prettyPrint=false")!, timeoutInterval: 20)
        var client: [String: Any] = ["clientName": c.name, "clientVersion": c.version, "hl": "ko", "gl": "KR"]
        client.merge(c.extra) { $1 }
        if let visitor { client["visitorData"] = visitor; r.setValue(visitor, forHTTPHeaderField: "X-Goog-Visitor-Id") }
        r.httpMethod = "POST"
        r.httpBody = try JSONSerialization.data(withJSONObject: ["context": ["client": client], "videoId": id, "contentCheckOk": true, "racyCheckOk": true])
        r.setValue("application/json", forHTTPHeaderField: "Content-Type")
        r.setValue(c.agent, forHTTPHeaderField: "User-Agent")
        r.setValue(c.number, forHTTPHeaderField: "X-YouTube-Client-Name")
        r.setValue(c.version, forHTTPHeaderField: "X-YouTube-Client-Version")
        let (data, response) = try await URLSession.shared.data(for: r)
        let code = (response as? HTTPURLResponse)?.statusCode ?? 0
        guard code == 200 else { throw SaveError.http(code) }
        return try JSONDecoder().decode(Answer.self, from: data)
    }
}

/// 사용자가 찾기를 누를 때만 LRCLIB에 묻는다.
enum LyricsSearch {
    struct Hit: Decodable, Identifiable {
        let id: Int
        let trackName: String?
        let artistName: String?
        let duration: Double?
        let plainLyrics: String?
        let syncedLyrics: String?
        var timed: Bool { !(syncedLyrics ?? "").isEmpty }
        var lines: [LyricLine] { LyricsText.parse(timed ? syncedLyrics! : plainLyrics ?? "") }
    }

    static func find(title: String, artist: String, duration: Int) async throws -> [Hit] {
        var c = URLComponents(string: "https://lrclib.net/api/search")!
        c.queryItems = [.init(name: "track_name", value: title)] + (artist.isEmpty ? [] : [.init(name: "artist_name", value: artist)])
        // URLComponents는 +를 그대로 두는데 서버는 이를 띄어쓰기로 읽는다.
        c.percentEncodedQuery = c.percentEncodedQuery?.replacingOccurrences(of: "+", with: "%2B")
        var r = URLRequest(url: c.url!, timeoutInterval: 20)
        r.setValue("SoundBox", forHTTPHeaderField: "User-Agent")
        let (data, response) = try await URLSession.shared.data(for: r)
        let code = (response as? HTTPURLResponse)?.statusCode ?? 0
        guard code == 200 else { throw SaveError.http(code) }
        // 시간 정보가 있고 길이가 비슷한 가사부터 보여 준다.
        func rank(_ h: Hit) -> Double { (h.timed ? 0 : 10000) + abs((h.duration ?? 9999) - Double(duration)) }
        return try JSONDecoder().decode([Hit].self, from: data).filter { !$0.lines.isEmpty }.sorted { rank($0) < rank($1) }
    }
}

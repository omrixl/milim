import Foundation

struct LyricLine: Codable, Hashable, Identifiable {
    var id: Int
    var t: Double
    var text: String
}

struct Song: Codable, Hashable, Identifiable {
    var key: String
    var title: String
    var artist: String
    var album: String?
    var duration: Double
    var synced: [LyricLine]
    var plain: String?
    var instrumental: Bool
    var spotifyId: String?
    var savedAt: Date
    var id: String { key }

    var hasSynced: Bool { !synced.isEmpty }
    var isHebrew: Bool { (title + artist).unicodeScalars.contains { (0x0590...0x05FF).contains($0.value) } }
}

enum LRC {
    private static let tag = try! NSRegularExpression(pattern: #"\[(\d{1,3}):(\d{1,2}(?:[.:]\d{1,3})?)\]"#)

    static func parse(_ text: String) -> [LyricLine] {
        var out: [(Double, String)] = []
        for raw in text.components(separatedBy: .newlines) {
            let ns = raw as NSString
            let matches = tag.matches(in: raw, range: NSRange(location: 0, length: ns.length))
            guard let last = matches.last else { continue }
            let body = ns.substring(from: last.range.location + last.range.length)
                .trimmingCharacters(in: .whitespaces)
            for m in matches {
                let mm = Double(ns.substring(with: m.range(at: 1))) ?? 0
                let ss = Double(ns.substring(with: m.range(at: 2)).replacingOccurrences(of: ":", with: ".")) ?? 0
                out.append((mm * 60 + ss, body))
            }
        }
        return out.sorted { $0.0 < $1.0 }.enumerated().map { LyricLine(id: $0.offset, t: $0.element.0, text: $0.element.1) }
    }

    /// Index of the line being sung at time t, or -1 before the first line.
    static func index(at t: Double, in lines: [LyricLine]) -> Int {
        var lo = 0, hi = lines.count - 1, ans = -1
        while lo <= hi {
            let mid = (lo + hi) / 2
            if lines[mid].t <= t { ans = mid; lo = mid + 1 } else { hi = mid - 1 }
        }
        return ans
    }

    static func norm(_ s: String) -> String {
        var x = s.lowercased()
        for p in [#"\(.*?\)"#, #"\[.*?\]"#, #"\s-\s.*(remaster|version|live|edit|mix|mono|stereo).*$"#] {
            x = x.replacingOccurrences(of: p, with: " ", options: .regularExpression)
        }
        x = x.replacingOccurrences(of: #"[^\p{L}\p{N}]+"#, with: " ", options: .regularExpression)
        return x.trimmingCharacters(in: .whitespaces)
    }

    static func key(artist: String, title: String) -> String { norm(artist) + "|" + norm(title) }

    static func time(_ t: Double) -> String {
        let s = max(0, Int(t.rounded(.down)))
        return String(format: "%d:%02d", s / 60, s % 60)
    }
}

/// Lyrics library kept on the phone, so songs seen once work without internet.
@MainActor
final class LyricsStore: ObservableObject {
    @Published private(set) var songs: [Song] = []
    private var missing = Set<String>()
    private let fileURL: URL

    init() {
        let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("milim", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true,
            attributes: [.protectionKey: FileProtectionType.completeUntilFirstUserAuthentication])
        fileURL = dir.appendingPathComponent("songs.json")
        if let data = try? Data(contentsOf: fileURL),
           let list = try? JSONDecoder().decode([Song].self, from: data) {
            songs = list.sorted { $0.savedAt > $1.savedAt }
        }
    }

    func cached(key: String? = nil, spotifyId: String? = nil) -> Song? {
        if let id = spotifyId, let s = songs.first(where: { $0.spotifyId == id }) { return s }
        if let k = key { return songs.first(where: { $0.key == k }) }
        return nil
    }

    func save(_ song: Song) {
        var s = song
        s.savedAt = Date()
        songs.removeAll { $0.key == s.key }
        songs.insert(s, at: 0)
        persist()
    }

    func delete(_ song: Song) {
        songs.removeAll { $0.key == song.key }
        persist()
    }

    private var writeScheduled = false

    /// Writes the library to disk, at most once a second, so a big download doesn't rewrite it per song.
    private func persist() {
        guard !writeScheduled else { return }
        writeScheduled = true
        Task { @MainActor in
            try? await Task.sleep(for: .seconds(1))
            writeScheduled = false
            let list = songs
            let url = fileURL
            await Task.detached(priority: .utility) {
                if let data = try? JSONEncoder().encode(list) {
                    try? data.write(to: url, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
                }
            }.value
        }
    }

    /// Finds lyrics: phone first, then LRCLIB. Saves what it finds.
    func lyrics(title: String, artist: String, album: String?, duration: Double, spotifyId: String?) async -> Song? {
        if case .found(let s) = await fetch(title: title, artist: artist, album: album, duration: duration, spotifyId: spotifyId) {
            return s
        }
        return nil
    }

    /// Like `lyrics`, but says whether a missing song is really missing or the network failed.
    func fetch(title: String, artist: String, album: String?, duration: Double, spotifyId: String?) async -> LRCLib.Fetch {
        let key = LRC.key(artist: artist, title: title)
        if var s = cached(key: key, spotifyId: spotifyId) {
            if s.spotifyId == nil, let id = spotifyId { s.spotifyId = id; save(s) }
            return .found(s)
        }
        if missing.contains(key) { return .none }
        var result = await LRCLib.get(title: title, artist: artist, album: album, duration: duration)
        if case .failed = result { return .failed }
        if result.song?.hasSynced != true {
            let better = await LRCLib.bestMatch(title: title, artist: artist, duration: duration)
            if let b = better.song, b.hasSynced || result.song == nil { result = .found(b) }
            else if case .failed = better, result.song == nil { return .failed }
        }
        guard var s = result.song else {
            missing.insert(key)
            return .none
        }
        s.key = key
        s.title = title
        s.artist = artist
        s.spotifyId = spotifyId
        save(s)
        return .found(s)
    }
}

/// lrclib.net: free, open lyrics database with time-synced lyrics.
enum LRCLib {
    enum Fetch {
        case found(Song), none, failed
        var song: Song? { if case .found(let s) = self { return s }; return nil }
    }

    struct Item: Decodable {
        let trackName: String?
        let artistName: String?
        let albumName: String?
        let duration: Double?
        let instrumental: Bool?
        let plainLyrics: String?
        let syncedLyrics: String?
    }

    /// The answer and its status code; code 0 means the request never got an answer.
    private static func send(_ path: String, _ query: [URLQueryItem]) async -> (Data?, Int) {
        var c = URLComponents(string: "https://lrclib.net/api/" + path)!
        c.queryItems = query
        var r = URLRequest(url: c.url!, timeoutInterval: 12)
        r.setValue("Milim/1.0 (https://github.com/omrixl/milim)", forHTTPHeaderField: "User-Agent")
        guard let (data, resp) = try? await URLSession.shared.data(for: r) else { return (nil, 0) }
        let code = (resp as? HTTPURLResponse)?.statusCode ?? 0
        return (code == 200 ? data : nil, code)
    }

    private static func request(_ path: String, _ query: [URLQueryItem]) async -> Data? {
        await send(path, query).0
    }

    static func song(from i: Item) -> Song {
        let title = i.trackName ?? ""
        let artist = i.artistName ?? ""
        return Song(key: LRC.key(artist: artist, title: title), title: title, artist: artist,
                    album: i.albumName, duration: i.duration ?? 0,
                    synced: LRC.parse(i.syncedLyrics ?? ""), plain: i.plainLyrics,
                    instrumental: i.instrumental ?? false, spotifyId: nil, savedAt: Date())
    }

    static func get(title: String, artist: String, album: String?, duration: Double) async -> Fetch {
        var q = [URLQueryItem(name: "track_name", value: title), URLQueryItem(name: "artist_name", value: artist)]
        if let a = album, !a.isEmpty { q.append(URLQueryItem(name: "album_name", value: a)) }
        if duration > 0 { q.append(URLQueryItem(name: "duration", value: String(Int(duration.rounded())))) }
        let (d, code) = await send("get", q)
        if code == 404 { return .none }
        guard let d, let i = try? JSONDecoder().decode(Item.self, from: d) else { return .failed }
        let s = song(from: i)
        return (s.hasSynced || s.plain != nil || s.instrumental) ? .found(s) : .none
    }

    static func search(_ text: String) async -> [Song] {
        guard let d = await request("search", [URLQueryItem(name: "q", value: text)]),
              let items = try? JSONDecoder().decode([Item].self, from: d) else { return [] }
        return items.map(song(from:))
    }

    static func bestMatch(title: String, artist: String, duration: Double) async -> Fetch {
        let (d, _) = await send("search", [URLQueryItem(name: "track_name", value: title),
                                           URLQueryItem(name: "artist_name", value: artist)])
        guard let d, let items = try? JSONDecoder().decode([Item].self, from: d) else { return .failed }
        let list = items.map(song(from:))
        let close = { (s: Song) in duration <= 0 || abs(s.duration - duration) <= 6 }
        let pick = list.first { $0.hasSynced && close($0) } ?? list.first { $0.hasSynced } ?? list.first { $0.plain != nil }
        return pick.map { .found($0) } ?? .none
    }
}

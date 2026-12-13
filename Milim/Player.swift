import Foundation
import SwiftUI
import UIKit
import ActivityKit
import AVFoundation
import MediaPlayer
import Network

enum Source: String {
    case none, spotify, appleMusic, manual
    var label: String {
        switch self {
        case .none: return "לא מחובר"
        case .spotify: return "מסונכרן עם Spotify"
        case .appleMusic: return "מסונכרן עם Apple Music"
        case .manual: return "מצב ידני"
        }
    }
}

enum LyricsState: Equatable { case idle, loading, found, notFound }

/// Knows which song plays, where in the song we are, and which line to show.
@MainActor
final class Player: ObservableObject {
    let store: LyricsStore
    let spotify: Spotify
    let remote: SpotifyRemote

    @Published private(set) var source: Source = .none
    @Published private(set) var track: Track?
    @Published private(set) var song: Song?
    @Published private(set) var lyricsState: LyricsState = .idle
    @Published private(set) var isPlaying = false
    @Published private(set) var online = true
    @Published private(set) var lineIndex = -1
    /// The song comes straight from the Spotify app on the phone, which works without internet.
    @Published private(set) var direct = false
    @Published var status: String?
    @Published var carMode: Bool { didSet { UserDefaults.standard.set(carMode, forKey: "carMode"); carModeChanged() } }
    @Published var useAppleMusic: Bool { didSet { UserDefaults.standard.set(useAppleMusic, forKey: "useAppleMusic") } }
    @Published var globalOffset: Double { didSet { UserDefaults.standard.set(globalOffset, forKey: "offset") } }

    private var basePos: Double = 0
    private var baseAt = Date()
    private var songOffset: Double = 0
    private var pollTask: Task<Void, Never>?
    private var tickTask: Task<Void, Never>?
    private let monitor = NWPathMonitor()
    private var activity: Activity<LyricsActivityAttributes>?
    private var lastPushed: LyricsActivityAttributes.ContentState?
    private let keepAlive = KeepAlive()
    private var loadingKey: String?
    private var lastRemoteRefresh = Date.distantPast

    init(store: LyricsStore, spotify: Spotify, remote: SpotifyRemote) {
        self.store = store
        self.spotify = spotify
        self.remote = remote
        carMode = UserDefaults.standard.bool(forKey: "carMode")
        useAppleMusic = UserDefaults.standard.bool(forKey: "useAppleMusic")
        globalOffset = UserDefaults.standard.double(forKey: "offset")
        monitor.pathUpdateHandler = { [weak self] path in
            Task { @MainActor in self?.online = path.status == .satisfied }
        }
        monitor.start(queue: DispatchQueue(label: "milim.net"))
        if useAppleMusic { MPMusicPlayerController.systemMusicPlayer.beginGeneratingPlaybackNotifications() }
        start()
        if carMode { carModeChanged() }
    }

    // MARK: clock

    var position: Double {
        let p = basePos + (isPlaying ? Date().timeIntervalSince(baseAt) : 0)
        return source == .manual ? p : p + globalOffset + songOffset
    }

    func position(at date: Date) -> Double {
        let p = basePos + (isPlaying ? date.timeIntervalSince(baseAt) : 0)
        return source == .manual ? p : p + globalOffset + songOffset
    }

    var duration: Double { track?.duration ?? song?.duration ?? 0 }

    private func rebase(_ pos: Double, playing: Bool) {
        basePos = pos
        baseAt = Date()
        isPlaying = playing
    }

    // MARK: loops

    private func start() {
        pollTask?.cancel()
        pollTask = Task { [weak self] in
            while !Task.isCancelled {
                await self?.poll()
                let fg = UIApplication.shared.applicationState == .active
                try? await Task.sleep(for: .seconds(fg ? 2 : 3))
            }
        }
        tickTask?.cancel()
        tickTask = Task { [weak self] in
            while !Task.isCancelled {
                self?.tick()
                try? await Task.sleep(for: .milliseconds(200))
            }
        }
    }

    private func tick() {
        guard let lines = song?.synced, !lines.isEmpty else {
            if lineIndex != -1 { lineIndex = -1 }
            pushActivity()
            return
        }
        let i = LRC.index(at: position, in: lines)
        if i != lineIndex { lineIndex = i }
        pushActivity()
    }

    private func poll() async {
        if source == .manual { return }
        if useAppleMusic, let np = appleMusicNow(), np.isPlaying || source == .appleMusic {
            direct = false
            await apply(np, from: .appleMusic)
            return
        }
        // The Spotify app on the phone first: it needs no internet and knows the exact position.
        if remote.connected {
            if Date().timeIntervalSince(lastRemoteRefresh) > 15 {
                lastRemoteRefresh = Date()
                remote.refresh()
            }
            direct = true
            if let np = remote.nowPlaying {
                await apply(np, from: .spotify)
            } else {
                source = .spotify
                isPlaying = false
            }
            return
        }
        direct = false
        if remote.linked { remote.attempt() }
        guard spotify.connected, online else {
            if source != .none, !spotify.connected { source = .none }
            return
        }
        do {
            if let np = try await spotify.currentlyPlaying() {
                await apply(np, from: .spotify)
            } else if source == .spotify {
                isPlaying = false
            } else {
                source = .spotify
            }
        } catch {
            if !spotify.connected { source = .none }
        }
    }

    private func apply(_ np: NowPlaying, from src: Source) async {
        source = src
        let sameTrack = track?.id == np.track.id
        track = np.track
        let lag = Date().timeIntervalSince(np.fetchedAt)
        let target = np.progress + (np.isPlaying ? lag : 0)
        // Small drifts are ignored so the lyrics don't jump.
        if !sameTrack || np.isPlaying != isPlaying || abs((basePos + (isPlaying ? Date().timeIntervalSince(baseAt) : 0)) - target) > 0.6 {
            rebase(target, playing: np.isPlaying)
        }
        if !sameTrack {
            songOffset = 0
            await load(np.track)
        }
    }

    private func load(_ t: Track) async {
        let key = LRC.key(artist: t.artist, title: t.title)
        loadingKey = key
        if let s = store.cached(key: key, spotifyId: src(t)) {
            song = s; lyricsState = .found; return
        }
        song = nil
        lyricsState = .loading
        let s = await store.lyrics(title: t.title, artist: t.artist, album: t.album, duration: t.duration, spotifyId: src(t))
        guard loadingKey == key else { return }
        song = s
        lyricsState = s == nil ? .notFound : .found
    }

    private func src(_ t: Track) -> String? { t.id.hasPrefix("am:") ? nil : t.id }

    private func appleMusicNow() -> NowPlaying? {
        let mp = MPMusicPlayerController.systemMusicPlayer
        guard let item = mp.nowPlayingItem, let title = item.title else { return nil }
        let t = Track(id: "am:\(item.persistentID)", title: title, artist: item.artist ?? "",
                      album: item.albumTitle, duration: item.playbackDuration, imageURL: nil)
        return NowPlaying(track: t, progress: mp.currentPlaybackTime.isFinite ? mp.currentPlaybackTime : 0,
                          isPlaying: mp.playbackState == .playing, fetchedAt: Date())
    }

    func enableAppleMusic(_ on: Bool) {
        guard on else { useAppleMusic = false; return }
        MPMediaLibrary.requestAuthorization { status in
            Task { @MainActor in
                self.useAppleMusic = status == .authorized
                if status == .authorized {
                    MPMusicPlayerController.systemMusicPlayer.beginGeneratingPlaybackNotifications()
                } else {
                    self.status = "צריך לאשר גישה ל-Apple Music בהגדרות של האייפון"
                }
            }
        }
    }

    // MARK: manual mode (flights, other players)

    func playManual(_ s: Song, from pos: Double = 0) {
        source = .manual
        track = Track(id: "manual:\(s.key)", title: s.title, artist: s.artist, album: s.album, duration: s.duration, imageURL: nil)
        song = s
        lyricsState = .found
        rebase(pos, playing: true)
        tick()
    }

    func toggleManual() {
        guard source == .manual else { return }
        rebase(position, playing: !isPlaying)
    }

    func seek(by d: Double) {
        guard source == .manual else { return }
        rebase(max(0, position + d), playing: isPlaying)
    }

    func exitManual() {
        source = .none
        track = nil
        song = nil
        lyricsState = .idle
        isPlaying = false
        Task { await poll() }
    }

    /// Tapping a line means "this is being sung now".
    func sync(to line: LyricLine) {
        if source == .manual {
            rebase(line.t, playing: isPlaying)
        } else {
            songOffset += line.t - position
        }
        tick()
    }

    func useLyrics(_ s: Song) {
        var s = s
        if let t = track, source != .manual {
            s.key = LRC.key(artist: t.artist, title: t.title)
            s.title = t.title
            s.artist = t.artist
            s.spotifyId = src(t)
        }
        store.save(s)
        song = s
        lyricsState = .found
    }

    func prefetchRecent() async -> (saved: Int, total: Int) {
        guard let list = try? await spotify.recentlyPlayed() else { return (0, 0) }
        var saved = 0
        for t in list {
            if await store.lyrics(title: t.title, artist: t.artist, album: t.album, duration: t.duration, spotifyId: t.id) != nil {
                saved += 1
            }
        }
        return (saved, list.count)
    }

    // MARK: car screen (Live Activity)

    private func carModeChanged() {
        if carMode {
            keepAlive.start()
            pushActivity(force: true)
        } else {
            keepAlive.stop()
            let a = activity
            activity = nil
            lastPushed = nil
            Task { await a?.end(nil, dismissalPolicy: .immediate) }
        }
    }

    private func pushActivity(force: Bool = false) {
        guard carMode, let t = track else { return }
        let lines = song?.synced ?? []
        let i = lineIndex
        var line = ""
        var next = ""
        if lines.isEmpty {
            line = lyricsState == .loading ? "מחפש מילים…" : (song?.plain != nil ? "אין מילים מסונכרנות" : "לא מצאתי מילים")
        } else {
            line = i >= 0 ? lines[i].text : "♪"
            if line.isEmpty { line = "♪" }
            let n = lines.dropFirst(max(i + 1, 0)).first { !$0.text.isEmpty }
            next = n?.text ?? ""
        }
        let d = duration
        let state = LyricsActivityAttributes.ContentState(
            title: t.title, artist: t.artist, line: line, next: next,
            progress: d > 0 ? min(1, max(0, position / d)) : 0, isPlaying: isPlaying)
        if !force, let last = lastPushed, last.line == state.line, last.title == state.title,
           last.isPlaying == state.isPlaying, abs(last.progress - state.progress) < 0.08 { return }
        lastPushed = state
        let content = ActivityContent(state: state, staleDate: Date().addingTimeInterval(120))
        if let a = activity, a.activityState == .active {
            Task { await a.update(content) }
        } else if ActivityAuthorizationInfo().areActivitiesEnabled {
            activity = try? Activity.request(attributes: LyricsActivityAttributes(), content: content, pushType: nil)
            if activity == nil { status = "לא הצלחתי להציג את המילים במסך הנעילה וברכב" }
        } else {
            status = "צריך להפעיל Live Activities בהגדרות של מילים באייפון"
        }
    }
}

/// Keeps the app awake in the background with silent audio mixed under the music,
/// so the lyrics on the car screen keep moving.
final class KeepAlive {
    private var player: AVAudioPlayer?
    private var observer: NSObjectProtocol?

    func start() {
        guard player == nil else { return }
        let session = AVAudioSession.sharedInstance()
        try? session.setCategory(.playback, options: [.mixWithOthers])
        try? session.setActive(true)
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("silence.wav")
        if !FileManager.default.fileExists(atPath: url.path) { try? Self.silentWav().write(to: url) }
        player = try? AVAudioPlayer(contentsOf: url)
        player?.numberOfLoops = -1
        player?.volume = 0.01
        player?.play()
        observer = NotificationCenter.default.addObserver(forName: AVAudioSession.interruptionNotification, object: nil, queue: .main) { [weak self] n in
            guard let raw = n.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt,
                  AVAudioSession.InterruptionType(rawValue: raw) == .ended else { return }
            try? AVAudioSession.sharedInstance().setActive(true)
            self?.player?.play()
        }
    }

    func stop() {
        player?.stop()
        player = nil
        if let o = observer { NotificationCenter.default.removeObserver(o) }
        observer = nil
        try? AVAudioSession.sharedInstance().setActive(false, options: [.notifyOthersOnDeactivation])
    }

    private static func silentWav(seconds: Int = 2, rate: Int = 8000) -> Data {
        let samples = seconds * rate
        var d = Data()
        func u32(_ v: Int) { var x = UInt32(v).littleEndian; d.append(Data(bytes: &x, count: 4)) }
        func u16(_ v: Int) { var x = UInt16(v).littleEndian; d.append(Data(bytes: &x, count: 2)) }
        d.append("RIFF".data(using: .ascii)!); u32(36 + samples * 2)
        d.append("WAVEfmt ".data(using: .ascii)!); u32(16); u16(1); u16(1); u32(rate); u32(rate * 2); u16(2); u16(16)
        d.append("data".data(using: .ascii)!); u32(samples * 2)
        d.append(Data(count: samples * 2))
        return d
    }
}

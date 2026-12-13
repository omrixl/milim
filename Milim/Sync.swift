import Foundation
import UIKit

/// Downloads lyrics for every song the user keeps in Spotify, so songs they downloaded
/// for a flight show lyrics without internet. Runs again once a day for new songs.
@MainActor
final class LibrarySync: ObservableObject {
    let store: LyricsStore
    let spotify: Spotify

    @Published private(set) var running = false
    @Published private(set) var phase = ""
    @Published private(set) var done = 0
    @Published private(set) var total = 0
    @Published private(set) var lastRun: Date?
    @Published private(set) var lastSummary: String?

    /// Songs LRCLIB had no lyrics for, by Spotify id, with when we asked. Asked again after two weeks.
    private var misses: [String: Date]
    private var task: Task<Void, Never>?

    init(store: LyricsStore, spotify: Spotify) {
        self.store = store
        self.spotify = spotify
        lastRun = UserDefaults.standard.object(forKey: "syncLastRun") as? Date
        lastSummary = UserDefaults.standard.string(forKey: "syncSummary")
        misses = (UserDefaults.standard.dictionary(forKey: "syncMisses") as? [String: Date]) ?? [:]
    }

    /// Songs from Spotify that already have lyrics on the phone.
    var readyCount: Int { store.songs.filter { $0.spotifyId != nil }.count }

    var progress: Double { total > 0 ? Double(done) / Double(total) : 0 }

    /// Once a day, quietly, when there's internet and the app is open.
    func runIfDue(online: Bool) {
        guard online, spotify.libraryAccess, !running else { return }
        if let last = lastRun, Date().timeIntervalSince(last) < 86400 { return }
        start()
    }

    func start() {
        guard !running else { return }
        task = Task { await run() }
    }

    func stop() {
        task?.cancel()
    }

    private func run() async {
        running = true
        done = 0
        total = 0
        UIApplication.shared.isIdleTimerDisabled = true
        var bg = UIApplication.shared.beginBackgroundTask(withName: "milim.sync")
        defer {
            running = false
            UIApplication.shared.isIdleTimerDisabled = false
            if bg != .invalid { UIApplication.shared.endBackgroundTask(bg); bg = .invalid }
        }

        let tracks: [Track]
        do {
            tracks = try await spotify.libraryTracks { [weak self] text in
                Task { @MainActor in self?.phase = text }
            }
        } catch {
            finish("Spotify לא אישר גישה לשירים שלך. צריך להתחבר שוב בהגדרות.", complete: false)
            return
        }

        let retryAfter = Date().addingTimeInterval(-14 * 86400)
        let todo = tracks.filter { t in
            if store.cached(key: LRC.key(artist: t.artist, title: t.title), spotifyId: t.id) != nil { return false }
            if let m = misses[t.id], m > retryAfter { return false }
            return true
        }
        total = todo.count
        phase = "מוריד מילים"
        var found = 0
        var failed = 0
        var next = 0

        // Four songs at a time keeps it quick without overloading the free lyrics service.
        let lyrics = self.store
        await withTaskGroup(of: (String, LRCLib.Fetch).self) { group in
            while next < min(4, todo.count) {
                let t = todo[next]
                next += 1
                group.addTask {
                    (t.id, await lyrics.fetch(title: t.title, artist: t.artist, album: t.album,
                                             duration: t.duration, spotifyId: t.id))
                }
            }
            while let res = await group.next() {
                switch res.1 {
                case .found: found += 1
                case .none: misses[res.0] = Date()
                case .failed: failed += 1
                }
                done += 1
                // Mostly failures means the internet is gone; stop and continue next time.
                if Task.isCancelled || (failed >= 12 && failed * 2 > done) { group.cancelAll(); break }
                if next < todo.count {
                    let t = todo[next]
                    next += 1
                    group.addTask {
                        (t.id, await lyrics.fetch(title: t.title, artist: t.artist, album: t.album,
                                                 duration: t.duration, spotifyId: t.id))
                    }
                }
            }
        }
        UserDefaults.standard.set(misses, forKey: "syncMisses")

        let ready = readyCount
        if done < total {
            finish("ההורדה נעצרה ב-\(done) מתוך \(total). אפשר להמשיך כשיש אינטרנט.", complete: false)
        } else {
            finish("\(ready) שירים מ-Spotify מוכנים בלי אינטרנט" + (found > 0 ? ", \(found) מהם חדשים." : "."), complete: true)
        }
    }

    private func finish(_ summary: String, complete: Bool) {
        phase = ""
        lastSummary = summary
        UserDefaults.standard.set(summary, forKey: "syncSummary")
        if complete {
            lastRun = Date()
            UserDefaults.standard.set(lastRun, forKey: "syncLastRun")
        }
    }
}

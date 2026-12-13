import Foundation
import UIKit
import SpotifyiOS

/// A direct link to the Spotify app on this iPhone. Unlike the Web API it needs no internet:
/// Spotify says it keeps working offline for up to 24 hours after the last time online.
final class SpotifyRemote: NSObject, ObservableObject, SPTAppRemoteDelegate, SPTAppRemotePlayerStateDelegate {
    @Published private(set) var connected = false
    /// The user linked Milim with the Spotify app at least once.
    @Published private(set) var linked = UserDefaults.standard.bool(forKey: "remoteLinked")
    @Published private(set) var lastError: String?
    private(set) var nowPlaying: NowPlaying?

    private var remote: SPTAppRemote?
    private var clientId = ""
    private var tokenProvider: (() async -> String?)?
    private var connecting = false
    private var lastAttempt = Date.distantPast

    private var savedToken: String? {
        get { Keychain.get("remoteToken").flatMap { String(data: $0, encoding: .utf8) } }
        set { Keychain.set(newValue?.data(using: .utf8), for: "remoteToken") }
    }

    func configure(clientId: String, tokenProvider: @escaping () async -> String?) {
        let id = clientId.trimmingCharacters(in: .whitespacesAndNewlines)
        self.tokenProvider = tokenProvider
        guard !id.isEmpty, id != self.clientId else { return }
        self.clientId = id
        let config = SPTConfiguration(clientID: id, redirectURL: URL(string: Spotify.redirect)!)
        let r = SPTAppRemote(configuration: config, logLevel: .none)
        r.delegate = self
        remote = r
    }

    /// Opens the Spotify app once to link. Spotify starts playing the last song if nothing is playing.
    func link() {
        guard let remote else { lastError = "צריך להדביק קודם את ה-Client ID"; return }
        remote.authorizeAndPlayURI("") { [weak self] ok in
            DispatchQueue.main.async {
                if !ok { self?.lastError = "לא מצאתי את אפליקציית Spotify באייפון" }
            }
        }
    }

    /// The Spotify app sends us back to milim://callback with a token.
    func handle(url: URL) -> Bool {
        guard let remote, let params = remote.authorizationParameters(from: url) else { return false }
        if let token = params[SPTAppRemoteAccessTokenKey] {
            savedToken = token
            remote.connectionParameters.accessToken = token
            linked = true
            UserDefaults.standard.set(true, forKey: "remoteLinked")
            lastError = nil
            attempt(force: true)
        } else if let e = params[SPTAppRemoteErrorDescriptionKey] {
            lastError = "Spotify לא אישר את החיבור: \(e)"
        }
        return true
    }

    /// Tries to connect quietly. Works only while the Spotify app is running.
    func attempt(force: Bool = false) {
        guard let remote, linked, !remote.isConnected, !connecting else { return }
        guard force || Date().timeIntervalSince(lastAttempt) > 8 else { return }
        lastAttempt = Date()
        connecting = true
        Task { @MainActor in
            // A fresh Web API token when there's internet, otherwise the one from the Spotify app.
            let fresh = await tokenProvider?()
            remote.connectionParameters.accessToken = fresh ?? savedToken
            remote.connect()
        }
    }

    func disconnect() {
        remote?.disconnect()
    }

    func unlink() {
        remote?.disconnect()
        savedToken = nil
        linked = false
        UserDefaults.standard.set(false, forKey: "remoteLinked")
    }

    /// Asks for the current state, to correct the clock now and then.
    func refresh() {
        guard let remote, remote.isConnected else { return }
        remote.playerAPI?.getPlayerState { [weak self] result, _ in
            if let state = result as? SPTAppRemotePlayerState { self?.update(state) }
        }
    }

    // MARK: SPTAppRemoteDelegate

    func appRemoteDidEstablishConnection(_ appRemote: SPTAppRemote) {
        DispatchQueue.main.async {
            self.connecting = false
            self.connected = true
            self.lastError = nil
        }
        appRemote.playerAPI?.delegate = self
        appRemote.playerAPI?.subscribe(toPlayerState: { _, _ in })
        refresh()
    }

    func appRemote(_ appRemote: SPTAppRemote, didFailConnectionAttemptWithError error: Error?) {
        DispatchQueue.main.async {
            self.connecting = false
            self.connected = false
        }
    }

    func appRemote(_ appRemote: SPTAppRemote, didDisconnectWithError error: Error?) {
        DispatchQueue.main.async {
            self.connecting = false
            self.connected = false
        }
    }

    // MARK: SPTAppRemotePlayerStateDelegate

    func playerStateDidChange(_ playerState: SPTAppRemotePlayerState) {
        update(playerState)
    }

    private func update(_ s: SPTAppRemotePlayerState) {
        let t = s.track
        guard !t.isAdvertisement, !t.isEpisode else { nowPlaying = nil; return }
        let id = t.uri.components(separatedBy: ":").last ?? t.uri
        let track = Track(id: id, title: t.name, artist: t.artist.name, album: t.album.name,
                          duration: Double(t.duration) / 1000, imageURL: nil)
        let np = NowPlaying(track: track, progress: Double(s.playbackPosition) / 1000,
                            isPlaying: !s.isPaused, fetchedAt: Date())
        DispatchQueue.main.async { self.nowPlaying = np }
    }
}

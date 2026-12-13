import Foundation
import AuthenticationServices
import CryptoKit
import Security
import UIKit

struct Track: Hashable {
    var id: String
    var title: String
    var artist: String
    var album: String?
    var duration: Double
    var imageURL: URL?
}

struct NowPlaying {
    var track: Track
    var progress: Double
    var isPlaying: Bool
    var fetchedAt: Date
}

enum Keychain {
    static func set(_ data: Data?, for key: String) {
        let base: [String: Any] = [kSecClass as String: kSecClassGenericPassword,
                                   kSecAttrService as String: "milim",
                                   kSecAttrAccount as String: key]
        SecItemDelete(base as CFDictionary)
        guard let data else { return }
        var add = base
        add[kSecValueData as String] = data
        add[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlock
        SecItemAdd(add as CFDictionary, nil)
    }

    static func get(_ key: String) -> Data? {
        let q: [String: Any] = [kSecClass as String: kSecClassGenericPassword,
                                kSecAttrService as String: "milim",
                                kSecAttrAccount as String: key,
                                kSecReturnData as String: true,
                                kSecMatchLimit as String: kSecMatchLimitOne]
        var out: AnyObject?
        return SecItemCopyMatching(q as CFDictionary, &out) == errSecSuccess ? out as? Data : nil
    }
}

enum SpotifyError: LocalizedError {
    case noClientId, cancelled, badResponse(String), needsReconnect
    var errorDescription: String? {
        switch self {
        case .needsReconnect: return "צריך להתחבר שוב ל-Spotify כדי לאשר גישה לשירים שלך"
        case .noClientId: return "צריך להדביק קודם את ה-Client ID מ-Spotify"
        case .cancelled: return "החיבור בוטל"
        case .badResponse(let s): return "Spotify לא אישר את החיבור: \(s)"
        }
    }
}

/// Spotify Web API with PKCE: no server and no secret needed.
@MainActor
final class Spotify: NSObject, ObservableObject, ASWebAuthenticationPresentationContextProviding {
    static let redirect = "milim://callback"
    private struct Tokens: Codable { var access: String; var refresh: String; var expires: Date; var scope: String? }
    static let scopes = "user-read-currently-playing user-read-playback-state user-read-recently-played user-library-read playlist-read-private playlist-read-collaborative app-remote-control"

    @Published var clientId: String {
        didSet { UserDefaults.standard.set(clientId.trimmingCharacters(in: .whitespacesAndNewlines), forKey: "spotifyClientId") }
    }
    @Published private(set) var connected = false
    /// True when the saved connection can read the user's songs and playlists.
    @Published private(set) var libraryAccess = false
    private var tokens: Tokens? {
        didSet {
            Keychain.set(tokens.flatMap { try? JSONEncoder().encode($0) }, for: "spotify")
            connected = tokens != nil
            libraryAccess = tokens?.scope?.contains("user-library-read") == true
        }
    }
    private var session: ASWebAuthenticationSession?

    override init() {
        clientId = UserDefaults.standard.string(forKey: "spotifyClientId") ?? ""
        super.init()
        if let d = Keychain.get("spotify"), let t = try? JSONDecoder().decode(Tokens.self, from: d) {
            tokens = t
            connected = true
            libraryAccess = t.scope?.contains("user-library-read") == true
        }
    }

    func presentationAnchor(for session: ASWebAuthenticationSession) -> ASPresentationAnchor {
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        return scenes.flatMap(\.windows).first(where: \.isKeyWindow) ?? ASPresentationAnchor()
    }

    func connect() async throws {
        let id = clientId.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !id.isEmpty else { throw SpotifyError.noClientId }
        let verifier = Self.randomString(64)
        let challenge = Data(SHA256.hash(data: Data(verifier.utf8))).base64URL
        var c = URLComponents(string: "https://accounts.spotify.com/authorize")!
        c.queryItems = [
            .init(name: "client_id", value: id),
            .init(name: "response_type", value: "code"),
            .init(name: "redirect_uri", value: Self.redirect),
            .init(name: "code_challenge_method", value: "S256"),
            .init(name: "code_challenge", value: challenge),
            .init(name: "scope", value: Self.scopes),
        ]
        let callback: URL = try await withCheckedThrowingContinuation { cont in
            let s = ASWebAuthenticationSession(url: c.url!, callbackURLScheme: "milim") { url, error in
                if let url { cont.resume(returning: url) } else { cont.resume(throwing: error ?? SpotifyError.cancelled) }
            }
            s.presentationContextProvider = self
            s.prefersEphemeralWebBrowserSession = false
            session = s
            s.start()
        }
        let items = URLComponents(url: callback, resolvingAgainstBaseURL: false)?.queryItems ?? []
        guard let code = items.first(where: { $0.name == "code" })?.value else {
            throw SpotifyError.badResponse(items.first(where: { $0.name == "error" })?.value ?? "no code")
        }
        tokens = try await tokenRequest([
            "grant_type": "authorization_code", "code": code, "redirect_uri": Self.redirect,
            "client_id": id, "code_verifier": verifier,
        ], keepRefresh: nil)
    }

    func disconnect() { tokens = nil }

    private func tokenRequest(_ form: [String: String], keepRefresh: String?) async throws -> Tokens {
        var r = URLRequest(url: URL(string: "https://accounts.spotify.com/api/token")!)
        r.httpMethod = "POST"
        r.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        r.httpBody = form.map { "\($0.key)=\($0.value.formEncoded)" }.joined(separator: "&").data(using: .utf8)
        let (data, resp) = try await URLSession.shared.data(for: r)
        struct R: Decodable { let access_token: String; let refresh_token: String?; let expires_in: Double; let scope: String? }
        guard (resp as? HTTPURLResponse)?.statusCode == 200, let t = try? JSONDecoder().decode(R.self, from: data) else {
            throw SpotifyError.badResponse(String(data: data, encoding: .utf8) ?? "")
        }
        return Tokens(access: t.access_token, refresh: t.refresh_token ?? keepRefresh ?? "",
                      expires: Date().addingTimeInterval(t.expires_in - 60), scope: t.scope ?? tokens?.scope)
    }

    private func accessToken() async throws -> String {
        guard let t = tokens else { throw SpotifyError.cancelled }
        if t.expires > Date() { return t.access }
        do {
            let n = try await tokenRequest(["grant_type": "refresh_token", "refresh_token": t.refresh,
                                            "client_id": clientId], keepRefresh: t.refresh)
            tokens = n
            return n.access
        } catch SpotifyError.badResponse(let s) where s.contains("invalid_grant") {
            tokens = nil
            throw SpotifyError.badResponse(s)
        }
    }

    /// A fresh Web API token, used also to link with the Spotify app on the phone.
    func currentAccessToken() async -> String? { try? await accessToken() }

    private func get(_ path: String) async throws -> (Data, Int) {
        let url = path.hasPrefix("https://") ? URL(string: path)! : URL(string: "https://api.spotify.com/v1/" + path)!
        for attempt in 0..<4 {
            var r = URLRequest(url: url, timeoutInterval: 12)
            r.setValue("Bearer " + (try await accessToken()), forHTTPHeaderField: "Authorization")
            let (d, resp) = try await URLSession.shared.data(for: r)
            let http = resp as? HTTPURLResponse
            if http?.statusCode == 429, attempt < 3 {
                let wait = Double(http?.value(forHTTPHeaderField: "Retry-After") ?? "") ?? Double(3 * (attempt + 1))
                try await Task.sleep(for: .seconds(min(wait, 30)))
                continue
            }
            return (d, http?.statusCode ?? 0)
        }
        return (Data(), 429)
    }

    /// Reads every page of a list from the Web API.
    private func all<T>(_ path: String, _ pick: (Data) -> ([T], String?)?) async throws -> [T] {
        var out: [T] = []
        var next: String? = path
        while let p = next {
            let (d, code) = try await get(p)
            if code == 401 || code == 403 { throw SpotifyError.needsReconnect }
            guard code == 200, let page = pick(d) else { break }
            out += page.0
            next = page.1
        }
        return out
    }

    /// Every song the user keeps in Spotify: Liked Songs, their playlists and saved albums.
    /// Spotify doesn't tell apps which songs are downloaded, and downloads come from these.
    func libraryTracks(phase: @escaping (String) -> Void) async throws -> [Track] {
        guard libraryAccess else { throw SpotifyError.needsReconnect }
        struct Saved: Decodable { let items: [Item]; let next: String?
            struct Item: Decodable { let track: LooseTrack? } }
        phase("קורא את השירים שאהבת…")
        let liked = try await all("me/tracks?limit=50") { d -> ([Track], String?)? in
            guard let r = try? JSONDecoder().decode(Saved.self, from: d) else { return nil }
            return (r.items.compactMap { $0.track?.value?.track }, r.next)
        }

        struct Lists: Decodable { let items: [PL?]; let next: String?
            struct PL: Decodable { let id: String } }
        phase("קורא את הפלייליסטים…")
        let lists = (try? await all("me/playlists?limit=50") { d -> ([String], String?)? in
            guard let r = try? JSONDecoder().decode(Lists.self, from: d) else { return nil }
            return (r.items.compactMap { $0?.id }, r.next)
        }) ?? []
        struct PItems: Decodable { let items: [Item]; let next: String?
            struct Item: Decodable { let item: LooseTrack?; let track: LooseTrack? } }
        var fromLists: [Track] = []
        for (i, id) in lists.enumerated() {
            phase("קורא פלייליסט \(i + 1) מתוך \(lists.count)…")
            // Playlists you only follow can be closed to apps; those are skipped.
            let items = (try? await all("playlists/\(id)/items?limit=50&additional_types=track") { d -> ([Track], String?)? in
                guard let r = try? JSONDecoder().decode(PItems.self, from: d) else { return nil }
                return (r.items.compactMap { ($0.item?.value ?? $0.track?.value)?.track }, r.next)
            }) ?? []
            fromLists += items
        }

        struct Albums: Decodable { let items: [Item]; let next: String?
            struct Item: Decodable { let album: Album? }
            struct Album: Decodable { let name: String?; let tracks: Tracks? }
            struct Tracks: Decodable { let items: [LooseTrack] } }
        phase("קורא את האלבומים…")
        let albums = (try? await all("me/albums?limit=50") { d -> ([Track], String?)? in
            guard let r = try? JSONDecoder().decode(Albums.self, from: d) else { return nil }
            let list = r.items.flatMap { item in
                (item.album?.tracks?.items ?? []).compactMap { $0.value?.track.map { t in
                    var t = t; if t.album == nil { t.album = item.album?.name }; return t } }
            }
            return (list, r.next)
        }) ?? []

        var seen = Set<String>()
        return (liked + fromLists + albums).filter { seen.insert($0.id).inserted }
    }

    /// Decodes a track, or nothing for episodes and local files, without failing the whole page.
    private struct LooseTrack: Decodable {
        let value: APITrack?
        init(from decoder: Decoder) throws { value = try? APITrack(from: decoder) }
    }

    private struct APITrack: Decodable {
        struct Artist: Decodable { let name: String }
        struct Image: Decodable { let url: String; let width: Int? }
        struct Album: Decodable { let name: String?; let images: [Image]? }
        let id: String?
        let name: String
        let duration_ms: Double
        let artists: [Artist]
        let album: Album?
        var track: Track? {
            guard let id else { return nil }
            let img = album?.images?.sorted { ($0.width ?? 0) < ($1.width ?? 0) }.first { ($0.width ?? 0) >= 200 }
                ?? album?.images?.first
            return Track(id: id, title: name, artist: artists.map(\.name).joined(separator: ", "),
                         album: album?.name, duration: duration_ms / 1000, imageURL: img.flatMap { URL(string: $0.url) })
        }
    }

    func currentlyPlaying() async throws -> NowPlaying? {
        let sent = Date()
        let (d, code) = try await get("me/player/currently-playing?additional_types=track")
        guard code == 200 else { return nil }
        struct R: Decodable { let is_playing: Bool; let progress_ms: Double?; let item: APITrack? }
        guard let r = try? JSONDecoder().decode(R.self, from: d), let t = r.item?.track else { return nil }
        let rtt = Date().timeIntervalSince(sent)
        return NowPlaying(track: t, progress: (r.progress_ms ?? 0) / 1000 + (r.is_playing ? rtt / 2 : 0),
                          isPlaying: r.is_playing, fetchedAt: Date())
    }

    func recentlyPlayed() async throws -> [Track] {
        let (d, code) = try await get("me/player/recently-played?limit=50")
        guard code == 200 else { return [] }
        struct Item: Decodable { let track: APITrack }
        struct R: Decodable { let items: [Item] }
        let list = (try? JSONDecoder().decode(R.self, from: d))?.items.compactMap { $0.track.track } ?? []
        var seen = Set<String>()
        return list.filter { seen.insert($0.id).inserted }
    }

    private static func randomString(_ n: Int) -> String {
        let chars = Array("ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789")
        return String((0..<n).map { _ in chars.randomElement()! })
    }
}

private extension Data {
    var base64URL: String {
        base64EncodedString().replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_").replacingOccurrences(of: "=", with: "")
    }
}

private extension String {
    var formEncoded: String {
        var allowed = CharacterSet.alphanumerics
        allowed.insert(charactersIn: "-._~")
        return addingPercentEncoding(withAllowedCharacters: allowed) ?? self
    }
}

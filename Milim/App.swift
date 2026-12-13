import SwiftUI

@main
struct MilimApp: App {
    @StateObject private var store: LyricsStore
    @StateObject private var spotify: Spotify
    @StateObject private var player: Player
    @StateObject private var remote: SpotifyRemote
    @StateObject private var sync: LibrarySync

    init() {
        let store = LyricsStore()
        let spotify = Spotify()
        let remote = SpotifyRemote()
        remote.configure(clientId: spotify.clientId) { [weak spotify] in await spotify?.currentAccessToken() }
        _store = StateObject(wrappedValue: store)
        _spotify = StateObject(wrappedValue: spotify)
        _remote = StateObject(wrappedValue: remote)
        _sync = StateObject(wrappedValue: LibrarySync(store: store, spotify: spotify))
        _player = StateObject(wrappedValue: Player(store: store, spotify: spotify, remote: remote))
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(store)
                .environmentObject(spotify)
                .environmentObject(player)
                .environmentObject(remote)
                .environmentObject(sync)
                .environment(\.layoutDirection, .rightToLeft)
                .environment(\.locale, Locale(identifier: "he"))
                .preferredColorScheme(.dark)
                .tint(Theme.accent)
        }
    }
}

enum Tab: Hashable { case library, now, flight }

struct RootView: View {
    @EnvironmentObject var player: Player
    @EnvironmentObject var remote: SpotifyRemote
    @EnvironmentObject var sync: LibrarySync
    @Environment(\.scenePhase) private var scenePhase
    @State private var tab: Tab = .now
    @State private var showSettings = false

    var body: some View {
        ZStack(alignment: .bottom) {
            Theme.ground.ignoresSafeArea()
            Group {
                switch tab {
                case .now: NowPlayingView(showSettings: $showSettings, tab: $tab)
                case .library: LibraryView(tab: $tab)
                case .flight: FlightView(tab: $tab)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .safeAreaInset(edge: .bottom) { TabBar(tab: $tab) }
        }
        .sheet(isPresented: $showSettings) { SettingsView() }
        .overlay(alignment: .top) { StatusToast() }
        .onAppear { if !player.spotify.connected && player.spotify.clientId.isEmpty { showSettings = true } }
        .onOpenURL { url in _ = remote.handle(url: url) }
        .onChange(of: scenePhase) { _, phase in
            guard phase == .active else { return }
            remote.configure(clientId: player.spotify.clientId) { [weak spotify = player.spotify] in await spotify?.currentAccessToken() }
            remote.attempt(force: true)
            sync.runIfDue(online: player.online)
        }
        .onChange(of: player.online) { _, online in sync.runIfDue(online: online) }
    }
}

struct TabBar: View {
    @Binding var tab: Tab
    var body: some View {
        HStack {
            item(.library, "השירים שלי", "music.note.list")
            item(.now, "מתנגן", "music.note")
            item(.flight, "טיסה", "airplane")
        }
        .padding(.horizontal, 12)
        .padding(.top, 6)
        .background(Theme.ground.opacity(0.94).ignoresSafeArea(edges: .bottom))
        .overlay(alignment: .top) { Rectangle().fill(Theme.hairline).frame(height: 1) }
    }

    private func item(_ t: Tab, _ title: String, _ icon: String) -> some View {
        Button {
            withAnimation(.snappy(duration: 0.25)) { tab = t }
        } label: {
            VStack(spacing: 5) {
                Image(systemName: icon).font(.system(size: 20, weight: .semibold))
                Text(title).font(Theme.font(12, tab == t ? .medium : .regular))
            }
            .foregroundStyle(tab == t ? Theme.text : Theme.text3)
            .frame(maxWidth: .infinity, minHeight: 52)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(tab == t ? .isSelected : [])
    }
}

struct StatusToast: View {
    @EnvironmentObject var player: Player
    var body: some View {
        if let s = player.status {
            Text(s)
                .font(Theme.font(14, .medium))
                .foregroundStyle(Theme.text)
                .padding(.horizontal, 16).padding(.vertical, 11)
                .background(Theme.panel, in: Capsule())
                .overlay(Capsule().stroke(Theme.hairline))
                .padding(.top, 8)
                .transition(.move(edge: .top).combined(with: .opacity))
                .task(id: s) {
                    try? await Task.sleep(for: .seconds(4))
                    withAnimation { player.status = nil }
                }
        }
    }
}

// MARK: shared pieces

struct Chip: View {
    var text: String
    var dot: Color?
    var body: some View {
        HStack(spacing: 7) {
            if let dot { Circle().fill(dot).frame(width: 7, height: 7) }
            Text(text).font(Theme.font(13, .medium))
        }
        .foregroundStyle(Color(hex: 0xE6E2FF))
        .padding(.horizontal, 12).padding(.vertical, 7)
        .background(Theme.glass, in: Capsule())
    }
}

struct RoundIcon: View {
    var systemName: String
    var label: String
    var tint: Color = Theme.glass
    var action: () -> Void
    var body: some View {
        Button(action: action) {
            Image(systemName: systemName)
                .font(.system(size: 18, weight: .semibold))
                .foregroundStyle(.white)
                .frame(width: 44, height: 44)
                .background(tint, in: Circle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }
}

/// Cover art: the real album picture when there is one, otherwise a shape made from the song's name.
struct Cover: View {
    var key: String
    var url: URL?
    var size: CGFloat
    var radius: CGFloat

    private static let palettes: [(Color, Color, Color)] = [
        (Theme.coral, Theme.flight, Theme.plum),
        (Theme.accent, Theme.circleA, Theme.sync),
        (Theme.plum, Theme.coral, Theme.circleB),
        (Theme.circleA, Theme.accent, Theme.flight),
        (Theme.sync, Theme.circleB, Theme.accent),
    ]

    var body: some View {
        let p = Self.palettes[abs(key.hashValueStable) % Self.palettes.count]
        ZStack {
            p.0
            Circle().fill(p.1).frame(width: size * 0.8).offset(x: -size * 0.28, y: -size * 0.3)
            Rectangle().fill(p.2).frame(height: size * 0.4).frame(maxHeight: .infinity, alignment: .bottom)
            if let url {
                AsyncImage(url: url) { img in img.resizable().scaledToFill() } placeholder: { Color.clear }
            }
        }
        .frame(width: size, height: size)
        .clipShape(RoundedRectangle(cornerRadius: radius, style: .continuous))
        .accessibilityHidden(true)
    }
}

extension String {
    /// A hash that stays the same between launches, so a song keeps its colors.
    var hashValueStable: Int {
        var h: UInt64 = 5381
        for b in utf8 { h = (h &* 33) &+ UInt64(b) }
        return Int(h % 1_000_003)
    }
}

struct PrimaryButton: View {
    var title: String
    var icon: String?
    var color: Color = Theme.accent
    var action: () -> Void
    var body: some View {
        Button(action: action) {
            HStack(spacing: 8) {
                if let icon { Image(systemName: icon).font(.system(size: 16, weight: .bold)) }
                Text(title).font(Theme.font(16, .bold))
            }
            .foregroundStyle(Theme.ground)
            .frame(maxWidth: .infinity, minHeight: 52)
            .background(color, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        }
        .buttonStyle(.plain)
    }
}

struct EmptyCard: View {
    var icon: String
    var title: String
    var text: String
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Image(systemName: icon).font(.system(size: 26, weight: .semibold)).foregroundStyle(Theme.accent)
            Text(title).font(Theme.font(22, .bold)).foregroundStyle(Theme.text)
            Text(text).font(Theme.font(15)).foregroundStyle(Theme.text3).fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

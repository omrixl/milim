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
            SeaBackground()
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
        HStack(spacing: 0) {
            item(.now, "מתנגן", "music.note")
            item(.library, "השירים שלי", "music.note.list")
            item(.flight, "טיסה", "airplane")
        }
        .padding(6)
        .background(.ultraThinMaterial, in: Capsule())
        .background(Color(hex: 0x12303F, alpha: 0.7), in: Capsule())
        .overlay(Capsule().strokeBorder(Theme.hairline, lineWidth: 1))
        .shadow(color: .black.opacity(0.45), radius: 15, y: 10)
        .padding(.horizontal, 20)
        .padding(.bottom, 6)
        .padding(.top, 30)
        .background(
            LinearGradient(colors: [Theme.ground.opacity(0), Theme.ground.opacity(0.93)], startPoint: .top, endPoint: UnitPoint(x: 0.5, y: 0.55))
                .ignoresSafeArea(edges: .bottom)
                .allowsHitTesting(false)
        )
    }

    private func item(_ t: Tab, _ title: String, _ icon: String) -> some View {
        Button {
            withAnimation(.snappy(duration: 0.25)) { tab = t }
        } label: {
            HStack(spacing: 7) {
                Image(systemName: icon).font(.system(size: 16, weight: .semibold))
                Text(title).font(Theme.font(14, tab == t ? .bold : .medium)).lineLimit(1)
            }
            .foregroundStyle(tab == t ? Color(hex: 0x0A2433) : Color(hex: 0xC3D6DC))
            .frame(maxWidth: .infinity, minHeight: 48)
            .background(tab == t ? Theme.text : .clear, in: Capsule())
            .contentShape(Capsule())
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
                .background(Color(hex: 0x12303F), in: Capsule())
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
        HStack(spacing: 8) {
            if let dot { Circle().fill(dot).frame(width: 8, height: 8) }
            Text(text).font(Theme.font(13, .medium))
        }
        .foregroundStyle(Color(hex: 0xE3EEF1))
        .padding(.horizontal, 13).padding(.vertical, 7)
        .background(Theme.glass, in: Capsule())
        .overlay(Capsule().strokeBorder(Theme.hairline, lineWidth: 1))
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
                .overlay(Circle().strokeBorder(Theme.hairline, lineWidth: 1))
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

    // Top color, bottom color, and the light that sits in the sky.
    private static let palettes: [(Color, Color, Color)] = [
        (Color(hex: 0xFFB36B), Color(hex: 0xE0566B), Color(hex: 0xFFE2A8)),
        (Color(hex: 0x7FE3D4), Color(hex: 0x2B7FA3), Color(hex: 0xD9FBF6)),
        (Color(hex: 0xFFD27A), Color(hex: 0xC9733F), Color(hex: 0xFFF1C9)),
        (Color(hex: 0x9EC9FF), Color(hex: 0x35588F), Color(hex: 0xEEF6FF)),
        (Color(hex: 0xB7F08A), Color(hex: 0x3D8F5C), Color(hex: 0xF1FFE3)),
    ]

    var body: some View {
        let p = Self.palettes[abs(key.hashValueStable) % Self.palettes.count]
        ZStack {
            LinearGradient(colors: [p.0, p.1], startPoint: .top, endPoint: .bottom)
            Circle().fill(p.2).frame(width: size * 0.4).shadow(color: p.2.opacity(0.6), radius: size * 0.12)
                .offset(x: size * 0.12, y: -size * 0.1)
            Rectangle().fill(p.1.opacity(0.85)).frame(height: size * 0.36).frame(maxHeight: .infinity, alignment: .bottom)
            if let url {
                AsyncImage(url: url) { img in img.resizable().scaledToFill() } placeholder: { Color.clear }
            }
        }
        .frame(width: size, height: size)
        .clipShape(RoundedRectangle(cornerRadius: radius, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: radius, style: .continuous).strokeBorder(Color.white.opacity(0.18), lineWidth: 1))
        .shadow(color: .black.opacity(0.35), radius: 8, y: 6)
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
            .foregroundStyle(Theme.onAccent)
            .frame(maxWidth: .infinity, minHeight: 54)
            .background(color, in: Capsule())
            .shadow(color: color.opacity(0.3), radius: 11, y: 8)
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

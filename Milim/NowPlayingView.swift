import SwiftUI

struct NowPlayingView: View {
    @EnvironmentObject var player: Player
    @EnvironmentObject var spotify: Spotify
    @EnvironmentObject var remote: SpotifyRemote
    @Binding var showSettings: Bool
    @Binding var tab: Tab
    @State private var showSearch = false
    @Environment(\.verticalSizeClass) private var vClass
    private var landscape: Bool { vClass == .compact }

    var body: some View {
        ZStack(alignment: .top) {
            VStack(spacing: 0) {
                header
                if let t = player.track {
                    songRow(t).padding(.top, landscape ? 4 : 22)
                    content.frame(maxHeight: .infinity)
                    ProgressRow().padding(.horizontal, 16).padding(.bottom, 8)
                } else {
                    idle.frame(maxHeight: .infinity)
                }
            }
        }
        .sheet(isPresented: $showSearch) {
            SearchSheet(initial: player.track.map { "\($0.artist) \($0.title)" } ?? "") { s in
                player.useLyrics(s)
                showSearch = false
            }
        }
    }

    private var header: some View {
        HStack {
            Chip(text: player.source == .none && spotify.connected ? "מחובר ל-Spotify" : player.source.label,
                 dot: player.source == .none ? Theme.text4 : (player.online || player.direct || player.source != .spotify ? Theme.sync : Theme.flight))
            Spacer()
            CarToggle()
            RoundIcon(systemName: "gearshape.fill", label: "הגדרות") { showSettings = true }
        }
        .padding(.horizontal, 22)
        .padding(.top, 8)
    }

    private func songRow(_ t: Track) -> some View {
        HStack(spacing: 16) {
            Cover(key: t.artist + t.title, url: player.online ? t.imageURL : nil, size: landscape ? 44 : 62, radius: landscape ? 12 : 16)
            VStack(alignment: .leading, spacing: 6) {
                Text(t.title).font(Theme.font(landscape ? 22 : 26, .heavy)).foregroundStyle(Theme.text).lineLimit(landscape ? 1 : 2)
                Text([t.artist, t.album].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " · "))
                    .font(Theme.font(15)).foregroundStyle(Color(hex: 0xA9C1C9)).lineLimit(1)
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 22)
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder private var content: some View {
        switch player.lyricsState {
        case .loading:
            VStack(spacing: 14) {
                ProgressView().tint(Theme.accent)
                Text("מחפש את המילים…").font(Theme.font(16)).foregroundStyle(Theme.text3)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        case .notFound:
            VStack(alignment: .leading, spacing: 18) {
                EmptyCard(icon: "text.magnifyingglass", title: "לא מצאתי מילים לשיר הזה",
                          text: "אפשר לחפש בעצמך, לפעמים השם של השיר כתוב קצת אחרת.")
                PrimaryButton(title: "חיפוש מילים", icon: "magnifyingglass") { showSearch = true }
            }
            .padding(.horizontal, 26).padding(.top, 40)
            .frame(maxHeight: .infinity, alignment: .top)
        default:
            if let s = player.song {
                if s.hasSynced {
                    LyricsScroller(lines: s.synced, big: 32, small: 22)
                } else if s.instrumental {
                    EmptyCard(icon: "pianokeys", title: "שיר בלי מילים", text: "תיהנה מהמוזיקה.")
                        .padding(.horizontal, 26).padding(.top, 40).frame(maxHeight: .infinity, alignment: .top)
                } else {
                    PlainLyrics(text: s.plain ?? "") { showSearch = true }
                }
            }
        }
    }

    @ViewBuilder private var idle: some View {
        VStack(alignment: .leading, spacing: 18) {
            if !spotify.connected && !player.useAppleMusic {
                EmptyCard(icon: "link", title: "בוא נחבר את Spotify",
                          text: "ככה אדע איזה שיר מתנגן ואציג את המילים שלו בזמן.")
                PrimaryButton(title: "לחיבור", icon: "arrow.left") { showSettings = true }
            } else if !player.online && remote.linked && !remote.connected {
                EmptyCard(icon: "airplane", title: "אין אינטרנט כרגע",
                          text: "פותחים את Spotify ומפעילים שיר, ואני אתחבר אליו ישירות. אפשר גם לבחור שיר ששמרת ולהתחיל אותו ידנית.")
                PrimaryButton(title: "למצב טיסה", icon: "airplane", color: Theme.flight) { tab = .flight }
            } else if !player.online && !remote.connected {
                EmptyCard(icon: "airplane", title: "אין אינטרנט כרגע",
                          text: "בלי אינטרנט Spotify לא מספר לי מה מתנגן, אלא אם מחברים אותי לאפליקציית Spotify בהגדרות. בינתיים בוחרים שיר ששמרת ומתחילים אותו יחד עם המוזיקה.")
                PrimaryButton(title: "למצב טיסה", icon: "airplane", color: Theme.flight) { tab = .flight }
            } else {
                EmptyCard(icon: "play.circle", title: "שום דבר לא מתנגן",
                          text: "תפעיל שיר ב-Spotify והמילים יופיעו כאן.")
            }
        }
        .padding(.horizontal, 26)
        .padding(.top, 70)
        .frame(maxHeight: .infinity, alignment: .top)
    }
}

/// Synced lyrics that follow the song. Tapping a line re-syncs to it.
struct LyricsScroller: View {
    @EnvironmentObject var player: Player
    var lines: [LyricLine]
    var big: CGFloat
    var small: CGFloat
    var marker = false

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView(showsIndicators: false) {
                LazyVStack(alignment: .leading, spacing: 18) {
                    Color.clear.frame(height: 24)
                    ForEach(lines) { line in
                        row(line)
                            .id(line.id)
                            .onTapGesture {
                                UIImpactFeedbackGenerator(style: .light).impactOccurred()
                                player.sync(to: line)
                            }
                    }
                    Color.clear.frame(height: 220)
                }
                .padding(.horizontal, 26)
            }
            .mask(LinearGradient(stops: [.init(color: .clear, location: 0), .init(color: .black, location: 0.08),
                                         .init(color: .black, location: 0.82), .init(color: .clear, location: 1)],
                                 startPoint: .top, endPoint: .bottom))
            .onChange(of: player.lineIndex) { _, i in
                withAnimation(.spring(response: 0.55, dampingFraction: 0.9)) {
                    proxy.scrollTo(max(i, 0), anchor: UnitPoint(x: 0.5, y: 0.28))
                }
            }
            .onAppear { proxy.scrollTo(max(player.lineIndex, 0), anchor: UnitPoint(x: 0.5, y: 0.28)) }
        }
    }

    @ViewBuilder private func row(_ line: LyricLine) -> some View {
        let i = player.lineIndex
        let isCur = line.id == i
        let ahead = line.id - i
        let falloff: [Double] = [1, 0.8, 0.62, 0.46, 0.34, 0.24]
        let fade = ahead > 0 ? (ahead <= falloff.count ? falloff[ahead - 1] : 0.2) : 1
        let text = line.text.isEmpty ? "♪" : line.text
        HStack(alignment: .top, spacing: 12) {
            if marker {
                RoundedRectangle(cornerRadius: 2).fill(isCur ? Theme.flight : .clear).frame(width: 4)
            }
            Text(text)
                .font(Theme.font(isCur ? big : small, isCur ? .heavy : .semibold))
                .foregroundStyle(isCur ? Theme.text : (line.id < i ? Theme.past : Theme.next))
                .opacity(fade)
                .shadow(color: isCur ? Theme.tide.opacity(0.25) : .clear, radius: 9, y: 2)
                .lineSpacing(isCur ? 2 : 3)
                .multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, alignment: .leading)
                .scaleEffect(isCur ? 1 : 0.985, anchor: .leading)
                .animation(.easeOut(duration: 0.3), value: isCur)
        }
        .contentShape(Rectangle())
        .accessibilityLabel(text)
        .accessibilityHint("לחיצה מסנכרנת את השיר לשורה הזו")
    }
}

struct PlainLyrics: View {
    var text: String
    var onSearch: () -> Void
    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 16) {
                HStack {
                    Chip(text: "אין גרסה מסונכרנת", dot: Theme.flight)
                    Spacer()
                    Button("חיפוש גרסה אחרת", action: onSearch).font(Theme.font(14, .medium)).foregroundStyle(Theme.accent)
                }
                Text(text).font(Theme.font(20, .bold)).foregroundStyle(Theme.text2).lineSpacing(8)
            }
            .padding(.horizontal, 26).padding(.vertical, 30)
        }
    }
}

struct ProgressRow: View {
    @EnvironmentObject var player: Player
    var body: some View {
        TimelineView(.periodic(from: .now, by: 0.5)) { ctx in
            let d = player.duration
            let p = min(max(player.position(at: ctx.date), 0), max(d, 0))
            VStack(spacing: 10) {
                TideProgress(progress: d > 0 ? p / d : 0)
                HStack {
                    Text(LRC.time(p)).font(Theme.font(14, .semibold).monospacedDigit()).foregroundStyle(Theme.accent)
                    Spacer()
                    Text("-" + LRC.time(max(d - p, 0))).font(Theme.font(13).monospacedDigit()).foregroundStyle(Theme.text4)
                        .environment(\.layoutDirection, .leftToRight)
                }
                .padding(.horizontal, 6)
            }
        }
        .accessibilityHidden(true)
    }
}

/// Turns the car screen on or off.
struct CarToggle: View {
    @EnvironmentObject var player: Player
    var body: some View {
        Button {
            UIImpactFeedbackGenerator(style: .medium).impactOccurred()
            player.carMode.toggle()
            player.status = player.carMode ? "המילים יופיעו גם ברכב ובמסך הנעילה" : "הפסקתי להציג ברכב"
        } label: {
            HStack(spacing: 6) {
                Image(systemName: "car.fill").font(.system(size: 15, weight: .semibold))
                Text("רכב").font(Theme.font(13, .medium))
            }
            .foregroundStyle(player.carMode ? Color(hex: 0x06261F) : .white)
            .padding(.horizontal, 13)
            .frame(height: 44)
            .background(player.carMode ? Theme.tide : Theme.glass, in: Capsule())
            .overlay(Capsule().strokeBorder(Theme.hairline, lineWidth: 1))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(player.carMode ? "מסך הרכב פועל" : "הפעלת מסך הרכב")
    }
}

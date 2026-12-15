import SwiftUI

/// Manual mode: for flights without internet, and for players other than Spotify.
struct FlightView: View {
    @EnvironmentObject var player: Player
    @EnvironmentObject var store: LyricsStore
    @Binding var tab: Tab

    var body: some View {
        VStack(spacing: 0) {
            banner
            if player.source == .manual, let s = player.song {
                songRow(s).padding(.top, 18)
                if s.hasSynced {
                    LyricsScroller(lines: s.synced, big: 30, small: 21, marker: true)
                        .frame(maxHeight: .infinity)
                    Text("המילים לא בזמן? לוחצים על השורה ששרים עכשיו")
                        .font(Theme.font(13)).foregroundStyle(Theme.text3)
                        .padding(.bottom, 10)
                } else {
                    PlainLyrics(text: s.plain ?? "") { tab = .library }.frame(maxHeight: .infinity)
                }
                ProgressRow().padding(.horizontal, 16)
                controls.padding(.vertical, 14)
            } else {
                home
            }
        }
    }

    /// Before a song is picked: a search, the last saved song ready to start, and the recent ones.
    private var home: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 16) {
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Text("טיסה").font(Theme.font(34, .heavy)).foregroundStyle(Theme.text)
                        Spacer()
                        if !player.online {
                            Label("בלי אינטרנט", systemImage: "airplane")
                                .font(Theme.font(13, .semibold)).foregroundStyle(Theme.flight)
                                .padding(.horizontal, 13).padding(.vertical, 7)
                                .background(Theme.flightBg, in: Capsule())
                        }
                    }
                    Text("בוחרים שיר, לוחצים להתחיל, והמילים רצות יחד איתו.")
                        .font(Theme.font(15)).foregroundStyle(Theme.text3)
                }
                .padding(.top, 12)

                Button { tab = .library } label: {
                    HStack(spacing: 10) {
                        Image(systemName: "magnifyingglass").foregroundStyle(Theme.text3)
                        Text(store.songs.isEmpty ? "לחפש בין השירים השמורים" : "לחפש בין \(store.songs.count) השירים השמורים")
                            .font(Theme.font(16)).foregroundStyle(Color(hex: 0xA9C1C9))
                        Spacer()
                    }
                    .padding(.horizontal, 16).frame(height: 50)
                    .background(Color.white.opacity(0.09), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(Color.white.opacity(0.14), lineWidth: 1))
                }
                .buttonStyle(.plain)

                if let first = store.songs.first {
                    startCard(first)
                    let recent = Array(store.songs.dropFirst().prefix(3))
                    if !recent.isEmpty {
                        Text("נשמרו לאחרונה").font(Theme.font(19, .bold)).foregroundStyle(Theme.text).padding(.top, 8)
                        VStack(spacing: 0) {
                            ForEach(recent) { s in
                                if s.id != recent.first?.id {
                                    Rectangle().fill(Color.white.opacity(0.07)).frame(height: 1).padding(.leading, 62)
                                }
                                SongRow(song: s) { player.playManual(s) }
                            }
                        }
                        .seaGroup()
                    }
                } else {
                    EmptyCard(icon: "music.note.list", title: "עוד אין שירים שמורים",
                              text: "כל שיר שהמילים שלו הופיעו נשמר אוטומטית. אפשר גם להוריד את כל השירים שלך מ-Spotify במסך \"השירים שלי\".")
                        .padding(.top, 20)
                    PrimaryButton(title: "לשירים שלי", icon: "music.note.list", color: Theme.flight) { tab = .library }
                }
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 30)
        }
    }

    private func startCard(_ s: Song) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 14) {
                Cover(key: s.artist + s.title, url: nil, size: 56, radius: 16)
                VStack(alignment: .leading, spacing: 3) {
                    Text(s.title).font(Theme.font(19, .bold)).foregroundStyle(Theme.text).lineLimit(1)
                    Text(s.duration > 0 ? "\(s.artist) · \(LRC.time(s.duration))" : s.artist)
                        .font(Theme.font(14)).foregroundStyle(Color(hex: 0xA9C1C9)).lineLimit(1)
                }
                Spacer(minLength: 0)
            }
            TideProgress(progress: 0, height: 52, dot: 12).opacity(0.9)
            Button {
                UIImpactFeedbackGenerator(style: .medium).impactOccurred()
                player.playManual(s)
            } label: {
                HStack(spacing: 10) {
                    Text("להתחיל עם השיר").font(Theme.font(17, .bold))
                    Image(systemName: "play.fill").font(.system(size: 15, weight: .bold)).scaleEffect(x: -1)
                }
                .foregroundStyle(Theme.onAccent)
                .frame(maxWidth: .infinity, minHeight: 54)
                .background(Theme.flight, in: Capsule())
                .shadow(color: Theme.flight.opacity(0.3), radius: 11, y: 8)
            }
            .buttonStyle(.plain)
            Label("שורה לא בזמן? מקישים עליה, והמילים מתיישרות.", systemImage: "hand.tap")
                .font(Theme.font(13)).foregroundStyle(Theme.text3)
        }
        .padding(18)
        .seaCard(radius: 28)
    }

    private var banner: some View {
        HStack(spacing: 10) {
            Image(systemName: player.online ? "hand.tap.fill" : "airplane").font(.system(size: 15, weight: .bold))
            Text(player.online ? "מצב ידני" : "מצב טיסה · בלי אינטרנט").font(Theme.font(14, .bold))
            Spacer()
            if player.source == .manual {
                Button("חזרה לסנכרון") { player.exitManual() }
                    .font(Theme.font(13, .medium))
            }
        }
        .foregroundStyle(Theme.flight)
        .padding(.horizontal, 18).frame(height: 46)
        .background(Theme.flightBg, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .padding(.horizontal, 18).padding(.top, 10)
    }

    private func songRow(_ s: Song) -> some View {
        HStack(spacing: 14) {
            Cover(key: s.artist + s.title, url: nil, size: 56, radius: 14)
            VStack(alignment: .leading, spacing: 3) {
                Text(s.title).font(Theme.font(19, .heavy)).foregroundStyle(Theme.text).lineLimit(1)
                Text(s.artist).font(Theme.font(14)).foregroundStyle(Theme.text3).lineLimit(1)
            }
            Spacer(minLength: 8)
            Button("החלפה") { tab = .library }
                .font(Theme.font(14, .medium)).foregroundStyle(Theme.accent)
                .padding(.horizontal, 14).frame(height: 36)
                .background(Theme.glass, in: Capsule())
        }
        .padding(.horizontal, 22)
    }

    private var controls: some View {
        HStack(spacing: 34) {
            skip("gobackward.5", "חמש שניות אחורה", -5)
            Button {
                UIImpactFeedbackGenerator(style: .medium).impactOccurred()
                player.toggleManual()
            } label: {
                Image(systemName: player.isPlaying ? "pause.fill" : "play.fill")
                    .font(.system(size: 30, weight: .bold))
                    .foregroundStyle(Theme.onAccent)
                    .frame(width: 78, height: 78)
                    .background(Theme.flight, in: Circle())
                    .shadow(color: Theme.flight.opacity(0.35), radius: 18, y: 6)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(player.isPlaying ? "עצירה" : "נגן")
            skip("goforward.5", "חמש שניות קדימה", 5)
        }
        .environment(\.layoutDirection, .leftToRight)
    }

    private func skip(_ icon: String, _ label: String, _ d: Double) -> some View {
        Button { player.seek(by: d) } label: {
            Image(systemName: icon).font(.system(size: 22, weight: .semibold)).foregroundStyle(Theme.text)
                .frame(width: 54, height: 54).background(Theme.glass, in: Circle())
                .overlay(Circle().strokeBorder(Theme.hairline, lineWidth: 1))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }
}

struct SettingsView: View {
    @EnvironmentObject var spotify: Spotify
    @EnvironmentObject var player: Player
    @EnvironmentObject var remote: SpotifyRemote
    @Environment(\.dismiss) private var dismiss
    @State private var error: String?
    @State private var busy = false

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    section("Spotify", icon: "dot.radiowaves.left.and.right") {
                        if spotify.connected {
                            HStack {
                                Chip(text: "מחובר", dot: Theme.sync)
                                Spacer()
                                Button("ניתוק", role: .destructive) { spotify.disconnect() }.font(Theme.font(15, .medium))
                            }
                            if !spotify.libraryAccess {
                                Text("כדי להוריד את המילים לכל השירים שלך, Spotify צריך לאשר גישה לשירים ולפלייליסטים. מתחברים שוב פעם אחת.")
                                    .font(Theme.font(13)).foregroundStyle(Theme.text3).fixedSize(horizontal: false, vertical: true)
                                PrimaryButton(title: busy ? "מתחבר…" : "להתחבר שוב", icon: "arrow.clockwise") { connect() }
                                    .disabled(busy)
                            }
                        } else {
                            VStack(alignment: .leading, spacing: 12) {
                                step(1, "נכנסים ל-developer.spotify.com/dashboard ויוצרים אפליקציה (צריך Spotify Premium).")
                                step(2, "בשדה Redirect URI מדביקים את הכתובת הזו:")
                                HStack {
                                    Text(Spotify.redirect).font(.system(size: 15, weight: .semibold, design: .monospaced))
                                        .foregroundStyle(Theme.text).environment(\.layoutDirection, .leftToRight)
                                    Spacer()
                                    Button { UIPasteboard.general.string = Spotify.redirect; player.status = "הועתק" } label: {
                                        Label("העתקה", systemImage: "doc.on.doc").font(Theme.font(13, .medium))
                                    }
                                }
                                .padding(12).background(Theme.ground, in: RoundedRectangle(cornerRadius: 12))
                                step(3, "מסמנים Web API וגם iOS. בשדה Bundle ID של iOS כותבים com.omrixl.milim. שומרים, ומעתיקים לכאן את ה-Client ID:")
                                TextField("", text: $spotify.clientId, prompt: Text("Client ID").foregroundStyle(Theme.text4))
                                    .font(.system(size: 15, design: .monospaced))
                                    .textInputAutocapitalization(.never).autocorrectionDisabled()
                                    .environment(\.layoutDirection, .leftToRight)
                                    .padding(12).background(Theme.ground, in: RoundedRectangle(cornerRadius: 12))
                                PrimaryButton(title: busy ? "מתחבר…" : "חיבור ל-Spotify", icon: "link") { connect() }
                                    .disabled(busy)
                                if let error {
                                    Text(error).font(Theme.font(13)).foregroundStyle(Color(hex: 0xFF8A8A))
                                }
                            }
                        }
                    }

                    section("בלי אינטרנט", icon: "airplane") {
                        HStack {
                            Chip(text: remote.connected ? "מחובר לאפליקציית Spotify" : (remote.linked ? "מחובר כשאפליקציית Spotify פתוחה" : "לא מחובר"),
                                 dot: remote.connected ? Theme.sync : (remote.linked ? Theme.flight : Theme.text4))
                            Spacer()
                        }
                        Text("חיבור ישיר לאפליקציית Spotify באייפון, כדי לדעת איזה שיר מתנגן גם בלי אינטרנט. לפי Spotify זה עובד עד 24 שעות מהפעם האחרונה שהיית באינטרנט. בחיבור הראשון Spotify נפתח, ואם שום דבר לא מתנגן הוא מפעיל את השיר האחרון.")
                            .font(Theme.font(13)).foregroundStyle(Theme.text3).fixedSize(horizontal: false, vertical: true)
                        if !remote.connected {
                            PrimaryButton(title: remote.linked ? "להתחבר שוב לאפליקציית Spotify" : "חיבור לאפליקציית Spotify", icon: "iphone") {
                                remote.configure(clientId: spotify.clientId) { [weak spotify] in await spotify?.currentAccessToken() }
                                remote.link()
                            }
                            .disabled(spotify.clientId.trimmingCharacters(in: .whitespaces).isEmpty)
                        }
                        if let e = remote.lastError {
                            Text(e).font(Theme.font(13)).foregroundStyle(Color(hex: 0xFF8A8A))
                        }
                    }

                    section("מסך הרכב", icon: "car.fill") {
                        Toggle(isOn: $player.carMode) {
                            Text("להציג את המילים ברכב ובמסך הנעילה").font(Theme.font(15)).foregroundStyle(Theme.text)
                        }
                        .tint(Theme.sync)
                        Text("כדי שזה יופיע ב-CarPlay: בהגדרות של האייפון, כללי ← CarPlay ← הרכב שלך, ומוודאים ש-Live Activities מופעלות. בזמן שזה פועל האפליקציה נשארת ערה ברקע ומשתמשת קצת יותר בסוללה.")
                            .font(Theme.font(13)).foregroundStyle(Theme.text3).fixedSize(horizontal: false, vertical: true)
                    }

                    section("Apple Music", icon: "music.note") {
                        Toggle(isOn: Binding(get: { player.useAppleMusic }, set: { player.enableAppleMusic($0) })) {
                            Text("לזהות שירים שמתנגנים ב-Apple Music").font(Theme.font(15)).foregroundStyle(Theme.text)
                        }
                        .tint(Theme.sync)
                        Text("עובד גם בלי אינטרנט, לשירים שהורדת לאייפון.").font(Theme.font(13)).foregroundStyle(Theme.text3)
                    }

                    section("תזמון", icon: "timer") {
                        HStack {
                            Text("הקדמה או איחור של המילים").font(Theme.font(15)).foregroundStyle(Theme.text)
                            Spacer()
                            Text(String(format: "%+.1f ש׳", player.globalOffset)).font(Theme.font(15, .medium).monospacedDigit())
                                .foregroundStyle(Theme.accent)
                        }
                        Slider(value: $player.globalOffset, in: -2...2, step: 0.1)
                        Text("אם המילים תמיד מקדימות או מאחרות, מזיזים כאן. לשיר אחד מספיק ללחוץ על השורה ששרים.")
                            .font(Theme.font(13)).foregroundStyle(Theme.text3).fixedSize(horizontal: false, vertical: true)
                    }

                    Text("המילים מגיעות מ-LRCLIB, מאגר מילים פתוח וחינמי.")
                        .font(Theme.font(12)).foregroundStyle(Theme.text4)
                }
                .padding(20)
            }
            .background(Theme.ground.ignoresSafeArea())
            .navigationTitle("הגדרות")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("סיום") { dismiss() } } }
        }
        .environment(\.layoutDirection, .rightToLeft)
        .presentationBackground(Theme.ground)
    }

    private func connect() {
        busy = true
        error = nil
        Task {
            do {
                try await spotify.connect()
                player.status = "Spotify מחובר"
                dismiss()
            } catch {
                self.error = (error as? LocalizedError)?.errorDescription ?? "החיבור לא הצליח, אפשר לנסות שוב"
            }
            busy = false
        }
    }

    private func step(_ n: Int, _ text: String) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Text("\(n)").font(Theme.font(13, .bold)).foregroundStyle(Theme.ground)
                .frame(width: 22, height: 22).background(Theme.accent, in: Circle())
            Text(text).font(Theme.font(14)).foregroundStyle(Theme.text2).fixedSize(horizontal: false, vertical: true)
        }
    }

    private func section<C: View>(_ title: String, icon: String, @ViewBuilder _ content: () -> C) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            Label(title, systemImage: icon).font(Theme.font(17, .bold)).foregroundStyle(Theme.text)
            content()
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.panel, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
    }
}

import SwiftUI

struct LibraryView: View {
    @EnvironmentObject var store: LyricsStore
    @EnvironmentObject var player: Player
    @EnvironmentObject var spotify: Spotify
    @EnvironmentObject var sync: LibrarySync
    @Binding var tab: Tab
    @State private var query = ""
    @State private var filter = Filter.all
    @State private var showSearch = false

    enum Filter: String, CaseIterable { case all = "הכול", recent = "אחרונים", hebrew = "עברית", foreign = "לועזית" }

    private var list: [Song] {
        var l = store.songs
        switch filter {
        case .all: break
        case .recent: l = l.filter { $0.savedAt > Date().addingTimeInterval(-7 * 86400) }
        case .hebrew: l = l.filter(\.isHebrew)
        case .foreign: l = l.filter { !$0.isHebrew }
        }
        let q = LRC.norm(query)
        if !q.isEmpty { l = l.filter { LRC.norm($0.title + " " + $0.artist).contains(q) } }
        return l
    }

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 18) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("השירים שלי").font(Theme.font(34, .heavy)).foregroundStyle(Theme.text)
                    Text(store.songs.isEmpty ? "עוד אין שירים שמורים" : "כל מה ששמרת, עם המילים, גם בלי אינטרנט")
                        .font(Theme.font(15)).foregroundStyle(Theme.text3)
                }
                .padding(.top, 12)

                if spotify.connected || !store.songs.isEmpty { heroCard }

                searchField

                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(Filter.allCases, id: \.self) { f in
                            Button { filter = f } label: {
                                Text(f.rawValue).font(Theme.font(14, .medium))
                                    .foregroundStyle(filter == f ? Color(hex: 0x0A2433) : Theme.text2)
                                    .padding(.horizontal, 16).frame(height: 36)
                                    .background(filter == f ? Theme.text : Theme.glass, in: Capsule())
                                    .overlay(Capsule().strokeBorder(filter == f ? .clear : Theme.hairline, lineWidth: 1))
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }

                if list.isEmpty {
                    EmptyCard(icon: "music.note.list", title: query.isEmpty ? "כאן יופיעו השירים" : "לא מצאתי בשירים השמורים",
                              text: query.isEmpty ? "כל שיר שהמילים שלו הופיעו נשמר כאן אוטומטית." : "אפשר לחפש אותו במאגר המילים.")
                        .padding(.top, 10)
                    if !query.isEmpty {
                        PrimaryButton(title: "חיפוש במאגר המילים", icon: "magnifyingglass") { showSearch = true }
                    }
                } else {
                    LazyVStack(spacing: 0) {
                        ForEach(list) { s in
                            if s.id != list.first?.id {
                                Rectangle().fill(Color.white.opacity(0.07)).frame(height: 1).padding(.leading, 62)
                            }
                            SongRow(song: s) {
                                player.playManual(s)
                                tab = .flight
                            }
                            .contextMenu {
                                Button(role: .destructive) { store.delete(s) } label: { Label("מחיקה", systemImage: "trash") }
                            }
                        }
                    }
                    .seaGroup()
                }
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 30)
        }
        .sheet(isPresented: $showSearch) {
            SearchSheet(initial: query) { s in
                store.save(s)
                showSearch = false
                player.playManual(s)
                tab = .flight
            }
        }
    }

    private var searchField: some View {
        HStack(spacing: 10) {
            Image(systemName: "magnifyingglass").foregroundStyle(Theme.text3)
            TextField("", text: $query, prompt: Text("חיפוש שיר או אמן").foregroundStyle(Theme.text4))
                .font(Theme.font(16)).foregroundStyle(Theme.text)
                .submitLabel(.search)
                .onSubmit { if list.isEmpty && !query.isEmpty { showSearch = true } }
            if !query.isEmpty {
                Button { query = "" } label: { Image(systemName: "xmark.circle.fill").foregroundStyle(Theme.text4) }
                    .accessibilityLabel("ניקוי החיפוש")
            }
        }
        .padding(.horizontal, 16).frame(height: 50)
        .background(Color.white.opacity(0.09), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(Color.white.opacity(0.14), lineWidth: 1))
    }

    private var syncedCount: Int { store.songs.filter(\.hasSynced).count }
    private var moonFraction: Double {
        if sync.running && sync.total > 0 { return Double(sync.done) / Double(sync.total) }
        return store.songs.isEmpty ? 0 : Double(syncedCount) / Double(store.songs.count)
    }

    /// The moon card: how much is ready for a flight, and the download button.
    private var heroCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .center, spacing: 12) {
                VStack(alignment: .leading, spacing: 6) {
                    Text("\(sync.running && sync.total > 0 ? sync.done : store.songs.count)")
                        .font(Theme.font(44, .bold).monospacedDigit()).foregroundStyle(Theme.text)
                    Text(sync.running && sync.total > 0 ? "מתוך \(sync.total), בהורדה" : "שירים מוכנים לטיסה")
                        .font(Theme.font(15)).foregroundStyle(Theme.text2)
                }
                Spacer(minLength: 0)
                MoonPhase(fraction: moonFraction, size: 112)
            }
            Text(subtitle).font(Theme.font(13)).foregroundStyle(Theme.text3)
                .fixedSize(horizontal: false, vertical: true)
            if sync.running {
                ProgressView(value: sync.progress).tint(Theme.flight)
                Text("אפשר להמשיך להשתמש באפליקציה. כדאי להשאיר אותה פתוחה עד הסוף.")
                    .font(Theme.font(12)).foregroundStyle(Theme.text4)
            } else if spotify.connected {
                Button {
                    if spotify.libraryAccess { sync.start() } else { player.status = "צריך להתחבר שוב ל-Spotify בהגדרות, כדי לאשר גישה לשירים שלך" }
                } label: {
                    Text(sync.lastRun == nil ? "להוריד את כל השירים" : "לעדכן את השירים").font(Theme.font(15, .bold))
                        .foregroundStyle(Theme.onAccent)
                        .padding(.horizontal, 20).frame(height: 44)
                        .background(Theme.flight, in: Capsule())
                        .shadow(color: Theme.flight.opacity(0.3), radius: 10, y: 6)
                }
                .buttonStyle(.plain)
                .disabled(!player.online)
                .opacity(player.online ? 1 : 0.5)
            }
        }
        .padding(18)
        .seaCard(radius: 28)
    }

    private var prefetchCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 14) {
                Image(systemName: "arrow.down.circle.fill").font(.system(size: 24, weight: .semibold))
                    .foregroundStyle(Theme.flight)
                    .frame(width: 48, height: 48)
                    .background(Theme.flightBg, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                VStack(alignment: .leading, spacing: 3) {
                    Text("כל השירים שלך ב-Spotify").font(Theme.font(16, .bold)).foregroundStyle(Theme.text)
                    Text(subtitle).font(Theme.font(13)).foregroundStyle(Theme.text3)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
                if !sync.running {
                    Button {
                        if spotify.libraryAccess { sync.start() } else { player.status = "צריך להתחבר שוב ל-Spotify בהגדרות, כדי לאשר גישה לשירים שלך" }
                    } label: {
                        Text(sync.lastRun == nil ? "להוריד" : "לעדכן").font(Theme.font(14, .bold))
                            .foregroundStyle(Theme.ground)
                            .padding(.horizontal, 16).frame(height: 38)
                            .background(Theme.flight, in: Capsule())
                    }
                    .buttonStyle(.plain)
                    .disabled(!player.online)
                    .opacity(player.online ? 1 : 0.5)
                }
            }
            if sync.running {
                ProgressView(value: sync.progress).tint(Theme.flight)
                Text("אפשר להמשיך להשתמש באפליקציה. כדאי להשאיר אותה פתוחה עד הסוף.")
                    .font(Theme.font(12)).foregroundStyle(Theme.text4)
            }
        }
        .padding(14)
        .background(Theme.panel, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
    }

    private var subtitle: String {
        if sync.running {
            return sync.total > 0 ? "מוריד מילים: \(sync.done) מתוך \(sync.total)" : (sync.phase.isEmpty ? "מתחיל…" : sync.phase)
        }
        if !spotify.libraryAccess { return "צריך להתחבר שוב ל-Spotify כדי להוריד את המילים לכל השירים שלך" }
        if let s = sync.lastSummary { return s }
        return "המילים לשירים שאהבת, לפלייליסטים ולאלבומים, כדי שיופיעו גם בלי אינטרנט"
    }
}

struct SongRow: View {
    var song: Song
    var action: () -> Void
    var body: some View {
        Button(action: action) {
            HStack(spacing: 14) {
                Cover(key: song.artist + song.title, url: nil, size: 48, radius: 14)
                VStack(alignment: .leading, spacing: 3) {
                    Text(song.title).font(Theme.font(16, .bold)).foregroundStyle(Theme.text).lineLimit(1)
                    Text(song.artist).font(Theme.font(14)).foregroundStyle(Theme.text3).lineLimit(1)
                }
                Spacer(minLength: 8)
                if song.hasSynced {
                    Image(systemName: "checkmark").font(.system(size: 12, weight: .heavy)).foregroundStyle(Color(hex: 0x8FF0E6))
                        .frame(width: 26, height: 26).background(Theme.tide.opacity(0.16), in: Circle())
                        .accessibilityLabel("מסונכרן")
                } else {
                    Text("בלי סנכרון").font(Theme.font(12)).foregroundStyle(Theme.text4)
                }
            }
            .padding(.vertical, 11)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

/// Searches the lyrics database and lets you pick the right version.
struct SearchSheet: View {
    @Environment(\.dismiss) private var dismiss
    @State var initial: String
    var onPick: (Song) -> Void
    @State private var results: [Song] = []
    @State private var searching = false
    @State private var searched = false

    var body: some View {
        NavigationStack {
            VStack(spacing: 14) {
                HStack(spacing: 10) {
                    Image(systemName: "magnifyingglass").foregroundStyle(Theme.text3)
                    TextField("", text: $initial, prompt: Text("שם השיר והאמן").foregroundStyle(Theme.text4))
                        .font(Theme.font(16)).submitLabel(.search).onSubmit(run)
                }
                .padding(.horizontal, 16).frame(height: 50)
                .background(Theme.panel, in: RoundedRectangle(cornerRadius: 16, style: .continuous))

                if searching {
                    ProgressView().tint(Theme.accent).padding(.top, 30)
                } else if searched && results.isEmpty {
                    Text("לא נמצאו תוצאות. אפשר לנסות בלי שם האמן.").font(Theme.font(15)).foregroundStyle(Theme.text3).padding(.top, 30)
                }
                List(results) { s in
                    Button { onPick(s) } label: {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(s.title).font(Theme.font(16, .bold)).foregroundStyle(Theme.text)
                            HStack(spacing: 6) {
                                Text(s.artist)
                                Text("·")
                                Text(LRC.time(s.duration))
                                if s.hasSynced { Text("· מסונכרן").foregroundStyle(Theme.sync) }
                            }
                            .font(Theme.font(13)).foregroundStyle(Theme.text3)
                        }
                    }
                    .listRowBackground(Theme.panel)
                }
                .scrollContentBackground(.hidden)
                .listStyle(.plain)
            }
            .padding(.horizontal, 18)
            .padding(.top, 8)
            .background(Theme.ground.ignoresSafeArea())
            .navigationTitle("חיפוש מילים")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("סגירה") { dismiss() } } }
            .onAppear { if !initial.isEmpty { run() } }
        }
        .environment(\.layoutDirection, .rightToLeft)
        .presentationBackground(Theme.ground)
    }

    private func run() {
        let q = initial.trimmingCharacters(in: .whitespaces)
        guard !q.isEmpty else { return }
        searching = true
        Task {
            let r = await LRCLib.search(q)
            results = r.sorted { ($0.hasSynced ? 0 : 1) < ($1.hasSynced ? 0 : 1) }
            searching = false
            searched = true
        }
    }
}

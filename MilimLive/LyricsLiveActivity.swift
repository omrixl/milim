import SwiftUI
import WidgetKit
import ActivityKit

@main
struct MilimLiveBundle: WidgetBundle {
    var body: some Widget {
        LyricsLiveActivity()
    }
}

struct LyricsLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: LyricsActivityAttributes.self) { context in
            LiveView(state: context.state)
                .activityBackgroundTint(Theme.field)
                .activitySystemActionForegroundColor(Theme.text)
        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    Image(systemName: "music.note").foregroundStyle(Theme.accent).padding(.leading, 6)
                }
                DynamicIslandExpandedRegion(.trailing) {
                    Text(context.state.artist).font(.caption2).foregroundStyle(Theme.text3).lineLimit(1)
                }
                DynamicIslandExpandedRegion(.bottom) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(context.state.line).font(.system(size: 20, weight: .heavy)).foregroundStyle(.white)
                            .lineLimit(2).minimumScaleFactor(0.7)
                        if !context.state.next.isEmpty {
                            Text(context.state.next).font(.system(size: 14, weight: .semibold)).foregroundStyle(Theme.text4).lineLimit(1)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .environment(\.layoutDirection, .rightToLeft)
                }
            } compactLeading: {
                Image(systemName: "music.note").foregroundStyle(Theme.accent)
            } compactTrailing: {
                Text(context.state.line).font(.caption2).foregroundStyle(.white).lineLimit(1).frame(maxWidth: 70)
            } minimal: {
                Image(systemName: "music.note").foregroundStyle(Theme.accent)
            }
        }
        .supplementalActivityFamilies([.small, .medium])
    }
}

/// Lock screen (medium) and the car screen / watch (small).
struct LiveView: View {
    @Environment(\.activityFamily) private var family
    var state: LyricsActivityAttributes.ContentState

    var body: some View {
        Group {
            switch family {
            case .small: small
            default: medium
            }
        }
        .environment(\.layoutDirection, .rightToLeft)
    }

    /// CarPlay: one large line you can read at a glance, and the next line under it.
    private var small: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(state.line)
                .font(.system(size: 26, weight: .heavy))
                .foregroundStyle(.white)
                .lineLimit(3)
                .minimumScaleFactor(0.55)
                .frame(maxWidth: .infinity, alignment: .leading)
            if !state.next.isEmpty {
                Text(state.next)
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(Theme.text2.opacity(0.8))
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            }
            Spacer(minLength: 0)
            Text(state.title)
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(Theme.text3)
                .lineLimit(1)
        }
        .padding(10)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    private var medium: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Image(systemName: "music.note").font(.system(size: 12, weight: .bold)).foregroundStyle(Theme.accent)
                Text("\(state.title) · \(state.artist)").font(.system(size: 13, weight: .medium))
                    .foregroundStyle(Theme.text2).lineLimit(1)
                Spacer(minLength: 0)
                if !state.isPlaying {
                    Image(systemName: "pause.fill").font(.system(size: 11)).foregroundStyle(Theme.text3)
                }
            }
            Text(state.line)
                .font(.custom("Rubik", size: 22).weight(.heavy))
                .foregroundStyle(.white)
                .lineLimit(2)
                .minimumScaleFactor(0.7)
                .frame(maxWidth: .infinity, alignment: .leading)
            if !state.next.isEmpty {
                Text(state.next).font(.custom("Rubik", size: 15).weight(.bold)).foregroundStyle(Theme.text4).lineLimit(1)
            }
            GeometryReader { g in
                ZStack(alignment: .leading) {
                    Capsule().fill(Color.white.opacity(0.15))
                    Capsule().fill(Theme.accent).frame(width: g.size.width * state.progress)
                }
            }
            .frame(height: 3)
            .environment(\.layoutDirection, .leftToRight)
        }
        .padding(16)
    }
}

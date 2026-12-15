import SwiftUI

/// "Night by the sea": the background behind every screen.
struct SeaBackground: View {
    var warm: Color = Color(hex: 0xFF8F6B, alpha: 0.22)
    var body: some View {
        ZStack {
            LinearGradient(colors: [Theme.sea1, Theme.sea2, Theme.ground],
                           startPoint: .top, endPoint: .bottom)
            RadialGradient(colors: [warm, .clear], center: UnitPoint(x: 0.85, y: -0.05),
                           startRadius: 0, endRadius: 420)
            RadialGradient(colors: [Theme.tide.opacity(0.12), .clear], center: UnitPoint(x: 0, y: 0.3),
                           startRadius: 0, endRadius: 360)
        }
        .ignoresSafeArea()
        .accessibilityHidden(true)
    }
}

/// The teal glass card used for the main card on each screen.
struct SeaCard: ViewModifier {
    var radius: CGFloat = 26
    func body(content: Content) -> some View {
        content
            .background(Theme.card, in: RoundedRectangle(cornerRadius: radius, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: radius, style: .continuous)
                .strokeBorder(Color.white.opacity(0.12), lineWidth: 1))
            .shadow(color: .black.opacity(0.35), radius: 15, y: 10)
    }
}

/// A grouped list panel with soft glass.
struct SeaGroup: ViewModifier {
    func body(content: Content) -> some View {
        content
            .padding(.horizontal, 14)
            .background(Color.white.opacity(0.05), in: RoundedRectangle(cornerRadius: 24, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 24, style: .continuous)
                .strokeBorder(Color.white.opacity(0.08), lineWidth: 1))
    }
}

extension View {
    func seaCard(radius: CGFloat = 26) -> some View { modifier(SeaCard(radius: radius)) }
    func seaGroup() -> some View { modifier(SeaGroup()) }
}

/// The song's energy as a smooth tide line. Same shape for every song, it rises at the choruses.
struct TideShape: Shape {
    var closed = false

    static let samples: [CGFloat] = {
        let env: [(CGFloat, CGFloat, CGFloat)] = [(0, 0.18, 0.30), (0.18, 0.38, 0.52), (0.38, 0.55, 0.92),
                                                 (0.55, 0.72, 0.48), (0.72, 0.9, 0.97), (0.9, 1, 0.25)]
        func e(_ t: CGFloat) -> CGFloat {
            for (a, b, v) in env where t >= a && t <= b { return v }
            return 0.3
        }
        let n = 40
        return (0...n).map { i in
            let t = CGFloat(i) / CGFloat(n)
            var v: CGFloat = 0
            for d in -3...3 { v += e(min(1, max(0, t + CGFloat(d) / CGFloat(n)))) }
            v /= 7
            return v + 0.035 * sin(t * 37) + 0.01 * sin(t * 91)
        }
    }()

    /// Height of the line (0 at the bottom, 1 at the top) at a point from 0 to 1.
    static func level(at t: CGFloat) -> CGFloat {
        let n = CGFloat(samples.count - 1)
        let x = min(max(t, 0), 1) * n
        let i = min(Int(x), samples.count - 2)
        let f = x - CGFloat(i)
        return samples[i] + (samples[i + 1] - samples[i]) * f
    }

    func path(in r: CGRect) -> Path {
        let n = Self.samples.count - 1
        func pt(_ i: Int) -> CGPoint {
            CGPoint(x: r.minX + r.width * CGFloat(i) / CGFloat(n),
                    y: r.maxY - 4 - Self.samples[i] * (r.height - 10))
        }
        var p = Path()
        p.move(to: pt(0))
        for i in 1...n {
            let a = pt(i - 1), b = pt(i)
            p.addQuadCurve(to: CGPoint(x: (a.x + b.x) / 2, y: (a.y + b.y) / 2), control: a)
        }
        p.addLine(to: pt(n))
        if closed {
            p.addLine(to: CGPoint(x: r.maxX, y: r.maxY))
            p.addLine(to: CGPoint(x: r.minX, y: r.maxY))
            p.closeSubpath()
        }
        return p
    }
}

/// Song progress drawn as the tide. Runs from right to left, the way Hebrew reads.
struct TideProgress: View {
    var progress: CGFloat
    var height: CGFloat = 64
    var dot: CGFloat = 15

    var body: some View {
        GeometryReader { g in
            let w = g.size.width, h = g.size.height
            let p = min(max(progress, 0), 1)
            let played = Rectangle().size(width: w * p, height: h + 20).offset(y: -10)
            let y = h - 4 - TideShape.level(at: p) * (h - 10)
            ZStack(alignment: .topLeading) {
                TideShape()
                    .stroke(Theme.tide.opacity(0.25), style: StrokeStyle(lineWidth: 2, lineCap: .round, dash: [1, 5]))
                TideShape(closed: true)
                    .fill(LinearGradient(colors: [Color(hex: 0x5FE0D2, alpha: 0.75), Color(hex: 0x1F7F93, alpha: 0.05)],
                                         startPoint: .top, endPoint: .bottom))
                    .clipShape(played)
                TideShape()
                    .stroke(Theme.tideLight, style: StrokeStyle(lineWidth: 2.5, lineCap: .round))
                    .clipShape(played)
                Circle()
                    .fill(Theme.accent)
                    .overlay(Circle().stroke(Color(hex: 0x0B2433), lineWidth: 3.5))
                    .shadow(color: Theme.accent.opacity(0.55), radius: 7)
                    .frame(width: dot, height: dot)
                    .position(x: w * p, y: y)
            }
            // Drawn left to right, then mirrored so the song starts on the right.
            .scaleEffect(x: -1, y: 1)
        }
        .frame(height: height)
        .environment(\.layoutDirection, .leftToRight)
        .accessibilityHidden(true)
    }
}

/// How much of the library is ready offline, as a moon phase. Full moon means every song is saved.
struct MoonPhase: View {
    var fraction: Double
    var size: CGFloat = 96

    var body: some View {
        let r = size * 0.41
        let f = min(max(fraction, 0), 1)
        ZStack {
            Circle()
                .fill(RadialGradient(colors: [Color(hex: 0xFFE9B0, alpha: 0.3), .clear],
                                     center: .center, startRadius: r * 0.9, endRadius: size / 2))
            Circle().fill(Color(hex: 0x2C5A6B)).frame(width: r * 2, height: r * 2)
            ZStack {
                Circle()
                    .fill(RadialGradient(colors: [Color(hex: 0xFFF8E4), Color(hex: 0xF1DFB3), Color(hex: 0xC7AE7C)],
                                         center: UnitPoint(x: 0.64, y: 0.34), startRadius: 0, endRadius: r * 1.6))
                craters(r)
            }
            .frame(width: r * 2, height: r * 2)
            .mask(LitPart(fraction: f).frame(width: r * 2, height: r * 2))
        }
        .frame(width: size, height: size)
        .environment(\.layoutDirection, .leftToRight)
        .accessibilityElement()
        .accessibilityLabel("\(Int((f * 100).rounded())) אחוז מהשירים מוכנים בלי אינטרנט")
    }

    private func craters(_ r: CGFloat) -> some View {
        let spots: [(CGFloat, CGFloat, CGFloat, CGFloat, Double)] = [
            (-0.14, -0.32, 0.30, 0.20, 0.26), (0.28, -0.10, 0.20, 0.14, 0.22), (0.04, 0.36, 0.32, 0.18, 0.2),
            (0.42, 0.42, 0.11, 0.09, 0.18), (-0.38, 0.10, 0.12, 0.11, 0.16), (0.1, -0.54, 0.09, 0.07, 0.15),
        ]
        return ZStack {
            ForEach(0..<spots.count, id: \.self) { i in
                let s = spots[i]
                Ellipse()
                    .fill(Color(hex: 0x8F7A52).opacity(s.4))
                    .frame(width: s.2 * r * 2, height: s.3 * r * 2)
                    .offset(x: s.0 * r, y: s.1 * r)
            }
        }
        .blur(radius: r * 0.015)
    }
}

/// The lit part of the moon: a disc whose dark edge moves in as fewer songs are saved.
private struct LitPart: Shape {
    var fraction: Double
    func path(in rect: CGRect) -> Path {
        let r = rect.width / 2, c = CGPoint(x: rect.midX, y: rect.midY)
        let rx = r * CGFloat(2 * fraction - 1)
        var p = Path()
        p.move(to: CGPoint(x: c.x, y: c.y - r))
        p.addArc(center: c, radius: r, startAngle: .degrees(-90), endAngle: .degrees(90), clockwise: false)
        // Back up the terminator, an ellipse that bulges left when more than half is lit.
        let steps = 32
        for i in 0...steps {
            let a = Double.pi / 2 - Double.pi * Double(i) / Double(steps)
            p.addLine(to: CGPoint(x: c.x - rx * CGFloat(cos(a)), y: c.y + r * CGFloat(sin(a))))
        }
        p.closeSubpath()
        return p
    }
}

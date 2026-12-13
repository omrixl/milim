import SwiftUI
import ActivityKit

/// Data the app sends to the Live Activity, which CarPlay shows on the car screen.
struct LyricsActivityAttributes: ActivityAttributes {
    public struct ContentState: Codable, Hashable {
        var title: String
        var artist: String
        var line: String
        var next: String
        var progress: Double
        var isPlaying: Bool
    }
    var appName: String = "מילים"
}

enum Theme {
    static let ground = Color(hex: 0x0D0B16)
    static let field = Color(hex: 0x2A1D5C)
    static let circleA = Color(hex: 0x3B2A80)
    static let circleB = Color(hex: 0x1F1647)
    static let accent = Color(hex: 0xB8B2FF)
    static let text = Color(hex: 0xF5F3FF)
    static let text2 = Color(hex: 0xCFC8FF)
    static let text3 = Color(hex: 0xA49FC2)
    static let text4 = Color(hex: 0x8F89AD)
    static let past = Color(hex: 0x5D5878)
    static let panel = Color(hex: 0x1B1830)
    static let sync = Color(hex: 0x8DFFB6)
    static let flight = Color(hex: 0xFFD36E)
    static let flightBg = Color(hex: 0x2A1D00)
    static let coral = Color(hex: 0xFF8A5C)
    static let plum = Color(hex: 0x7A2E52)
    static let glass = Color.white.opacity(0.12)
    static let hairline = Color.white.opacity(0.08)

    static func font(_ size: CGFloat, _ weight: Font.Weight = .regular) -> Font {
        Font.custom("Rubik", size: size).weight(weight)
    }
}

extension Color {
    init(hex: UInt32, alpha: Double = 1) {
        self.init(.sRGB,
                  red: Double((hex >> 16) & 0xFF) / 255,
                  green: Double((hex >> 8) & 0xFF) / 255,
                  blue: Double(hex & 0xFF) / 255,
                  opacity: alpha)
    }
}

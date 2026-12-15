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
    static let ground = Color(hex: 0x06131D)
    static let sea1 = Color(hex: 0x0D3346)
    static let sea2 = Color(hex: 0x0A2230)
    static let field = Color(hex: 0x0D3346)
    static let circleA = Color(hex: 0x1A5266)
    static let circleB = Color(hex: 0x0F3445)
    static let accent = Color(hex: 0xFFD27A)
    static let onAccent = Color(hex: 0x2A1A00)
    static let tide = Color(hex: 0x4FD1C5)
    static let tideLight = Color(hex: 0x9AF3EA)
    static let text = Color(hex: 0xF2F7F8)
    static let text2 = Color(hex: 0xCFE0E5)
    static let text3 = Color(hex: 0x9FB7C1)
    static let text4 = Color(hex: 0x86A3AE)
    static let next = Color(hex: 0xB6CBD2)
    static let past = Color(hex: 0x557785)
    static let panel = Color(hex: 0x123142)
    static let sync = Color(hex: 0x4FD1C5)
    static let flight = Color(hex: 0xFFD27A)
    static let flightBg = Color(hex: 0xFFD27A, alpha: 0.15)
    static let coral = Color(hex: 0xFF9F6B)
    static let plum = Color(hex: 0xC94C63)
    static let glass = Color.white.opacity(0.09)
    static let hairline = Color.white.opacity(0.12)
    static let card = LinearGradient(colors: [Color(hex: 0x1A5266), Color(hex: 0x0F3445)], startPoint: .topLeading, endPoint: .bottomTrailing)

    static func font(_ size: CGFloat, _ weight: Font.Weight = .regular) -> Font {
        // Everything is drawn 20% larger than the design sizes, for reading at a glance.
        Font.custom("Rubik", size: (size * 1.2).rounded()).weight(weight)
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

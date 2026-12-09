import SwiftUI
import NotesTaskCore

extension Color {
    init(hex: UInt32, opacity: Double = 1) {
        self.init(.sRGB,
                  red: Double((hex >> 16) & 0xFF) / 255,
                  green: Double((hex >> 8) & 0xFF) / 255,
                  blue: Double(hex & 0xFF) / 255,
                  opacity: opacity)
    }
}

enum Palette {
    static let accent = Color(hex: 0x0A64D6)
    static let danger = Color(hex: 0xC4271D)
    static let warningBg = Color(hex: 0xFFF1D6)
    static let warningFg = Color(hex: 0x8A5300)
    /// Cards on hold.
    static let holdFill = Color(hex: 0xE5E5EA)
    static let holdDot = Color(hex: 0x8E8E93)
    static let holdBadge = Color(hex: 0xC7C7CC)
}

extension Stage {
    var color: Color {
        switch self {
        case .screening: return Color(hex: 0x2F6FDB)
        case .techInterview: return Color(hex: 0xD9730D)
        case .liveCoding: return Color(hex: 0x7C4DDB)
        case .offer: return Color(hex: 0x1F8A4C)
        }
    }

    var tint: Color { color.opacity(0.12) }

    /// Darker shade for text on the tint.
    var textColor: Color {
        switch self {
        case .screening: return Color(hex: 0x1D4FA8)
        case .techInterview: return Color(hex: 0x9A4F05)
        case .liveCoding: return Color(hex: 0x5A32AD)
        case .offer: return Color(hex: 0x16683A)
        }
    }
}

extension CardColor {
    var fill: Color {
        switch self {
        case .white: return Color(hex: 0xFFFFFF)
        case .blue: return Color(hex: 0xDBE8FD)
        case .yellow: return Color(hex: 0xFDF1C7)
        case .pink: return Color(hex: 0xFBE0EA)
        case .green: return Color(hex: 0xDCF2E3)
        case .lilac: return Color(hex: 0xECE3FB)
        }
    }

    var dot: Color {
        switch self {
        case .white: return Color(hex: 0x8E8E93)
        case .blue: return Color(hex: 0x2F6FDB)
        case .yellow: return Color(hex: 0xB8860B)
        case .pink: return Color(hex: 0xC2306A)
        case .green: return Color(hex: 0x1F8A4C)
        case .lilac: return Color(hex: 0x7C4DDB)
        }
    }
}

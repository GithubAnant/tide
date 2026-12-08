import SwiftUI

/// Black surfaces, white ink, colour only where it carries a reading.
enum Palette {
    static let surface = Color.black
    static let secondary = Color(white: 0.5)            // #808080
    static let track = Color.white.opacity(0.188)
    static let fill = Color.white.opacity(0.08)

    static let focusGradient = LinearGradient(
        colors: [Color(hex: 0xFF8A3D), Color(hex: 0xFF3F00)], startPoint: .top, endPoint: .bottom)
}

/// Springs, from codenotch's fold and boring.notch's open/close.
enum Motion {
    static let unfold = Animation.spring(response: 0.62, dampingFraction: 0.72)
    static let open = Animation.spring(response: 0.42, dampingFraction: 0.8)
    static let close = Animation.spring(response: 0.45, dampingFraction: 1.0)
    static let contents = Animation.spring(response: 0.48, dampingFraction: 0.8)
    static let glide = Animation.spring(response: 0.5, dampingFraction: 0.86)
    static let reading = Animation.spring(response: 0.9, dampingFraction: 0.9)
    static let crossfade = Animation.easeInOut(duration: 0.16)

    static func stagger(_ index: Int) -> Animation {
        contents.delay(min(Double(index) * 0.045, 0.18))
    }
}

extension Color {
    init(hex: UInt32) {
        self.init(red: Double((hex >> 16) & 0xFF) / 255,
                  green: Double((hex >> 8) & 0xFF) / 255,
                  blue: Double(hex & 0xFF) / 255)
    }
}

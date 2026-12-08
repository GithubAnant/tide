import SwiftUI

/// The Tide mark, "Crest": a wave rolling over into a timer's sweep.
/// Drawn from Design/logo/a-crest.svg (100 × 100 artboard).
struct TideMark: View {
    var ink: Color = Color(hex: 0xF6F2ED)
    var accent = true

    var body: some View {
        GeometryReader { proxy in
            let side = min(proxy.size.width, proxy.size.height)
            let style = StrokeStyle(lineWidth: 9.5 * side / 100, lineCap: .round)
            ZStack {
                Crest(full: true).stroke(ink, style: style)
                if accent {
                    Crest(full: false).stroke(
                        LinearGradient(stops: [.init(color: Color(hex: 0xFF8A3D).opacity(0), location: 0),
                                               .init(color: Color(hex: 0xFF8A3D), location: 0.4),
                                               .init(color: Color(hex: 0xFF3F00), location: 1)],
                                       startPoint: UnitPoint(x: 0.26, y: 0.5), endPoint: UnitPoint(x: 0.75, y: 0.5)),
                        style: style)
                }
            }
            .frame(width: side, height: side)
        }
        .aspectRatio(1, contentMode: .fit)
    }
}

private struct Crest: Shape {
    /// The whole stroke, or only the curl that carries the accent.
    let full: Bool

    func path(in rect: CGRect) -> Path {
        let s = min(rect.width, rect.height) / 100
        func p(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: rect.minX + x * s, y: rect.minY + y * s) }
        var path = Path()
        if full {
            path.move(to: p(81, 69))
            path.addCurve(to: p(30, 79), control1: p(69, 83), control2: p(48, 91))
            path.addCurve(to: p(23, 34), control1: p(13, 68), control2: p(12, 48))
        } else {
            path.move(to: p(23, 34))
        }
        path.addCurve(to: p(73, 23), control1: p(36, 18), control2: p(58, 14))
        path.addCurve(to: p(73, 54), control1: p(86, 30), control2: p(86, 51))
        path.addCurve(to: p(61, 50), control1: p(68, 56), control2: p(63, 53))
        return path
    }
}

/// App icon artwork, "Edge Tide": an orange wave rolling in from the right
/// edge, the way Tide arrives on screen. Rendered by `Scripts/icon.swift`.
struct TideIcon: View {
    var body: some View {
        let body = RoundedRectangle(cornerRadius: 185, style: .continuous)
        ZStack {
            body.fill(LinearGradient(colors: [Color(hex: 0x1E6A84), Color(hex: 0x082C3E)],
                                     startPoint: .top, endPoint: .bottom))
            EdgeWave()
                .fill(LinearGradient(colors: [Color(hex: 0xFF7A3D), Color(hex: 0xFF5A1F), Color(hex: 0xE8440C)],
                                     startPoint: .top, endPoint: .bottom))
                .shadow(color: .black.opacity(0.45), radius: 18, x: -8, y: 6)
        }
        .clipShape(body)
        .overlay(body.strokeBorder(LinearGradient(colors: [.white.opacity(0.14), .white.opacity(0.02)],
                                                  startPoint: .top, endPoint: .bottom), lineWidth: 3))
        .shadow(color: .black.opacity(0.35), radius: 12, y: 8)
        .padding(100)
        .frame(width: 1024, height: 1024)
    }
}

private struct EdgeWave: Shape {
    func path(in rect: CGRect) -> Path {
        func p(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: rect.minX + x * rect.width, y: rect.minY + y * rect.height) }
        var path = Path()
        path.move(to: p(0.98, 0.02))
        path.addCurve(to: p(0.46, 0.38), control1: p(0.75, 0.06), control2: p(0.48, 0.18))
        path.addCurve(to: p(0.50, 0.56), control1: p(0.45, 0.46), control2: p(0.53, 0.50))
        path.addCurve(to: p(0.26, 1.05), control1: p(0.46, 0.64), control2: p(0.26, 0.76))
        path.addLine(to: p(1.05, 1.05))
        path.addLine(to: p(1.05, -0.05))
        path.closeSubpath()
        return path
    }
}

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

/// App icon artwork, rendered into the asset catalog by `Scripts/icon.swift`.
struct TideIcon: View {
    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 185, style: .continuous)
                .fill(LinearGradient(colors: [Color(white: 0.14), Color(white: 0.02)], startPoint: .top, endPoint: .bottom))
                .overlay(RoundedRectangle(cornerRadius: 185, style: .continuous)
                    .strokeBorder(.white.opacity(0.08), lineWidth: 2))
                .shadow(color: .black.opacity(0.35), radius: 12, y: 8)
                .padding(100)
            TideMark()
                .padding(240)
        }
        .frame(width: 1024, height: 1024)
    }
}

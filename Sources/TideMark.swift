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

/// App icon artwork, "Matte": the menu bar curl in orange on soft-touch
/// graphite, lit from the top. Rendered by `Scripts/icon.swift`.
struct TideIcon: View {
    var body: some View {
        let body = RoundedRectangle(cornerRadius: 185, style: .continuous)
        ZStack {
            body.fill(LinearGradient(colors: [Color(hex: 0x303033), Color(hex: 0x131315)], startPoint: .top, endPoint: .bottom))
            LinearGradient(colors: [.white.opacity(0.10), .white.opacity(0.03), .clear],
                           startPoint: .top, endPoint: UnitPoint(x: 0.5, y: 0.55))
            Grain()
            // a slight lift: lit top lip, faint shade at the bottom
            body.stroke(LinearGradient(stops: [.init(color: .white.opacity(0.26), location: 0), .init(color: .clear, location: 0.18),
                                               .init(color: .clear, location: 0.8), .init(color: .black.opacity(0.18), location: 1)],
                                       startPoint: .top, endPoint: .bottom), lineWidth: 20).blur(radius: 8)
            Crest(full: true)
                .stroke(Color(hex: 0xFF5A1F), style: StrokeStyle(lineWidth: 53, lineCap: .round))
                .frame(width: 560, height: 560)
                .shadow(color: .black.opacity(0.5), radius: 14, y: 8)
        }
        .clipShape(body)
        .overlay(body.strokeBorder(LinearGradient(colors: [.white.opacity(0.28), .white.opacity(0.04), .clear],
                                                  startPoint: .top, endPoint: .bottom), lineWidth: 4))
        .shadow(color: .black.opacity(0.35), radius: 12, y: 8)
        .padding(100)
        .frame(width: 1024, height: 1024)
    }
}

/// Soft-touch speckle, seeded so every render matches.
private struct Grain: View {
    var body: some View {
        Canvas { context, size in
            var seed: UInt64 = 0x7469_6465
            func next() -> CGFloat {
                seed = seed &* 6364136223846793005 &+ 1442695040888963407
                return CGFloat(seed >> 33) / CGFloat(1 << 31)
            }
            for _ in 0..<60000 {
                let point = CGRect(x: next() * size.width, y: next() * size.height, width: 2, height: 2)
                context.fill(Path(point), with: .color(next() < 0.5 ? .white.opacity(0.05) : .black.opacity(0.10)))
            }
        }
    }
}

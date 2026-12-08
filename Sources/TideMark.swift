import SwiftUI

/// The Tide mark: a timer dial with the tide coming in. The ring is the clock,
/// the wave is how far the session has filled it.
struct TideMark: View {
    var level: CGFloat = 0.46
    var ring: Color = .white
    var water: AnyShapeStyle = AnyShapeStyle(Palette.focusGradient)

    var body: some View {
        GeometryReader { proxy in
            let side = min(proxy.size.width, proxy.size.height)
            let stroke = side * 0.105
            ZStack {
                Wave(level: level, amplitude: side * 0.05)
                    .fill(water)
                    .clipShape(Circle().inset(by: stroke * 1.55))
                Circle()
                    .inset(by: stroke / 2)
                    .stroke(ring, lineWidth: stroke)
            }
            .frame(width: side, height: side)
        }
        .aspectRatio(1, contentMode: .fit)
    }
}

/// Water up to `level` (0 empty, 1 full) with one and a half swells on top.
struct Wave: Shape {
    var level: CGFloat
    var amplitude: CGFloat
    var phase: CGFloat = 0

    var animatableData: AnimatablePair<CGFloat, CGFloat> {
        get { AnimatablePair(level, phase) }
        set { level = newValue.first; phase = newValue.second }
    }

    func path(in rect: CGRect) -> Path {
        let surface = rect.maxY - rect.height * level
        var path = Path()
        path.move(to: CGPoint(x: rect.minX, y: rect.maxY))
        let steps = 48
        for step in 0...steps {
            let t = CGFloat(step) / CGFloat(steps)
            let y = surface + sin((t * 3 + phase) * .pi) * amplitude
            path.addLine(to: CGPoint(x: rect.minX + rect.width * t, y: y))
        }
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
        path.closeSubpath()
        return path
    }
}

/// App icon artwork, rendered once into the asset catalog by `Scripts/icon.swift`.
struct TideIcon: View {
    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 230, style: .continuous)
                .fill(LinearGradient(colors: [Color(white: 0.13), .black], startPoint: .top, endPoint: .bottom))
                .overlay(RoundedRectangle(cornerRadius: 230, style: .continuous)
                    .strokeBorder(.white.opacity(0.09), lineWidth: 3))
                .padding(100)
            TideMark()
                .padding(250)
        }
        .frame(width: 1024, height: 1024)
    }
}

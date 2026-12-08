import AppKit
import SwiftUI

/// Icon button with a soft capsule on hover — boring.notch's control language.
struct HoverButton: View {
    let symbol: String
    var size: CGFloat = 30
    var font: Font = .system(size: 14, weight: .semibold)
    /// A toggle shows white with a dot when on, grey when off.
    var toggle: Bool?
    let action: () -> Void
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(font)
                .contentTransition(.symbolEffect(.replace))
                .foregroundStyle(toggle == false ? Palette.secondary : .white)
                .frame(width: size, height: size)
                .overlay(alignment: .bottom) {
                    if toggle == true {
                        Circle().fill(.white).frame(width: 3, height: 3).offset(y: -1)
                    }
                }
                .background(Capsule().fill(.gray.opacity(hovering ? 0.2 : 0)))
                .contentShape(Capsule())
        }
        .buttonStyle(PressScale())
        .onHover { value in withAnimation(.smooth(duration: 0.3)) { hovering = value } }
    }
}

struct PressScale: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.88 : 1)
            .animation(.spring(response: 0.3, dampingFraction: 0.5), value: configuration.isPressed)
    }
}

/// Thumbless bar that thickens while dragged and commits on release.
struct Scrubber: View {
    let value: Double
    var tint: Color = .white
    let onCommit: (Double) -> Void
    @State private var dragValue: Double?

    var body: some View {
        GeometryReader { proxy in
            let shown = dragValue ?? value
            let height: CGFloat = dragValue == nil ? 5 : 9
            ZStack(alignment: .leading) {
                Capsule().fill(.gray.opacity(0.3))
                Capsule().fill(tint).frame(width: proxy.size.width * shown.clamped)
            }
            .frame(height: height)
            .frame(maxHeight: .infinity)
            .contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 0)
                .onChanged { dragValue = ($0.location.x / proxy.size.width).clamped }
                .onEnded { _ in
                    if let dragValue { onCommit(dragValue) }
                    dragValue = nil
                })
            .animation(.spring(response: 0.35, dampingFraction: 0.7), value: dragValue == nil)
        }
        .frame(height: 12)
    }
}

/// Four bouncing bars while music plays; resting low when paused.
struct Visualizer: View {
    let playing: Bool
    var color: Color = .white

    var body: some View {
        Group {
            if playing {
                TimelineView(.periodic(from: .now, by: 0.3)) { context in
                    bars(seed: Int(context.date.timeIntervalSinceReferenceDate / 0.3))
                }
            } else {
                bars(seed: nil)
            }
        }
        .frame(width: 16, height: 14)
    }

    private func bars(seed: Int?) -> some View {
        HStack(spacing: 2) {
            ForEach(0..<4, id: \.self) { index in
                Capsule()
                    .fill(color)
                    .frame(width: 2.5, height: 14 * (seed.map { Self.level($0, index) } ?? 0.3))
            }
        }
        .animation(.easeInOut(duration: 0.3), value: seed)
    }

    private static func level(_ seed: Int, _ index: Int) -> CGFloat {
        var x = UInt64(truncatingIfNeeded: seed &* 31 &+ index &* 7919)
        x ^= x >> 33; x &*= 0xff51afd7ed558ccd; x ^= x >> 33
        return 0.35 + CGFloat(x % 650) / 1000
    }
}

/// Album art with boring.notch's blurred glow behind it.
struct Artwork: View {
    let image: NSImage?
    let playing: Bool
    var size: CGFloat = 64
    var corner: CGFloat = 13

    var body: some View {
        ZStack {
            if let image {
                Image(nsImage: image).resizable().aspectRatio(1, contentMode: .fill)
                    .frame(width: size, height: size)
                    .scaleEffect(x: 1.3, y: 1.4)
                    .rotationEffect(.degrees(92))
                    .blur(radius: 26)
                    .opacity(playing ? 0.5 : 0)
                Image(nsImage: image).resizable().aspectRatio(1, contentMode: .fill)
                    .frame(width: size, height: size)
                    .clipShape(RoundedRectangle(cornerRadius: corner, style: .continuous))
            } else {
                RoundedRectangle(cornerRadius: corner, style: .continuous)
                    .fill(Color(white: 0.12))
                    .frame(width: size, height: size)
                    .overlay(Image(systemName: "music.note").font(.system(size: size * 0.34, weight: .medium))
                        .foregroundStyle(Palette.secondary))
            }
        }
        .scaleEffect(playing ? 1 : 0.88)
        .animation(.spring(response: 0.42, dampingFraction: 0.8), value: playing)
    }
}

extension NSImage {
    /// Mean colour of the image, lifted so it stays readable on black.
    var averageColor: Color? {
        guard let cg = cgImage(forProposedRect: nil, context: nil, hints: nil) else { return nil }
        var pixel = [UInt8](repeating: 0, count: 4)
        guard let context = CGContext(data: &pixel, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 4,
                                      space: CGColorSpaceCreateDeviceRGB(),
                                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        context.interpolationQuality = .medium
        context.draw(cg, in: CGRect(x: 0, y: 0, width: 1, height: 1))
        let color = NSColor(red: CGFloat(pixel[0]) / 255, green: CGFloat(pixel[1]) / 255,
                            blue: CGFloat(pixel[2]) / 255, alpha: 1)
        var (h, s, b, a): (CGFloat, CGFloat, CGFloat, CGFloat) = (0, 0, 0, 0)
        color.getHue(&h, saturation: &s, brightness: &b, alpha: &a)
        return Color(hue: h, saturation: min(s, 0.75), brightness: max(b, 0.75))
    }
}

extension Double {
    var clamped: Double { Swift.min(Swift.max(self, 0), 1) }
}

extension CGFloat {
    var clamped: CGFloat { Swift.min(Swift.max(self, 0), 1) }
}

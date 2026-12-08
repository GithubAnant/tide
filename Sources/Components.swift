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
                .foregroundStyle(toggle == true ? Palette.green : toggle == false ? Palette.secondary : .white)
                .frame(width: size, height: size)
                .overlay(alignment: .bottom) {
                    if toggle == true {
                        Circle().fill(Palette.green).frame(width: 3, height: 3).offset(y: -1)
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

/// Four bouncing bars while music plays, resting low when paused. Core
/// Animation layers with staggered periods: the render server runs them, so
/// a playing rail costs no main-thread work.
struct Visualizer: NSViewRepresentable {
    let playing: Bool
    var color: Color = .white

    func makeNSView(context: Context) -> BarsView { BarsView() }

    func updateNSView(_ view: BarsView, context: Context) {
        view.update(playing: playing, color: NSColor(color).cgColor)
    }

    func sizeThatFits(_ proposal: ProposedViewSize, nsView: BarsView, context: Context) -> CGSize? {
        CGSize(width: 16, height: 14)
    }
}

final class BarsView: NSView {
    private let bars: [CALayer] = (0..<4).map { _ in CALayer() }
    private var playing: Bool?
    private static let periods: [CFTimeInterval] = [0.43, 0.61, 0.37, 0.53]

    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
        for (index, bar) in bars.enumerated() {
            bar.frame = CGRect(x: CGFloat(index) * 4.5, y: 0, width: 2.5, height: 14)
            bar.cornerRadius = 1.25
            bar.anchorPoint = CGPoint(x: 0.5, y: 0.5)
            bar.position = CGPoint(x: CGFloat(index) * 4.5 + 1.25, y: 7)
            bar.transform = CATransform3DMakeScale(1, 0.3, 1)
            layer?.addSublayer(bar)
        }
    }

    required init?(coder: NSCoder) { fatalError() }

    func update(playing: Bool, color: CGColor) {
        bars.forEach { $0.backgroundColor = color }
        guard playing != self.playing else { return }
        self.playing = playing
        for (index, bar) in bars.enumerated() {
            bar.removeAllAnimations()
            guard playing else { continue }
            let bounce = CABasicAnimation(keyPath: "transform.scale.y")
            bounce.fromValue = 0.3
            bounce.toValue = 1.0
            bounce.duration = Self.periods[index]
            bounce.autoreverses = true
            bounce.repeatCount = .infinity
            bounce.timeOffset = Double(index) * 0.17
            bounce.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
            bar.add(bounce, forKey: "bounce")
        }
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

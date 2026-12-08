import AppKit
import Combine
import SwiftUI

/// The notch home, after boring.notch: a black shape welded to the notch that
/// grows wings with the timer while a session runs, and drops open into the
/// full panel on hover. On a Mac without a notch it sits as a pill under the
/// top edge.
@MainActor
final class NotchPresentation: ObservableObject {
    @Published var open = false
    /// The hardware notch (or a stand-in), in points.
    @Published var notch = CGSize(width: 185, height: 32)

    static let wing: CGFloat = 58
    static let margin: CGFloat = 24

    func body(open: Bool, live: Bool) -> CGSize {
        open ? CGSize(width: PanelView.width + 48, height: notch.height + 344)
            : CGSize(width: notch.width + 12 + (live ? 2 * Self.wing : 0), height: notch.height)
    }

    var window: CGSize {
        let open = body(open: true, live: false)
        return CGSize(width: open.width + 2 * Self.margin, height: open.height + Self.margin)
    }
}

@MainActor
final class NotchController {
    private let panel = NotchPanel()
    private let model: AppModel
    private let presentation = NotchPresentation()
    private let frozen: Bool
    private var observers = Set<AnyCancellable>()
    private var monitors: [Any] = []
    private var leaveTask: Task<Void, Never>?
    private var menuOpen = false
    private var poll: Timer?

    /// `frozen` pins the surface open or closed for screenshots.
    init(model: AppModel, frozen: Bool? = nil) {
        self.model = model
        self.frozen = frozen != nil
        panel.contentView = EdgeHostingView(rootView: NotchView(model: model, spotify: model.spotify, notch: presentation))
        place()
        if let frozen {
            presentation.open = frozen
            panel.allowsKey = frozen
        }

        NotificationCenter.default.publisher(for: NSApplication.didChangeScreenParametersNotification)
            .sink { [weak self] _ in self?.place() }
            .store(in: &observers)
        NotificationCenter.default.publisher(for: NSMenu.didBeginTrackingNotification)
            .sink { [weak self] _ in self?.menuOpen = true }
            .store(in: &observers)
        NotificationCenter.default.publisher(for: NSMenu.didEndTrackingNotification)
            .sink { [weak self] _ in self?.menuOpen = false; self?.pointerMoved() }
            .store(in: &observers)
        model.$home.removeDuplicates()
            .sink { [weak self] home in self?.setVisible(home == .notch || frozen != nil) }
            .store(in: &observers)
    }

    private var screen: NSScreen? {
        NSScreen.screens.first { $0.safeAreaInsets.top > 0 } ?? NSScreen.main
    }

    private func place() {
        guard let screen else { return }
        let frame = screen.frame
        if screen.safeAreaInsets.top > 0,
           let left = screen.auxiliaryTopLeftArea?.width, let right = screen.auxiliaryTopRightArea?.width {
            presentation.notch = CGSize(width: frame.width - left - right, height: screen.safeAreaInsets.top)
        } else {
            presentation.notch = CGSize(width: 185, height: max(24, frame.maxY - screen.visibleFrame.maxY))
        }
        let size = presentation.window
        panel.setFrame(CGRect(x: frame.midX - size.width / 2, y: frame.maxY - size.height,
                              width: size.width, height: size.height), display: true)
    }

    private func setVisible(_ visible: Bool) {
        if visible {
            place()
            panel.orderFrontRegardless()
            startMonitoring()
            pointerMoved()
        } else {
            set(open: false)
            panel.orderOut(nil)
            monitors.forEach(NSEvent.removeMonitor)
            monitors.removeAll()
        }
    }

    private func startMonitoring() {
        guard monitors.isEmpty, !frozen else { return }
        let moves: NSEvent.EventTypeMask = [.mouseMoved, .leftMouseDragged]
        if let global = NSEvent.addGlobalMonitorForEvents(matching: moves, handler: { [weak self] _ in
            self?.pointerMoved()
        }) { monitors.append(global) }
        if let local = NSEvent.addLocalMonitorForEvents(matching: moves, handler: { [weak self] event in
            self?.pointerMoved()
            return event
        }) { monitors.append(local) }
        if let clicks = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown], handler: { [weak self] _ in
            self?.set(open: false)
        }) { monitors.append(clicks) }
    }

    /// The shape's frame in window coordinates, top-left origin.
    private func bodyRect(open: Bool) -> CGRect {
        let size = presentation.body(open: open, live: !model.idle)
        return CGRect(x: (presentation.window.width - size.width) / 2, y: 0, width: size.width, height: size.height)
    }

    private func set(open: Bool) {
        guard !frozen else { return }
        leaveTask?.cancel()
        leaveTask = nil
        if presentation.open != open { presentation.open = open }
        panel.allowsKey = open
        if !open, panel.isKeyWindow { panel.resignKey() }
    }

    private var pointer: CGPoint {
        let mouse = NSEvent.mouseLocation
        return CGPoint(x: mouse.x - panel.frame.minX, y: panel.frame.maxY - mouse.y)
    }

    private func pointerMoved() {
        guard !frozen, panel.isVisible else { return }
        let point = pointer
        // Monitors miss moves the panel itself swallows; poll while open.
        if !presentation.open { poll?.invalidate(); poll = nil }
        else if poll == nil {
            let timer = Timer(timeInterval: 0.1, repeats: true) { [weak self] _ in
                Task { @MainActor in self?.pointerMoved() }
            }
            RunLoop.main.add(timer, forMode: .common)
            poll = timer
        }

        if presentation.open {
            let inside = bodyRect(open: true).insetBy(dx: -8, dy: -8).contains(point)
            setIgnores(!inside)
            if inside || menuOpen {
                leaveTask?.cancel()
                leaveTask = nil
            } else if leaveTask == nil {
                leaveTask = Task { [weak self] in
                    try? await Task.sleep(for: .seconds(0.4))
                    guard !Task.isCancelled else { return }
                    self?.set(open: false)
                }
            }
        } else {
            setIgnores(true)
            if bodyRect(open: false).insetBy(dx: -6, dy: 0).contains(point) {
                set(open: true)
                pointerMoved()
            }
        }
    }

    private func setIgnores(_ value: Bool) {
        if panel.ignoresMouseEvents != value { panel.ignoresMouseEvents = value }
    }
}

private final class NotchPanel: NSPanel {
    init() {
        super.init(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel],
                   backing: .buffered, defer: false)
        level = .mainMenu + 3
        collectionBehavior = [.canJoinAllSpaces, .stationary, .fullScreenAuxiliary, .ignoresCycle]
        isOpaque = false
        backgroundColor = .clear
        hasShadow = false
        hidesOnDeactivate = false
        isMovable = false
        isReleasedWhenClosed = false
        ignoresMouseEvents = true
        acceptsMouseMovedEvents = true
    }

    var allowsKey = false
    override var canBecomeKey: Bool { allowsKey }
    override var canBecomeMain: Bool { false }
}

/// boring.notch's notch silhouette: ears that curve out of the top edge, a
/// rounded chin. Both radii animate.
struct NotchShape: Shape {
    var top: CGFloat
    var bottom: CGFloat

    var animatableData: AnimatablePair<CGFloat, CGFloat> {
        get { AnimatablePair(top, bottom) }
        set { top = newValue.first; bottom = newValue.second }
    }

    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: rect.minX, y: rect.minY))
        path.addQuadCurve(to: CGPoint(x: rect.minX + top, y: rect.minY + top), control: CGPoint(x: rect.minX + top, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.minX + top, y: rect.maxY - bottom))
        path.addQuadCurve(to: CGPoint(x: rect.minX + top + bottom, y: rect.maxY), control: CGPoint(x: rect.minX + top, y: rect.maxY))
        path.addLine(to: CGPoint(x: rect.maxX - top - bottom, y: rect.maxY))
        path.addQuadCurve(to: CGPoint(x: rect.maxX - top, y: rect.maxY - bottom), control: CGPoint(x: rect.maxX - top, y: rect.maxY))
        path.addLine(to: CGPoint(x: rect.maxX - top, y: rect.minY + top))
        path.addQuadCurve(to: CGPoint(x: rect.maxX, y: rect.minY), control: CGPoint(x: rect.maxX - top, y: rect.minY))
        path.closeSubpath()
        return path
    }
}

struct NotchView: View {
    @ObservedObject var model: AppModel
    @ObservedObject var spotify: Spotify
    @ObservedObject var notch: NotchPresentation
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var glow: Double = 0
    @State private var pop = false

    private var live: Bool { !model.idle }

    var body: some View {
        let open = notch.open
        let size = notch.body(open: open, live: live)
        let shape = NotchShape(top: open ? 19 : 6, bottom: open ? 24 : 14)
        ZStack(alignment: .top) {
            Color.black
            if open {
                PanelView(model: model, spotify: spotify)
                    .padding(.top, notch.notch.height + 4)
                    .transition(.asymmetric(
                        insertion: .opacity.combined(with: .offset(y: -16))
                            .animation(motion(Motion.contents.delay(0.06))),
                        removal: .opacity.animation(.easeOut(duration: 0.1))))
            } else if live {
                wings
                    .transition(.opacity.animation(.easeOut(duration: 0.15)))
            }
        }
        .frame(width: size.width, height: size.height)
        .clipShape(shape)
        .overlay {
            shape.stroke(Palette.green, lineWidth: 2)
                .shadow(color: Palette.green, radius: 10)
                .opacity(glow)
                .allowsHitTesting(false)
        }
        .shadow(color: .black.opacity(open ? 0.6 : 0), radius: 14, y: 4)
        .scaleEffect(pop ? 1.08 : 1, anchor: .top)
        .animation(motion(open ? Motion.open : Motion.close), value: open)
        .animation(motion(Motion.unfold), value: live)
        .frame(width: notch.window.width, height: notch.window.height, alignment: .top)
        .environment(\.colorScheme, .dark)
        .onChange(of: model.completions) { celebrate() }
    }

    /// The live activity: mode and progress left of the notch, time right.
    private var wings: some View {
        HStack(spacing: 0) {
            ZStack {
                Dial(progress: model.progress, tint: model.mode.tint, track: 2.6, arc: 1.6)
                Image(systemName: model.mode.symbol).font(.system(size: 8, weight: .bold))
            }
            .frame(width: 18, height: 18)
            .frame(width: NotchPresentation.wing, alignment: .center)
            Spacer(minLength: notch.notch.width)
            Text(model.remaining)
                .font(.system(size: 13, weight: .semibold))
                .monospacedDigit()
                .foregroundStyle(model.running ? .white : Palette.secondary)
                .frame(width: NotchPresentation.wing, alignment: .center)
        }
        .padding(.horizontal, 6)
        .frame(height: notch.notch.height)
        .foregroundStyle(.white)
    }

    private func motion(_ animation: Animation) -> Animation? { reduceMotion ? nil : animation }

    private func celebrate() {
        withAnimation(.easeOut(duration: 0.18)) { glow = 1 }
        if !reduceMotion { withAnimation(.spring(response: 0.28, dampingFraction: 0.55)) { pop = true } }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
            withAnimation(Motion.unfold) { pop = false }
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.9) {
            withAnimation(.easeOut(duration: 1.6)) { glow = 0 }
        }
    }
}

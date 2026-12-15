import AppKit
import Combine
import SwiftUI

/// The notch home, after boring.notch: a black shape welded to the notch that
/// grows wings with the timer while a session runs, and drops open into a
/// wide, short panel on hover, with a timer page and a music page. On a Mac
/// without a notch it sits as a pill under the top edge.
@MainActor
final class NotchPresentation: ObservableObject {
    enum Page { case timer, music }

    @Published var open = false
    @Published var hovering = false
    @Published var page = Page.timer
    /// The hardware notch (or a stand-in), in points.
    @Published var notch = CGSize(width: 185, height: 32)

    static let wing: CGFloat = 50
    static let margin: CGFloat = 24
    static let content: CGFloat = 150

    var header: CGFloat { max(28, notch.height) }

    func body(open: Bool, live: Bool) -> CGSize {
        open ? CGSize(width: 620, height: header + Self.content + 14)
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
    private var hoverTask: Task<Void, Never>?
    private var menuOpen = false
    private var poll: Timer?
    /// Whether the window is at its open size. Closed, it shrinks to the
    /// notch shape so the shape itself can take hover and clicks, without
    /// relying on system-wide mouse monitoring (which macOS can withhold).
    private var expanded = false
    private let tracker = HoverTracker()

    /// The display this notch hangs from; asked again on every placement.
    private let screenFor: () -> NSScreen?
    private var placedOn: NSScreen?

    /// `frozen` pins the surface open or closed for screenshots. `screen`
    /// picks the display; it defaults to the one with a hardware notch.
    init(model: AppModel, frozen: Bool? = nil, page: NotchPresentation.Page = .timer,
         screen: @escaping () -> NSScreen? = NotchController.notchedScreen) {
        self.model = model
        self.screenFor = screen
        self.frozen = frozen != nil
        presentation.page = page
        let host = EdgeHostingView(rootView: NotchView(model: model, spotify: model.spotify, notch: presentation))
        panel.contentView = host
        tracker.moved = { [weak self] in self?.pointerMoved() }
        host.addTrackingArea(NSTrackingArea(rect: .zero, options: [.mouseEnteredAndExited, .mouseMoved, .activeAlways, .inVisibleRect],
                                            owner: tracker, userInfo: nil))
        panel.onPress = { [weak self] in
            guard let self, !self.presentation.open else { return false }
            self.set(open: true)
            return true
        }
        expanded = frozen == true
        place()
        if let frozen {
            presentation.open = frozen
            panel.allowsKey = frozen
            panel.ignoresMouseEvents = !frozen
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
        // The wings come and go with a session: grow the window at once,
        // shrink it once the shape has animated in.
        model.$session.map { $0.clock.isIdle }.removeDuplicates().dropFirst()
            .receive(on: DispatchQueue.main)
            .sink { [weak self] idle in
                guard let self, !self.expanded else { return }
                if idle { self.placeAfterAnimation() } else { self.place() }
            }
            .store(in: &observers)
    }

    private func placeAfterAnimation() {
        Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(600))
            guard let self, !self.presentation.open else { return }
            self.expanded = false
            self.place()
            self.setIgnores(false)
        }
    }

    static func notchedScreen() -> NSScreen? {
        NSScreen.screens.first { $0.safeAreaInsets.top > 0 } ?? NSScreen.main
    }

    static func pointerScreen() -> NSScreen? {
        NSScreen.screens.first { NSMouseInRect(NSEvent.mouseLocation, $0.frame, false) } ?? NSScreen.main
    }

    /// Hop to another display if the provider now names one, while closed.
    func follow() {
        guard !presentation.open, let screen = screenFor(), screen != placedOn else { return }
        place()
    }

    func tearDown() {
        setVisible(false)
        poll?.invalidate()
        observers.removeAll()
    }

    private func place() {
        guard let screen = screenFor() else { return }
        placedOn = screen
        let frame = screen.frame
        if screen.safeAreaInsets.top > 0,
           let left = screen.auxiliaryTopLeftArea?.width, let right = screen.auxiliaryTopRightArea?.width {
            presentation.notch = CGSize(width: frame.width - left - right, height: screen.safeAreaInsets.top)
        } else {
            // No hardware notch to hide: keep the stand-in narrow so the
            // dial and the time sit together instead of at far ends.
            presentation.notch = CGSize(width: 96, height: max(24, frame.maxY - screen.visibleFrame.maxY))
        }
        let closed = presentation.body(open: false, live: !model.idle)
        let size = expanded ? presentation.window
            : CGSize(width: closed.width + 2 * Self.slack, height: closed.height + Self.slack)
        panel.setFrame(CGRect(x: frame.midX - size.width / 2, y: frame.maxY - size.height,
                              width: size.width, height: size.height), display: true)
    }

    /// Room around the closed shape for its hover shadow.
    private static let slack: CGFloat = 8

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
        return CGRect(x: (panel.frame.width - size.width) / 2, y: 0, width: size.width, height: size.height)
    }

    /// boring.notch's springs: a lively open, a critically damped close.
    private func set(open: Bool) {
        guard !frozen else { return }
        hoverTask?.cancel()
        hoverTask = nil
        panel.allowsKey = open
        if !open, panel.isKeyWindow { panel.resignKey() }
        guard presentation.open != open else { return }
        let animate = { [presentation] in
            withAnimation(open ? Motion.open : Motion.close) {
                presentation.open = open
                if !open { presentation.hovering = false }
            }
        }
        if open, !expanded {
            // Grow the window first and settle its layout, so the spring only
            // animates the shape (from the centre) and not the re-centring.
            expanded = true
            place()
            panel.contentView?.layoutSubtreeIfNeeded()
            DispatchQueue.main.async(execute: animate)
        } else {
            animate()
        }
        if open { setIgnores(false) } else { placeAfterAnimation() }
    }

    private func setHovering(_ value: Bool) {
        guard presentation.hovering != value else { return }
        if value { NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now) }
        withAnimation(.interactiveSpring(response: 0.38, dampingFraction: 0.8)) { presentation.hovering = value }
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
            let inside = bodyRect(open: true).insetBy(dx: -6, dy: -6).contains(point)
            setIgnores(!inside)
            if inside || menuOpen {
                hoverTask?.cancel()
                hoverTask = nil
            } else if hoverTask == nil {
                hoverTask = Task { [weak self] in
                    try? await Task.sleep(for: .milliseconds(120))
                    guard !Task.isCancelled else { return }
                    self?.set(open: false)
                }
            }
            return
        }

        // Closed, the window is only the shape (plus its shadow's room), so it
        // can take events directly; once it has shrunk back, that is.
        setIgnores(expanded)
        let inside = bodyRect(open: false).insetBy(dx: -8, dy: 0).contains(point)
        setHovering(inside)
        if !inside {
            hoverTask?.cancel()
            hoverTask = nil
        } else if hoverTask == nil {
            // A short dwell, so passing through the menu bar doesn't pop it open.
            hoverTask = Task { [weak self] in
                try? await Task.sleep(for: .milliseconds(220))
                guard let self, !Task.isCancelled else { return }
                self.set(open: true)
                self.pointerMoved()
            }
        }
    }

    private func setIgnores(_ value: Bool) {
        if panel.ignoresMouseEvents != value { panel.ignoresMouseEvents = value }
    }
}

/// One notch per display, or one that follows the pointer, per Settings.
@MainActor
final class NotchHost {
    private let model: AppModel
    private var notches: [NotchController] = []
    private var observers = Set<AnyCancellable>()
    private var follow: Timer?

    init(model: AppModel) {
        self.model = model
        model.$notchScreens.removeDuplicates()
            .sink { [weak self] screens in self?.rebuild(screens) }
            .store(in: &observers)
        NotificationCenter.default.publisher(for: NSApplication.didChangeScreenParametersNotification)
            .sink { [weak self] _ in guard let self else { return }; self.rebuild(self.model.notchScreens) }
            .store(in: &observers)
    }

    private func rebuild(_ screens: NotchScreens) {
        notches.forEach { $0.tearDown() }
        follow?.invalidate()
        follow = nil
        switch screens {
        case .builtIn:
            notches = [NotchController(model: model)]
        case .all:
            notches = NSScreen.screens.map { screen in
                let id = screen.displayID
                return NotchController(model: model, screen: { NSScreen.screens.first { $0.displayID == id } })
            }
        case .pointer:
            let notch = NotchController(model: model, screen: NotchController.pointerScreen)
            notches = [notch]
            // ponytail: a cheap poll; nothing posts "the pointer changed display".
            let timer = Timer(timeInterval: 0.3, repeats: true) { _ in
                Task { @MainActor in notch.follow() }
            }
            RunLoop.main.add(timer, forMode: .common)
            follow = timer
        }
    }
}

extension NSScreen {
    var displayID: CGDirectDisplayID? {
        deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? CGDirectDisplayID
    }
}

/// Forwards tracking-area events from the notch window to the controller.
private final class HoverTracker: NSResponder {
    var moved: (() -> Void)?
    override func mouseEntered(with event: NSEvent) { moved?() }
    override func mouseMoved(with event: NSEvent) { moved?() }
    override func mouseExited(with event: NSEvent) { moved?() }
}

private final class NotchPanel: NSPanel {
    /// A press on the closed shape opens it; returns whether it was handled.
    var onPress: (() -> Bool)?

    override func sendEvent(_ event: NSEvent) {
        if event.type == .leftMouseDown, onPress?() == true { return }
        super.sendEvent(event)
    }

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
    /// Leave the top edge open, so a stroke traces only the curved outline.
    var outline = false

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
        if !outline { path.closeSubpath() }
        return path
    }
}

struct NotchView: View {
    @ObservedObject var model: AppModel
    @ObservedObject var spotify: Spotify
    @ObservedObject var notch: NotchPresentation
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Namespace private var tabs
    @State private var glow: Double = 0
    @State private var pop = false

    private var live: Bool { !model.idle }

    var body: some View {
        let open = notch.open
        let size = notch.body(open: open, live: live)
        let shape = NotchShape(top: open ? 19 : 6, bottom: open ? 24 : 14)
        VStack(spacing: 0) {
            if open {
                header
                    .transition(.opacity.animation(.easeOut(duration: 0.12)))
                page
                    .transition(.asymmetric(
                        insertion: .opacity.combined(with: .scale(scale: 0.94, anchor: .top))
                            .animation(reduceMotion ? nil : Motion.contents.delay(0.05)),
                        removal: .opacity.animation(.easeOut(duration: 0.08))))
            } else if live {
                wings.transition(.opacity.animation(.easeOut(duration: 0.15)))
            }
        }
        .padding(.horizontal, open ? 19 + 12 : 6)
        .frame(width: size.width, height: size.height, alignment: .top)
        .background(.black)
        .clipShape(shape)
        .overlay {
            NotchShape(top: shape.top, bottom: shape.bottom, outline: true)
                .stroke(Palette.green, style: StrokeStyle(lineWidth: 2, lineCap: .round))
                .shadow(color: Palette.green, radius: 10)
                .opacity(glow)
                .allowsHitTesting(false)
        }
        .shadow(color: .black.opacity(open || notch.hovering ? 0.7 : 0), radius: 6)
        .scaleEffect(pop ? 1.08 : 1, anchor: .top)
        .animation(reduceMotion ? nil : Motion.unfold, value: live)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .compositingGroup()
        .environment(\.colorScheme, .dark)
        .onChange(of: model.completions) { celebrate() }
    }

    // MARK: Open

    /// Page tabs left of the notch, mode and menu right of it.
    private var header: some View {
        HStack(spacing: 0) {
            HStack(spacing: 0) {
                tab(.timer, symbol: "timer")
                tab(.music, symbol: "music.note")
            }
            Spacer(minLength: notch.notch.width)
            if notch.page == .timer { ModeTabs(model: model).scaleEffect(0.9, anchor: .trailing) }
            MoreMenu(model: model)
        }
        .frame(height: notch.header)
    }

    private func tab(_ page: NotchPresentation.Page, symbol: String) -> some View {
        let selected = notch.page == page
        return Button {
            withAnimation(.smooth(duration: 0.3)) { notch.page = page }
        } label: {
            Image(systemName: symbol)
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(selected ? .white : Palette.secondary)
                .frame(width: 36, height: 24)
                .background {
                    if selected {
                        Capsule().fill(.white.opacity(0.14)).matchedGeometryEffect(id: "tab", in: tabs)
                    }
                }
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
    }

    @ViewBuilder private var page: some View {
        Group {
            switch notch.page {
            case .timer: TimerSection(model: model)
            case .music: MusicSection(model: model, spotify: spotify)
            }
        }
        .id(notch.page)
        .transition(.opacity.animation(.easeInOut(duration: 0.18)))
        .frame(maxWidth: .infinity, maxHeight: NotchPresentation.content, alignment: .center)
        .foregroundStyle(.white)
    }

    // MARK: Closed

    /// The live activity: mode and progress left of the notch, time right.
    private var wings: some View {
        // boring.notch's live activity: a mark the notch's height less 12 on
        // the left, a reading on the right, each inset the same from the ears.
        let mark = max(16, notch.notch.height - 12)
        return HStack(spacing: 0) {
            ZStack {
                Dial(progress: model.progress, tint: model.mode.tint, track: mark * 0.14, arc: mark * 0.09)
                Image(systemName: model.mode.symbol).font(.system(size: mark * 0.42, weight: .bold))
            }
            .frame(width: mark, height: mark)
            Spacer(minLength: notch.notch.width)
            Text(model.remaining)
                .font(.system(size: 13, weight: .semibold))
                .monospacedDigit()
                .foregroundStyle(model.running ? .white : Palette.secondary)
        }
        .padding(.horizontal, 8)
        .frame(height: notch.notch.height)
        .foregroundStyle(.white)
    }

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

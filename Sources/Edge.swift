import AppKit
import Combine
import SwiftUI

/// Measurements from codenotch's design frame (px × 44/117), in points.
enum EdgeLayout {
    static let depth: CGFloat = 69.9
    static let flare: CGFloat = 38.7
    static let corner: CGFloat = 29.6
    static let padTop: CGFloat = 26.1
    static let padBottom: CGFloat = 18.8
    static let cellSpacing: CGFloat = 31.4
    static let ring: CGFloat = 44
    static let labelGap: CGFloat = 10.1
    static let labelHeight: CGFloat = 17
    static let cell = ring + labelGap + labelHeight
    static let pill = CGSize(width: 9.8, height: 79)
    static let hotZone: CGFloat = 33.8

    static let cardWidth: CGFloat = 225.6
    static let cardCorner: CGFloat = 18.6
    static let cardPadding: CGFloat = 12
    static let tailLength: CGFloat = 28.2
    static let tailHeight: CGFloat = 32.7
    static let tailGap: CGFloat = 10.5

    static let open = CGSize(width: PanelView.width + 40, height: 432)
    static let window = CGSize(width: 440, height: 540)

    static func railHeight(_ cells: Int) -> CGFloat {
        2 * flare + padTop + CGFloat(cells) * cell + CGFloat(max(0, cells - 1)) * cellSpacing + padBottom
    }

    /// Centre of a cell's ring, in window coordinates (top-left origin).
    static func ringY(_ index: Int, of cells: Int) -> CGFloat {
        (window.height - railHeight(cells)) / 2 + flare + padTop + CGFloat(index) * (cell + cellSpacing) + ring / 2
    }
}

enum EdgeCell: Hashable {
    case timer, cycle, music
}

enum EdgeState: Equatable {
    case folded, rail, open
}

@MainActor
final class EdgePresentation: ObservableObject {
    @Published var state = EdgeState.folded { willSet { previous = state } }
    private(set) var previous = EdgeState.folded
    @Published var hovered: EdgeCell?
    /// Which screen edge it hugs; drag it across the screen to switch.
    @Published var left = UserDefaults.standard.bool(forKey: "edgeLeft")
}

// MARK: - Window

@MainActor
final class EdgeController {
    private let panel: EdgePanel
    private let model: AppModel
    private let presentation = EdgePresentation()
    private let frozen: EdgeState?
    private var observers = Set<AnyCancellable>()
    private var monitors: [Any] = []
    private var leaveTask: Task<Void, Never>?
    private var menuOpen = false
    private var poll: Timer?
    private var follow: Timer?
    private var display: CGDirectDisplayID?

    init(model: AppModel, frozen: EdgeState? = nil) {
        self.model = model
        self.frozen = frozen
        panel = EdgePanel(contentRect: CGRect(origin: .zero, size: EdgeLayout.window))
        let host = EdgeHostingView(rootView: EdgeView(model: model, spotify: model.spotify, edge: presentation))
        panel.contentView = host
        panel.contextMenu = { [weak self, weak model] in
            guard let self, let model, self.bodyRect(self.presentation.state).contains(self.pointer) else { return nil }
            let menu = NSMenu()
            menu.addItem(ClosureMenuItem("Settings…") { model.openSettings() })
            for home in model.home.others {
                menu.addItem(ClosureMenuItem(home.moveTitle) { model.home = home })
            }
            menu.addItem(ClosureMenuItem(self.presentation.left ? "Move to Right Edge" : "Move to Left Edge") { [weak self] in
                guard let self else { return }
                self.presentation.left.toggle()
                UserDefaults.standard.set(self.presentation.left, forKey: "edgeLeft")
                self.place()
            })
            menu.addItem(.separator())
            menu.addItem(ClosureMenuItem("Quit Tide") { NSApp.terminate(nil) })
            return menu
        }
        panel.railHit = { [weak self] in
            guard let self else { return false }
            return self.presentation.state == .rail && self.bodyRect(.rail).contains(self.pointer)
        }
        panel.onTap = { [weak self] in self?.set(.open) }
        panel.onDrag = { [weak self] dy in
            guard let self else { return }
            self.presentation.hovered = nil
            self.offset += dy
            // Past the middle of the screen, it jumps to the other edge.
            if let screen = self.panel.screen {
                let left = NSEvent.mouseLocation.x < screen.frame.midX
                if left != self.presentation.left { self.presentation.left = left }
            }
            self.place()
        }
        panel.onDragEnd = { [weak self] in
            guard let self else { return }
            UserDefaults.standard.set(Double(self.offset), forKey: "edgeOffset")
            UserDefaults.standard.set(self.presentation.left, forKey: "edgeLeft")
            self.pointerMoved()
        }
        place()

        if let frozen {
            presentation.state = frozen
            presentation.hovered = frozen == .rail ? .timer : nil
            panel.ignoresMouseEvents = frozen != .open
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
            .sink { [weak self] home in self?.setVisible(home == .edge || frozen != nil) }
            .store(in: &observers)
        model.$completions.dropFirst()
            .sink { [weak self] _ in self?.reveal() }
            .store(in: &observers)
        model.$session.map { $0.clock.isIdle }.removeDuplicates().dropFirst()
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in self?.pointerMoved() }
            .store(in: &observers)
    }

    private var cells: [EdgeCell] { EdgeView.cells(for: model) }

    /// How far the surface has been slid up the edge from centre, in points.
    private var offset = CGFloat(UserDefaults.standard.double(forKey: "edgeOffset"))

    private func place() {
        // The screen with the focused window, so the edge follows you between displays.
        guard let screen = NSScreen.main ?? NSScreen.screens.first else { return }
        display = screen.displayID
        let size = EdgeLayout.window
        // Keep the open panel on screen wherever the rail was slid to.
        let reach = max(0, (screen.visibleFrame.height - EdgeLayout.open.height) / 2 - 8)
        offset = min(max(offset, -reach), reach)
        panel.setFrame(CGRect(x: presentation.left ? screen.frame.minX : screen.frame.maxX - size.width,
                              y: screen.visibleFrame.midY - size.height / 2 + offset,
                              width: size.width, height: size.height), display: true)
    }

    private func setVisible(_ visible: Bool) {
        if visible {
            panel.orderFrontRegardless()
            startMonitoring()
            // ponytail: a cheap poll; nothing posts "the focused display changed".
            if follow == nil, frozen == nil {
                let timer = Timer(timeInterval: 0.4, repeats: true) { [weak self] _ in
                    Task { @MainActor in
                        guard let self, self.presentation.state != .open,
                              let main = NSScreen.main, main.displayID != self.display else { return }
                        self.place()
                    }
                }
                RunLoop.main.add(timer, forMode: .common)
                follow = timer
            }
            pointerMoved()
        } else {
            panel.orderOut(nil)
            follow?.invalidate()
            follow = nil
            monitors.forEach(NSEvent.removeMonitor)
            monitors.removeAll()
        }
    }

    private func startMonitoring() {
        guard monitors.isEmpty, frozen == nil else { return }
        let moves: NSEvent.EventTypeMask = [.mouseMoved, .leftMouseDragged]
        if let global = NSEvent.addGlobalMonitorForEvents(matching: moves, handler: { [weak self] _ in
            self?.pointerMoved()
        }) { monitors.append(global) }
        if let local = NSEvent.addLocalMonitorForEvents(matching: moves, handler: { [weak self] event in
            self?.pointerMoved()
            return event
        }) { monitors.append(local) }
        // A click anywhere else puts the open panel away.
        if let clicks = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown], handler: { [weak self] _ in
            guard let self, self.presentation.state == .open else { return }
            self.set(self.resting)
        }) { monitors.append(clicks) }
    }

    /// A segment just ended: come out for a few seconds even if idle.
    private func reveal() {
        guard frozen == nil, presentation.state == .folded else { return }
        set(.rail)
        leaveTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(3.5))
            guard let self, !Task.isCancelled else { return }
            self.leaveTask = nil
            self.pointerMoved()
            if self.presentation.state == .rail, !self.bodyRect(.rail).contains(self.pointer) {
                self.set(self.resting)
            }
        }
    }

    /// Where the surface settles when nobody is using it.
    private var resting: EdgeState { model.idle ? .folded : .rail }

    private func bodyRect(_ state: EdgeState) -> CGRect {
        let size: CGSize = switch state {
        case .folded: EdgeLayout.pill
        case .rail: CGSize(width: EdgeLayout.depth, height: EdgeLayout.railHeight(cells.count))
        case .open: EdgeLayout.open
        }
        let window = EdgeLayout.window
        return CGRect(x: window.width - size.width, y: (window.height - size.height) / 2,
                      width: size.width, height: size.height)
    }

    func set(_ state: EdgeState) {
        guard frozen == nil else { return }
        leaveTask?.cancel()
        leaveTask = nil
        if presentation.state != state { presentation.state = state }
        panel.allowsKey = state == .open
        if state != .open, panel.isKeyWindow { panel.resignKey() }
        if state != .rail, presentation.hovered != nil { presentation.hovered = nil }
        pointerMoved()
    }

    /// The cursor in window coordinates, top-left origin, mirrored on the
    /// left edge so all the geometry below can assume the right edge.
    private var pointer: CGPoint {
        let mouse = NSEvent.mouseLocation
        let x = mouse.x - panel.frame.minX
        return CGPoint(x: presentation.left ? panel.frame.width - x : x, y: panel.frame.maxY - mouse.y)
    }

    private func pointerMoved() {
        guard frozen == nil, panel.isVisible else { return }
        let point = pointer
        let frame = panel.frame
        let state = presentation.state
        // Monitors miss moves the panel itself swallows; poll while unfolded.
        if state == .folded { poll?.invalidate(); poll = nil }
        else if poll == nil {
            let timer = Timer(timeInterval: 0.1, repeats: true) { [weak self] _ in
                Task { @MainActor in self?.pointerMoved() }
            }
            RunLoop.main.add(timer, forMode: .common)
            poll = timer
        }

        if state == .folded, !model.idle { return set(.rail) }

        switch state {
        case .folded:
            let pill = bodyRect(.folded)
            let zone = CGRect(x: frame.width - EdgeLayout.hotZone, y: pill.minY - 12,
                              width: EdgeLayout.hotZone, height: pill.height + 24)
            setIgnores(true)
            if zone.contains(point) { set(.rail) }
        case .rail:
            let body = bodyRect(.rail)
            let inside = body.insetBy(dx: -6, dy: 0).contains(point)
            setIgnores(!inside)
            let hovered = inside ? cell(at: point.y) : nil
            if presentation.hovered != hovered { presentation.hovered = hovered }
            inside ? cancelLeave() : scheduleLeave(after: 0.45)
        case .open:
            let inside = bodyRect(.open).insetBy(dx: -8, dy: -8).contains(point)
            setIgnores(!inside)
            inside || menuOpen ? cancelLeave() : scheduleLeave(after: 0.6)
        }
    }

    private func setIgnores(_ value: Bool) {
        if panel.ignoresMouseEvents != value { panel.ignoresMouseEvents = value }
    }

    private func cell(at y: CGFloat) -> EdgeCell? {
        let cells = self.cells
        return cells.indices.first { index in
            abs(EdgeLayout.ringY(index, of: cells.count) + (EdgeLayout.cell - EdgeLayout.ring) / 2 - y)
                <= (EdgeLayout.cell + EdgeLayout.cellSpacing) / 2
        }.map { cells[$0] }
    }

    private func cancelLeave() {
        leaveTask?.cancel()
        leaveTask = nil
    }

    private func scheduleLeave(after delay: TimeInterval) {
        guard leaveTask == nil else { return }
        leaveTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(delay))
            guard let self, !Task.isCancelled else { return }
            self.leaveTask = nil
            if self.presentation.hovered != nil { self.presentation.hovered = nil }
            let resting = self.resting
            if self.presentation.state != resting { self.set(resting) }
        }
    }
}

private final class EdgePanel: NSPanel {
    var contextMenu: (() -> NSMenu?)?
    /// Whether a press here belongs to the rail (tap opens, drag slides it).
    var railHit: (() -> Bool)?
    var onTap: (() -> Void)?
    var onDrag: ((CGFloat) -> Void)?
    var onDragEnd: (() -> Void)?

    init(contentRect: CGRect) {
        super.init(contentRect: contentRect, styleMask: [.borderless, .nonactivatingPanel],
                   backing: .buffered, defer: false)
        level = .statusBar
        collectionBehavior = [.canJoinAllSpaces, .stationary, .fullScreenAuxiliary]
        isOpaque = false
        backgroundColor = .clear
        hasShadow = false
        hidesOnDeactivate = false
        isMovable = false
        isReleasedWhenClosed = false
        ignoresMouseEvents = true
        acceptsMouseMovedEvents = true
    }

    /// Key only while the full panel is open, so its controls take clicks.
    /// Non-activating: the app underneath stays frontmost.
    var allowsKey = false
    override var canBecomeKey: Bool { allowsKey }
    override var canBecomeMain: Bool { false }

    /// codenotch's pattern: own the press until the button lifts. A press that
    /// travels more than a few points is a drag along the edge, else a tap.
    private func track(from start: NSEvent) {
        var travelled: CGFloat = 0
        var dragging = false
        while let event = nextEvent(matching: [.leftMouseDragged, .leftMouseUp]) {
            if event.type == .leftMouseUp { break }
            travelled += abs(event.deltaY) + abs(event.deltaX)
            if !dragging, travelled > 4 { dragging = true }
            if dragging { onDrag?(-event.deltaY) }
        }
        dragging ? onDragEnd?() : onTap?()
    }

    override func sendEvent(_ event: NSEvent) {
        if event.type == .rightMouseDown, let menu = contextMenu?(), let view = contentView {
            NSMenu.popUpContextMenu(menu, with: event, for: view)
            return
        }
        if event.type == .leftMouseDown, railHit?() == true { return track(from: event) }
        super.sendEvent(event)
    }
}

final class EdgeHostingView<Content: View>: NSHostingView<Content> {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}

final class ClosureMenuItem: NSMenuItem {
    private let handler: () -> Void

    init(_ title: String, handler: @escaping () -> Void) {
        self.handler = handler
        super.init(title: title, action: #selector(fire), keyEquivalent: "")
        target = self
    }

    required init(coder: NSCoder) { fatalError() }

    @objc private func fire() { handler() }
}

// MARK: - Shape

/// codenotch's side body: welded to the bezel at x = maxX, flaring out of it
/// at both ends with a concave sweep, rounded on the screen side.
struct EdgeShape: Shape {
    /// Leave the bezel side open, so a stroke traces only the curved outline.
    var outline = false

    func path(in rect: CGRect) -> Path {
        let w = rect.width, h = rect.height
        let corner = min(EdgeLayout.corner, w / 2, h / 4)
        let flare = max(0, min(EdgeLayout.flare, w - corner, h / 4))
        let k: CGFloat = 0.5523
        func p(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: rect.minX + x, y: rect.minY + y) }

        var path = Path()
        path.move(to: p(w, 0))
        // Leaves the bezel straight down, arrives heading inward: the long
        // reach on the bezel side keeps the curvature soft where it starts.
        path.addCurve(to: p(w - flare, flare), control1: p(w, flare * 0.78), control2: p(w - flare * 0.62, flare))
        path.addLine(to: p(corner, flare))
        path.addCurve(to: p(0, flare + corner), control1: p(corner - k * corner, flare), control2: p(0, flare + corner - k * corner))
        path.addLine(to: p(0, h - flare - corner))
        path.addCurve(to: p(corner, h - flare), control1: p(0, h - flare - corner + k * corner), control2: p(corner - k * corner, h - flare))
        path.addLine(to: p(w - flare, h - flare))
        path.addCurve(to: p(w, h), control1: p(w - flare * 0.62, h - flare), control2: p(w, h - flare * 0.78))
        if !outline { path.closeSubpath() }
        return path
    }
}

/// The tooltip card and its tail as one black silhouette, tail on the right.
struct CardShape: Shape {
    func path(in rect: CGRect) -> Path {
        let body = CGRect(x: rect.minX, y: rect.minY, width: rect.width - EdgeLayout.tailLength, height: rect.height)
        var path = Path(roundedRect: body, cornerRadius: EdgeLayout.cardCorner)
        let tail = CGRect(x: body.maxX - 1, y: rect.midY - EdgeLayout.tailHeight / 2,
                          width: EdgeLayout.tailLength + 1, height: EdgeLayout.tailHeight)
        let w = tail.width, h = tail.height
        path.move(to: CGPoint(x: tail.minX, y: tail.minY))
        path.addCurve(to: CGPoint(x: tail.maxX, y: tail.midY),
                      control1: CGPoint(x: tail.minX, y: tail.minY + 0.25 * h),
                      control2: CGPoint(x: tail.maxX - 0.42 * w, y: tail.midY - 0.12 * h))
        path.addCurve(to: CGPoint(x: tail.minX, y: tail.maxY),
                      control1: CGPoint(x: tail.maxX - 0.42 * w, y: tail.midY + 0.12 * h),
                      control2: CGPoint(x: tail.minX, y: tail.maxY - 0.25 * h))
        path.closeSubpath()
        return path
    }
}

// MARK: - View

struct EdgeView: View {
    @ObservedObject var model: AppModel
    @ObservedObject var spotify: Spotify
    @ObservedObject var edge: EdgePresentation
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var glow: Double = 0
    @State private var pop = false

    /// A finished segment: the outline flashes green and the body swells once.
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

    static func cells(for model: AppModel) -> [EdgeCell] {
        model.cycleLength > 0 ? [.timer, .cycle, .music] : [.timer, .music]
    }

    private var cells: [EdgeCell] { Self.cells(for: model) }
    private var window: CGSize { EdgeLayout.window }
    private var flip: CGFloat { edge.left ? -1 : 1 }

    private var bodySize: CGSize {
        switch edge.state {
        case .folded: EdgeLayout.pill
        case .rail: CGSize(width: EdgeLayout.depth, height: EdgeLayout.railHeight(cells.count))
        case .open: EdgeLayout.open
        }
    }

    private func motion(_ animation: Animation) -> Animation? { reduceMotion ? nil : animation }

    var body: some View {
        ZStack(alignment: .topLeading) {
            // Contents live inside the body and are clipped to it, so nothing
            // can draw past the black while it grows or shrinks.
            ZStack {
                Color.black
                if edge.state == .open {
                    PanelView(model: model, spotify: spotify)
                        .frame(width: EdgeLayout.open.width, height: EdgeLayout.open.height)
                        .scaleEffect(x: flip, y: 1)
                        .offset(x: (bodySize.width - EdgeLayout.open.width) / 2)
                        .transition(.asymmetric(
                            insertion: .opacity.combined(with: .offset(x: 24))
                                .animation(motion(Motion.contents.delay(0.06))),
                            removal: .opacity.animation(.easeOut(duration: 0.1))))
                }
            }
            .frame(width: bodySize.width, height: bodySize.height)
            .clipShape(EdgeShape())
            .overlay {
                EdgeShape(outline: true)
                    .stroke(Palette.green, style: StrokeStyle(lineWidth: 2, lineCap: .round))
                    .shadow(color: Palette.green, radius: 10)
                    .shadow(color: Palette.green.opacity(0.6), radius: 22)
                    .opacity(glow)
                    .allowsHitTesting(false)
            }
            .shadow(color: .black.opacity(edge.state == .folded ? 0 : 0.4), radius: 10, y: 3)
            .position(x: window.width - bodySize.width / 2, y: window.height / 2)
            .animation(motion(edge.state == .open ? Motion.open : edge.previous == .open ? Motion.close : Motion.unfold),
                       value: edge.state)
            .animation(motion(Motion.unfold), value: cells.count)

            rail
            card
        }
        .scaleEffect(pop ? 1.07 : 1, anchor: .trailing)
        .frame(width: window.width, height: window.height)
        // Drawn for the right edge; on the left the whole surface mirrors and
        // each piece of content mirrors back so text reads normally.
        .scaleEffect(x: flip, y: 1)
        .environment(\.colorScheme, .dark)
        .onChange(of: model.completions) { celebrate() }
    }

    // MARK: Rail

    private var rail: some View {
        let shown = edge.state == .rail
        return TimelineView(.periodic(from: .now, by: 1)) { context in
            ZStack(alignment: .topLeading) {
                ForEach(Array(cells.enumerated()), id: \.element) { index, cell in
                    railCell(cell, at: context.date).scaleEffect(x: flip, y: 1)
                        .opacity(shown ? 1 : 0)
                        .offset(x: shown ? 0 : 10.5)
                        .animation(shown ? motion(Motion.stagger(index)) : .easeOut(duration: 0.06), value: shown)
                        .position(x: window.width - EdgeLayout.depth / 2,
                                  y: EdgeLayout.ringY(index, of: cells.count) + (EdgeLayout.cell - EdgeLayout.ring) / 2)
                        .animation(motion(Motion.unfold), value: cells.count)
                }
            }
            .frame(width: window.width, height: window.height)
        }
        .allowsHitTesting(false)
    }

    private func railCell(_ cell: EdgeCell, at date: Date) -> some View {
        let reading = reading(cell, at: date)
        return VStack(spacing: EdgeLayout.labelGap) {
            ZStack {
                Dial(progress: reading.progress, tint: reading.tint)
                glyph(cell)
            }
            .frame(width: EdgeLayout.ring, height: EdgeLayout.ring)
            Group {
                if cell == .music, spotify.nowPlaying.isPlaying {
                    Visualizer(playing: true, color: reading.tint)
                } else {
                    Text(reading.label)
                        .font(.system(size: 14.2, weight: .semibold))
                        .monospacedDigit()
                        .foregroundStyle(reading.dim ? Palette.secondary : .white)
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                }
            }
            .frame(height: EdgeLayout.labelHeight)
        }
        .frame(width: EdgeLayout.depth)
    }

    @ViewBuilder private func glyph(_ cell: EdgeCell) -> some View {
        switch cell {
        case .timer:
            Image(systemName: model.mode.symbol).font(.system(size: 15, weight: .semibold))
        case .cycle:
            Image(systemName: "flame.fill").font(.system(size: 15, weight: .semibold))
        case .music:
            if let art = spotify.nowPlaying.artwork {
                Image(nsImage: art).resizable().aspectRatio(contentMode: .fill)
                    .frame(width: 24, height: 24).clipShape(Circle())
            } else {
                Image(systemName: "music.note").font(.system(size: 15, weight: .semibold))
            }
        }
    }

    private struct Reading {
        var label: String
        var progress: Double
        var tint: Color
        var dim = false
    }

    private var musicTint: Color { spotify.nowPlaying.artwork?.averageColor ?? .white }

    private func reading(_ cell: EdgeCell, at date: Date) -> Reading {
        switch cell {
        case .timer:
            return Reading(label: model.remaining, progress: model.progress, tint: model.mode.tint, dim: model.idle)
        case .cycle:
            let total = max(1, model.cycleLength)
            return Reading(label: "\(model.cycleCompleted)/\(total)",
                           progress: Double(model.cycleCompleted) / Double(total), tint: Color(hex: 0xF2E600))
        case .music:
            let track = spotify.nowPlaying
            guard spotify.isRunning else { return Reading(label: "Off", progress: 0, tint: .white, dim: true) }
            return Reading(label: track.isPlaying ? "" : "Paused",
                           progress: track.duration > 0 ? track.elapsed(at: date) / track.duration : 0,
                           tint: musicTint, dim: !track.isPlaying)
        }
    }

    // MARK: Card

    @ViewBuilder private var card: some View {
        if edge.state == .rail, let cell = edge.hovered, let index = cells.firstIndex(of: cell) {
            TimelineView(.periodic(from: .now, by: 1)) { context in
                cardContent(cell, at: context.date)
                    .scaleEffect(x: flip, y: 1)
                    .id(cell)
                    .transition(.opacity.animation(Motion.crossfade))
                    .padding(EdgeLayout.cardPadding)
                    .frame(width: EdgeLayout.cardWidth, alignment: edge.left ? .trailing : .leading)
                    .padding(.trailing, EdgeLayout.tailLength)
                    .background(CardShape().fill(.black).shadow(color: .black.opacity(0.5), radius: 12, x: -3, y: 4))
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(width: window.width - EdgeLayout.depth - EdgeLayout.tailGap, alignment: .trailing)
            .position(x: (window.width - EdgeLayout.depth - EdgeLayout.tailGap) / 2,
                      y: EdgeLayout.ringY(index, of: cells.count))
            .animation(motion(Motion.glide), value: index)
            .transition(.asymmetric(
                insertion: .opacity.combined(with: .offset(x: -9)).animation(.easeOut(duration: 0.18)),
                removal: .opacity.animation(.easeOut(duration: 0.06))))
            .allowsHitTesting(false)
        }
    }

    @ViewBuilder private func cardContent(_ cell: EdgeCell, at date: Date) -> some View {
        let reading = reading(cell, at: date)
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 6.4) {
                glyph(cell).font(.system(size: 13, weight: .semibold)).scaleEffect(0.8)
                    .frame(width: 18, height: 18)
                Text(cardTitle(cell))
                    .font(.system(size: 13.7, weight: .semibold))
                    .lineLimit(1)
            }
            .padding(.bottom, 7.9)
            ForEach(Array(cardRows(cell, at: date).enumerated()), id: \.offset) { index, row in
                CardRow(row: row, tint: reading.tint)
                    .padding(.top, index == 0 ? 0 : 7.5)
            }
        }
        .foregroundStyle(.white)
    }

    private func cardTitle(_ cell: EdgeCell) -> String {
        switch cell {
        case .timer: model.activity.title
        case .cycle: "Pomodoro"
        case .music: spotify.nowPlaying.title.isEmpty ? spotify.playerName : spotify.nowPlaying.title
        }
    }

    private func cardRows(_ cell: EdgeCell, at date: Date) -> [CardRow.Row] {
        switch cell {
        case .timer:
            let ends = model.session.clock.endsAt.map { "Ends " + $0.formatted(date: .omitted, time: .shortened) }
            let pct = Int((model.progress * 100).rounded())
            var rows = [CardRow.Row(label: model.cycleLength > 0 ? model.phaseCaption : model.mode.title,
                                    trailing: ends ?? (model.idle ? "Click to start" : "Paused"),
                                    progress: model.progress, value: "\(pct)% done")]
            if model.cycleLength > 0 {
                let next = model.session.next(after: model.session.clock.segment)
                let minutes = Int(model.session.plan.duration(for: next) / 60)
                rows.append(CardRow.Row(label: "Up next", trailing: "\(next.title) · \(minutes) min"))
            }
            return rows
        case .cycle:
            return [CardRow.Row(label: "Focus sessions", trailing: "Long break after \(model.cycleLength)",
                                progress: Double(model.cycleCompleted) / Double(max(1, model.cycleLength)),
                                value: "\(model.cycleCompleted) of \(model.cycleLength) done"),
                    CardRow.Row(label: "Completed this session", trailing: "\(model.session.completedFocus)")]
        case .music:
            let track = spotify.nowPlaying
            guard spotify.isRunning else {
                return [CardRow.Row(label: spotify.idleMessage, trailing: "Click to open Tide")]
            }
            let elapsed = track.elapsed(at: date)
            return [CardRow.Row(label: track.artist.isEmpty ? spotify.playerName : track.artist,
                                trailing: track.duration > 0 ? "\(Self.minutes(elapsed)) / \(Self.minutes(track.duration))" : Self.minutes(elapsed),
                                progress: track.duration > 0 ? elapsed / track.duration : 0,
                                value: track.isPlaying ? "Playing" : "Paused")]
        }
    }

    private static func minutes(_ seconds: TimeInterval) -> String {
        let total = Int(max(0, seconds))
        return String(format: "%d:%02d", total / 60, total % 60)
    }
}

private struct CardRow: View {
    struct Row {
        var label: String
        var trailing: String
        var progress: Double?
        var value: String?
    }

    let row: Row
    let tint: Color

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text(row.label).foregroundStyle(.white)
                Spacer(minLength: 6)
                Text(row.trailing).foregroundStyle(Palette.secondary).monospacedDigit()
            }
            .font(.system(size: 10.5, weight: .regular))
            .lineLimit(1)
            if let progress = row.progress {
                GeometryReader { proxy in
                    ZStack(alignment: .leading) {
                        Capsule().fill(Color.white.opacity(0.176))
                        Capsule().fill(tint).frame(width: max(4, proxy.size.width * progress.clamped))
                    }
                }
                .frame(height: 4)
                .padding(.top, 6.3)
            }
            if let value = row.value {
                Text(value)
                    .font(.system(size: 10.5, weight: .regular))
                    .padding(.top, 6.7)
            }
        }
    }
}


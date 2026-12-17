import SwiftUI

/// The open Tide surface: timer on top, music under it. Shown inside the edge
/// body or the menu bar window — the same view in both homes.
struct PanelView: View {
    @ObservedObject var model: AppModel
    @ObservedObject var spotify: Spotify

    static let width: CGFloat = 336

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            header
            TimerSection(model: model)
            MusicSection(model: model, spotify: spotify)
        }
        .frame(width: Self.width)
        .foregroundStyle(.white)
        .environment(\.colorScheme, .dark)
    }

    private var header: some View {
        HStack(spacing: 10) {
            ModeTabs(model: model)
            Spacer()
            MoreMenu(model: model)
        }
    }
}

/// Settings, moving between homes, quitting.
struct MoreMenu: View {
    @ObservedObject var model: AppModel

    var body: some View {
        Menu {
            Button("Settings…") { model.openSettings() }
            ForEach(model.home.others, id: \.self) { home in
                Button(home.moveTitle) { model.home = home }
            }
            Divider()
            Button("Quit Tide") { NSApp.terminate(nil) }
        } label: {
            Image(systemName: "ellipsis")
                .font(.system(size: 13, weight: .bold))
                .foregroundStyle(Palette.secondary)
                .frame(width: 30, height: 26)
                .contentShape(Rectangle())
        }
        .menuStyle(.button)
        .buttonStyle(.plain)
        .menuIndicator(.hidden)
        .fixedSize()
    }
}

struct ModeTabs: View {
    @ObservedObject var model: AppModel
    @Namespace private var capsule

    var body: some View {
        HStack(spacing: 0) {
            ForEach(Mode.allCases, id: \.self) { mode in
                let selected = (model.pendingMode ?? model.mode) == mode
                Button {
                    withAnimation(.smooth) { model.select(mode) }
                } label: {
                    Image(systemName: mode.symbol)
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(selected ? .white : Palette.secondary)
                        .frame(width: 40, height: 28)
                        .background {
                            if selected {
                                Capsule().fill(.white.opacity(0.14))
                                    .matchedGeometryEffect(id: "capsule", in: capsule)
                            }
                        }
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .help(mode.title)
            }
        }
        .clipShape(Capsule())
    }
}

/// A quick "+N" chip that adds minutes to the running segment.
private struct AddTime: View {
    let minutes: Int
    let action: () -> Void
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            Text("+\(minutes)m")
                .font(.system(size: 11, weight: .semibold))
                .monospacedDigit()
                .foregroundStyle(hovering ? .white : Palette.secondary)
                .padding(.horizontal, 8)
                .frame(height: 20)
                .background(Capsule().fill(.white.opacity(hovering ? 0.16 : 0.08)))
                .contentShape(Capsule())
        }
        .buttonStyle(PressScale())
        .onHover { value in withAnimation(.smooth(duration: 0.2)) { hovering = value } }
        .help("Add \(minutes) minutes")
    }
}

struct TimerSection: View {
    @ObservedObject var model: AppModel

    var body: some View {
        HStack(spacing: 20) {
            ZStack {
                TimerDial(session: model.session, tint: model.mode.tint)
                if model.idle {
                    // Idle: the time is the length picker.
                    Menu { lengthMenu } label: { readout(chevron: true) }
                        .menuStyle(.button)
                        .buttonStyle(.plain)
                        .menuIndicator(.hidden)
                        .fixedSize()
                        .help("Change length")
                } else {
                    readout(chevron: false)
                }
            }
            .frame(width: 134, height: 134)

            VStack(alignment: .leading, spacing: 0) {
                Menu {
                    ForEach(model.mode.activities) { activity in
                        Button(activity.title) { model.select(activity) }
                    }
                } label: {
                    HStack(spacing: 5) {
                        Text(model.activity.title)
                            .font(.system(size: 16, weight: .semibold))
                        Image(systemName: "chevron.down")
                            .font(.system(size: 9, weight: .bold))
                            .foregroundStyle(Palette.secondary)
                    }
                    .contentShape(Rectangle())
                }
                .menuStyle(.button)
                .buttonStyle(.plain)
                .menuIndicator(.hidden)
                .fixedSize()

                Text(caption)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(Palette.secondary)
                    .padding(.top, 3)

                if model.cycleLength > 0 {
                    HStack(spacing: 4) {
                        ForEach(0..<model.cycleLength, id: \.self) { index in
                            Capsule()
                                .fill(index < model.cycleCompleted ? model.mode.tint : Palette.track)
                                .frame(width: 16, height: 4)
                        }
                    }
                    .padding(.top, 10)
                    .animation(Motion.reading, value: model.cycleCompleted)
                }

                Spacer(minLength: 8)

                if !model.idle {
                    HStack(spacing: 6) {
                        ForEach([2, 5, 10], id: \.self) { minutes in
                            AddTime(minutes: minutes) { model.extend(minutes: minutes) }
                        }
                    }
                    .padding(.bottom, 8)
                    .transition(.opacity)
                }

                HStack(spacing: 8) {
                    HoverButton(symbol: "arrow.counterclockwise", size: 34, action: model.reset)
                        .help("Reset")
                    Button(action: model.toggleTimer) {
                        Image(systemName: model.running ? "pause.fill" : "play.fill")
                            .font(.system(size: 17, weight: .bold))
                            .contentTransition(.symbolEffect(.replace))
                            .foregroundStyle(.black)
                            .frame(width: 46, height: 46)
                            .background(Circle().fill(.white))
                    }
                    .buttonStyle(PressScale())
                    .help(model.actionTitle)
                    HoverButton(symbol: "forward.end.fill", size: 34, action: model.skip)
                        .help("Skip")
                }
            }
            .frame(height: 134)
        }
    }

    private func readout(chevron: Bool) -> some View {
        VStack(spacing: 2) {
            Text(model.remaining)
                .font(.system(size: 25, weight: .semibold))
                .tracking(-0.3)
                .monospacedDigit()
                .contentTransition(.numericText(countsDown: true))
            HStack(spacing: 3) {
                Text(model.segmentTitle)
                if chevron { Image(systemName: "chevron.down").font(.system(size: 7, weight: .bold)) }
            }
            .font(.system(size: 11, weight: .medium))
            .foregroundStyle(Palette.secondary)
        }
        .contentShape(Rectangle())
    }

    /// Lengths for the segment about to start, plus the breaks in Focus.
    @ViewBuilder private var lengthMenu: some View {
        let segment = model.session.clock.segment
        let current: AppModel.Duration = switch (model.mode, segment) {
        case (.focus, .shortBreak): .shortBreak
        case (.focus, .longBreak): .longBreak
        case (.focus, _): .focus
        case (.relax, _): .relax
        case (.sleep, _): .sleep
        case (.meditate, _): .meditate
        }
        lengthPicker(current, presets: current == .shortBreak ? [3, 5, 10, 15]
                     : current == .longBreak ? [10, 15, 20, 30] : [10, 15, 20, 25, 30, 45, 50, 60, 90])
        if model.mode == .focus {
            Divider()
            ForEach([AppModel.Duration.focus, .shortBreak, .longBreak].filter { $0 != current }) { other in
                Menu("\(other.title) · \(model.minutes(for: other)) min") {
                    lengthPicker(other, presets: other == .focus ? [15, 20, 25, 30, 45, 50, 60, 90]
                                 : other == .shortBreak ? [3, 5, 10, 15] : [10, 15, 20, 30])
                }
            }
        }
        Divider()
        Button("Custom…") { model.openSettings() }
    }

    @ViewBuilder private func lengthPicker(_ duration: AppModel.Duration, presets: [Int]) -> some View {
        let current = model.minutes(for: duration)
        ForEach(Array(Set(presets + [current])).sorted(), id: \.self) { minutes in
            Button {
                model.setMinutes(minutes, for: duration)
            } label: {
                if minutes == current { Label("\(minutes) min", systemImage: "checkmark") } else { Text("\(minutes) min") }
            }
        }
    }

    private var caption: String {
        if let next = model.pendingMode, !model.idle { return "\(next.title) next" }
        return switch model.session.clock {
        case let .running(_, endsAt, _): "Ends " + endsAt.formatted(date: .omitted, time: .shortened)
        case .paused: "Paused"
        case .idle:
            model.cycleLength > 0 ? "Round \(model.cycleCompleted + 1) of \(model.cycleLength)"
                : "\(Int(model.session.plan.duration(for: .block) / 60)) minute session"
        }
    }
}

struct MusicSection: View {
    @ObservedObject var model: AppModel
    @ObservedObject var spotify: Spotify
    @State private var tint: Color = .white

    var body: some View {
        let track = spotify.nowPlaying
        VStack(spacing: 10) {
            HStack(alignment: .top, spacing: 14) {
                Artwork(image: track.artwork, playing: track.isPlaying, size: 76)
                VStack(alignment: .leading, spacing: 4) {
                    if spotify.isRunning {
                        HStack(alignment: .top) {
                            VStack(alignment: .leading, spacing: 1) {
                                Text(track.title.isEmpty ? "Nothing playing" : track.title)
                                    .font(.system(size: 13, weight: .semibold))
                                    .lineLimit(1)
                                Text(track.artist.isEmpty ? spotify.playerName : track.artist)
                                    .font(.system(size: 13, weight: .medium))
                                    .foregroundStyle(tint)
                                    .lineLimit(1)
                            }
                            Spacer(minLength: 6)
                            Visualizer(playing: track.isPlaying, color: tint)
                                .padding(.top, 3)
                        }
                        TimelineView(.periodic(from: .now, by: 1)) { context in
                            let elapsed = track.elapsed(at: context.date)
                            VStack(spacing: 2) {
                                Scrubber(value: track.duration > 0 ? elapsed / track.duration : 0) {
                                    spotify.seek(to: $0 * track.duration)
                                }
                                HStack {
                                    Text(minutes(elapsed))
                                    Spacer()
                                    if track.duration > 0 { Text(minutes(track.duration)) }
                                }
                                .font(.system(size: 10, weight: .medium))
                                .monospacedDigit()
                                .foregroundStyle(Palette.secondary)
                            }
                        }
                        .padding(.top, 2)
                    } else {
                        Text(spotify.idleMessage)
                            .font(.system(size: 13, weight: .semibold))
                        Text(spotify.followsSystem ? "Play something in any app and it shows up here."
                                                   : "Each activity plays its own playlist.")
                            .font(.system(size: 12, weight: .medium))
                            .foregroundStyle(Palette.secondary)
                        HStack(spacing: 6) {
                            if !spotify.followsSystem {
                                Button("Open \(spotify.playerName)", action: spotify.open)
                                    .buttonStyle(CapsuleButton())
                            }
                            AllMediaChip(active: spotify.showsAllMedia, action: spotify.toggleAllMedia)
                                .help(allMediaHelp)
                        }
                        .padding(.top, 4)
                    }
                }
                .padding(.top, 4)
            }
            if spotify.isRunning {
                controls(track)
            }
            if let error = spotify.error {
                Text(error)
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(Palette.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .onChange(of: track.artworkURL, initial: true) {
            tint = track.artwork?.averageColor ?? .white
        }
        .onChange(of: track.artwork) {
            tint = track.artwork?.averageColor ?? .white
        }
    }

    private var allMediaHelp: String {
        spotify.showsAllMedia
            ? "Showing all multimedia — click for music apps only"
            : "Showing music apps only — click for all multimedia"
    }

    private func controls(_ track: NowPlaying) -> some View {
        HStack(spacing: 0) {
            HStack(spacing: 2) {
                HoverButton(symbol: "waveform", toggle: spotify.showsAllMedia, action: spotify.toggleAllMedia)
                    .help(allMediaHelp)
                    .accessibilityLabel("Show all multimedia")
                    .accessibilityValue(spotify.showsAllMedia ? "On" : "Off")
                if spotify.supportsPlaylists {
                    HoverButton(symbol: "music.note.list", action: model.playMix)
                        .help("Play the \(model.activity.title) playlist")
                }
            }
            .padding(.leading, -7)
            Spacer()
            if spotify.supportsShuffle {
                HoverButton(symbol: "shuffle", toggle: track.shuffling, action: spotify.toggleShuffle)
            }
            HoverButton(symbol: "backward.fill", size: 34, action: spotify.previous)
            HoverButton(symbol: track.isPlaying ? "pause.fill" : "play.fill", size: 40,
                        font: .system(size: 22, weight: .semibold), action: spotify.playPause)
            HoverButton(symbol: "forward.fill", size: 34, action: spotify.next)
            if spotify.supportsRepeat {
                HoverButton(symbol: "repeat", toggle: track.repeating, action: spotify.toggleRepeat)
            }
            Spacer()
            if spotify.supportsVolume {
                VolumeButton(spotify: spotify)
                    .padding(.trailing, -7)
            } else {
                Color.clear
                    .frame(width: 23, height: 1)
            }
        }
    }

    private func minutes(_ seconds: TimeInterval) -> String {
        let total = Int(max(0, seconds))
        return String(format: "%d:%02d", total / 60, total % 60)
    }
}

private struct AllMediaChip: View {
    let active: Bool
    let action: () -> Void
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 4) {
                Image(systemName: "waveform")
                    .font(.system(size: 11, weight: .semibold))
                Text("All media")
                    .font(.system(size: 12, weight: .semibold))
                    .lineLimit(1)
            }
            .foregroundStyle(active ? Palette.green : hovering ? .white : Palette.secondary)
            .padding(.horizontal, 9)
            .frame(height: 26)
            .fixedSize(horizontal: true, vertical: false)
            .background(Capsule().fill(active ? Palette.green.opacity(hovering ? 0.22 : 0.16)
                                              : .white.opacity(hovering ? 0.16 : 0.08)))
            .overlay(Capsule().strokeBorder(active ? Palette.green.opacity(0.4) : .clear, lineWidth: 1))
            .contentShape(Capsule())
        }
        .buttonStyle(PressScale())
        .onHover { value in withAnimation(.smooth(duration: 0.2)) { hovering = value } }
        .accessibilityLabel("Show all multimedia")
        .accessibilityValue(active ? "On" : "Off")
    }
}

private struct VolumeButton: View {
    @ObservedObject var spotify: Spotify
    @State private var open = false

    var body: some View {
        HStack(spacing: 4) {
            if open {
                Scrubber(value: Double(spotify.nowPlaying.volume) / 100) { spotify.setVolume(Int($0 * 100)) }
                    .frame(width: 56)
                    .transition(.scale(scale: 0.6, anchor: .trailing).combined(with: .opacity))
            }
            HoverButton(symbol: symbol) { withAnimation(.easeInOut(duration: 0.15)) { open.toggle() } }
        }
    }

    private var symbol: String {
        switch spotify.nowPlaying.volume {
        case 0: "speaker.slash.fill"
        case ..<34: "speaker.1.fill"
        case ..<67: "speaker.2.fill"
        default: "speaker.3.fill"
        }
    }
}

struct CapsuleButton: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 12, weight: .semibold))
            .lineLimit(1)
            .minimumScaleFactor(0.85)
            .padding(.horizontal, 10)
            .frame(height: 26)
            .background(Capsule().fill(.white.opacity(configuration.isPressed ? 0.22 : 0.14)))
    }
}

/// codenotch's ring: a wide translucent track with a thin round-capped arc
/// centred in it, sweeping clockwise from 12 o'clock.
struct Dial: View {
    let progress: Double
    let tint: Color
    var track: CGFloat = 5.83
    var arc: CGFloat = 3.01

    var body: some View {
        ZStack {
            Circle().strokeBorder(Palette.track, lineWidth: track)
            Circle()
                .inset(by: track / 2)
                .trim(from: 0, to: progress.clamped)
                .stroke(tint, style: StrokeStyle(lineWidth: arc, lineCap: .round))
                .rotationEffect(.degrees(-90))
        }
    }
}

/// The big timer: a watch bezel of 60 ticks that light up as time passes,
/// around a gradient arc with a glowing head.
struct TimerDial: View {
    let session: Session
    let tint: Color

    var body: some View {
        // Drawn from the end time every frame while running, so the sweep is continuous.
        TimelineView(.animation(minimumInterval: 1.0 / 12, paused: session.clock.endsAt == nil)) { context in
            face(progress: session.progress(now: context.date), live: session.clock.endsAt != nil)
        }
    }

    private func face(progress: Double, live: Bool) -> some View {
        GeometryReader { proxy in
            let size = min(proxy.size.width, proxy.size.height)
            let inset: CGFloat = 14
            let arc: CGFloat = 6
            let value = progress.clamped
            ZStack {
                Canvas { context, canvas in
                    let center = CGPoint(x: canvas.width / 2, y: canvas.height / 2)
                    let outer = size / 2
                    for tick in 0..<60 {
                        let major = tick % 5 == 0
                        let angle = Double(tick) / 60 * 2 * .pi - .pi / 2
                        let length: CGFloat = major ? 6 : 3.5
                        let direction = CGPoint(x: cos(angle), y: sin(angle))
                        var line = Path()
                        line.move(to: CGPoint(x: center.x + direction.x * outer, y: center.y + direction.y * outer))
                        line.addLine(to: CGPoint(x: center.x + direction.x * (outer - length),
                                                 y: center.y + direction.y * (outer - length)))
                        let lit = Double(tick) / 60 < value && value > 0
                        context.stroke(line, with: .color(lit ? tint : .white.opacity(major ? 0.28 : 0.14)),
                                       style: StrokeStyle(lineWidth: major ? 1.6 : 1.1, lineCap: .round))
                    }
                }
                Circle()
                    .inset(by: inset)
                    .stroke(.white.opacity(0.08), lineWidth: arc)
                Circle()
                    .inset(by: inset)
                    .trim(from: 0, to: value)
                    .stroke(AngularGradient(colors: [tint.opacity(0.15), tint], center: .center,
                                            startAngle: .degrees(0), endAngle: .degrees(360 * max(value, 0.001))),
                            style: StrokeStyle(lineWidth: arc, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                    .shadow(color: tint.opacity(live ? 0.55 : 0.25), radius: 6)
                Circle()
                    .fill(.white)
                    .frame(width: arc + 4, height: arc + 4)
                    .shadow(color: tint, radius: live ? 6 : 2)
                    .offset(y: -(size / 2 - inset))
                    .rotationEffect(.degrees(360 * value))
                    .opacity(value > 0 ? 1 : 0)
            }
            .frame(width: size, height: size)
        }
        .aspectRatio(1, contentMode: .fit)
    }
}

import AppKit
import SwiftUI

/// First launch: what Tide is, where it lives, which music it follows, and
/// how to use it. Four short pages; every choice can change later in Settings.
struct OnboardingView: View {
    @ObservedObject var model: AppModel
    @ObservedObject var spotify: Spotify
    let finish: () -> Void
    @State var page = 0

    private let pages = 4

    var body: some View {
        VStack(spacing: 0) {
            Group {
                switch page {
                case 0: welcome
                case 1: home
                case 2: music
                default: tips
                }
            }
            .id(page)
            .transition(.asymmetric(insertion: .opacity.combined(with: .offset(x: 24)),
                                    removal: .opacity.combined(with: .offset(x: -24))))
            .frame(maxWidth: .infinity, maxHeight: .infinity)

            HStack {
                HStack(spacing: 6) {
                    ForEach(0..<pages, id: \.self) { index in
                        Capsule()
                            .fill(index == page ? Color.white : Palette.track)
                            .frame(width: index == page ? 16 : 6, height: 6)
                    }
                }
                Spacer()
                if page > 0 {
                    Button("Back") { go(page - 1) }
                        .buttonStyle(.plain)
                        .foregroundStyle(Palette.secondary)
                        .padding(.trailing, 14)
                }
                Button(page == pages - 1 ? "Start focusing" : "Continue") {
                    page == pages - 1 ? finish() : go(page + 1)
                }
                .buttonStyle(PrimaryButton())
                .keyboardShortcut(.defaultAction)
            }
            .font(.system(size: 13, weight: .semibold))
            .animation(.smooth(duration: 0.3), value: page)
        }
        .padding(32)
        .frame(width: 520, height: 420)
        .background(.black)
        .foregroundStyle(.white)
        .environment(\.colorScheme, .dark)
    }

    private func go(_ index: Int) {
        withAnimation(.smooth(duration: 0.35)) { page = index }
    }

    private func title(_ text: String, _ detail: String) -> some View {
        VStack(spacing: 8) {
            Text(text).font(.system(size: 24, weight: .semibold))
            Text(detail)
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(Palette.secondary)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    // MARK: Pages

    private var welcome: some View {
        VStack(spacing: 22) {
            Image(nsImage: NSApp.applicationIconImage)
                .resizable()
                .frame(width: 104, height: 104)
            title("Welcome to Tide",
                  "A focus timer that stays out of your way, with your music one hover away.")
        }
    }

    private var home: some View {
        VStack(spacing: 26) {
            title("Where should Tide live?", "Hover it to open. You can move it any time from the ••• menu.")
            HStack(spacing: 12) {
                ForEach(Home.allCases, id: \.self) { home in
                    choice(home.title, symbol: home.symbol, selected: model.home == home) { model.home = home }
                }
            }
        }
    }

    private var music: some View {
        VStack(spacing: 26) {
            title("Bring your music",
                  "Tide shows and controls what's playing. When macOS asks, allow Tide to control your music app.")
            HStack(spacing: 12) {
                ForEach(MusicPreference.allCases, id: \.self) { preference in
                    choice(preference.rawValue, symbol: preference.symbol, selected: spotify.preference == preference) {
                        spotify.preference = preference
                    }
                }
            }
            Text("Tide never starts or stops your music unless you turn on “Music follows timer” in Settings.")
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(Palette.secondary)
                .multilineTextAlignment(.center)
        }
    }

    private var tips: some View {
        VStack(spacing: 26) {
            title("You're set", "A few things worth knowing:")
            VStack(alignment: .leading, spacing: 14) {
                tip("cursorarrow.rays", "Hover Tide to open it; move away and it tucks itself back.")
                tip("timer", "Click the time on the dial to change a session's length.")
                tip("plus.circle", "Running late? Add 2, 5 or 10 minutes without stopping.")
                tip("square.grid.2x2", "Focus, Relax, Sleep and Meditate each have their own timer and mixes.")
            }
            .frame(maxWidth: 380, alignment: .leading)
        }
    }

    // MARK: Pieces

    private func choice(_ label: String, symbol: String, selected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 10) {
                Image(systemName: symbol).font(.system(size: 22, weight: .medium))
                Text(label).font(.system(size: 12, weight: .semibold)).lineLimit(1).minimumScaleFactor(0.8)
            }
            .foregroundStyle(selected ? .white : Palette.secondary)
            .frame(maxWidth: .infinity)
            .frame(height: 92)
            .background(RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(.white.opacity(selected ? 0.12 : 0.05)))
            .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(selected ? Color(hex: 0xFF5A1F) : .clear, lineWidth: 1.5))
            .contentShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        }
        .buttonStyle(PressScale())
        .animation(.smooth(duration: 0.2), value: selected)
    }

    private func tip(_ symbol: String, _ text: String) -> some View {
        HStack(spacing: 12) {
            Image(systemName: symbol)
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(Color(hex: 0xFF5A1F))
                .frame(width: 22)
            Text(text).font(.system(size: 13, weight: .medium))
        }
    }
}

extension Home {
    var symbol: String {
        switch self {
        case .notch: "macbook"
        case .edge: "sidebar.right"
        case .menuBar: "menubar.rectangle"
        }
    }
}

extension MusicPreference {
    var symbol: String {
        switch self {
        case .automatic: "wand.and.stars"
        case .spotify: "dot.radiowaves.left.and.right"
        case .appleMusic: "music.note"
        case .youtubeMusic: "play.rectangle.fill"
        case .system: "waveform"
        }
    }
}

/// The white pill from the play button, for the one action on each page.
private struct PrimaryButton: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 13, weight: .semibold))
            .foregroundStyle(.black)
            .padding(.horizontal, 18)
            .frame(height: 34)
            .background(Capsule().fill(.white))
            .scaleEffect(configuration.isPressed ? 0.96 : 1)
            .animation(.spring(response: 0.3, dampingFraction: 0.6), value: configuration.isPressed)
    }
}

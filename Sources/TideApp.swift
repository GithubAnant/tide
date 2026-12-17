import AppKit
import Sparkle
import SwiftUI

@main
struct TideApp: App {
    @NSApplicationDelegateAdaptor(TideDelegate.self) private var delegate
    @ObservedObject private var model = TideDelegate.sharedModel

    var body: some Scene {
        MenuBarExtra(isInserted: Binding(get: { model.home == .menuBar },
                                         set: { if !$0, model.home == .menuBar { model.home = .edge } })) {
            PanelView(model: model, spotify: model.spotify)
                .padding(20)
                .background(.black)
        } label: {
            HStack(spacing: 4) {
                Image(nsImage: MenuMark.image)
                if !model.idle {
                    Text(model.remaining).monospacedDigit()
                }
            }
            .accessibilityLabel(model.idle ? "Tide" : "Tide, \(model.remaining) remaining")
        }
        .menuBarExtraStyle(.window)

        // In the notch or on the edge, a small icon still gives quick access to settings.
        MenuBarExtra(isInserted: .constant(model.home != .menuBar)) {
            Button("Settings…") { model.openSettings() }
            ForEach(model.home.others, id: \.self) { home in
                Button(home.moveTitle) { model.home = home }
            }
            Divider()
            Button("Check for Updates…") { model.checkForUpdates() }
            Button("Show Welcome Tour") { model.showWelcome() }
            Divider()
            Button("Quit Tide") { NSApp.terminate(nil) }
        } label: {
            Image(nsImage: MenuMark.image)
        }
        .menuBarExtraStyle(.menu)
    }
}

/// The mark as a template image, so the menu bar tints it.
@MainActor
enum MenuMark {
    static let image: NSImage = {
        let renderer = ImageRenderer(content: TideMark(ink: .black, accent: false)
            .frame(width: 16, height: 16))
        renderer.scale = 2
        let image = renderer.nsImage ?? NSImage(systemSymbolName: "timer", accessibilityDescription: nil)!
        image.size = NSSize(width: 16, height: 16)
        image.isTemplate = true
        return image
    }()
}

@MainActor
final class TideDelegate: NSObject, NSApplicationDelegate, SPUUpdaterDelegate {
    private static let arguments = ProcessInfo.processInfo.arguments
    /// `--shot-open` / `--shot-rail`: freeze the edge in one state with sample data, for screenshots.
    private static let frozen: EdgeState? = arguments.contains("--shot-open") ? .open
        : arguments.contains("--shot-rail") ? .rail : nil

    /// `--shot-notch open|music|live`: freeze the notch home open on a page, or closed with a session running.
    private static let notchShot = arguments.firstIndex(of: "--shot-notch").map { arguments[safe: $0 + 1] ?? "" }
    private static let frozenNotch: Bool? = notchShot.map { $0 != "live" }

    static let sharedModel = AppModel(preview: frozen != nil || frozenNotch != nil)

    var model: AppModel { Self.sharedModel }
    private var updaterController: SPUStandardUpdaterController?
    private var settingsWindow: NSWindow?
    private var onboardingWindow: NSWindow?
    private var edge: EdgeController?
    private var notch: NotchController?
    private var notches: NotchHost?

    func applicationDidFinishLaunching(_ notification: Notification) {
        model.openSettings = { [weak self] in self?.showSettings() }
        model.showWelcome = { [weak self] in self?.showOnboarding() }
        if Self.frozen == nil, Self.frozenNotch == nil {
            updaterController = SPUStandardUpdaterController(
                startingUpdater: true, updaterDelegate: self, userDriverDelegate: nil
            )
            model.checkForUpdates = { [weak self] in self?.updaterController?.checkForUpdates(nil) }
        }
        if let index = Self.arguments.firstIndex(of: "--mode"), index + 1 < Self.arguments.count,
           let mode = Mode(rawValue: Self.arguments[index + 1]) {
            model.select(mode)
            model.reset() // screenshots start mid-session; land on the picked mode
        }
        if Self.arguments.contains("--onboarding")
            || (Self.frozen == nil && Self.frozenNotch == nil && !UserDefaults.standard.bool(forKey: "onboarded")) {
            showOnboarding()
        }
        if let frozenNotch = Self.frozenNotch {
            notch = NotchController(model: model, frozen: frozenNotch, page: Self.notchShot == "music" ? .music : .timer)
        } else {
            edge = EdgeController(model: model, frozen: Self.frozen)
            notches = NotchHost(model: model)
        }
    }

    /// Quitting mid sleep-fade waits (up to 2 s) for the music app's volume
    /// to be put back, or it would stay faded.
    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        guard let restore = model.spotify.stop() else { return .terminateNow }
        Task {
            await withTaskGroup(of: Void.self) { group in
                group.addTask { await restore.value }
                group.addTask { try? await Task.sleep(for: .seconds(2)) }
                await group.next()
            }
            sender.reply(toApplicationShouldTerminate: true)
        }
        return .terminateLater
    }

    /// Never interrupt a session with an update prompt: background checks
    /// wait until the clock is idle. "Check for Updates…" always runs.
    nonisolated func updater(_ updater: SPUUpdater, mayPerform updateCheck: SPUUpdateCheck) throws {
        guard updateCheck == .updatesInBackground else { return }
        let busy = MainActor.assumeIsolated { !Self.sharedModel.idle }
        if busy { throw NSError(domain: "Tide", code: 1, userInfo: [NSLocalizedDescriptionKey: "A session is running."]) }
    }

    /// Tide has no Dock icon, so opening it again from Finder or Spotlight
    /// would otherwise do nothing visible: show Settings instead.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        if !flag { showSettings() }
        return false
    }

    func showOnboarding() {
        let window = NSWindow(contentRect: .zero, styleMask: [.titled, .closable, .fullSizeContentView],
                              backing: .buffered, defer: false)
        window.titlebarAppearsTransparent = true
        window.titleVisibility = .hidden
        window.isMovableByWindowBackground = true
        window.backgroundColor = .black
        window.isReleasedWhenClosed = false
        // `--onboarding N` opens on page N, for screenshots.
        let page = Self.arguments.firstIndex(of: "--onboarding").flatMap { Int(Self.arguments[safe: $0 + 1] ?? "") } ?? 0
        window.contentViewController = NSHostingController(rootView: OnboardingView(
            model: model, spotify: model.spotify,
            finish: { [weak self] in self?.onboardingWindow?.close() }, page: page))
        window.center()
        // Closing it any way counts as done; it never comes back on its own.
        UserDefaults.standard.set(true, forKey: "onboarded")
        onboardingWindow = window
        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
    }

    func showSettings() {
        if settingsWindow == nil {
            let window = NSWindow(contentRect: .zero, styleMask: [.titled, .closable],
                                  backing: .buffered, defer: false)
            window.title = "Tide Settings"
            window.isReleasedWhenClosed = false
            window.contentViewController = NSHostingController(rootView: SettingsView(model: model))
            window.center()
            settingsWindow = window
        }
        NSApp.activate(ignoringOtherApps: true)
        settingsWindow?.makeKeyAndOrderFront(nil)
    }
}

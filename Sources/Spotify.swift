import AppKit
import Combine

struct NowPlaying {
    var title = ""
    var artist = ""
    var artworkURL: URL?
    var artwork: NSImage?
    var isPlaying = false
    var shuffling = false
    var repeating = false
    var volume = 50
    var position: TimeInterval = 0
    var duration: TimeInterval = 0
    var sampledAt = Date()

    func elapsed(at now: Date) -> TimeInterval {
        let delta = isPlaying ? max(0, now.timeIntervalSince(sampledAt)) : 0
        return min(duration, max(0, position + delta))
    }
}

@MainActor
final class Spotify: ObservableObject {
    @Published private(set) var nowPlaying = NowPlaying()
    @Published private(set) var isRunning = false
    @Published private(set) var error: String?

    private static let bundleID = "com.spotify.client"
    private let bridge = SpotifyBridge()
    private var observers = Set<AnyCancellable>()
    private var refreshTask: Task<Void, Never>?
    private var refreshAgain = false
    private var artworkTask: Task<Void, Never>?
    private var trackEndTask: Task<Void, Never>?
    private var fadeTask: Task<Void, Never>?
    private var fadeVolume: (original: Int, latest: Int)?

    init() {
        let workspace = NSWorkspace.shared.notificationCenter
        for name in [NSWorkspace.didLaunchApplicationNotification, NSWorkspace.didTerminateApplicationNotification] {
            workspace.publisher(for: name)
                .filter {
                    let app = $0.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication
                    return app?.bundleIdentifier == Self.bundleID
                }
                .receive(on: DispatchQueue.main)
                .sink { [weak self] _ in self?.refresh() }
                .store(in: &observers)
        }

        DistributedNotificationCenter.default()
            .publisher(for: Notification.Name("com.spotify.client.PlaybackStateChanged"))
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in self?.refresh() }
            .store(in: &observers)
        refresh()
    }

    nonisolated static func playlistURI(_ input: String) -> String? {
        let value = input.trimmingCharacters(in: .whitespacesAndNewlines)
        let prefix = "spotify:playlist:"
        let id: String
        if value.hasPrefix(prefix) {
            id = String(value.dropFirst(prefix.count))
        } else {
            guard let url = URLComponents(string: value), url.scheme == "https",
                  url.host?.lowercased() == "open.spotify.com" else { return nil }
            let path = url.path.split(separator: "/")
            guard path.count == 2, path[0] == "playlist" else { return nil }
            id = String(path[1])
        }
        guard id.utf8.count == 22, id.utf8.allSatisfy({
            (48...57).contains($0) || (65...90).contains($0) || (97...122).contains($0)
        }) else { return nil }
        return prefix + id
    }

    func open() {
        guard !isRunning else { return }
        guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: Self.bundleID) else {
            error = "Spotify desktop app is missing."
            return
        }
        NSWorkspace.shared.openApplication(at: url, configuration: .init()) { [weak self] _, failure in
            Task { @MainActor in
                if let failure { self?.error = failure.localizedDescription }
                else { self?.refresh() }
            }
        }
    }

    func play(_ playlistURI: String, activityID: String? = nil) {
        guard let uri = Self.playlistURI(playlistURI) else { return }
        command(.playlist(uri, activityID: activityID ?? uri))
    }

    func playPause() { command(.script("playpause")) }
    func next() { command(.script("next track")) }
    func previous() { command(.script("previous track")) }
    func pause() { command(.script("pause")) }
    func seek(to seconds: TimeInterval) {
        nowPlaying.position = max(0, min(nowPlaying.duration, seconds))
        nowPlaying.sampledAt = Date()
        command(.script("set player position to \(Int(nowPlaying.position))"))
    }
    func setVolume(_ value: Int) {
        nowPlaying.volume = max(0, min(100, value))
        command(.script("set sound volume to \(nowPlaying.volume)"))
    }
    func toggleShuffle() {
        nowPlaying.shuffling.toggle()
        command(.script("set shuffling to not shuffling"))
    }
    func toggleRepeat() {
        nowPlaying.repeating.toggle()
        command(.script("set repeating to not repeating"))
    }

    private func command(_ command: SpotifyBridge.Command) {
        cancelFade()
        bridge.enqueue(command) { [weak self] result in
            self?.report(result)
            // Spotify applies changes a beat later; reading back at once undoes the optimistic flip.
            Task { [weak self] in
                try? await Task.sleep(for: .milliseconds(700))
                self?.refresh()
            }
        }
    }

    func refresh() {
        isRunning = SpotifyBridge.isRunning
        guard isRunning else {
            nowPlaying = NowPlaying()
            artworkTask?.cancel()
            error = nil
            return
        }
        guard refreshTask == nil else {
            refreshAgain = true
            return
        }
        refreshTask = Task { [weak self, bridge] in
            let result = await bridge.run(.script("""
                set playback to player state as text
                try
                    set song to current track
                    set trackName to name of song
                    set trackArtist to artist of song
                    set artURL to artwork url of song
                    set trackPosition to player position
                    set trackDuration to duration of song
                    set shuffleState to shuffling
                    set repeatState to repeating
                    set volumeLevel to sound volume
                    set AppleScript's text item delimiters to (ASCII character 30)
                    return {playback, trackName, trackArtist, artURL, trackPosition, trackDuration, shuffleState, repeatState, volumeLevel} as text
                on error
                    return playback
                end try
                """))
            guard let self else { return }
            self.refreshTask = nil
            if self.isRunning, self.report(result), case let .success(output) = result {
                self.updatePlaying(output)
            }
            if self.refreshAgain {
                self.refreshAgain = false
                self.refresh()
            }
        }
    }

    private func updatePlaying(_ output: String) {
        let fields = output.components(separatedBy: "\u{001E}")
        var state = NowPlaying(isPlaying: fields.first == "playing")
        let previousURL = nowPlaying.artworkURL
        if fields.count == 9 {
            state.title = fields[1]
            state.artist = fields[2]
            state.artworkURL = URL(string: fields[3]).flatMap { $0.scheme == "https" ? $0 : nil }
            state.position = Double(fields[4]) ?? 0
            state.duration = (Double(fields[5]) ?? 0) / 1000
            state.shuffling = fields[6] == "true"
            state.repeating = fields[7] == "true"
            state.volume = Int(fields[8]) ?? 50
            if previousURL == state.artworkURL { state.artwork = nowPlaying.artwork }
        }
        nowPlaying = state
        // Spotify posts no change when repeat replays the same track, so read
        // the player again once this track should have ended.
        trackEndTask?.cancel()
        if state.isPlaying, state.duration > 0 {
            let left = max(0, state.duration - state.position) + 0.5
            trackEndTask = Task { [weak self] in
                try? await Task.sleep(for: .seconds(left))
                guard !Task.isCancelled else { return }
                self?.refresh()
            }
        }

        if previousURL != state.artworkURL {
            artworkTask?.cancel()
            if let url = state.artworkURL {
                artworkTask = Task { [weak self] in
                    guard let (data, _) = try? await URLSession.shared.data(from: url),
                          !Task.isCancelled, self?.nowPlaying.artworkURL == url else { return }
                    self?.nowPlaying.artwork = NSImage(data: data)
                }
            }
        }
    }

    func fadeOutAndPause(seconds: TimeInterval) {
        cancelFade()
        fadeTask = Task { [weak self, bridge] in
            guard case let .success(value) = await bridge.run(.script("return sound volume")),
                  let original = Int(value), !Task.isCancelled else { return }
            let steps = 20
            let deadline = Date().addingTimeInterval(seconds)
            var latest = original
            for step in 1...steps {
                let target = deadline.addingTimeInterval(-seconds * Double(steps - step) / Double(steps))
                try? await Task.sleep(for: .seconds(max(0, target.timeIntervalSinceNow)))
                guard let self, !Task.isCancelled else { return }
                let volume = (original * (steps - step)) / steps
                self.fadeVolume = (original, volume)
                let result = await bridge.run(.script("""
                    if sound volume is not \(latest) then return "changed"
                    set sound volume to \(volume)
                    return "set"
                    """))
                guard !Task.isCancelled else { return }
                guard case .success("set") = result else {
                    self.fadeVolume = nil
                    self.fadeTask = nil
                    if case .success("changed") = result { self.pause() }
                    else { self.report(result) }
                    return
                }
                latest = volume
            }
            guard let self, !Task.isCancelled else { return }
            self.fadeVolume = nil
            self.fadeTask = nil
            let result = await bridge.run(.script("""
                pause
                if sound volume is 0 then set sound volume to \(original)
                """))
            self.report(result)
            self.refresh()
        }
    }

    func cancelFade() {
        fadeTask?.cancel()
        fadeTask = nil
        guard let volume = fadeVolume else { return }
        fadeVolume = nil
        bridge.enqueue(.script("""
            if sound volume is \(volume.latest) then set sound volume to \(volume.original)
            """))
    }

    @discardableResult
    private func report(_ result: Result<String, SpotifyBridge.Failure>) -> Bool {
        switch result {
        case .success: error = nil
        case .failure(.closed): return false
        case .failure(.denied): error = "Allow Tide to control Spotify in System Settings → Privacy & Security → Automation."
        case .failure(.script): error = "Tide couldn’t connect to Spotify."
        }
        return error == nil
    }
}

private final class SpotifyBridge: @unchecked Sendable {
    enum Command {
        case script(String)
        case playlist(String, activityID: String)
    }

    enum Failure: Error { case closed, denied, script }

    private let queue = DispatchQueue(label: "com.anant.tide.spotify")
    private var lastPlaylist: (uri: String, activityID: String)?

    /// Main thread only: the running-app list goes stale when read off it.
    @MainActor static var isRunning: Bool {
        NSWorkspace.shared.runningApplications.contains { $0.bundleIdentifier == "com.spotify.client" && !$0.isTerminated }
    }

    func run(_ command: Command) async -> Result<String, Failure> {
        await withCheckedContinuation { continuation in
            enqueue(command) { continuation.resume(returning: $0) }
        }
    }

    func enqueue(_ command: Command, done: (@MainActor (Result<String, Failure>) -> Void)? = nil) {
        queue.async {
            let result = self.execute(command)
            if let done { DispatchQueue.main.async { done(result) } }
        }
    }

    /// The script itself checks Spotify is running, so this never launches it.
    private func execute(_ command: Command) -> Result<String, Failure> {
        switch command {
        case let .script(source):
            let result = script(source)
            if case .failure(.closed) = result { lastPlaylist = nil }
            return result
        case let .playlist(uri, activityID):
            if let lastPlaylist, lastPlaylist.uri == uri, lastPlaylist.activityID == activityID {
                return script("play")
            }
            let result = script("play track \"\(uri)\"")
            if case .success = result { lastPlaylist = (uri, activityID) }
            return result
        }
    }

    private func script(_ source: String) -> Result<String, Failure> {
        // Checking both before spawning and inside the script avoids targeting a stopped player.
        let process = Process()
        let output = Pipe()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/osascript")
        process.arguments = ["-e", """
            if application id "com.spotify.client" is not running then return "TIDE_SPOTIFY_CLOSED"
            with timeout of 4 seconds
                tell application id "com.spotify.client"
                    \(source)
                end tell
            end timeout
            """]
        process.standardOutput = output
        process.standardError = output
        do { try process.run() }
        catch { return .failure(.script) }
        let data = output.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        let value = String(decoding: data, as: UTF8.self).trimmingCharacters(in: .newlines)
        guard process.terminationStatus == 0 else {
            return .failure(value.contains("-1743") ? .denied : .script)
        }
        if value == "TIDE_SPOTIFY_CLOSED" { return .failure(.closed) }
        return .success(value)
    }
}

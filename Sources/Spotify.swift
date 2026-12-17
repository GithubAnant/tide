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
    var playbackRate: Double = 1
    var sampledAt = Date()

    func elapsed(at now: Date) -> TimeInterval {
        let rate = playbackRate > 0 ? playbackRate : 1
        let delta = isPlaying ? max(0, now.timeIntervalSince(sampledAt)) * rate : 0
        let raw = max(0, position + delta)
        return duration > 0 ? min(duration, raw) : raw
    }
}

enum MusicPreference: String, CaseIterable {
    case automatic = "Automatic"
    case spotify = "Spotify"
    case appleMusic = "Apple Music"
    case youtubeMusic = "YouTube Music"
    /// Anything playing on the Mac, like boring.notch's Now Playing source.
    case system = "All Apps"

    /// Dedicated music-app preferences when not following all system multimedia.
    static let musicApps: [MusicPreference] = [.automatic, .spotify, .appleMusic, .youtubeMusic]
}

/// Persists the active source and remembers the last music-only preference so
/// toggling all multimedia on and off restores the user's chosen music app.
struct MediaPreferenceStore {
    static let preferenceKey = "musicPlayer"
    static let musicPreferenceKey = "musicAppPlayer"

    private let defaults: UserDefaults
    private(set) var preference: MusicPreference
    private(set) var musicPreference: MusicPreference

    var showsAllMedia: Bool { preference == .system }

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        let stored = MusicPreference(rawValue: defaults.string(forKey: Self.preferenceKey) ?? "") ?? .automatic
        let savedMusic = MusicPreference(rawValue: defaults.string(forKey: Self.musicPreferenceKey) ?? "")
        preference = stored
        if stored != .system {
            musicPreference = stored
        } else if let savedMusic, savedMusic != .system {
            musicPreference = savedMusic
        } else {
            musicPreference = .automatic
        }
    }

    mutating func setPreference(_ value: MusicPreference) {
        preference = value
        if value != .system { musicPreference = value }
        persist()
    }

    mutating func setMusicPreference(_ value: MusicPreference) {
        guard value != .system else { return }
        musicPreference = value
        if !showsAllMedia { preference = value }
        persist()
    }

    mutating func setShowsAllMedia(_ enabled: Bool) {
        preference = enabled ? .system : musicPreference
        persist()
    }

    private func persist() {
        defaults.set(preference.rawValue, forKey: Self.preferenceKey)
        defaults.set(musicPreference.rawValue, forKey: Self.musicPreferenceKey)
    }
}

enum MusicPlayer: CaseIterable, Sendable {
    case spotify, appleMusic, youtubeMusic

    var name: String {
        switch self {
        case .spotify: MusicPreference.spotify.rawValue
        case .appleMusic: MusicPreference.appleMusic.rawValue
        case .youtubeMusic: MusicPreference.youtubeMusic.rawValue
        }
    }

    var bundleID: String {
        switch self {
        case .spotify: "com.spotify.client"
        case .appleMusic: "com.apple.Music"
        case .youtubeMusic: "com.github.th-ch.youtube-music"
        }
    }

    @MainActor var runningApplication: NSRunningApplication? {
        NSWorkspace.shared.runningApplications.first {
            $0.bundleIdentifier == bundleID && !$0.isTerminated
        }
    }
}

@MainActor
final class Spotify: ObservableObject {
    @Published private(set) var nowPlaying = NowPlaying()
    @Published private(set) var isRunning = false
    @Published private(set) var error: String?
    @Published var preference: MusicPreference {
        didSet {
            guard !syncingPreferences, oldValue != preference else { return }
            syncingPreferences = true
            preferenceStore.setPreference(preference)
            musicPreference = preferenceStore.musicPreference
            syncingPreferences = false
            applyPreferenceChange()
        }
    }
    /// Selected music app when not following all system multimedia.
    @Published var musicPreference: MusicPreference {
        didSet {
            guard !syncingPreferences, oldValue != musicPreference else { return }
            syncingPreferences = true
            preferenceStore.setMusicPreference(musicPreference)
            preference = preferenceStore.preference
            syncingPreferences = false
            applyPreferenceChange()
        }
    }

    var followsSystem: Bool { preference == .system }

    /// Toggle between music apps only and all system multimedia (browsers, video, podcasts, etc.).
    var showsAllMedia: Bool {
        get { followsSystem }
        set {
            guard newValue != followsSystem else { return }
            syncingPreferences = true
            preferenceStore.setShowsAllMedia(newValue)
            preference = preferenceStore.preference
            musicPreference = preferenceStore.musicPreference
            syncingPreferences = false
            applyPreferenceChange()
        }
    }

    func toggleAllMedia() {
        showsAllMedia.toggle()
    }

    private var preferredPlayer: MusicPlayer? {
        MusicPlayer.allCases.first { $0.name == preference.rawValue }
    }

    var playerName: String {
        if followsSystem {
            return systemSource.flatMap { NSRunningApplication.runningApplications(withBundleIdentifier: $0).first?.localizedName }
                ?? "Now Playing"
        }
        return (activePlayer ?? preferredPlayer ?? .spotify).name
    }
    /// What to say when there's nothing to show.
    var idleMessage: String { followsSystem ? "Nothing playing" : "\(playerName) isn’t open" }
    var supportsVolume: Bool { !followsSystem }
    var supportsPlaylists: Bool { activePlayer == .spotify }
    var supportsShuffle: Bool { activePlayer != nil }
    var supportsRepeat: Bool { activePlayer != nil }

    private var preferenceStore: MediaPreferenceStore
    private var syncingPreferences = false
    private let scripts = ScriptMusicBackend()
    private let youtube = YouTubeMusicBackend()
    private let system = SystemMediaBackend()
    private var systemSource: String?
    private var activePlayer: MusicPlayer?
    private var lastUsed: MusicPlayer?
    private var snapshots: [MusicPlayer: Result<NowPlaying, MusicFailure>] = [:]
    private var observers = Set<AnyCancellable>()
    private var refreshing = Set<MusicPlayer>()
    private var pendingRefresh = Set<MusicPlayer>()
    private var pollTask: Task<Void, Never>?
    private var artworkTask: Task<Void, Never>?
    private var trackEndTask: Task<Void, Never>?
    private var commandTask: Task<Void, Never>?
    private var fadeTask: Task<Void, Never>?
    private var fadeVolume: (player: MusicPlayer, original: Int, latest: Int)?

    init(defaults: UserDefaults = .standard) {
        let store = MediaPreferenceStore(defaults: defaults)
        preferenceStore = store
        preference = store.preference
        musicPreference = store.musicPreference

        let workspace = NSWorkspace.shared.notificationCenter
        for name in [NSWorkspace.didLaunchApplicationNotification, NSWorkspace.didTerminateApplicationNotification] {
            workspace.publisher(for: name)
                .receive(on: DispatchQueue.main)
                .sink { [weak self] notification in
                    let app = notification.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication
                    guard let player = MusicPlayer.allCases.first(where: { $0.bundleID == app?.bundleIdentifier }) else { return }
                    self?.updatePolling()
                    self?.refresh([player])
                }
                .store(in: &observers)
        }

        for (name, player): (String, MusicPlayer) in [
            ("com.spotify.client.PlaybackStateChanged", .spotify),
            ("com.apple.Music.playerInfo", .appleMusic)
        ] {
            DistributedNotificationCenter.default().publisher(for: Notification.Name(name))
                .receive(on: DispatchQueue.main)
                .sink { [weak self] _ in self?.refresh([player]) }
                .store(in: &observers)
        }
        system.onChange = { [weak self] state, source in
            self?.applySystemUpdate(state, source: source)
        }
        followSystem()
        updatePolling()
        refresh()
    }

    /// Shuts down for quit. Returns the queued volume restore when a sleep
    /// fade was cut short, so the caller can wait for it before exiting.
    @discardableResult
    func stop() -> Task<Void, Never>? {
        system.stop()
        pollTask?.cancel()
        pollTask = nil
        artworkTask?.cancel()
        trackEndTask?.cancel()
        return cancelFade() ? commandTask : nil
    }

    func applySystemUpdate(_ state: NowPlaying, source: String?) {
        guard followsSystem else { return }
        let changedSource = systemSource != source
        systemSource = source
        isRunning = !state.title.isEmpty
        error = nil
        updatePlaying(state, switched: changedSource)
    }

    private func applyPreferenceChange() {
        followSystem()
        selectPlayer()
        refresh()
    }

    private func followSystem() {
        if followsSystem {
            cancelFade()
            activePlayer = nil
            snapshots = [:] // stale by the time all-media turns off again
            systemSource = nil
            isRunning = false
            error = nil
            updatePlaying(NowPlaying(), switched: true)
            updatePolling()
            system.start()
        } else {
            system.stop()
            systemSource = nil
            updatePolling()
        }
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
        let player = preferredPlayer ?? .spotify
        guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: player.bundleID) else {
            error = "\(player.name) desktop app is missing."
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
        guard supportsPlaylists, let uri = Self.playlistURI(playlistURI) else { return }
        command(.playlist(uri, activityID: activityID ?? uri))
    }

    func playPause() { command(.playPause) }
    func next() { command(.next) }
    func previous() { command(.previous) }
    func pause() { command(.pause) }

    func seek(to seconds: TimeInterval) {
        guard isRunning, seconds.isFinite, nowPlaying.duration > 0 else { return }
        nowPlaying.position = max(0, min(nowPlaying.duration, seconds))
        nowPlaying.sampledAt = Date()
        command(.seek(nowPlaying.position))
    }

    func setVolume(_ value: Int) {
        guard isRunning else { return }
        nowPlaying.volume = max(0, min(100, value))
        command(.volume(nowPlaying.volume))
    }

    func toggleShuffle() {
        guard supportsShuffle else { return }
        command(.shuffle)
    }

    func toggleRepeat() {
        guard supportsRepeat else { return }
        command(.repeatMode)
    }

    private func command(_ command: MusicCommand) {
        if followsSystem { return system.execute(command) }
        guard let player = activePlayer, let app = player.runningApplication else { return }
        cancelFade()
        lastUsed = player
        enqueue { [weak self] in
            guard let self, self.activePlayer == player, !app.isTerminated else { return }
            let result = await self.execute(command, on: player)
            if self.activePlayer == player { self.report(result, on: player) }
            Task { [weak self] in
                try? await Task.sleep(for: .milliseconds(700))
                self?.refresh([player])
            }
        }
    }

    private func enqueue(_ operation: @escaping @MainActor () async -> Void) {
        let previous = commandTask
        commandTask = Task {
            await previous?.value
            await operation()
        }
    }

    func refresh() { refresh(Set(MusicPlayer.allCases)) }

    private func refresh(_ players: Set<MusicPlayer>) {
        for player in MusicPlayer.allCases where players.contains(player) {
            refresh(player)
        }
    }

    private func refresh(_ player: MusicPlayer) {
        guard !followsSystem else { return }
        guard let app = player.runningApplication else {
            snapshots[player] = nil
            if activePlayer == player { selectPlayer() }
            return
        }
        guard refreshing.insert(player).inserted else {
            pendingRefresh.insert(player)
            return
        }
        Task { [weak self] in
            guard let self else { return }
            let result = await self.read(player)
            self.refreshing.remove(player)
            if !app.isTerminated {
                self.snapshots[player] = result
                self.selectPlayer(updated: player)
            }
            if self.pendingRefresh.remove(player) != nil { self.refresh(player) }
        }
    }

    private func updatePolling() {
        guard !followsSystem, MusicPlayer.youtubeMusic.runningApplication != nil else {
            pollTask?.cancel()
            pollTask = nil
            youtube.resetConnection()
            return
        }
        guard pollTask == nil else { return }
        pollTask = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(2))
                guard !Task.isCancelled, let self else { return }
                self.refresh([.youtubeMusic])
            }
        }
    }

    private func selectPlayer(updated: MusicPlayer? = nil) {
        guard !followsSystem else { return }
        let running = MusicPlayer.allCases.filter { $0.runningApplication != nil }
        let playing = running.filter { (try? snapshots[$0]?.get())?.isPlaying == true }
        let chosen: MusicPlayer?
        if let activePlayer, playing.contains(activePlayer) {
            chosen = activePlayer
        } else if let preferredPlayer {
            chosen = running.contains(preferredPlayer) ? preferredPlayer : nil
        } else {
            chosen = playing.first
                ?? lastUsed.flatMap { running.contains($0) ? $0 : nil }
                ?? running.first
        }

        let previous = activePlayer
        if chosen != previous {
            cancelFade()
            activePlayer = chosen
        }
        guard updated == nil || chosen == updated || chosen != previous else { return }
        isRunning = chosen != nil
        guard let chosen else {
            error = nil
            updatePlaying(NowPlaying(), switched: true)
            return
        }

        let snapshot = snapshots[chosen]
        let state = (try? snapshot?.get()) ?? NowPlaying()
        if state.isPlaying { lastUsed = chosen }
        if let snapshot { report(snapshot, on: chosen) }
        else if previous != chosen { error = nil }
        updatePlaying(state, switched: previous != chosen)
    }

    private func updatePlaying(_ newState: NowPlaying, switched: Bool) {
        var state = newState
        let previousURL = nowPlaying.artworkURL
        if !switched, previousURL == state.artworkURL, state.artworkURL != nil {
            state.artwork = nowPlaying.artwork
        }
        nowPlaying = state

        trackEndTask?.cancel()
        if let player = activePlayer, state.isPlaying, state.duration > 0 {
            let left = max(0, state.duration - state.elapsed(at: Date())) + 0.5
            trackEndTask = Task { [weak self] in
                try? await Task.sleep(for: .seconds(left))
                guard !Task.isCancelled else { return }
                self?.refresh([player])
            }
        }

        guard switched || previousURL != state.artworkURL else { return }
        artworkTask?.cancel()
        if let url = state.artworkURL {
            artworkTask = Task { [weak self] in
                guard let (data, _) = try? await URLSession.shared.data(from: url),
                      !Task.isCancelled, self?.nowPlaying.artworkURL == url else { return }
                self?.nowPlaying.artwork = NSImage(data: data)
            }
        }
    }

    func fadeOutAndPause(seconds: TimeInterval) {
        if followsSystem { return pause() }
        cancelFade()
        guard let player = activePlayer, let app = player.runningApplication else { return }
        let pendingCommand = commandTask
        fadeTask = Task { [weak self] in
            await pendingCommand?.value
            guard let self, !Task.isCancelled, !app.isTerminated,
                  case let .success(original) = await self.volume(on: player),
                  !Task.isCancelled else { return }
            let steps = 20
            let deadline = Date().addingTimeInterval(seconds)
            var latest = original
            for step in 1...steps {
                let target = deadline.addingTimeInterval(-seconds * Double(steps - step) / Double(steps))
                try? await Task.sleep(for: .seconds(max(0, target.timeIntervalSinceNow)))
                guard !Task.isCancelled, !app.isTerminated else { return }
                let volume = (original * (steps - step)) / steps
                self.fadeVolume = (player, original, volume)
                let result = await self.execute(.replaceVolume(expected: latest, with: volume), on: player)
                guard !Task.isCancelled else { return }
                guard case .success(true) = result else {
                    self.fadeVolume = nil
                    self.fadeTask = nil
                    if case .success(false) = result { self.pause() }
                    else { self.report(result, on: player) }
                    return
                }
                latest = volume
            }
            guard !Task.isCancelled, !app.isTerminated else { return }
            let result = await self.execute(.pause, on: player)
            guard !Task.isCancelled else { return }
            self.fadeVolume = nil
            self.fadeTask = nil
            if !app.isTerminated {
                _ = await self.execute(.replaceVolume(expected: latest, with: original), on: player)
            }
            self.report(result, on: player)
            self.refresh([player])
        }
    }

    @discardableResult
    func cancelFade() -> Bool {
        let cancelled = fadeTask
        cancelled?.cancel()
        fadeTask = nil
        guard let volume = fadeVolume else { return false }
        fadeVolume = nil
        guard let app = volume.player.runningApplication else { return false }
        enqueue { [weak self] in
            await cancelled?.value
            guard !app.isTerminated else { return }
            _ = await self?.execute(.replaceVolume(expected: volume.latest, with: volume.original), on: volume.player)
        }
        return true
    }

    private func read(_ player: MusicPlayer) async -> Result<NowPlaying, MusicFailure> {
        guard player.runningApplication != nil else { return .failure(.closed) }
        if player == .youtubeMusic { return await youtube.read() }
        return await scripts.read(player)
    }

    private func execute(_ command: MusicCommand, on player: MusicPlayer) async -> Result<Bool, MusicFailure> {
        guard player.runningApplication != nil else { return .failure(.closed) }
        if player == .youtubeMusic { return await youtube.execute(command) }
        return await scripts.execute(command, on: player)
    }

    private func volume(on player: MusicPlayer) async -> Result<Int, MusicFailure> {
        if player == .youtubeMusic { return await youtube.volume() }
        return await scripts.volume(on: player)
    }

    private func report<T>(_ result: Result<T, MusicFailure>, on player: MusicPlayer) {
        guard activePlayer == player else { return }
        switch result {
        case .success: error = nil
        case .failure(.closed): break
        case .failure(.denied):
            error = "Allow Tide to control \(player.name) in System Settings → Privacy & Security → Automation."
        case .failure(.connection):
            error = player == .youtubeMusic
                ? "Enable the YouTube Music API Server plugin and approve Tide’s connection."
                : "Tide couldn’t connect to \(player.name)."
        }
    }
}

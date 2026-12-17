import AppKit

enum MusicCommand: Sendable {
    case playPause, next, previous, pause, shuffle, repeatMode
    case seek(TimeInterval)
    case volume(Int)
    case replaceVolume(expected: Int, with: Int)
    case playlist(String, activityID: String)
}

enum MusicFailure: Error { case closed, denied, connection }

final class ScriptMusicBackend: @unchecked Sendable {
    private let queue = DispatchQueue(label: "com.anant.tide.music")
    private var lastPlaylist: (uri: String, activityID: String, pid: pid_t)?
    private var musicArtwork: (trackID: String, image: NSImage)?

    @MainActor func read(_ player: MusicPlayer) async -> Result<NowPlaying, MusicFailure> {
        guard let app = player.runningApplication else { return .failure(.closed) }
        return await run {
            let spotify = player == .spotify
            return self.script("""
                set playback to player state as text
                set volumeLevel to sound volume
                set shuffleState to \(spotify ? "shuffling" : "shuffle enabled")
                set repeatState to \(spotify ? "repeating" : "song repeat is not off")
                set AppleScript's text item delimiters to (ASCII character 30)
                try
                    set currentSong to current track
                    -- Resolve app properties before coercing the list to text.
                    set trackTitle to name of currentSong
                    set trackArtist to artist of currentSong
                    set trackPosition to player position
                    set trackDuration to duration of currentSong
                    set artworkKey to ""
                    try
                        set artworkKey to (\(spotify ? "artwork url" : "persistent ID") of currentSong) as text
                    end try
                    return {playback, trackTitle, trackArtist, artworkKey, trackPosition, trackDuration, shuffleState, repeatState, volumeLevel} as text
                on error
                    return {playback, "", "", "", 0, 0, shuffleState, repeatState, volumeLevel} as text
                end try
                """, on: player, app: app).map { output in
                    let fields = output.components(separatedBy: "\u{001E}")
                    guard fields.count == 9 else { return NowPlaying() }
                    var state = NowPlaying(
                        title: fields[1], artist: fields[2], isPlaying: fields[0] == "playing",
                        shuffling: fields[6] == "true", repeating: fields[7] == "true",
                        volume: Int(fields[8]) ?? 50, position: Double(fields[4]) ?? 0,
                        duration: (Double(fields[5]) ?? 0) / (spotify ? 1000 : 1)
                    )
                    if spotify {
                        state.artworkURL = secureArtworkURL(fields[3])
                    } else if !fields[3].isEmpty {
                        state.artwork = self.appleArtwork(trackID: fields[3], app: app)
                    }
                    return state
                }
        }
    }

    @MainActor func execute(_ command: MusicCommand, on player: MusicPlayer) async -> Result<Bool, MusicFailure> {
        guard let app = player.runningApplication else { return .failure(.closed) }
        return await run {
            let source: String
            switch command {
            case .playPause: source = "playpause"
            case .next: source = "next track"
            case .previous: source = "previous track"
            case .pause: source = "pause"
            case .seek(let seconds): source = "set player position to \(seconds)"
            case .volume(let value): source = "set sound volume to \(value)"
            case .replaceVolume(let expected, let value):
                source = """
                    if sound volume is not \(expected) then return "changed"
                    set sound volume to \(value)
                    """
            case .shuffle:
                let property = player == .spotify ? "shuffling" : "shuffle enabled"
                source = "set \(property) to not (\(property))"
            case .repeatMode:
                source = player == .spotify ? "set repeating to not repeating" : """
                    if song repeat is off then
                        set song repeat to all
                    else if song repeat is all then
                        set song repeat to one
                    else
                        set song repeat to off
                    end if
                    """
            case .playlist(let uri, let activityID):
                guard player == .spotify else { return .failure(.connection) }
                if let last = self.lastPlaylist, last.uri == uri, last.activityID == activityID,
                   last.pid == app.processIdentifier {
                    return self.script("play", on: player, app: app).map { _ in true }
                }
                return self.script("play track \"\(uri)\"", on: player, app: app).map { _ in
                    self.lastPlaylist = (uri, activityID, app.processIdentifier)
                    return true
                }
            }
            return self.script(source, on: player, app: app).map { $0 != "changed" }
        }
    }

    @MainActor func volume(on player: MusicPlayer) async -> Result<Int, MusicFailure> {
        guard let app = player.runningApplication else { return .failure(.closed) }
        return await run {
            self.script("return sound volume", on: player, app: app).flatMap {
                guard let value = Int($0) else { return .failure(.connection) }
                return .success(value)
            }
        }
    }

    private func run<T>(_ work: @escaping () -> Result<T, MusicFailure>) async -> Result<T, MusicFailure> {
        await withCheckedContinuation { continuation in
            queue.async { continuation.resume(returning: work()) }
        }
    }

    private func appleArtwork(trackID: String, app: NSRunningApplication) -> NSImage? {
        if let musicArtwork, musicArtwork.trackID == trackID { return musicArtwork.image }
        // The track can change between the metadata and artwork queries.
        guard !trackID.isEmpty, trackID.utf8.allSatisfy({
            (48...57).contains($0) || (65...70).contains($0) || (97...102).contains($0)
        }), case let .success(output) = script("""
            if persistent ID of current track is "\(trackID)" then return raw data of artwork 1 of current track
            """, on: .appleMusic, app: app),
            output.hasPrefix("«data "), output.hasSuffix("»") else { return nil }

        // osascript prints raw descriptors as «data TYPE<hex bytes>».
        let hex = Array(output.dropFirst(10).dropLast().utf8)
        guard !hex.isEmpty, hex.count.isMultiple(of: 2) else { return nil }
        var data = Data(capacity: hex.count / 2)
        for offset in stride(from: 0, to: hex.count, by: 2) {
            guard let byte = UInt8(String(decoding: hex[offset..<(offset + 2)], as: UTF8.self), radix: 16) else { return nil }
            data.append(byte)
        }
        guard let image = NSImage(data: data) else { return nil }
        musicArtwork = (trackID, image)
        return image
    }

    private func script(_ source: String, on player: MusicPlayer, app: NSRunningApplication) -> Result<String, MusicFailure> {
        guard !app.isTerminated else { return .failure(.closed) }
        let process = Process()
        let output = Pipe()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/osascript")
        process.arguments = ["-e", """
            if application id "\(player.bundleID)" is not running then return "TIDE_PLAYER_CLOSED"
            with timeout of 4 seconds
                tell application id "\(player.bundleID)"
                    \(source)
                end tell
            end timeout
            """]
        process.standardOutput = output
        process.standardError = output
        do { try process.run() }
        catch { return .failure(.connection) }
        let data = output.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        let value = String(decoding: data, as: UTF8.self).trimmingCharacters(in: .newlines)
        guard process.terminationStatus == 0 else {
            return .failure(value.contains("-1743") ? .denied : .connection)
        }
        if value == "TIDE_PLAYER_CLOSED" { return .failure(.closed) }
        return .success(value)
    }
}

@MainActor
final class YouTubeMusicBackend {
    private struct Song: Decodable {
        let title: String?
        let artist: String?
        let isPaused: Bool?
        let elapsedSeconds: Double?
        let songDuration: Double?
        let imageSrc: String?
        let isShuffled: Bool?
        let repeatMode: Int?
        let volume: Int?
    }

    private struct Token: Decodable { let accessToken: String }
    private struct Volume: Decodable { let state: Int }
    private struct Shuffle: Decodable { let state: Bool }
    private struct Repeat: Decodable { let mode: String? }

    private let session: URLSession = {
        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = 4
        config.timeoutIntervalForResource = 30
        return URLSession(configuration: config)
    }()

    private var token: String?
    private var authentication: Task<String, Error>?
    private var retryAuthAt = Date.distantPast

    func resetConnection() {
        authentication?.cancel()
        authentication = nil
        token = nil
        retryAuthAt = .distantPast
    }

    func read() async -> Result<NowPlaying, MusicFailure> {
        do {
            let data = try await request("/song")
            guard !data.isEmpty else { return .success(NowPlaying()) }
            let song = try JSONDecoder().decode(Song.self, from: data)
            async let shuffle = shuffleState(known: song.isShuffled)
            async let repeating = repeatState(known: song.repeatMode)
            async let volume = volumeState(known: song.volume)
            return await .success(NowPlaying(
                title: song.title ?? "", artist: song.artist ?? "",
                artworkURL: song.imageSrc.flatMap(secureArtworkURL), isPlaying: song.isPaused == false,
                shuffling: shuffle, repeating: repeating, volume: volume ?? 50,
                position: song.elapsedSeconds ?? 0, duration: song.songDuration ?? 0
            ))
        } catch { return .failure(error as? MusicFailure ?? .connection) }
    }

    func volume() async -> Result<Int, MusicFailure> {
        guard let value = await volumeState() else { return .failure(.connection) }
        return .success(value)
    }

    func execute(_ command: MusicCommand) async -> Result<Bool, MusicFailure> {
        let endpoint: String
        var body: [String: Double]?
        switch command {
        case .playPause: endpoint = "/toggle-play"
        case .next: endpoint = "/next"
        case .previous: endpoint = "/previous"
        case .pause: endpoint = "/pause"
        case .shuffle: endpoint = "/shuffle"
        case .repeatMode:
            endpoint = "/switch-repeat"
            body = ["iteration": 1]
        case .seek(let seconds):
            endpoint = "/seek-to"
            body = ["seconds": seconds]
        case .volume(let value):
            endpoint = "/volume"
            body = ["volume": Double(value)]
        case .replaceVolume(let expected, let value):
            guard let current = await volumeState() else { return .failure(.connection) }
            guard current == expected else { return .success(false) }
            endpoint = "/volume"
            body = ["volume": Double(value)]
        case .playlist:
            return .failure(.connection)
        }

        do {
            _ = try await request(endpoint, method: "POST", body: body)
            return .success(true)
        } catch { return .failure(error as? MusicFailure ?? .connection) }
    }

    private func volumeState(known: Int? = nil) async -> Int? {
        if let known { return max(0, min(100, known)) }
        guard let data = try? await request("/volume"),
              let value = try? JSONDecoder().decode(Volume.self, from: data) else { return nil }
        return max(0, min(100, value.state))
    }

    private func shuffleState(known: Bool?) async -> Bool {
        if let known { return known }
        guard let data = try? await request("/shuffle"),
              let value = try? JSONDecoder().decode(Shuffle.self, from: data) else { return false }
        return value.state
    }

    private func repeatState(known: Int?) async -> Bool {
        if let known { return known != 0 }
        guard let data = try? await request("/repeat-mode"),
              let value = try? JSONDecoder().decode(Repeat.self, from: data) else { return false }
        return value.mode == "ALL" || value.mode == "ONE"
    }

    private func request(_ endpoint: String, method: String = "GET", body: [String: Double]? = nil) async throws -> Data {
        guard let app = MusicPlayer.youtubeMusic.runningApplication else { throw MusicFailure.closed }
        let accessToken = try await authenticate()
        guard !app.isTerminated else { throw MusicFailure.closed }
        var request = URLRequest(url: URL(string: "http://localhost:26538/api/v1\(endpoint)")!)
        request.httpMethod = method
        request.setValue("Bearer \(accessToken)", forHTTPHeaderField: "Authorization")
        if let body {
            request.httpBody = try JSONEncoder().encode(body)
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        }
        let (data, response) = try await session.data(for: request)
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        if (status == 401 || status == 403), token == accessToken { token = nil }
        guard (200..<300).contains(status) else { throw MusicFailure.connection }
        return data
    }

    private func authenticate() async throws -> String {
        if let token { return token }
        if let authentication { return try await authentication.value }
        guard Date() >= retryAuthAt else { throw MusicFailure.connection }
        let task = Task {
            var request = URLRequest(url: URL(string: "http://localhost:26538/auth/Tide")!)
            request.timeoutInterval = 30
            request.httpMethod = "POST"
            let (data, response) = try await session.data(for: request)
            guard let response = response as? HTTPURLResponse, (200..<300).contains(response.statusCode) else {
                throw MusicFailure.connection
            }
            try Task.checkCancellation()
            return try JSONDecoder().decode(Token.self, from: data).accessToken
        }
        authentication = task
        defer { if !task.isCancelled { authentication = nil } }
        do {
            let accessToken = try await task.value
            guard !task.isCancelled else { throw MusicFailure.closed }
            token = accessToken
            return accessToken
        } catch {
            if !task.isCancelled { retryAuthAt = Date().addingTimeInterval(30) }
            throw error
        }
    }
}

private func secureArtworkURL(_ text: String) -> URL? {
    URL(string: text).flatMap { $0.scheme == "https" ? $0 : nil }
}

/// Whatever is playing anywhere on the Mac (any music app, a browser tab, a
/// podcast) via boring.notch's route: MediaRemote's Now Playing, which since
/// macOS 15.4 only entitled Apple processes may read, so `/usr/bin/perl` loads
/// the bundled MediaRemoteAdapter framework and streams it as JSON lines.
@MainActor
final class SystemMediaBackend {
    var onChange: ((NowPlaying, _ sourceBundleID: String?) -> Void)?

    private var process: Process?
    private var buffer = Data()
    private var running = false

    private struct Update: Decodable { let payload: Payload }
    private struct Payload: Decodable {
        let title: String?
        let artist: String?
        let duration: Double?
        let elapsedTime: Double?
        let playbackRate: Double?
        let timestamp: String?
        let playing: Bool?
        let artworkData: String?
        let bundleIdentifier: String?
        let parentApplicationBundleIdentifier: String?
    }

    nonisolated static func decodeUpdate(_ line: Data, now: Date = Date()) -> (state: NowPlaying, source: String?)? {
        guard let payload = try? JSONDecoder().decode(Update.self, from: line).payload else { return nil }
        var state = NowPlaying()
        state.title = payload.title ?? ""
        state.artist = payload.artist ?? ""
        state.isPlaying = payload.playing ?? false
        state.duration = payload.duration ?? 0
        state.position = payload.elapsedTime ?? 0
        state.playbackRate = payload.playbackRate ?? 1
        state.sampledAt = parseTimestamp(payload.timestamp) ?? now
        state.artwork = payload.artworkData
            .flatMap { Data(base64Encoded: $0, options: .ignoreUnknownCharacters) }
            .flatMap(NSImage.init(data:))
        return (state, resolveSourceBundleID(parent: payload.parentApplicationBundleIdentifier,
                                             bundle: payload.bundleIdentifier))
    }

    private nonisolated static func parseTimestamp(_ value: String?) -> Date? {
        guard let value, !value.isEmpty else { return nil }
        if let date = try? Date(value, strategy: .iso8601) { return date }
        return try? Date(value, strategy: Date.ISO8601FormatStyle(includingFractionalSeconds: true))
    }

    private nonisolated static func resolveSourceBundleID(parent: String?, bundle: String?) -> String? {
        if let parent, !parent.isEmpty { return parent }
        if let bundle, !bundle.isEmpty { return bundle }
        return nil
    }

    private static var adapter: (script: String, framework: String)? {
        guard let script = Bundle.main.path(forResource: "mediaremote-adapter", ofType: "pl"),
              let frameworks = Bundle.main.privateFrameworksPath else { return nil }
        return (script, frameworks + "/MediaRemoteAdapter.framework")
    }

    func start() {
        running = true
        guard process == nil, let adapter = Self.adapter else { return }
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/perl")
        process.arguments = [adapter.script, adapter.framework, "stream", "--no-diff", "--debounce=100"]
        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = FileHandle.nullDevice
        pipe.fileHandleForReading.readabilityHandler = { [weak self] handle in
            let data = handle.availableData
            if data.isEmpty { handle.readabilityHandler = nil }
            Task { @MainActor in self?.receive(data) }
        }
        process.terminationHandler = { [weak self] ended in
            Task { @MainActor in
                guard let self, self.process === ended else { return }
                self.process = nil
                self.buffer.removeAll()
                // ponytail: fixed 2s retry if the adapter dies; back off if it ever loops.
                try? await Task.sleep(for: .seconds(2))
                if self.running { self.start() }
            }
        }
        do {
            try process.run()
            self.process = process
        } catch {
            onChange?(NowPlaying(), nil)
        }
    }

    func stop() {
        running = false
        let process = self.process
        self.process = nil
        buffer.removeAll()
        process?.terminate()
    }

    private func receive(_ data: Data) {
        guard process != nil else { return }
        buffer.append(data)
        while let newline = buffer.firstIndex(of: 0x0A) {
            let line = buffer.subdata(in: buffer.startIndex..<newline)
            buffer = buffer.subdata(in: buffer.index(after: newline)..<buffer.endIndex)
            guard let update = Self.decodeUpdate(line) else { continue }
            onChange?(update.state, update.source)
        }
    }

    /// MediaRemote commands go to whichever app owns Now Playing.
    func execute(_ command: MusicCommand) {
        let arguments: [String]
        switch command {
        case .playPause: arguments = ["send", "2"]
        case .pause: arguments = ["send", "1"]
        case .next: arguments = ["send", "4"]
        case .previous: arguments = ["send", "5"]
        case .seek(let seconds): arguments = ["seek", String(Int(seconds * 1_000_000))]
        case .volume, .replaceVolume, .shuffle, .repeatMode, .playlist: return
        }
        guard let adapter = Self.adapter else { return }
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/perl")
        process.arguments = [adapter.script, adapter.framework] + arguments
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
        try? process.run()
    }
}

import AppKit
import Foundation

@main
enum MediaCheck {
    static func main() async {
        checkPreferenceStore()
        checkDecodeUpdate()
        checkElapsedRate()
        await checkSpotifyToggleTransitions()
        print("Media self-check passed (preferences, persistence, payload decoding, playbackRate, toggle transitions).")
    }

    private static func makeIsolatedDefaults(_ suffix: String) -> (UserDefaults, String) {
        let suite = "com.anant.tide.test.\(suffix).\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defaults.removePersistentDomain(forName: suite)
        return (defaults, suite)
    }

    private static func checkPreferenceStore() {
        let (defaults, suite) = makeIsolatedDefaults("prefs")
        defer { defaults.removePersistentDomain(forName: suite) }

        var store = MediaPreferenceStore(defaults: defaults)
        precondition(store.preference == .automatic)
        precondition(store.musicPreference == .automatic)
        precondition(!store.showsAllMedia)

        for musicApp in MusicPreference.musicApps {
            store.setMusicPreference(musicApp)
            precondition(store.preference == musicApp)
            precondition(store.musicPreference == musicApp)
            precondition(!store.showsAllMedia)

            store.setShowsAllMedia(true)
            precondition(store.preference == .system)
            precondition(store.showsAllMedia)
            precondition(store.musicPreference == musicApp)

            let reloaded = MediaPreferenceStore(defaults: defaults)
            precondition(reloaded.preference == .system)
            precondition(reloaded.showsAllMedia)
            precondition(reloaded.musicPreference == musicApp)

            store.setShowsAllMedia(false)
            precondition(store.preference == musicApp)
            precondition(!store.showsAllMedia)
        }

        // Changing preferred music app while all-multimedia is active remembers it without leaving system mode.
        store.setShowsAllMedia(true)
        store.setMusicPreference(.appleMusic)
        precondition(store.showsAllMedia)
        precondition(store.preference == .system)
        precondition(store.musicPreference == .appleMusic)
        store.setShowsAllMedia(false)
        precondition(store.preference == .appleMusic)

        // Legacy v0.1.12 "All Apps" without saved musicAppPlayer falls back to Automatic when toggled off.
        let (legacyDefaults, legacySuite) = makeIsolatedDefaults("legacy")
        defer { legacyDefaults.removePersistentDomain(forName: legacySuite) }
        legacyDefaults.set(MusicPreference.system.rawValue, forKey: MediaPreferenceStore.preferenceKey)
        var legacy = MediaPreferenceStore(defaults: legacyDefaults)
        precondition(legacy.showsAllMedia)
        precondition(legacy.musicPreference == .automatic)
        legacy.setShowsAllMedia(false)
        precondition(!legacy.showsAllMedia)
        precondition(legacy.preference == .automatic)
    }

    private static func checkDecodeUpdate() {
        let pngBase64 = "iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNk+A8AAQUBAScY42YAAAAASUVORK5CYII="
        let fallbackNow = Date(timeIntervalSince1970: 50_000)

        let browserLine = Data("""
        {"type":"data","diff":false,"payload":{"playbackRate":1.6,"elapsedTime":271.25,"timestamp":"2026-12-17T01:54:47Z","bundleIdentifier":"com.brave.Browser","title":"Lecture Clip","artist":"Channel Name","duration":623.5,"playing":true,"artworkData":"\(pngBase64)"}}
        """.utf8)
        let decoded = SystemMediaBackend.decodeUpdate(browserLine, now: fallbackNow)
        precondition(decoded != nil)
        precondition(decoded?.state.title == "Lecture Clip")
        precondition(decoded?.state.artist == "Channel Name")
        precondition(decoded?.state.isPlaying == true)
        precondition(decoded?.state.duration == 623.5)
        precondition(decoded?.state.position == 271.25)
        precondition(decoded?.state.playbackRate == 1.6)
        precondition(decoded?.state.artwork != nil)
        precondition(decoded?.state.sampledAt != fallbackNow)
        precondition(decoded?.source == "com.brave.Browser")

        let helperLine = Data("""
        {"type":"data","diff":false,"payload":{"title":"Web Video","playing":true,"bundleIdentifier":"com.apple.WebKit.GPU","parentApplicationBundleIdentifier":"com.apple.Safari","timestamp":"2026-12-17T01:54:47.250Z"}}
        """.utf8)
        let helperDecoded = SystemMediaBackend.decodeUpdate(helperLine, now: fallbackNow)
        precondition(helperDecoded?.source == "com.apple.Safari")
        precondition(helperDecoded?.state.sampledAt != fallbackNow)

        let emptyLine = Data("""
        {"type":"data","diff":false,"payload":{}}
        """.utf8)
        let emptyDecoded = SystemMediaBackend.decodeUpdate(emptyLine, now: fallbackNow)
        precondition(emptyDecoded != nil)
        precondition(emptyDecoded?.state.title == "")
        precondition(emptyDecoded?.state.isPlaying == false)
        precondition(emptyDecoded?.source == nil)

        precondition(SystemMediaBackend.decodeUpdate(Data("not json".utf8), now: fallbackNow) == nil)
    }

    private static func checkElapsedRate() {
        let start = Date(timeIntervalSince1970: 1000)
        var track = NowPlaying(title: "Video", artist: "Creator", isPlaying: true,
                               position: 100, duration: 200, playbackRate: 1.5, sampledAt: start)
        precondition(abs(track.elapsed(at: start.addingTimeInterval(10)) - 115) < 0.001)
        precondition(abs(track.elapsed(at: start.addingTimeInterval(100)) - 200) < 0.001)

        track.isPlaying = false
        precondition(abs(track.elapsed(at: start.addingTimeInterval(50)) - 100) < 0.001)

        // Live stream with unknown duration (0) still advances elapsed time.
        let live = NowPlaying(title: "Live Stream", isPlaying: true, position: 30, duration: 0, playbackRate: 1, sampledAt: start)
        precondition(abs(live.elapsed(at: start.addingTimeInterval(12)) - 42) < 0.001)
    }

    @MainActor
    private static func checkSpotifyToggleTransitions() async {
        let (defaults, suite) = makeIsolatedDefaults("spotify")
        defer { defaults.removePersistentDomain(forName: suite) }

        defaults.set(MusicPreference.spotify.rawValue, forKey: MediaPreferenceStore.preferenceKey)
        let spotify = Spotify(defaults: defaults)
        defer { spotify.stop() }

        precondition(!spotify.showsAllMedia)
        precondition(spotify.preference == .spotify)
        precondition(spotify.musicPreference == .spotify)
        precondition(spotify.supportsVolume)

        // Browser multimedia update must be ignored while music-only mode is active.
        let browserVideo = NowPlaying(title: "Browser Video", artist: "Browser Channel",
                                      isPlaying: true, position: 42, duration: 300, playbackRate: 1.5)
        spotify.applySystemUpdate(browserVideo, source: "com.brave.Browser")
        precondition(spotify.nowPlaying.title != "Browser Video")

        // Toggle ON -> switches to all multimedia and accepts non-music sources.
        spotify.toggleAllMedia()
        precondition(spotify.showsAllMedia)
        precondition(spotify.followsSystem)
        precondition(spotify.preference == .system)
        precondition(spotify.musicPreference == .spotify)
        precondition(!spotify.supportsVolume)
        precondition(!spotify.supportsShuffle)
        precondition(!spotify.supportsRepeat)
        precondition(!spotify.supportsPlaylists)
        precondition(spotify.idleMessage == "Nothing playing")

        spotify.applySystemUpdate(browserVideo, source: "com.brave.Browser")
        precondition(spotify.isRunning)
        precondition(spotify.nowPlaying.title == "Browser Video")
        precondition(spotify.nowPlaying.artist == "Browser Channel")
        precondition(spotify.nowPlaying.playbackRate == 1.5)

        // Empty system update clears active playback.
        spotify.applySystemUpdate(NowPlaying(), source: nil)
        precondition(!spotify.isRunning)
        precondition(spotify.nowPlaying.title.isEmpty)

        // Toggle OFF -> restores Spotify preference and clears any active browser multimedia.
        spotify.applySystemUpdate(browserVideo, source: "com.brave.Browser")
        precondition(spotify.isRunning)
        spotify.toggleAllMedia()
        precondition(!spotify.showsAllMedia)
        precondition(spotify.preference == .spotify)
        precondition(spotify.nowPlaying.title != "Browser Video")
    }
}

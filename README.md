# Tide

Tide is a native macOS 15+ menu-bar Pomodoro and session timer with an optional right-edge panel.
Focus, Relax, Sleep and Meditate use Brain.fm’s mode and activity structure. Spotify playlists stand in for its audio.

## Build and run

Install Xcode and XcodeGen. The project uses Apple Development signing for team `N6B77Y36J5`.
Run `make build`, then `make run`. Run `make check` for the session self-check.
Launch the app with `--preview` for a titled timer window or `--preview-side` for a sample side panel.

Tide only controls the running Spotify desktop app. Use **Open Spotify** to launch it.
Allow Tide to control Spotify in **System Settings → Privacy & Security → Automation** when prompted.

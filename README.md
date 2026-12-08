# Tide

A focus companion for macOS 15+ that lives on the edge of your screen: a black sliver welded to the bezel that becomes your timer and your music.

- **Edge:** idle, it folds to a thin pill. Hover the edge for rings (timer, pomodoro cycle, track); hover a ring for its card; click to open the full panel; drag the rail to slide it along the edge. A finished session flashes the outline green.
- **Menu bar:** the same panel from a menu bar item instead. Switch homes from the `…` menu or right-click.
- **Modes:** Focus (pomodoro), Relax, Sleep, Meditate with their activities, after Brain.fm's structure. Spotify playlists stand in for its audio; paste your own per activity in Settings.
- **Spotify:** play/pause, skip, seek, shuffle, repeat, volume, artwork. Starting focus plays the activity playlist, breaks pause it, sleep fades out.

Design lineage: codenotch (side body, rings, cards, springs) and boring.notch (player layout, motion). Logo studies in `Design/logo/`.

## Build

`make build`, `make run`, `make check` (session state machine self-check). Needs Xcode and XcodeGen; signs with Apple Development team `N6B77Y36J5`.
`--shot-open` / `--shot-rail` freeze the edge with sample state for screenshots; add `--mode relax` or `--ends-in 3` to catch a mode or the finish flash.

Tide never launches Spotify on its own. Allow it under **System Settings → Privacy & Security → Automation** when asked.

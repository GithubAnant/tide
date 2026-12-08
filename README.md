# Tide

A focus companion for macOS 15+ that lives on the edge of your screen: a black sliver welded to the bezel that becomes your timer and your music.

- **Edge:** idle, it folds to a thin pill. Hover the edge for rings (timer, pomodoro cycle, track); hover a ring for its card; click to open the full panel; drag the rail to slide it along the edge. A finished session flashes the outline green.
- **Menu bar:** the same panel from a menu bar item instead. Switch homes from the `…` menu or right-click.
- **Modes:** Focus (pomodoro), Relax, Sleep, Meditate with their activities, after Brain.fm's structure. Spotify playlists stand in for its audio; paste your own per activity in Settings.
- **Spotify:** play/pause, skip, seek, shuffle, repeat, volume, artwork. Starting focus plays the activity playlist, breaks pause it, sleep fades out.

Design lineage: codenotch (side body, rings, cards, springs) and boring.notch (player layout, motion). Logo studies in `Design/logo/`.

## Install

Tide requires macOS 15 or later. Get it from [tide-focus.vercel.app](https://tide-focus.vercel.app). [Download Tide.dmg](https://github.com/GithubAnant/tide/releases/latest/download/Tide.dmg).

1. Open Tide.dmg and drag Tide to Applications.
2. Open Terminal and run:

   ```sh
   xattr -dr com.apple.quarantine /Applications/Tide.app
   ```

   Tide isn’t notarized, so the command clears the macOS quarantine flag for Tide.
3. Open Tide from Applications. Allow Tide to control your music app when macOS asks.

## Build

`make build`, `make run`, `make check` (session state machine self-check). Needs Xcode and XcodeGen; signs with Apple Development team `N6B77Y36J5`.
`--shot-open` / `--shot-rail` freeze the edge with sample state for screenshots; add `--mode relax` or `--ends-in 3` to catch a mode or the finish flash.

Tide never launches Spotify on its own. Allow it under **System Settings → Privacy & Security → Automation** when asked.

## Release

From the commit you want to ship, create and push a version tag. Use a version higher than the latest release.

```sh
git tag vX.Y.Z && git push origin vX.Y.Z
```

GitHub Actions builds and publishes the DMG, ZIP, and Sparkle appcast. To retry an unpublished tag, run the **Release Tide** workflow with that tag.

To package locally with Xcode and XcodeGen, supply a matching Sparkle EdDSA seed through the `SPARKLE_PRIVATE_KEY` environment variable, then run `Scripts/release.sh vX.Y.Z OUTPUT_DIR`.

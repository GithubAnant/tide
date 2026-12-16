<p align="center">
  <img src="Design/logo/app-icon-matte.png" width="128" alt="Tide app icon">
</p>

<h1 align="center">Tide</h1>

<p align="center">
  A focus timer and music player that lives in your notch, on the edge of your screen or in the menu bar.<br>
  macOS 15+
</p>

<p align="center">
  <a href="https://github.com/GithubAnant/tide/releases/latest/download/Tide.dmg"><b>Download Tide.dmg</b></a>
  ·
  <a href="https://tide.anants.studio">tide.anants.studio</a>
  ·
  <a href="https://github.com/GithubAnant/tide/releases">Releases</a>
</p>

<p align="center">
  <img src="site/public/hero.webp" alt="Tide open in the MacBook notch">
</p>

## What it does

<table>
  <tr>
    <td width="50%"><img src="site/public/hero-ui.webp" alt="Tide's notch panel in Focus mode with a countdown ring and the current track"></td>
    <td width="50%"><img src="site/public/notch-music.webp" alt="Tide's music player in the notch with album art and playback controls"></td>
  </tr>
  <tr>
    <td><b>A timer you can see.</b> A ring counts down the session, with the time it ends and +2, +5 and +10 minute buttons.</td>
    <td><b>Your music, right there.</b> Play, pause, skip, seek, shuffle and volume for Spotify, Apple Music, YouTube Music, or whatever is playing in any app.</td>
  </tr>
  <tr>
    <td><img src="site/public/edge-rail.webp" alt="Tide's slim rail on the screen edge with a Focus round card"></td>
    <td><img src="site/public/edge-focus.webp" alt="Tide's panel open on the screen edge with the Focus timer and current track"></td>
  </tr>
  <tr>
    <td><b>Glance at the rail.</b> On the screen edge, hover for rings: timer, pomodoro cycle and track. Hover a ring for its card.</td>
    <td><b>A mix for every mode.</b> Focus, Relax, Sleep and Meditate each start their own playlist. Breaks pause it, sleep fades it out.</td>
  </tr>
</table>

- **Three homes.** The notch (default), the left or right screen edge, or the menu bar. The edge follows the display you're working on and can be dragged to either side.
- **Music from anywhere.** Pick Spotify, Apple Music or YouTube Music, or choose **All Apps** to follow the system's Now Playing, like boring.notch.
- **Stays out of the way.** A finished session flashes the outline green. Updates install through Sparkle, never mid-session.

## Install

Tide requires macOS 15 or later. [Download Tide.dmg](https://github.com/GithubAnant/tide/releases/latest/download/Tide.dmg).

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

## Credits

Design lineage: codenotch (side body, rings, cards, springs) and boring.notch (player layout, motion). System Now Playing uses [mediaremote-adapter](https://github.com/ungive/mediaremote-adapter) (BSD-3-Clause, `Vendor/mediaremote-adapter/LICENSE`). Logo studies live in `Design/logo/`.

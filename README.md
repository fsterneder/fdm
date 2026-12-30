# fdm

A compact macOS metronome with round beat lights, tap tempo, subdivisions, gap practice, five sounds, and IDE/Vim themes.

<img src="docs/images/fdm.svg" alt="Dracula interface preview" width="396">

<img src="docs/images/widget.svg" alt="Compact widget preview" width="306">

## Build and run

Requires macOS 13+ and Apple Command Line Tools with Swift 5.9+. Full Xcode is optional.
The packaged build targets Apple Silicon. Local builds target the architecture of the build Mac.

```sh
xcode-select --install
bash scripts/build.sh
open dist/fdm.app
```

For a public download, set `FDM_SIGNING_IDENTITY` to a Developer ID Application
identity and `FDM_NOTARY_PROFILE` to a stored `notarytool` keychain profile
before running the build script. The script staples the notarization ticket
before creating the release ZIP.

Set the release in [VERSION](VERSION) and increment [BUILD_NUMBER](BUILD_NUMBER) for each build you distribute. Commit both files and [CHANGELOG.md](CHANGELOG.md) with every new version. See the [release checklist](TODO.md#manual-checklist-for-every-release).

## Tests

Apple Command Line Tools can build the app and run the C transport suite. The Swift tests use XCTest and require full Xcode selected as the developer directory.

```sh
bash scripts/test-transport.sh
bash scripts/test-transport.sh thread
bash scripts/test-transport.sh address,undefined
swift test
```

## Controls

- **BPM / subdivision / gap:** drag up/down. Gap cycles Off, 1, 2, 4, Random audible bars.
- **Beat lights:** drag up or down anywhere on the main window’s beat row to change beats per bar (1–7).
- **Right column:** Widget, Settings, Accent, Mute, and Start/Stop.
- **Settings:** tap **TAP TEMPO** in time to set the tempo. Its border flashes on each tap and the current BPM appears below the label. Gap Length (1–8 bars), Sound, Theme, and volume are also here.
- **Space:** Start/Stop. **T:** tap. **M:** mute. **A:** accent.
- **↑/↓:** tempo ±1. **←/→:** tempo ±10. **Shift + ↑/↓:** gap. **Shift + ←/→:** previous/next sound. Shift shortcuts work only in the main window.
- **Tab or &#92;:** switch to the floating widget.

VoiceOver can adjust tempo, subdivision, gap, and beats per bar. While Settings is open, T still taps the tempo. Tab, Space, and the arrow keys stay with the focused controls. Shortcuts pause during drags.

Completed beats stay filled. With Accent enabled, the first indicator keeps the solid Play accent, including while active; other active beats use the current-beat color. Beat-count and accent edits appear immediately; their audio changes follow the boundaries below. The widget shows read-only BPM and beat progress, with a flat expand control. The always-visible speaker button toggles mute; it shows a slash when muted. Silent gap bars keep the normal theme colors, with current and completed beats filled on the lower half, including accented beats.

Tempo, sound, accent, and subdivision changes take effect on the next beat. Beats per bar and gap changes take effect on the next bar, without restarting playback.

Subdivision includes **1/1** (one click every four beats) and **1/2** (every two), followed by 1/4, 1/8, triplets, and 1/16. Beat lights always advance on every beat.

If an output change interrupts playback or the Mac sleeps, fdm restarts on a fresh downbeat when the output returns. Stop cancels a pending restart. If the device is unavailable, choose an output and press Play again.

## Gap practice

Play 1, 2, or 4 audible bars, then 1–8 silent bars. **Random** chooses a fresh audible run length each cycle. The Gap value always shows the selected interval; the dot row shows progress through audible and silent bars.

When Gap is on, small neutral dots below the beats show the bar sequence: current brightest, audible softer, silent faint. Random keeps its audible run hidden, then shows progress through the silent bars.

Existing beat-based gap lengths round up to whole bars. Accent is independent of meter. Closing the main window quits the app.

The Dock icon follows the selected theme; Finder uses Default. Homebrew installation is not published yet. See [CHANGELOG.md](CHANGELOG.md) and [theme palette sources](docs/themes.md).

## License

fdm is licensed under the [BSD Zero Clause License (0BSD)](LICENSE).

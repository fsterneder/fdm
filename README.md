# fdm

A compact, zero-dependency macOS metronome with round beat lights, tap tempo, subdivisions, gap practice, five synthesized sounds, a floating widget, and 12 IDE/Vim themes.

<img src="docs/images/fdm.svg" alt="Dracula interface preview" width="396">

<img src="docs/images/widget.svg" alt="Compact widget preview" width="306">

## Highlights

- **Real-time C11 audio core:** Lock-free, sample-accurate click synthesis with zero bundled audio files and zero third-party dependencies.
- **Seamless live edits:** Tempo, subdivision, sound, and accent changes apply on the next beat; meter and gap changes apply on the next bar without restarting playback.
- **Gap practice:** Alternate 1, 2, 4, or random audible bars with 1–8 silent bars to train internal time.
- **Compact floating widget:** Stays above other apps and across Spaces, remembers its position across launches, and automatically moves back onto a visible display if a monitor disconnects.
- **12 editor themes:** Adapts the main window, widget, and live Dock icon to classic IDE/Vim palettes (Finder keeps the Default icon). See [theme palette sources](docs/themes.md).
- **Accessible by design:** Full VoiceOver support for tempo, subdivision, gap, and beats per bar.

## Controls

### Mouse and drag

- **BPM (`30–252`), Note, Gap:** Drag up or down on any metric column.
- **Beats per bar (`1–7`):** Drag up or down anywhere on the main window's beat row.
- **Right column:** Widget mode, Settings, First-beat Accent, Mute, and Start/Stop.
- **Settings popover:** **TAP TEMPO** button (flashes on every tap and shows live BPM), **Gap Length** (`1–8` bars), **Sound** (`Click`, `Wood`, `Bright`, `Clave`, `Soft Pulse`), **Theme**, and **Volume**.
- **Floating widget:** Drag the background to reposition, click the speaker to mute/unmute, or click expand to return to the main window.

### Keyboard shortcuts

| Key | Action | Scope |
|---|---|---|
| `Space` | Start / Stop | Main & widget |
| `T` | Tap tempo | Main, widget, & Settings |
| `M` | Mute / Unmute | Main & widget |
| `A` | First-beat accent on / off | Main & widget |
| `↑` / `↓` | Tempo ±1 BPM | Main & widget |
| `←` / `→` | Tempo ±10 BPM | Main & widget |
| `Shift + ↑` / `↓` | Increase / decrease Gap | Main window only |
| `Shift + ←` / `→` | Previous / next sound | Main window only |
| `Tab` or `\` | Toggle floating widget | Main & widget |

While **Settings** is open, `T` still taps the tempo while `Tab`, `Space`, and arrow keys stay with focused controls. Shortcuts pause automatically during value drags. Closing the main window quits the app.

## Playback and visual behavior

- **Beat lights:** Completed beats stay filled. With Accent enabled, beat 1 uses the solid Play accent (including while active) and other active beats use the current-beat color. Beat-count and accent edits preview immediately while audio commits cleanly on the next boundary.
- **Note values:** Custom vector note glyphs for whole (`1/1`, one click every four beats), half (`1/2`, every two beats), quarter (`1/4`), beamed eighth (`1/8`), beamed triplet (`1/8T`), and beamed sixteenth (`1/16`). Beat lights always advance on every beat.
- **Gap practice:** Cycles `Off`, `1`, `2`, `4`, or `Random` audible bars followed by `1–8` silent bars. Small neutral dots below the beat row show bar progress (brightest: current, softer: audible, faint: silent). `Random` chooses a fresh run length each cycle while keeping the audible length hidden until the silent bars begin. In the widget, silent-bar beats half-fill from the bottom in normal theme colors.
- **Output changes and sleep:** If switching audio outputs or sleeping the Mac interrupts active playback, `fdm` resumes on a fresh downbeat once the output settles. Pressing Stop cancels a pending restart.

## Build and run

Requires **macOS 13+** and Apple Command Line Tools with **Swift 5.9+**. Full Xcode is optional for building and running the C transport tests, and required for `swift test` (`XCTest`). Packaged builds target Apple Silicon; local builds target your Mac's architecture.

```sh
xcode-select --install
bash scripts/build.sh
open dist/fdm.app
```

## Tests

```sh
bash scripts/test-transport.sh
bash scripts/test-transport.sh thread
bash scripts/test-transport.sh address,undefined
swift test -Xswiftc -strict-concurrency=complete
```

## Releases and signing

For signed and notarized direct downloads, set `FDM_SIGNING_IDENTITY` (Developer ID Application identity) and `FDM_NOTARY_PROFILE` (stored `notarytool` keychain profile) before running `bash scripts/build.sh`. The script staples and validates the notarization ticket before zipping `dist/fdm-<version>.zip`.

Set the version in [VERSION](VERSION) and increment [BUILD_NUMBER](BUILD_NUMBER) for every distributed build. **Commit changes to Git after every new version**, including updates to [VERSION](VERSION), [BUILD_NUMBER](BUILD_NUMBER), and [CHANGELOG.md](CHANGELOG.md). Pushing a matching `v<version>` tag triggers the GitHub Release workflow (`.github/workflows/release.yml`), which builds the archive and generates a Homebrew cask via `scripts/make-cask.sh`. See the [release checklist](TODO.md#manual-checklist-for-every-release).

Homebrew installation is not published yet. See [CHANGELOG.md](CHANGELOG.md) for full version history.

## License

`fdm` is licensed under the [BSD Zero Clause License (0BSD)](LICENSE).

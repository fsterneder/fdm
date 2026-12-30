# fdm

A minimalist macOS metronome built around gap practice.

Native, zero-dependency, and focused on internal time: drop into 1–8 silent bars on a fixed or hidden random schedule, follow calm round beat lights and custom vector note glyphs, or shrink into an always-on-top widget over your sheet music or DAW.

<img src="docs/images/fdm.svg" alt="fdm main window in Dracula theme during an audible gap cycle" width="468">

<img src="docs/images/widget.svg" alt="fdm floating widget in Solarized Light theme during a silent gap bar" width="306">

## Why fdm

- **Gap-oriented by design:** Gap practice sits right on the main readout beside BPM and Note—never buried in a submenu. Alternate `1`, `2`, or `4` audible bars (or a hidden **Random** run) with `1–8` silent bars to test and strengthen your internal clock.
- **Minimalist interface:** Calm, distraction-free layout with equal-span beat lights (`1–7` beats), custom engraved vector note glyphs (`1/1` through `1/16`), direct vertical dragging on every control, 12 IDE/Vim themes with a matching live Dock icon, and a compact floating widget that remembers its position across launches.
- **Native macOS audio:** Built with SwiftUI, AppKit, and a lock-free C11 real-time audio engine—zero third-party dependencies, zero bundled audio assets, five mathematically synthesized click voices, live beat/bar-aligned edits without restarting, and automatic recovery after output switches or sleep.

## Gap practice

Gap practice is at the core of `fdm`:

- **Audible run (`GAP` on the main readout):** Drag up or down (or press `Shift + ↑/↓`) to choose `Off`, `1`, `2`, `4`, or **Random** audible bars.
- **Silent length (`GAP LENGTH` in Settings):** Choose `1–8` silent bars per cycle.
- **Bar-sequence dots:** Neutral dots below the beat row show where you are in the cycle—brightest for the current bar, softer for audible bars, faint for silent bars. **Random** chooses a fresh run of `1`, `2`, or `4` audible bars each cycle while keeping that run hidden behind a shuffle icon until the silent bars begin.
- **Silent-bar visual cue in the widget:** During silent gap bars, completed and current widget beat lights half-fill from the bottom in normal theme colors (including accented beat 1) so silence is unmistakable without jarring color flashes.
- **Uninterrupted edits:** Changing tempo, note value, sound, or accent takes effect on the next beat; changing beats per bar or gap settings takes effect cleanly on the next bar without restarting playback.

## Controls

### Mouse and drag

- **BPM (`30–252`), Note, Gap:** Drag up or down on any metric column.
- **Beats per bar (`1–7`):** Drag up or down anywhere on the main window's beat row.
- **Right column:** Widget mode, Settings, First-beat Accent, Mute, and Start/Stop.
- **Settings popover:** **TAP TEMPO** (flashes on each tap with live BPM), **Gap Length** (`1–8` bars), **Sound** (`Click`, `Wood`, `Bright`, `Clave`, `Soft Pulse`), **Theme**, and **Volume**.
- **Floating widget:** Drag the background to move (position persists across launches and snaps onto a visible screen if a display disconnects), click the speaker to mute/unmute, or click expand to return to the main window.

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

While **Settings** is open, `T` still taps the tempo while `Tab`, `Space`, and arrow keys stay with focused controls. Shortcuts pause during drags. VoiceOver can adjust tempo, note value, gap, and beats per bar. Closing the main window quits the app.

## Note values and themes

- **Vector note glyphs:** Whole (`1/1`, one click every four beats), half (`1/2`, every two beats), quarter (`1/4`), beamed eighth (`1/8`), beamed triplet (`1/8T`), and beamed sixteenth (`1/16`). Beat lights always advance on every beat.
- **12 IDE/Vim themes:** Default, Blue, Desert, Dracula, Everforest, Gruvbox, Nord, PaperColor Light, Peachpuff, Solarized Light, Tokyo Night, and Zenwritten. The Dock icon updates live to match the active theme while Finder keeps Default. See [theme palette sources](docs/themes.md).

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

For signed and notarized direct downloads, set `FDM_SIGNING_IDENTITY` (Developer ID Application identity) and `FDM_NOTARY_PROFILE` (stored `notarytool` keychain profile) before running `bash scripts/build.sh`. The script staples and validates the notarization ticket before creating `dist/fdm-<version>.zip`.

Set the version in [VERSION](VERSION) and increment [BUILD_NUMBER](BUILD_NUMBER) for every distributed build. **Commit changes to Git after every new version**, including updates to [VERSION](VERSION), [BUILD_NUMBER](BUILD_NUMBER), and [CHANGELOG.md](CHANGELOG.md). Pushing a matching `v<version>` tag triggers `.github/workflows/release.yml`, which builds the release archive and generates a Homebrew cask via `scripts/make-cask.sh`. See the [release checklist](TODO.md#manual-checklist-for-every-release).

Homebrew installation is not published yet. See [CHANGELOG.md](CHANGELOG.md) for full version history.

## License

`fdm` is licensed under the [BSD Zero Clause License (0BSD)](LICENSE).

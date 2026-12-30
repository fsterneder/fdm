# fdm roadmap

Active plan starting at 1.5.0 (skipping 1.4). Completed 1.1.1–1.3.0 work is recorded in [CHANGELOG.md](CHANGELOG.md).

## 1.5.0 — Main window visual balance

Keep the unified right-hand control column and focus strictly on main-window spacing, equal-span beats, and optically balanced metrics.

- [x] Unify the beat-row width at `360 pt` so **4, 5, 6, and 7 beats all occupy the exact same horizontal span** (4 beats: `72 pt` circles / `24 pt` gap; 5 beats: `~61 pt` / `14 pt`; 6 beats: `50 pt` / `12 pt`; 7 beats: `~43 pt` / `10 pt`; 1–3 beats stay `72 pt` centered).
- [x] Align the three metric columns evenly across that same `360 pt` span (`3 × 120 pt`) and balance their optical height (~`46–48 pt`) so all three feel equally dominant: `BPM` `60 pt` regular, `SUBDIVISION` `52 pt` regular, numeric `GAP` `60 pt` regular, `shuffle` `52 pt` regular, and `circle.slash` (Gap off) `36 pt` light so it holds the column while staying quietly inactive.
- [x] Tighten the metric value box (`94 pt` → `72 pt`, `4 pt` gap to `14 pt` caption) so `BPM / SUBDIVISION / GAP` sit close under their values with a clear `26 pt` break above the `72 pt` beat row (`188 pt` combined).
- [x] Match the unified right control column to that exact `188 pt` height (`5 × 32 pt` buttons with `7 pt` spacing, top-aligned so Play aligns with the beat-row bottom instead of dipping into the gap-dot slot).
- [x] Balance outer margins (`28 pt` left, `24 pt` readout-to-rail, `20 pt` right → `~28 / 33 / 29 pt` visual margins; `20 pt` top, `14 + 8 pt` gap-dot slot, `18 pt` bottom → `468 × 248 pt` content) and update [docs/images/fdm.svg](docs/images/fdm.svg) to match.
- [x] Visually verify 1–7 beats, 2- and 3-digit BPMs, all 6 subdivisions, Gap Off/1/2/4/Random, and light/dark themes; update [VERSION](VERSION) (`1.5.0`), [BUILD_NUMBER](BUILD_NUMBER) (`54`), and [CHANGELOG.md](CHANGELOG.md), build, and commit.

## 1.6.0 — On-device verification and audio sync

- [ ] Push pending commits to `origin/main` and confirm GitHub Actions passes all jobs: `transport` (Thread Sanitizer and Address/Undefined Behavior Sanitizer) and `build` (full Xcode `swift test` and packaged release artifact).
- [ ] Test switching among built-in speakers, wired/USB audio, and Bluetooth during playback and while stopped—including Control Center / System Settings default-output switches, device disconnection, sample-rate changes, sleep/wake, and repeated switches. Confirm the `!engine.isRunning` guard in [ContinuousAudio.swift](Sources/Metronom/ContinuousAudio.swift) reliably triggers recovery, with no duplicate clicks, frozen lights, or silent playback while Stop is shown.
- [ ] Measure click-to-light offset on built-in, wired/USB, and Bluetooth outputs (recording device, sample rate, BPM, and observed offset). Compare render timestamps and `outputNode.presentationLatency` before applying any correction, and ensure any change improves high-latency outputs without delaying already synchronized ones. *(1.3.0 baseline: muted built-in 44.1 kHz / 120 BPM probe reported 1.54 ms device latency; physical offset unmeasured.)*
- [ ] Listen to VoiceOver announce all six subdivisions on a Mac with speech enabled.
- [ ] Verify widget hide and minimize, click the Dock icon after hiding or minimizing in each mode, confirm only the active window returns, and check the themed Dock icon and default Finder icon.

## 1.7.0 — Polish, maintainability, and distribution

- [ ] Persist the floating widget's position across launches in `UserDefaults`, validated through `WindowModes.replacementOrigin` so it always opens on a visible screen (falling back to the main window's top-left when an external display is gone).
- [ ] Verify Swift strict concurrency cleanliness (`-strict-concurrency=complete`) across `TempoCore` and `Metronom` to keep the codebase Swift 6-ready, and clean up minor indentation on `.disabled(model.isDraggingValue)` in [TempoWidget.swift](Sources/Metronom/TempoWidget.swift).
- [ ] Compare the 60 Hz display timer with display-linked updates only if real 60 Hz / 120 Hz checks show visible jitter without hurting idle or active energy scores. *(1.3.0 baseline at 70 BPM muted: 4.5% CPU / 4.7 POWER in main window, 3.1% CPU / 3.3 POWER in widget, returning to zero after Stop.)*
- [ ] Verify signed + notarized release packaging with `FDM_SIGNING_IDENTITY` and `FDM_NOTARY_PROFILE` in [scripts/build.sh](scripts/build.sh), test the generated cask from [scripts/make-cask.sh](scripts/make-cask.sh), and optionally add a tagged GitHub Release workflow / publish Homebrew installation (updating [README.md](README.md) once live).

## Manual checklist for every release

Use a fresh copy for each release candidate. Record the build number, macOS version, devices tested, and any skipped checks.

- [ ] Run the C transport suite and Swift tests. Build the candidate with `bash scripts/build.sh`.
- [ ] Unzip the candidate into a clean folder and launch that copy. Verify the app version, build number, archive name, icon, and signature. For a notarized build, validate the stapled ticket.
- [ ] Upgrade from the previous release with nondefault settings. Confirm tempo, beats, subdivision, accent, gaps, voice, theme, mute, and volume survive relaunch.
- [ ] Drag on a light and between lights from 1 to 7 beats and back during audible and silent bars. Check immediate visual feedback and next-bar audio changes.
- [ ] Tap using the Settings button and T. Check the border flash, matching BPM displays, and a fresh tempo after a pause.
- [ ] Try fixed and random gaps, switch to the widget and back, and verify mute, accent, keyboard shortcuts, and VoiceOver adjustments. Hide (`Cmd+H`), minimize, and click the Dock icon in both modes to confirm the active window restores without spawning a second window.
- [ ] Switch and disconnect outputs, then sleep and wake the Mac. Verify playback state, click timing, and beat-light alignment. Stop and confirm idle CPU usage returns to baseline.

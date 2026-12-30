# fdm roadmap

The changes through 1.3.0 preserve the current interface and improve playback reliability, test coverage, and packaging. Open items track remaining verification and work that depends on measurements.

## 1.1.1 — Tests, cleanup, and packaging

### Test the code the app runs

- [x] Cover all six `Subdivision` options, their order, labels, spoken descriptions, and fallback for invalid saved values. Check singular wording for one click per beat.
- [x] Exercise `ValueScrubber` directly for BPM and beats. Check small drags, both limits, and immediate reversal after reaching a limit.
- [x] Test beat-count changes during audible and silent bars. Verify the next-bar transition and uninterrupted gap cycle in C. Check immediate light feedback in the manual checklist.
- [x] Test preference restoration with isolated defaults. Cover legacy theme names, the old No Accent setting, one-beat meters, beat-to-bar gap migration, invalid values, and restoring volume after mute.
- [x] Check duration, finite samples, peak levels, and accent ordering for all five voices at 44.1 and 48 kHz. Keep the clean-ending checks for Clave and Soft Pulse.
- [x] Run [the C transport tests](Tests/RealtimeAudioTests/transport_test.c) in separate CI jobs for Thread Sanitizer and Address Sanitizer with Undefined Behavior Sanitizer.

### Remove obsolete code without losing coverage

- [x] Remove `Tempo.isValidDraft`, `Tempo.fromText`, and the old text-entry tests. Replace `TempoScrubber` tests with the direct drag tests above before retiring the wrapper.
- [x] Move useful timing, gap, and accent assertions to the C transport tests. Check coverage of odd meters, sparse clicks, random gaps, and live edits before deleting the duplicate Swift logic.
- [x] Remove `Tempo.frames`, `GapCycle.label`, `GapCycle.isSilent`, `GapCycle.silentBarsRemaining`, `GapSequence`, and `BeatPattern.soundKind` once their callers are gone. Keep preference migration tests and use an independent duration calculation in the voice tests.
- [x] Remove unused `Metronome` properties `beatNumber`, `playbackBeats`, and `playbackAccent`. Replace the flat gradients in Settings and the widget with `palette.background`, then remove `bodyColors`.

### Package and document the release

- [x] Build in a fresh staging directory in [build.sh](scripts/build.sh). Verify the new app before replacing the previous build. Confirm a file left in an old bundle cannot enter the new ZIP.
- [x] Keep the temporary PNG used to generate the icon in [make-icon.swift](scripts/make-icon.swift). Ship only `AppIcon.icns` in the bundle and verify its format.
- [x] Track an explicit, increasing `CFBundleVersion` alongside [VERSION](VERSION). Read both files directly, independent of Git history.
- [x] Add `LSApplicationCategoryType` (`public.app-category.music`) and `NSHumanReadableCopyright` to the generated Info.plist.
- [x] Document `bash scripts/test-transport.sh` and `swift test` in the [README](README.md). Distinguish the Command Line Tools build and C test setup from the full Xcode setup for XCTest.
- [x] Document all 12 palettes in [the theme notes](docs/themes.md), identifying original palettes and linking upstream sources where applicable. Remove `docs/images/fdm-3.png` after confirming it has no remaining references.

## 1.2.0 — Audio reliability, synchronization, and sound

### High priority

- [x] Handle `AVAudioEngineConfigurationChange` in [ContinuousAudio.swift](Sources/Metronom/ContinuousAudio.swift). Recover only if playback was active. Respect Stop during recovery, discard stale beat events, and show a stopped state with a useful error if restart fails.
- [ ] Test switching among built-in speakers, wired or USB audio, and Bluetooth during playback and while stopped. Include device disconnection, sample-rate changes, sleep and wake, and repeated switches. Check for duplicate clicks, frozen lights, and silent playback with Stop still showing.
- [ ] Measure the offset between audible clicks and beat lights on each output. Record the device, sample rate, BPM, and observed offset. Compare the render timestamp and reported latency before applying any correction. Verify that a fix improves affected outputs without delaying already synchronized ones.

A muted probe on the built-in output (44.1 kHz, 120 BPM) reported 1.54 ms of device latency and resumed on beat one after each of three simulated configuration changes. Physical click-to-light offset remains unmeasured.

### Sound and resource use

- [x] Handle engine creation and sample-loading failures without crashing. Use `UInt32(clamping:)` in `PlaybackConfiguration.raw` so negative values cannot trap. Test a failed start followed by a successful retry.
- [x] Stop playback cleanly in `applicationWillTerminate` so quitting via `Cmd+Q` or the menu bar ends audio and sleep assertions just like closing the main window.
- [x] Add short fades to Click, Wood, and Bright. Extend the zero-ending tests to all voices and compare the samples at 120 BPM and at 252 BPM with sixteenths.
- [x] Measure CPU usage and energy impact before, during, and after playback in both window modes. Check for timers or display updates that keep running after Stop.

## 1.3.0 — Accessibility and internal organization

- [x] Add VoiceOver increment and decrement actions to Subdivision in [InstrumentReadout.swift](Sources/Metronom/InstrumentReadout.swift). Verify all six choices, both bounds, and the accessibility value after each adjustment.
- [ ] Listen to VoiceOver announce each subdivision on a Mac with speech enabled.
- [x] Make keyboard handling consistent across menu commands and the local event monitor. Check that holding T produces one tap per press, Tab and backslash toggle once, and shortcuts respect drags and Settings focus.
- [x] Split [MetronomApp.swift](Sources/Metronom/MetronomApp.swift) in small, behavior-preserving steps. Start with the model and persistence, then themes, Settings and dropdowns, main view, widget, and window management. Keep app startup and commands in the entry point.
- [x] Rename `editingTempo` to `isDraggingValue`, replace numeric key codes with named constants, and remove observers and monitors when their owner is torn down.
- [x] Keep the floating widget on-screen when switching to widget mode after an external display is disconnected. Reset its position to the main window's top-left if its saved frame no longer intersects any visible screen.
- [x] Use a single instrument window and restore the active window in `applicationShouldHandleReopen`.
- [ ] Verify widget hide and minimize, then click the Dock icon after hiding or minimizing in each mode. Confirm that only the active window returns. Check the themed Dock icon and the default Finder icon.

### Lower priority, as evidence warrants

- [ ] Compare the 60 Hz timer with display-linked updates only if measurements show visible jitter. Check 60 Hz and 120 Hz displays and compare energy use.
- [x] Document which C API pointers must be valid. Add guards and tests where a caller can supply a null pointer and recovery is meaningful.
- [x] Check that Swift and C agree on 30–252 BPM, 1–7 beats, 1–8 gap bars, and five voices. Prefer boundary tests if sharing constants would couple otherwise independent targets.
- [x] Review legacy file and type names as those files change. Preserve the `app.metronom.desktop` bundle identifier and saved preference keys.

## 1.3.0 verification — build 53

- On macOS 15.8.4 (Apple silicon), all 19 C scenarios passed normally, under Thread Sanitizer, and under Address Sanitizer with Undefined Behavior Sanitizer. The Command Line Tools lack XCTest, so the 27 Swift tests ran through a temporary Swift Testing adapter. Run the unchanged XCTest suite with full Xcode in CI.
- Verified the ZIP, ad hoc signature, version, build, and bundled icon. Launched the unpacked app and checked saved settings, beat drags during audible and silent bars, fixed and random gaps, tap tempo, shortcuts, both window modes, and accessibility adjustments across all six subdivisions. Main window hide and minimize worked. Display removal was simulated.
- With playback muted at 70 BPM, four beats and eighth notes, median CPU usage in short samples was 4.5% in the main window and 3.1% in the widget. Median `top` POWER scores were 4.7 and 3.3 respectively. Both measures returned to zero after Stop from a baseline near zero. The display timer remains at 60 Hz pending evidence of jitter.

## Manual checklist for every release

Use a fresh copy for each release candidate. Record the build number, macOS version, devices tested, and any skipped checks.

- [ ] Run the C transport suite and Swift tests. Build the candidate with `bash scripts/build.sh`.
- [ ] Unzip the candidate into a clean folder and launch that copy. Verify the app version, build number, archive name, icon, and signature. For a notarized build, validate the stapled ticket.
- [ ] Upgrade from the previous release with nondefault settings. Confirm tempo, beats, subdivision, accent, gaps, voice, theme, mute, and volume survive relaunch.
- [ ] Drag on a light and between lights from 1 to 7 beats and back during audible and silent bars. Check immediate visual feedback and next-bar audio changes.
- [ ] Tap using the Settings button and T. Check the border flash, matching BPM displays, and a fresh tempo after a pause.
- [ ] Try fixed and random gaps, switch to the widget and back, and verify mute, accent, keyboard shortcuts, and VoiceOver adjustments. Hide (`Cmd+H`), minimize, and click the Dock icon in both modes to confirm the active window restores without spawning a second window.
- [ ] Switch and disconnect outputs, then sleep and wake the Mac. Verify playback state, click timing, and beat-light alignment. Stop and confirm idle CPU usage returns to baseline.

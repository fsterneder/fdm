# fdm TODO

All code items through `1.6.0` are complete and recorded in [CHANGELOG.md](CHANGELOG.md). Only on-device, evidence-gated, and release-credential checks remain.

## Open verification (1.6.0)

- [ ] Push `1.1.1`–`1.6.0` to `origin/main` and confirm GitHub Actions passes `transport` (TSan, ASan+UBSan) and `build` (full Xcode `swift test -Xswiftc -strict-concurrency=complete`, packaged app, and `make-cask.sh` check).
- [ ] Test output switching across built-in, wired/USB, and Bluetooth (playing and stopped, Control Center / System Settings changes, disconnects, sample-rate changes, sleep/wake), confirming `!engine.isRunning` in [ContinuousAudio.swift](Sources/Metronom/ContinuousAudio.swift) recovers cleanly with no duplicate clicks, frozen lights, or silent playback.
- [ ] Measure physical click-to-light offset across built-in, USB, and Bluetooth outputs before considering `presentationLatency` compensation. *(1.3.0 muted built-in baseline at 44.1 kHz / 120 BPM: 1.54 ms reported device latency.)*
- [ ] Listen to VoiceOver announce all six subdivisions with speech enabled.
- [ ] Verify widget hide, minimize, position persistence across relaunch, Dock-icon reopen in both modes, and themed Dock vs. default Finder icons.
- [ ] Evaluate display-link updates vs. the 60 Hz timer only if real 60 Hz / 120 Hz checks show visible jitter without raising energy use. *(1.3.0 muted 70 BPM baseline: 4.5% CPU / 4.7 POWER main, 3.1% / 3.3 widget, 0 idle.)*
- [ ] Verify Developer ID signing + notarization (`FDM_SIGNING_IDENTITY` / `FDM_NOTARY_PROFILE`), tag `v1.6.0` to run [.github/workflows/release.yml](.github/workflows/release.yml), and update [README.md](README.md) once Homebrew installation is live.

## Manual checklist for every release

Use a fresh copy for each release candidate. Record the build number, macOS version, devices tested, and any skipped checks.

- [ ] Run the C transport suite and Swift tests. Build the candidate with `bash scripts/build.sh`.
- [ ] Unzip the candidate into a clean folder and launch that copy. Verify the app version, build number, archive name, icon, and signature. For a notarized build, validate the stapled ticket.
- [ ] Upgrade from the previous release with nondefault settings. Confirm tempo, beats, subdivision, accent, gaps, voice, theme, mute, volume, and widget position survive relaunch.
- [ ] Drag on a light and between lights from 1 to 7 beats and back during audible and silent bars. Check immediate visual feedback and next-bar audio changes.
- [ ] Tap using the Settings button and T. Check the border flash, matching BPM displays, and a fresh tempo after a pause.
- [ ] Try fixed and random gaps, switch to the widget and back, and verify mute, accent, keyboard shortcuts, and VoiceOver adjustments. Hide (`Cmd+H`), minimize, and click the Dock icon in both modes to confirm the active window restores without spawning a second window.
- [ ] Switch and disconnect outputs, then sleep and wake the Mac. Verify playback state, click timing, and beat-light alignment. Stop and confirm idle CPU usage returns to baseline.

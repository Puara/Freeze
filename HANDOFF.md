# Handoff: Puara processes for Freeze (2026-12-19)

This file moves a Claude Code session from the desktop to the laptop. Delete it once you have read it.

## Goal

Edu wants the Freeze score to detect its gestures with Puara processes. Two JavaScript scripts do it now (`score/src/gestures/jab3d.qml` and `score/src/gestures/drop.qml`). The conductor (`score/src/conductor.qml`) stays in JavaScript, since it holds the logic of the sections.

## Pull requests

| PR | Content | State |
|---|---|---|
| Puara/puara-gestures#155 | New `Sweep` class, tests, `docs/sweep.md` (Sweep compared with Jab) | Merged into `development` as d5e114a. Release 1.1.1 on `main` contains the fix of `Spin` for clang 19 (#157). |
| ossia/score-addon-puara#82 | Jab, Jab 2D and Jab 3D with event outputs, window, min interval and a float threshold. New Sweep process. | Merged by jcelerier on master (eb14488), with the comment "looks good!" |
| ossia/score-addon-puara#83 | Processes for the 19 classes of puara-gestures that score did not have | Open, ready for review. Head cae9c59, 3 commits. CI: 56 checks pass, 2 fail for reasons outside the addon (see below). |

The maintainer merges by rebasing, so a PR stacked on another one needs a rebase after the first one lands. I did this for #83 on 2026-12-18.

### CI failures outside the addon

Both failures also appear on Renovate PR #81, and nobody has reported them to the score maintainers yet:

- JIT Windows continuous: the nightly score build crashes at its own startup (`Gfx::Settings::Model::Model`), before it compiles the addon.
- SDK Windows 3.9.0: `fetch-sdk.sh` calls `unzip`, which the current Windows runner does not have.

## Next step: replace the JavaScript in Freeze

This step has not started. It needs a score build that ships the addon at eb14488 or later. I have not checked which score build will include it. Score 3.9.1 bundles an older Puara addon with the same UUIDs (Jab without events, no Sweep), so a document made with the new processes needs the new build to load correctly.

`score/src/build.js` creates the gestures with `script(engine, "gestures/jab3d.qml", ...)` (lines 114 to 116). The new version would create the Puara processes by UUID and keep the same cables to the conductor.

### `jab3d.qml` to Jab 3D (UUID 70cf4250-d66e-4a78-824f-4b51fb3d0075)

The port names, ranges and defaults are identical, so the cables and the addresses in `build.js` stay as they are:

| JavaScript | Puara Jab 3D |
|---|---|
| Acceleration 3D | Acceleration 3D |
| Threshold (0 to 50, default 5) | Threshold (0 to 50, default 5) |
| Window (samples) (default 10) | Window (samples) (default 10) |
| Min interval (ms) (default 0) | Min interval (ms) (default 0) |
| Output 3D, Jab X, Jab Y, Jab Z | Output 3D, Jab X, Jab Y, Jab Z |

### `drop.qml` to Sweep (UUID d9904404-d706-420a-9013-9fa618746922)

| JavaScript | Puara Sweep |
|---|---|
| Signal | Input |
| Drop (default 54) | Threshold, set to 54 |
| Window (ms) (default 600) | Window (ms), set to 600 |
| Smoothing (ms) (default 120) | Smoothing (ms), set to 120 |
| Min interval (ms) (default 1500) | Min interval (ms), set to 1500 |
| (always down) | Direction, set to Down |
| Drop (outlet, positive amount) | Sweep (negative value for a drop) |
| Smoothed (outlet) | No equivalent. `build.js` does not connect it. |

The sign does not matter for the conductor: it only checks that a value arrived on `rh descent` (`conductor.qml` line 482). In `build.js`, line 186 connects the outlet named "Drop", which becomes "Sweep".

## State of the desktop

- `/media/Storage/score-addon-puara-feat-missing-gestures`: worktree of #83 (branch `feat/missing-gestures`). Keep it until #83 is merged.
- `/media/Storage/temp/puara-sdk-build` (about 8.5 GB): test SDKs and the score test harness. Edu approved deleting it once #83 is merged. The desktop session watches #83 and deletes it, but only while that session runs. Otherwise, delete it by hand on the desktop.
- Backup branches, to delete when no longer needed: `backup/main-before-push-6541a40` in this repo (state before the push of 2026-12-19) and `backup/missing-gestures-355e14e` in `/media/Storage/score-addon-puara` (state of #83 before the rebase).
- Branches on the fork edumeneses/score-addon-puara: `feat/jab-trigger` (merged as #82) and `feat/missing-gestures` (#83).
- The session running in `/media/Storage/puara-gestures` owns the puara-gestures work. It may delete the `feat/sweep` branch, which nothing needs anymore.
- The Claude memory note of this project is on the desktop only: `~/.claude/projects/-media-Storage-freeze-score/memory/puara-processes-replace-freeze-js.md`.

## Open points

- #83 supersedes ossia/score-addon-puara#11 (Touch Array, by yrevash, credited in the commit). Close #11 once #83 is merged.
- Classes left out of #83, since they are filters or helpers: OneEuro, SchmittTrigger, PeakDetector, Normalizer, Smooth, Discretizer, MapRange, Threshold, Wrap, Unwrap, RollingMinMax, BlobDetector, GyroCalibration and the fusion filters (Madgwick, Mahony, Kalman). PR #12 covers the magnetometer calibration.
- Bugs found in the addon and not fixed: the "Activation Threshold" knob of Shake has no effect. Smoother may ignore a saved Tau or Cutoff when a document loads. Tilt and Gesture Recognizer have a port named "Gyrosocope".
- Not tested: recordings of real sensors (all tests used simulated signals), and the Max, TouchDesigner and Godot versions (CI only builds them).
- Known limits of #83: the Python binding cannot use ports with two, three or four values. In score, Derivative and Ribbon give a velocity that fluctuates when messages come almost as fast as the audio buffers.
- Commit 6541a40 ("update") published two backup files: `backups/README.md.backupclaude` and `score/backups/README.md.backupclaude`. Remove them if they were not meant for the repository.

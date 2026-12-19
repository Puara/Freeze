# Freeze! in ossia score

The first version of the Freeze! electronics ran in SuperCollider ([`modules.sc`](../modules.sc), see the [main README](../README.md) for the piece and its mapping). This folder rebuilds them as an ossia score document, `freeze.score`, with the TimeMachine plug-in for the four spectral-freeze buffers and the Hasegawa plug-in for the virtual-fundamental harmonizer.

The musical plan follows the mapping in the main README (also in `Freeze_elx_summary.docx`, in the shared `Public/Freeze!` folder) and the CIRMMT technical sheet (seven drum microphones on an X-Air 18, stereo output, two gestural controllers).

## Requirements

- ossia score with virtual audio ports and the Puara addon from ossia/score-addon-puara@eb14488 or later (the Sweep process and the event outputs of Jab 3D). The document is built and tested with the edu integration build of 17 December 2026 (upstream `master` and a few open pull requests), which `tools/make.sh` and `tools/test.py` expect at `~/Applications/ossia.score-master-linux-x86_64-edu.AppImage`. Score 3.9.1 bundles an older Puara addon (no Sweep, and a Jab 3D without event outputs), so the gestures do not work in it.
- The [TimeMachine](https://github.com/edumeneses/TimeMachine) VST3 (`avnd_time_machine.vst3`) and the [Hasegawa](https://github.com/edumeneses/Hasegawa) VST3 (`avnd_hasegawa.vst3`) in `~/.vst3`. Hasegawa must come from `main` after 27 November 2026, because older builds number their parameters differently and the harmonizer controls would land on the wrong parameters.
- An audio interface with at least seven inputs in the CIRMMT order: 1 kick, 2 snare, 3 tom 1, 4 tom 2, 5 floor tom, 6 overhead R, 7 overhead L. The master goes out on outputs 1 and 2.
- Two AMIwrists sending OSC to this computer on UDP port 8000. The right hand is `AMIWrist_001` and the left hand is `AMIWrist_002` (see the open questions below).
- Optionally, [puara-server](https://github.com/Puara/puara-server) to rehearse with a phone in place of the wrists (see "Rehearsing with a phone" below).

## Performing

1. Open `freeze.score`, check the audio settings (inputs and outputs above), and press play. Section 1 starts at once.
2. Each section is open-ended. Click the trigger at the end of a section to move to the next one. Section 6 (the coda) ends the piece.
3. `python3 tools/osc_listen.py` prints what the conductor detects and does (jabs, freezes, chokes, partial counts), which helps while calibrating the wrists.

The conductor also listens on UDP port 9000 for a few commands, which a phone (TouchOSC, for instance) or the simulator can send:

| Address | Arguments | Effect |
|---|---|---|
| `/section` | int 0 to 6 | Jump to a section (0 stops everything) |
| `/panic` | none | Unfreeze every buffer, close both harmonizers, reset the gains |
| `/cmd` | `rh jabout`, `rh jabdown`, `rh descent`, `lh jabout`, `lh jabdown` | Stand in for a gesture |
| `/cmd` | `rh elev x`, `rh roll deg` | Set an elevation (from -1 to 1) or a roll angle by hand |
| `/cmd` | `input puara`, `input amiwrist` | Take the gestures from the phone or from the wrists, like the "puara-server" toggle |
| `/cmd` | `phone lh`, `phone rh` | Choose the hand the phone stands for, like a touch on the screen |

### Rehearsing with a phone

One phone running the puara-server player can stand for both hands. Start puara-server with `./scripts/start.sh --port 9002`, because Freeze already listens for its cues on port 9000, and set the touch surface to `columns` (the dashboard's touch-surface panel, or `touch.split: columns` in `config/puara.yaml`). In score, switch on the "puara-server" toggle of the Input process (or send `/cmd input puara`). Touching the left half of the screen makes the phone the left hand, and touching the right half makes it the right hand, until the other half is touched. The right hand is selected at start.

The phone goes through the same gesture processes as the wrists. Its acceleration is divided by 9.81 (puara-server sends m/s², the wrists send g), and its orientation (alpha, beta, gamma) takes the place of yaw, pitch, and roll. The phone uses the axes of the wrists (`cfg.jabOut` and `cfg.jabDown`): held flat with the screen up and its top edge pointing away, a jab out pushes it forward and a jab down drops it. Tilting the top edge up raises the elevation, and tilting the phone sideways sets the roll. While the phone is on, the wrists are ignored, and the hand the phone does not stand for keeps its last elevation and roll.

## Signal flow

All processes live in the Engine interval, which runs for the whole piece next to the section timeline.

| Process | Input | Role |
|---|---|---|
| Kit mix (Mono mix 8) | `audio:/in/1` to `audio:/in/7` | Mixes the seven microphones (one level per microphone) to mono |
| Kit bus (Stereo Mixer) | Kit mix | Puts the mono mix on both channels of the virtual port `audio:/kit` (two inputs panned hard left and hard right) |
| Low tom resonator (Faust) | `audio:/in/5` | Resonant band-pass on the floor tom (90 Hz), source of the sustained bass |
| Time Machine 1 to 4 | `audio:/kit`, `audio:/kit`, resonator, `audio:/kit` | The four freeze buffers (0.5 s window, fully wet, so a buffer is silent until it freezes) |
| Granulator (Faust) | Buffer 2 | Four grain voices with aleatoric durations and pitches and a swell-shrink envelope |
| Hasegawa (bass) | Buffer 3 | Three partials low in the series (ranks 2 to 7) over the transposed low tom |
| Hasegawa (upper) | Buffer 4 | Up to 12 partials high in the series (ranks 13 to 34) |
| Fader 1, 3 and 4 (Gain) | Buffer 1, bass and upper harmonizers | Gains driven by the conductor |
| Master (Faust) | Faders and granulator | Reverb (zita), gain and limiter, to outputs 1 and 2 |
| Input (JavaScript) | `/ypr` of each wrist, the phone orientation and screen region, `/cmd` | The "puara-server" toggle: opens the Spigots of the chosen source and passes its elevation and roll to the conductor |
| Phone accel to g (Arraymap) | `/puara/audience/0/accel` | Divides the phone acceleration by 9.81 |
| Spigots (six) | `/accl` of each wrist, the phone acceleration, the elevation of the right wrist and of the phone | Let one source through to each gesture process, under the control of Input |
| Jab right hand, Jab left hand (Puara Jab 3D) | Spigots: `/accl` of each wrist, or the phone | One event per jab on each axis, with its direction and strength |
| Descent right hand (Puara Sweep) | Spigots: `/ypr` index 1 of the right wrist, or the phone orientation index 1 | One event when the arm drops quickly |
| Conductor (JavaScript) | Gesture events, Input and cues | Section logic and mapping, cabled to every control above |

## Sections and gestures

| Section | Right hand | Left hand | Automatic |
|---|---|---|---|
| 1 Freeze | Jab out freezes buffer 1, jab down chokes it, elevation sets its pitch (centre is the original pitch, one octave up or down at 60 degrees) | | |
| 2 Granulation | As in 1, and elevation also sets the level of buffer 1 (arm lowered is silent) | Jab out freezes buffer 2 (granulator source), jab down chokes it, elevation sets the grain pitch (one octave up or down) | The granulator fades in |
| 3 Fallaway and bass | Jab out freezes buffer 1, a quick descent of the arm starts the fallaway (one octave glide down and decrescendo al niente over 6 s) | Jab out freezes the low tom an octave down and opens three bass partials, jab down stops the bass | The granulator fades out |
| 4 Virtual fundamental | Jab out freezes buffer 4 and opens 5 to 11 upper partials with random ranks, jab down closes them | Jab down stops the bass | The bass transposition jumps every 4 to 9 s among the ratios k/16 (k from 8 to 16) |
| 5 Rotation | Roll sets the number of upper partials from 1 to 12, and returning to 1 draws a new series. Elevation sets the pitch of buffer 1 | As in 2 | Buffer 4 freezes and the granulator returns |
| 6 Coda | | | Every buffer freezes, all layers swell over 20 s, then the master fades out over 30 s |

Each gesture is a separate Puara process in the Engine interval, running a detector from [puara-gestures](https://github.com/Puara/puara-gestures) through the score Puara addon. The two Jab 3D processes read `/accl` (see the firmware notes below) and send the signed strength of a jab, in g, on the outlet of the axis that moved (Jab X, Jab Y, or Jab Z). The Sweep process smooths the elevation of the right wrist (in degrees), watches it in the Down direction, and sends an event when it falls by more than 54 degrees within 600 ms. That event carries the size of the fall as a negative value, and the conductor only checks that it arrived.

A Spigot sits in front of each gesture input, one per source, and both Spigots of a gesture are cabled to the same inlet. A Spigot passes a message only in the tick it arrives, so the Jab 3D window keeps counting sensor samples. We measured that a Mux inlets process sends its output again at every audio tick, which would make the window count ticks.

The detector settings (threshold 1.9 g, a window of 4 samples, 400 ms between two jabs, and the descent values) are the `JAB` and `DESCENT` constants at the top of `src/build.js`, and they show as controls of the gesture processes in score. The conductor maps the events to the music, and the `cfg` block of `src/conductor.qml` holds the axis and sign of "out" and "down" and the elevation and roll ranges. Calibrating means editing these values and running `tools/make.sh` again.

## From SuperCollider to score

| `modules.sc` | `freeze.score` |
|---|---|
| `/freeze/store`, `/freeze/play`, `/freeze/now` (VBPVoc spectral freeze) | TimeMachine `Freeze` on (it keeps the last 4 s and plays a 0.5 s window) |
| `/freeze/stop`, `/freeze/erase` | TimeMachine `Freeze` off |
| `/freeze/pitch` (0 to 4) | TimeMachine `Pitch` (0.5 to 2.0, so one octave down and one up) |
| `/freeze/pointer` | TimeMachine `Pointer` (fixed at 0.5) |
| Granulator (GrainBuf) | Faust granulator on buffer 2 |
| `/harmonizer/play buf n low high` | Hasegawa `Partial 1` to `Partial n`, `Low Harm`, `High Harm` |
| `/harmonizer/stop`, `/harmonizer/stopAll` | Hasegawa `Stop All` |
| Pitch recognition | Hasegawa (internal pitch tracking) |
| Band-pass (BBandPass) | Faust low tom resonator |
| `masterOut` | Faust master |
| `/freeze/panic` | `/panic` on port 9000 |

## Building

`freeze.score` is generated. Edit the sources and run `tools/make.sh`:

```
src/conductor.qml      section logic and mapping (JavaScript process)
src/input.qml          choice between the AMIwrists and puara-server (JavaScript process)
src/dsp/*.dsp          Faust processes (resonator, granulator, master)
src/build.js           score script: devices, timeline, processes, audio and control cables
src/patch.py           device nodes, the kit bus port, Hasegawa controls and their cables, layout
src/finalize.js        score reloads the patched document and saves freeze.score
tools/make.sh          runs the three stages and tools/check.py
tools/test.py          headless end-to-end test
tools/amiwrist_sim.py  simulated wrists, phone, and cues for rehearsal without hardware
tools/osc_listen.py    prints the conductor log
```

The build has three stages because two things cannot yet go through score's script API. Device nodes created by `Score.createAddress` in a script are missing from the saved file, and score gives no control inlets to a VST3 plug-in with an editor and more than a few parameters (Hasegawa has 43). `src/patch.py` adds both to the JSON, with the virtual port `audio:/kit` (two channels) on the audio device, then score loads and saves the document again, and `tools/check.py` confirms that every cable, control and address survived the reload.

`make.sh` runs score without a window or a sound card (`QT_QPA_PLATFORM=offscreen`, `SCORE_AUDIO_BACKEND=dummy`) and with a copy of the score settings in `build/config`, so the build never touches `~/.config/ossia`. Set `SCORE` to use another score binary. Both `make.sh` and `tools/test.py` set `APPIMAGELAUNCHER_DISABLE=1`, because AppImageLauncher 3.0 (beta) starts AppImages through its own binfmt interpreter, and score started that way only finds the xcb Qt platform and aborts with offscreen.

`python3 tools/test.py` plays the document headless and performs the piece with the simulated wrists: every section, jabs of both hands, the fallaway, the bass, the rotation sweep, the coda, panic and `/cmd`. It then switches to the simulated phone, chooses each hand with the screen, checks that the wrists are ignored meanwhile, and switches back. It checks the conductor log and fails if score exits. The test does not listen to the result, because the dummy driver has no input signal.

## Open questions

1. Which AMIwrist is on which hand. The document assumes `AMIWrist_001` on the right and `AMIWrist_002` on the left (`RIGHT_HAND` and `LEFT_HAND` in `src/build.js` and `src/patch.py`).
2. Jab axes, signs and threshold. "Out" is a swing above 1.9 g along +y and "down" a swing along -z, which are guesses until we record Martin's gestures with the real devices.
3. Elevation is read from `ypr[1]` (full range at 60 degrees) and rotation from `ypr[2]` (from -90 to 90 degrees). Both need the same check, and so does the descent (54 degrees within 600 ms).
4. Which microphones feed the buffers. The kit mix sums all seven (kick at 0.3) for buffers 1, 2 and 4, and buffer 3 takes the floor tom alone. Once the score mixer and its port gains are released (ossia/score#2302), the seven levels can move from the Kit mix process to the input strips of the mixer.
5. The summary does not say which gesture starts the sustained bass in section 3. The document uses a left-hand jab out.
6. Section 5 reads "number of partials 1 to 12, spectrum resets at 1" as N open partials, with a new random series each time the count comes back to 1.
7. The fallaway (6 s), the coda (20 s swell, 30 s fade), the upper partial counts in section 4 (5 to 11) and the bass ratios are first proposals.
8. Sections advance with a click on the timeline trigger. A foot pedal (MIDI or OSC) would free the performer from the computer.
9. Levels, reverb and resonator settings have not been heard yet and need a session with the kit.

## AMIwrist firmware notes

Reading `src/main.cpp` of [Puara/AMIwrist](https://github.com/Puara/AMIwrist) for this port turned up three issues, which is why the jab processes read `/accl` and the document ignores `/jab`:

- Around line 201, the jab block tests `discretizer.jab.x` three times, so changes on y and z are only sent when x also changes. The shake block has the same pattern.
- `tilt_roll.update(data.accel.z, data.accel.y, data.accel.z)` passes z twice, which looks like a typo for x.
- The README gives `/accl` in m/s², while M5Unified reports g. The jab thresholds assume g.

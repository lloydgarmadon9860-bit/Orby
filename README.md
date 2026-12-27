# ORBY project

**The add-on is the folder `addons/orby`.** That is the only thing you copy into a game.
How to use it (easy English, short Czech part at the end): **[addons/orby/README.md](addons/orby/README.md)**

What else is here:

| Folder | What it is |
|---|---|
| `demo` | A small room to try ORBY. Open this project in Godot and press play. W A S D walks, right mouse button looks around, F10 opens the tablet. |
| `screenshots` | Pictures of everything. |
| `tests` | Tests that run by themselves: `tests/run_tests.sh`. Pictures: `tests/run_shots.sh`. |
| `android_plugin` | The source of the small Android part for videos on a Quest. `build.sh` builds it, `test_on_android.sh` tries it on a connected Quest. |

## For the AI helper: what is tested and what is not

- Tested on a computer with a pretend headset (Godot 4.5.1, GL Compatibility, Jolt and Godot physics): all modes, walls, buttons, grabbing, layers, photos, AVI video with sound, second window, two-eye drawing.
- The Android part (Kotlin, MediaCodec, MediaMuxer, MediaStore) was tried in an Android 11 emulator without a graphics chip: it wrote correct MP4 files (H.264 and AAC, right way up, voice removed) and photos.
  The emulator could not draw Godot's 3D materials, so a real 3D picture has not gone through it yet.
- It was also tried in a copy of a real game (Torn Toys): one node added, nothing else changed. Pictures: `screenshots/tried_in_torn_toys.png`. A debug APK for the Quest (arm64, with the Meta files and ORBY's Android part) builds, but nobody has started it.
- This demo is for the computer. It does not have the Meta files (Godot OpenXR Vendors plugin) that a Quest game needs. To try ORBY on a Quest, put it into your own game.
- **Not tested: anything on a real Quest.** Speed, heat, the shared graphics context on the Quest's Adreno chip together with OpenXR, the place of the fingertip, how the tablet lies in the hand.

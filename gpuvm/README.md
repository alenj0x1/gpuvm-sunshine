English | [Español](README.es.md)

# GpuVM Sunshine

GpuVM's Sunshine is a fork of [Sunshine](https://github.com/LizardByte/Sunshine) (GPL-3.0) at `v2026.914.233613`.
GpuVM installs upstream's MSI in every machine and then puts two files from this fork over it: `sunshine.exe` and
`tools\sunshine_wgc_capture.exe`. Everything else stays as upstream wrote it.

## Why

On Hyper-V GPU-P machines with a virtual display, Desktop Duplication loses access after every frame (GpuVM lab 055),
so the viewer stays black. Windows.Graphics.Capture works, but only for the console session's own user: Sunshine
running as SYSTEM can't use it, and running Sunshine as that user would hand it Sunshine's keys. This fork lets the
SYSTEM service capture with WGC through a small helper that runs as the signed-in user and holds nothing secret.

## What changes from upstream

| File | Change |
|---|---|
| `tools/sunshine_wgc_capture.cpp` | The capture helper, from [Vibeshine](https://github.com/Nonary/vibeshine) (GPL-3.0, commit `95254e2`). Captures with WGC and publishes frames in a keyed-mutex shared texture. |
| `src/platform/windows/ipc/*`, `wgc_capture_policy.h` | Vibeshine's IPC (pipes, process launcher, session). The launcher only ever uses the console user's non-elevated token: Vibeshine's SYSTEM fallback is removed. |
| `src/platform/windows/display.h`, `display_wgc.cpp`, `display_vram.cpp` | `display_wgc_*_t` pick their frame source at init: the helper as SYSTEM, WGC in-process otherwise. |
| `tools/CMakeLists.txt`, `cmake/compile_definitions/windows.cmake` | Build the helper and the IPC. |
| `cmake/packaging/windows.cmake` | `GPUVM_SKIP_WIX` (GpuVM doesn't use the MSI). |
| `build-gpuvm.*`, `build-target.sh` | Build in MSYS2 UCRT64: no docs, tests or tray (no UI of a SYSTEM process on the user's desktop). |
| `src/main.cpp`, `src/platform/windows/nvprefs/nvprefs_interface.*` | In a GPU-P machine the driver refuses to save NVIDIA settings (`NVAPI_ACCESS_DENIED`); the global settings object then retried the restore from its destructor after logging was gone and Sunshine ended with `std::terminate` (0xc0000409) on every stop. It now lets go of the undo file after the restore at the end of `main`. |
| `src/main.cpp` | A machine's second screen: with `config/sunshine-2.conf` next to the main config, the main Sunshine starts a second one with it (its own port, display and log, no sound), starts it again if it ends, and the second one ends with the main one and leaves the NVIDIA settings alone. |

The first commit after the upstream tag imports Vibeshine's files unmodified; the following ones show every change.

### Changes to the helper

- **Multithread-protected D3D11 device.** The free-threaded frame pool, the FrameArrived callback and the delivery
  thread share one device; without protection the capture stopped for good after 1-2.5 minutes on a GPU-P virtual
  display.
- **Stall watchdog.** A thread stuck inside a copy or a lock for 5 s ends the helper, and Sunshine starts a new one
  (a picture again in about a second instead of a frozen one). An idle helper on a still screen is left alone.
- **Capture broker watch.** WGC sessions live in Windows' per-user `CaptureService`. When it crashes, Windows restarts
  it, but a session opened before gets no Closed event and no frames. The helper notes the service's process when the
  capture starts and starts over when it changes (picture back in about 2 s).
- **Copy finished before the frame goes back.** Each copy out of a WGC buffer waits for the GPU (an event query, at
  most 50 ms) before the frame is released, so Windows doesn't draw the next frame into a buffer still being copied.
- **Only finished frames.** On a GPU-P display Windows can hand a frame over while it is still drawing it: what
  changed is cleared to transparent black and drawn after, and the stream showed black bands, wedges or a black screen
  for one frame. With a video playing, a whole-desktop redraw is cleared to an opaque colour instead (black, or a
  window's grey background) with the video half drawn. Each copy is checked on the GPU (a mip chain, ~8 KB read back):
  blocks that turn transparent where the last frame was opaque, or many blocks much darker than in the last frame,
  are suspect, and the helper copies again every 0.5 ms (the frame is still held, so Windows finishes it in place;
  usually within 2 ms) until nothing is transparent and two copies in a row are the same, at most 25 ms. Content that
  really is transparent (some games) or darker (a video's dark scene) costs that one more copy and becomes the
  reference.
  `tools\gpuvm-frame-check-off.txt` turns it off.
- **One log per run.** `%APPDATA%\Sunshine\wgc-helper\helper-<date>-<pid>.log`, the newest 40 kept (Sunshine starts the
  helper several times while a viewer opens).

## Build (Windows)

Requirements: MSYS2 in `C:\msys64` with the UCRT64 packages in `docs/building.md` plus `libtiff` and
`nlohmann-json`, and Node.js on the PATH (web UI).

```powershell
git submodule update --init --recursive
.\build-gpuvm.ps1
.\gpuvm\publish.ps1   # copies the two files GpuVM ships into ..\gpu-vm\sunshine
```

## Following upstream

```powershell
git fetch upstream --tags
git rebase --onto vX.Y.Z v2026.914.233613 gpuvm
```

Then update `streaming/components.json` in GpuVM to the same upstream version (the fork's `sunshine.exe` replaces
the MSI's), build, and run GpuVM lab 055 (`open.ps1` on an agent copy) before shipping.

## License

GPL-3.0, like Sunshine and Vibeshine. The source of every build GpuVM ships is published. GpuVM itself (MIT) is a
separate program.

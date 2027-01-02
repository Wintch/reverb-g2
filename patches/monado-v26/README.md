# Monado patches for 26.0.0

The work of [`../monado`](../monado) carried to Monado `v26.0.0` (`bd5168b59587c328f5ad8112543f8bd28192f731`), as two patches. It is the start of
the move to the new release, not the recipe of this repo yet: `scripts/bootstrap-lab.sh` still pins `735e29e4e` and applies `../monado`.

| Patch | What it is |
|---|---|
| `0001` | The whole series of `../monado` and `../monado/controllers-6dof` as **one change**: the 160 commits merged onto `v26.0.0`, with our controller tracking ported onto the constellation tracker that 26.0.0 brings. Read the per-patch series for the history and the reasons; this file is only the result |
| `0002` | `CONSTELLATION_BLOB_SIZE_LIMIT`, see [docs/161](../../docs/161-monado-26-and-the-blob-size-limit.md). The default, 4, changes nothing |

## Whose work is in `0001`

One change hides the authors that the per-patch series names in its headers. Not ours in it:

- **Ashish Kumar Singh** ([Project-VR](https://github.com/AshishKumar4/Project-VR)): the 90 Hz nominal frame interval of the WMR screens (`patches/monado/0018`).
- **Marcin Zając** ([pingpongcat/reverb-g2](https://github.com/pingpongcat/reverb-g2)): the velocity estimate and bounded prediction of the controller position, the shift of the tracker's
  prior along the hand velocity, and the IMU bridge through constellation gaps (`controllers-6dof/0122` to `0124`).
- **Jan Schmidt**: `fill_timesync_packet()` is ported from his `dev-constellation-controller-tracking` branch (`controllers-6dof/0108`).

The patch message carries a `Co-authored-by` line for the first two. AI coding assistants co-wrote most of the series; each patch of the per-patch series names the ones used. The rest of
the people and projects this rests on are in [`CREDITS.md`](../../CREDITS.md).

Against the per-patch series, `0001` changes eight texts and no behaviour: four quotes of the wearer in comments are now in English, a comment no longer names a path in a home folder, and two log
lines and one title of the debug window no longer say that the controller position is "telemetry only" or that the factory IMU rotation is "never applied", which the code contradicts.

## How to use it

```bash
git clone https://gitlab.freedesktop.org/monado/monado.git && cd monado
git checkout v26.0.0
git am /path/to/reverb-g2/patches/monado-v26/*.patch
cmake -S . -B build -GNinja -DCMAKE_BUILD_TYPE=RelWithDebInfo -DXRT_FEATURE_SERVICE=ON && ninja -C build
```

**New build dependency:** the constellation tracker of 26.0.0 needs the full Ceres, 2.1 or newer, with EigenSparse (`libceres-dev` on Debian 13, or a
local static build passed with `-DCMAKE_PREFIX_PATH`). Without it CMake switches the module off without an error (`MODULE_CONSTELLATION_TRACKING: OFF` in its
summary) and the controllers have no position. Basalt is loaded at run time as before (`VIT_SYSTEM_LIBRARY_PATH`).

The environment variables of the `735e29e4e` build keep their names. `scripts/jack-in-wayland.sh` was not run on this build: the worn sessions ran it in a
container with private scripts. Two things changed for whoever comes from the `735e29e4e` build:

- **A client must match the service.** 26.0.0 changed the IPC protocol: `monado-ctl`, `libopenxr_monado.so` and the service have to come from the same build. A client of the old
  build is refused, unless `IPC_IGNORE_VERSION=1` is set (`play360.sh` sets it for the player): then it connects and reads wrong data. Rebuild the client.
- **Recordings of the controller tracker** (`CONSTELLATION_TRACKER_DATA_RECORDER_OUTPUT`) have a new layout. `tests/ct_replay` of this build reads 0 samples from a file recorded before;
  `tests/ct_convert OLD.bin NEW.bin` converts one.

## What was checked

- `applies-on-base.txt`: both apply with `git am` on `v26.0.0`.
- Built from a clean checkout with the two patches and ran its tests: see the numbers in [docs/161](../../docs/161-monado-26-and-the-blob-size-limit.md).
- Worn on 2027-01-02: a build of `0001` with unpublished lab changes on top (transitions between games, capture, and hand and LED experiments), six titles. `0002` was **not** worn, and no build with a factor other than 4 was.

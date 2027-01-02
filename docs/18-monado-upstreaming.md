# 18 — Upstreaming the Monado patches

State as of 2026-08-05: our seven Monado patches were regrouped into **four independent MR
branches**, rebased onto upstream `main` (`735e29e4e`, zero drift in `d/wmr` since our old
base), adversarially reviewed, reworked to fix three real defects the review found, and
build-tested (full build plus per-branch incrementals, no warnings; changed lines verified
clang-format-clean; every commit carries the DCO `Signed-off-by`).

The branches live in the **main system's** Monado clone,
`~/Documents/linux_vr_base/monado` (the refs are in the clone itself, not in any /tmp
worktree):

| branch | commits | what it does |
|---|---|---|
| `wmr-hid-resilience` | 4 | survive transient HID errors instead of killing the session |
| `wmr-controller-input-fixes` | 4 | squeeze click, haptic name, timestamps, opt-in deadzone |
| `wmr-camera-stream-toggle` | 1 | `WMR_CAMERAS=0` runs orientation-only, cameras never start |
| `steamvr-drv-origin-rpath` | 1 | `$ORIGIN` runtime path on `driver_monado.so` |
| `companion-hot-reconnect` (added 2026-09-07, stacked on `wmr-hid-resilience`) | 2 | back off the companion read on a sustained dropout; on Linux reopen the new hidraw node after a USB re-enumeration (lab patches 0049+0055 and 0090+0094, rebuilt as two clean commits) |

The same ten commits, as a linear series, are `patches/monado/0001–0010` in this repo, which
is what `bootstrap-lab.sh sources` applies (pinned base updated to `735e29e4e`).

*State as of 2026-10-30: three MRs merged (!3021, !3036, !2971), five open (!2967, !2968, !2969,
!3004, !3020), all five merge clean against `main`, each ending in its `doc: Document !NNNN`
changelog commit. Review discussion and current status live on the upstream MR pages, which
are the source of truth; this file keeps the runbook and the MR bodies.*

## What the review changed (do not resubmit the old versions)

- **Bounded startup wait**: the first version exited when the *first* controller status
  arrived; upstream's cond fires only when *both* have been processed. That would routinely
  have lost the second controller. Now waits for both, 10 s deadline, re-requesting once per
  second inside the window.
- **Periodic status re-request dropped**: controllers are only surfaced to the runtime while
  `wmr_hmd_create` runs (no hotplug path — issue #617), so re-requesting forever created
  controllers nobody would ever see.
- **Firmware-read retries now validate replies**: fw replies only echo the command id, so
  with retries in play a late reply to an earlier request could corrupt the block. Replies
  are checked against the request (`block_id_echo`, `blk_remain + len == remain`).
- **Thumbstick "negative overshoot" claim removed**: `(0 - 0x07FF)/0x07FF` is exactly -1.0;
  only the positive end overshoots and upstream already clamps it. What survives is the
  **opt-in** radial deadzone (`WMR_STICK_DEADZONE`, default 0 = no behaviour change),
  following the `LH_STICK_DEADZONE` precedent (!2770).
- **`WMR_CAMERAS=0` now actually yields 3DoF**: the first version skipped the stream but left
  SLAM enabled, which froze the pose on SLAM-enabled builds (tracker got no frames and no
  IMU, yet still reported VALID+TRACKED). Now `setup_trackers` forces SLAM and hand tracking
  off when cameras are off.
- Debunked claims scrubbed: no more "physical-layer weakness of the cable", no more
  "camera traffic knocks the companion off the bus" (our own measurements falsified it).

## Prior art checked (2026-08-05)

None of the ten changes is implemented, in flight, or rejected upstream. Relevant context to
cite in the MRs is linked in the bodies below. One open MR (!2937, EuRoC recorder) touches
the same controller files — textual conflict risk only, no functional overlap.

## Submission runbook

1. **Account**: gitlab.freedesktop.org (OAuth via GitHub works). New freedesktop accounts may
   need a short approval before forking/CI. Creating an MR through the API is blocked by the
   instance's spam filter: open MRs through the web form (issues work over the API).
2. **Fork** `monado/monado` in the web UI. Add your SSH key to the GitLab account.
3. **Push the branches** from the main system:

   ```bash
   cd ~/Documents/linux_vr_base/monado
   git remote add fork git@gitlab.freedesktop.org:YOUR_USER/monado.git
   git push fork wmr-hid-resilience wmr-controller-input-fixes \
                 wmr-camera-stream-toggle steamvr-drv-origin-rpath
   ```

4. **Open four MRs** against `monado/monado`, target `main`, one per branch, bodies below.
5. **Changelog fragment** (after each MR has a number — the convention is to add it as the
   final commit): create `doc/changes/drivers/mr.<N>.md` (for the three wmr MRs) or
   `doc/changes/misc_fixes/mr.<N>.md` (for the rpath one) with one or two lines, commit,
   push again. Fragments need no license header.
6. **Formatting**: changed lines were verified with clang-format 22 against the repo's
   `.clang-format`; upstream CI uses its own version and, if it disagrees, exports the fix
   as the `patches/fixes.diff` artifact of the `format-and-spellcheck` job — apply it and
   push.
7. **DCO**: every commit carries `Signed-off-by: brunduk <your-email>` matching the git
   author. That sign-off is *your* legal certification of the DCO
   (developercertificate.org): read it once before pushing. Monado's policy only requires that
   the tag match the git author; do not add anyone's sign-off but your own.

**Testing disclosure (include in every MR, it will be asked):** everything was validated on
a single HP Reverb G2 (rev B) and its controllers over the tunnelled transport, on Debian
13 / X11, mostly 3DoF sessions. The direct-Bluetooth path and other WMR headsets (Odyssey,
Explorer, Visor, G1) are untested by us. Changes that would alter behaviour for those
devices default to off or preserve upstream behaviour.

---

## MR body 1 — `wmr-hid-resilience`

**Title:** `d/wmr: Survive transient HID errors instead of failing the session`

> On flaky USB (and on the Reverb G2's companion device, which can drop off the bus and
> re-enumerate while the display powers up), the WMR driver currently turns single transient
> HID errors into permanent failures:
>
> - one `os_hid_read` error on the companion device kills `wmr_run_thread`, taking down the
>   hololens sensors feed (IMU + tunnelled controller packets) of a still-healthy device;
> - one lost firmware-read reply fails the whole controller for the session (#491 is this
>   path in the wild);
> - one read error permanently silences the direct-Bluetooth controller thread while its
>   xdev stays registered;
> - a lost controller-status reply hangs `wmr_hmd_create` forever in an unbounded
>   `os_cond_wait` (the `@todo` at that spot).
>
> This series makes those paths tolerate *bounded, transient* trouble — retries with
> validation, bounded waits, error-run caps — before giving up, in line with the direction
> discussed in !2828 (transient handling belongs below the "device lost" decision). It is
> complementary to the hotplug design sketched in #617: nothing here creates or destroys
> devices outside `wmr_hmd_create`.
>
> Details worth reviewer attention:
> - the fw-read retry validates each reply against its request (`block_id_echo`,
>   `blk_remain + len == remain`) because fw replies only echo the command id, so with
>   retries a late reply to an earlier request could otherwise corrupt the block;
> - the per-chunk pacing drop (10 ms → 1 ms) also applies to BT-connected controllers,
>   where `read_sync` blocks identically but which we could not test;
> - the companion read loop gets no extra pacing on error: it shares its thread with the
>   blocking hololens read, which already paces the loop.
>
> Tested on an HP Reverb G2 (rev B), tunnelled transport, Debian 13/X11. Odyssey-era BT
> controllers untested; the BT change only widens one error into a capped run of ten.

## MR body 2 — `wmr-controller-input-fixes`

**Title:** `d/wmr: Controller input fixes (squeeze click, haptic name, timestamps, opt-in deadzone)`

> Four small input fixes for WMR controllers, found bringing up a Reverb G2:
>
> - **Squeeze click** read the analog squeeze float into its boolean, so any grip pressure
>   registered as a click. !1859 added `SQUEEZE_VALUE` but left the click on the analog
>   value; the parsed `squeeze_click` bit existed and was unused.
> - **G2 haptic output name** didn't match what the binding profiles and `bindings.json`
>   reference (`XRT_OUTPUT_NAME_G2_CONTROLLER_HAPTIC`), and `oxr_xdev_find_output()`
>   matches by name — haptic actions could never resolve on the G2 profile. (Driving the
>   motor still needs the wire command; this makes the action resolvable so that can be
>   built.)
> - **`xrt_input::timestamp` was never set**, so OpenXR reported `lastChangeTime == 0` for
>   every WMR action (same fix as !2080 for qwerty).
> - **`WMR_STICK_DEADZONE`** (default 0 = off): WMR configs carry no stick centre
>   calibration and per-unit centre offset shows up as constant drift; opt-in radial
>   deadzone with rescale, shared by the hp/og parsers, following the `LH_STICK_DEADZONE`
>   precedent (!2770). No behaviour change unless set.
>
> Plus two trivia: the input-activation loop wrote `inputs[0]` repeatedly (harmless only
> because `u_device_allocate()` pre-sets active), and the debug-GUI thumbstick x/y labels
> were swapped.
>
> Tested on a Reverb G2 pair over the tunnelled transport; the og-file changes affect
> Odyssey-era controllers, which is why the deadzone defaults to off.

## MR body 3 — `wmr-camera-stream-toggle`

**Title:** `d/wmr: Add WMR_CAMERAS=0 to run without tracking-camera streaming`

> Camera streaming is currently all-or-nothing: `wmr_source` starts unconditionally and a
> failed stream start destroys the whole HMD. A headset whose cameras are in a bad state
> cannot run at all, even orientation-only — #460 (G2 cameras fail to start), #200
> (`LIBUSB_ERROR_BUSY`), #501 are that situation in the wild.
>
> `WMR_CAMERAS=0` (default on; same `DEBUG_GET_ONCE_BOOL_OPTION` pattern as the driver's
> other `WMR_*` options) makes `setup_trackers` force SLAM and hand tracking off — their
> status vars report `Disabled by the user (WMR_CAMERAS=0)` — so the driver takes the
> existing 3DoF path and never reports poses from a tracker that receives no data, and the
> camera stream is never started, so a broken camera cannot abort the session.
>
> The camera USB interface is still claimed by `wmr_source_create`; skipping the source
> entirely is left as a follow-up since teardown assumes it exists.

## MR body 4 — `steamvr-drv-origin-rpath`

**Title:** `t/steamvr_drv: Add $ORIGIN runtime path so bundled deps resolve in pressure-vessel`

> SteamVR's `vrserver` runs inside the Steam Linux Runtime container, which has neither the
> host's locally-built libraries nor its `LD_LIBRARY_PATH`, so `driver_monado.so` fails to
> load whenever a direct dependency is missing from the runtime (#240, #423, #519). Adding
> `$ORIGIN` lets a deployment bundle those dependencies next to the `.so` — no host paths,
> no container configuration, and it also helps the relocatability concern in #336.
>
> Implementation note: the plugin ships via `install(DIRECTORY)` of the build output, so the
> build-tree binary is installed verbatim and `BUILD_RPATH` is what takes effect;
> `INSTALL_RPATH` is set alongside for the day the install method changes. Linux-only
> (`if(LINUX)` — v1–v3 said `UNIX AND NOT APPLE`; switched on review, 2026-08-28). `DT_RUNPATH` is non-transitive — it covers the driver's direct
> `NEEDED` entries, which is what the reported failures are.
>
> Complementary to !2802 (IPC-client mode), which solves the same environment the other way
> and is the better long-term answer; this is a two-line change that makes today's
> in-process driver deployable.

---

## Status 2027-01-02: our work on Monado 26.0.0, worn

Nothing posted upstream. Published here as two patches on `v26.0.0`, [`patches/monado-v26`](../patches/monado-v26/README.md): the whole series as one change, and the new blob size limit
([161](161-monado-26-and-the-blob-size-limit.md)). The per-patch series in `patches/monado` still applies to `735e29e4e`, and `bootstrap-lab.sh` still pins it, until the move is finished.

- **What was done:** the 160 commits of this project (the published series and the controller tracking) merged onto `v26.0.0` (`bd5168b59`), with our controller tracking ported onto the
  constellation tracker that 26.0.0 brings. The published patches build and pass their 48 tests. The recording layout of the tracker changed in 26.0.0, so old recordings need a converter before a replay.
- **Worn, 2027-01-02, three sessions, not the patches as published:** the build was the first patch with unpublished lab changes on top (transitions between games, capture, and hand and LED
  experiments); the second patch was not in it. SUPERHOT VR, Propagation VR, Blast the Past, I Expect You To Die, Interkosmos and Star Wars: Droid Repair Bay all ran, changing between loaded titles
  with a controller button (10 to 52 ms for the order). With everything loaded and no recording, 89.6 frames per second; with a title loading behind or the screen recorder on, 60 to 86.
- **Against the old base, blind, with that same build:** three rounds of 45 s in SUPERHOT VR; the wearer found them very similar. Hands with a tracked position: 97/94 % on the old base, 71/93 % and 83/92 % on 26.0.0,
  with fewer jumps on 26.0.0. Too few rounds to name a winner.
- **Found on the way:** five starts failed to register the controllers, all of them with the Bluetooth adapter plugged straight into the PC (other starts that way did register them); once it was back on a short USB
  extension, every later start of that night registered both.

## Status 2027-01-01: Monado 26.0.0, and what hare_ware found about the controller lights

Read-only check, nothing posted. Heads of our five open merge requests: unchanged; comments were not read.

- **Monado 26.0.0** was tagged on 2026-12-31 (`bd5168b59`). It carries three changes from this project: !2971 (SteamVR driver finds its libraries), !3021 (EuRoC player) and !3036
  (controllers on a host Bluetooth adapter no longer leave the user without a headset). New since 12-30: a RealSense frameserver and a fix for the reset of the
  clock-skew tracker (`24e70f75a`). !3064 lets the EuRoC recorder store the controller cameras and light calibration: worth trying for our replays. Our pin stays on `735e29e4e`.
- **Basalt** `main` = `dfc830c` (2026-12-31): one commit, it corrects the time offset of its sample datasets and applies the offset of the calibration to the live tracker
  too. We have our own knob for that (`VIT_CAM_TIME_OFFSET_NS`). The pin stays.
- **hare_ware** `wmr-new-constellation-tracking` = `83ee9be94` (2026-10-23), 20 commits after the version we tried in [143](143-hare-ware-clock-fix-desk-ab.md). For the lights: the 11-bit field is the
  width of the pulse, 1000 us + 2 us per step, as our reading of the Windows driver also gave ([re-windows/04](re-windows/04-led-model.md)); and pattern 3 means always on, 4 always off.
  Their timing against the cameras is still marked as broken. **Always on needs no timing**, and we never tried it.
- **xrizer** `main` unchanged; open pull requests to watch: 486 (pose prediction for `GetPosesForFrame`) and 482 (no panic on motion smoothing and frame timings).
- **NVIDIA**: newest tag 621.73.07, as on 12-30. **Oasis/Ignition**: still 1.1.1 (2026-11-21).

## Status 2026-12-30: what moved since 2026-12-27

`scripts/upstream-sweep.sh`, read-only. NVIDIA (tags, PR 1275, forum) and xrizer: no change. Our five open Monado merge requests: no new commits;
comments were not read.

- **Monado** `main` = `1e59add5f`: 15 commits, almost all about the EuRoC recorder and player (unsynchronised streams, controllers, camera and
  LED calibration) plus a race fix on stream restart (`75a1cb368`). They matter for our offline replays, not for wearing the headset.
- **Basalt** `main` = `25cb957` (2026-12-28), one commit after our pin: "VIO Speedup 3: publish the pose earlier, no OpenCV in basalt_vio,
  8-bit images", 54 files. **Evaluated, not adopted.** Our series ports with one hand edit
  (`0004`: upstream removed `optimize_and_marg()`), `0002`, `0003` and `0023` by 3-way merge, the rest clean; it builds, needs no new configuration keys, and
  10 of 10 shutdown tests finished. But it was not faster here: on MGO13 in real time (4 threads, Ryzen 5 3600, six alternating pairs) the median from
  frame to pose was 1.0 to 2.3 ms *higher* than with our pin (20.8-22.8 against 19.8-20.5 ms), with 2-3% more CPU and the same trajectory
  length. Accuracy and other recordings were not checked, and we did not look for the reason. The pin stays.

## Status 2026-12-26: upstream check (previous one: 2026-12-09)

Checked again on 2026-12-27 with `scripts/upstream-sweep.sh`: nothing moved. The Basalt pin was moved to `805c978` that day (`docs/154`).

Read-only; nothing pushed, posted or commented upstream. All "applies" results are text-level:
nothing was built or run on a headset.

- **Monado** `main` = `70160224c` (2026-12-24), 98 non-merge commits since `07c0fe1c9`. No new
  comments on our five open MRs. !2968 and !3020 merge cleanly; !2967, !2969 and !3004 still conflict in
  `wmr_hmd.c`, and our three local rebases of 2026-12-09 (not published, see that section) still merge cleanly.
  The constellation tracker changed a lot: divergence detection/reset (`ac407bb02`), gravity-based match
  filtering (`7447516b1`), fusion seeded from PnP (`5a94cf174`), dead-reckoning flags (`af1691c73`,
  the !3145 change discussed below, now merged). AI policy !3066 and !3116: both still open.
- **Basalt** `main` = `805c978` (2026-12-25), 9 commits past our pin `df6e970`, after months without
  any. Upstream reports 34% lower latency and 25% lower memory for `805c978` alone, on top of a
  "~2.2x" tracker speed-up in `f355528`. `6092715` fixes the same essential-matrix index as our
  patch 0022. Applied in order, 14 of our 21 patch files still apply; 0005, 0009, 0010, 0012, 0019,
  0020-0021 and 0022 do not. Config files now need `optical_flow_min_update` and `vio_min_cost_decrease`.
- **xrizer** `main` = `d01051e67` (2026-12-17), 2 commits since the last check (OpenVR 2.18.4
  interfaces, a panic fix for non-VR Proton games). 13 of our 17 patches apply; 0003, 0009 and
  0010 already failed on the previous head, 0012 is new.
- **NVIDIA** newest tag 621.73.07 still has the `bpc < 8` clamp. Our 615 port (`d2028a13`, the head commit of PR 1275) applies to it.
  595.112.13 (2026-11-23) takes all four patches of `patches/nvidia/`. PR 1275: no movement since 2026-09-17.
  Forum 337744: last post still 2026-11-21.
- **Fork `pingpongcat/reverb-g2`**, branch `fedora44-controller-6dof` (2026-11-20): an independent worn
  report on Fedora 44, RTX 4060 + RTX 2060. It has the first headset run of the
  controller patches of the time (then `patches/monado/unapplied/`), four new patches numbered 0117-0120 in the fork (not
  the ones of the same numbers here) and measurement tools. It also reports a picture on
  stock 615.78.08 at an 11.11 ms frame period, with the refresh rate not independently verified. No pull
  request was opened. Not reproduced here.

`scripts/upstream-sweep.sh` now also watches Basalt, xrizer and the forks of this repository.

## Status 2026-12-09: drift against upstream `main`, local rebases (nothing pushed)

Read-only survey plus local rebases. **Nothing was pushed, posted or commented upstream.**
Review discussion on the MR pages stays the source of truth.

**Upstream.** `main` was `07c0fe1c9` (2026-12-07), 203 commits since 2026-11-02
(`git rev-list --count --since='2026-11-02 00:00 -0800' refs/remotes/up/main` in the local
clone). Our open MRs are the same five: !2967, !2968, !2969, !3004, !3020, with no reviewer
activity on any of them since 2026-10-31. Closed upstream since the last status: !2535
(hidapi) and !3038. The pin `735e29e4e` (committed 2026-08-03) is 548 commits behind `main`.

**Merge status against `main`** (`git merge-tree --write-tree refs/remotes/up/main
refs/remotes/mrx/<MR>`, text-level, conflict hunks counted in `wmr_hmd.c`):

| MR | Result | Cause |
|---|---|---|
| !2968 | merges cleanly | |
| !3020 | merges cleanly | |
| !2967 | 1 conflict hunk | `wmr_hmd.c`: upstream `e440845cb` moved `os_hid` into `aux_hid` and renamed `os_hid_*` to `h_hid_*` (authored 2026-11-05) |
| !2969 | 2 conflict hunks | `wmr_hmd.c`: upstream `e3346ae5c` (authored 2026-10-23) made `slam_enabled` / `hand_enabled` `const`; the MR appends `&& cams_enabled` to those lines |
| !3004 | 7 conflict hunks | `wmr_hmd.c`, same `e440845cb`; it also needs a mechanical `os_hid_*` to `h_hid_*` port (`os_hid_open_hidraw`, `os_hid_destroy`, `os_hid_get_feature`, `struct os_hid_device`) that git does not flag as a conflict |

**Local rebases** (branches that exist only in the maintainer's own Monado clone; they were never pushed, so the names below cannot be fetched from anywhere):
`rebase-2967-20261209`, `rebase-2969-20261209` and `rebase-3004-stacked-20261209` (the five
commits !3004 shares with !2967 keep the same SHAs as in !2967's rebase). Each diff is
clang-format-19 clean. Build and `ctest` on the lab system, 0 warnings in each: !2967 and !3004 built 724/724 steps and passed
35/35 tests, with Ceres disabled (the known Ceres/glog configure problem); !2969 built 755 steps
and passed 36/36, configured with default options plus a libunwind path override. **None of this ran on hardware**: the rebuilt
WMR code paths are untested on a headset, and the hand-tracking branch was not compiled in the
!2969 build. The tests ran on the unstacked !3004 rebase (`rebase-3004-20261209`); the stacked
branch has an identical tree (same `git rev-parse <branch>^{tree}`).

**Lab patch series** (`patches/monado`, 76 patches at the time, 77 since 2027-01-01; `scripts/check-series-apply.sh`): on its pin
`735e29e4e` it applies 74 clean + 2 by 3-way merge, none skipped (corrected 2026-12-27: those two failed on a fresh clone; now 76 clean). On current `main` it applies
23 clean + 3 by 3-way merge = 26 of 76, 50 skipped. Failures cascade, because patches are applied
cumulatively, which inflates that number; a per-patch heuristic (patch context lines against
lines upstream changed; a rough estimate, not re-run) says about 37 of 76 touch upstream-changed lines. Moving the lab base to
`main` is therefore a real rebase of roughly half the series (WMR driver, SLAM tracker and
constellation patches), not a pin bump. For reference, the lab's earlier Monado base `a6d31c6c1` was
committed 2026-09-11; the series does not apply cleanly there either (44 clean + 4 by 3-way, 28
skipped).

**Controller freeze lead.** Upstream has no WMR constellation integration (only `rift` and
`pssense` use `t_constellation_tracker_get_tracked_pose`). !3145 (`155b92da0`, 2026-12-08,
"Properly set relation flags when dead reckoning") stops flagging dead-reckoned positions
TRACKED after 0.5 s and VALID after 5 s since the last solve, which only partly addresses a
stale pose flagged TRACKED: its own commit message admits a kludge in `m_space.cpp` that
re-sets the position VALID. Whether it changes our freeze is **unverified**; only a live repro
on a build with it can tell.

**AI-contribution policy (facts only).** !3066 (now titled "Add More Machine Learning Policy Clauses") is the stricter text: open, and its
title is still prefixed `Draft:` on the MR page on 2026-12-09; the base policy, titled "Add
Generative Machine Learning Policy", was split out into !3116 on 2026-11-17. !3116 is a minimal disclosure policy, open, head `0796284d6` (2026-12-05): it requires an
`Assisted-by: TOOL_NAME:MODEL_VERSION` trailer on commits partly drafted with generative AI and
a human who vouches for every line; it does not mention `Co-authored-by`. A maintainer's remark in the
!3066 thread (2026-11-18; paraphrased, not re-read verbatim when this was written, the notes
need an authenticated API call) gives the status quo as: AI-assisted MRs are acceptable if the
changes are good. The commits of our five MRs carry only `Signed-off-by`. Not an
instruction to post anything.

**LVRA wiki (2026-12-01).** It reports the NVIDIA `wait_semaphore ... timed out > 100ms`
warning fixed by `__GL_SHADER_DISK_CACHE=0` and by clearing `~/.cache/nvidia/GLCache`. As reported by the
wiki, not reproduced here: testing it needs the headset. A count of `wait_semaphore` lines in
141 recent session logs kept on the rig found none (local logs, not part of this repo).

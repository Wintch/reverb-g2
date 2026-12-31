# xrizer patches

Patches on top of xrizer `main` @ `6c3e45f4c18b014a7aba87282ee0677306315052` (on
`github.com/Supreeeme/xrizer`, not on the `The-personified-devil` fork). All 26 apply in order
(`applies-on-base.txt`, applied by `bootstrap-lab.sh sources`) and the 98 unit tests of `cargo test --lib` passed on
2026-12-31, with `0026` included. A frame-timing ring test can fail on a loaded computer with "the reader never got to run": that is thread
scheduling, run it again. Build with `--features static-openxr`. xrizer is the working path for
SteamVR titles on this rig (`docs/23`, `docs/06`).

| # | What |
|---|---|
| 0001 | Global recenter: hold the real menu button for 3 s. Uses a dedicated `system_recenter` action, because `app_menu` on the `oculus/touch_controller` profile is the face buttons |
| 0002 | Alias the OpenVR-legacy `system` path to the `Menu` subpath, so a game that binds MENU to `system` gets a working menu |
| 0003 | Real HMD presence through `XR_EXT_user_presence` (`ShouldApplicationPause`, `IsInputAvailable`, HMD activity level were hardcoded stubs). Pairs with Monado 0075 `WMR_USER_PRESENCE=1`. Without the extension it degrades to the old behaviour |
| 0004 | Legacy input coexists with action manifests (two independent slots); short menu press passes through as `EVRButtonId::System`, a 3 s hold recenters. Fixes recenter being dead in manifest-loading titles |
| 0005 | Honest `GetFrameTiming` values (they were constants), and `GetFrameTimings` implemented (it was `todo!()`) |
| 0006 | Keeps the frame-timing history off the frame path (contention redesign of 0005) |
| 0007 | Optional digital brightness gain through `XR_KHR_composition_layer_color_scale_bias` on the projection layer. The gain is read from a file (`$HOME/vr/logs/xrizer-brightness` or `$XRIZER_BRIGHTNESS_FILE`), clamped `[0,4]`. **Keep it at 1.0**: other values cause dithering flicker (`docs/112`) |
| 0008 | External recenter trigger file (`$HOME/vr/logs/xrizer-recenter`, `$XRIZER_RECENTER_FILE`) for headset-only titles with no button to hold. Both Standing and Seated origins recenter, yaw only |
| 0009 | Opt-in recentre a few seconds after the headset is put on (flag file `$HOME/vr/logs/xrizer-recenter-on-don`), needs `XR_EXT_user_presence`. Titles that re-base their own 3DoF view only move a few degrees |
| 0010 | Recenter diagnostics in the log; `XRIZER_LOG_SERVED_YAW=1` logs the yaw served to the game |
| 0011 | Legacy action sync folded into the game's own `UpdateActionState` |
| 0012 | `is_active` and profile-state diagnostics |
| 0013 | Fixes 0004's binding clobber: the manifest's bindings were replaced by the legacy suggest for the same profile, so every manifest action read `is_active=false`. Legacy bindings are now folded into one suggest per profile (`docs/89`) |
| 0014 | 0013 broke upstream's `load_actions_race` test; the legacy branch now skips the sync while a manifest loads. A repeated `SetActionManifestPath` no longer restarts the session |
| 0015 | Frame-timing ring: a full-history reader never gets the slot being written, reads are re-validated |
| 0016 | The refresh-rate fallback returned seconds (0.011 for 90 Hz); it now returns Hz and assumes 90 until the period is known. A bug in xrizer's base code |
| 0017 | A bad `XRIZER_RECENTER_HOLD_SECS` no longer panics in `WaitGetPoses` |
| 0018 | Live hand pitch from the file named by `XRIZER_HAND_TILT_FILE`, unset by default ([below](#hand-pitch)) |
| 0019 | Comment only: where the hand tilt pivots |
| 0020 | Removed overlays are dropped after the overlay lock is released. The Lab froze on a scene change, with the sound still playing |
| 0021 | Proton's request for `IVRApplications_008`, made when a game starts another program, is answered by the factory; unknown names get a null pointer. The Lab closed when it started a minigame |
| 0022 | Hand poses stay valid when a game with an action manifest skips `UpdateActionState` for a frame. It did **not** fix the ship going back to its origin in The Lab's Xortex |
| 0023 | The interfaces the older programs of The Lab ask for: `IVRCompositor_013`, `IVRChaperoneSetup_005`, `IVRExtendedDisplay_001`, `IVRSettings_001`, `IVRResources_001`, `IVRTrackedCamera_003` (all but the compositor are minimal) |
| 0024 | A `trigger` and a `tip` component on every controller model. SteamVR's Unity plugin attaches held objects to them by name with no null check; without `trigger` the ship of Xortex (The Lab) is never fully grabbed and goes back to its origin. Confirmed in the headset |
| 0025 | `GetFrameTiming` is answered for the older interface versions. SteamVR's Unity plugin sets its physics step from it; a zero made Secret Shop (The Lab) run thousands of physics steps per frame, at 1 fps. With it Secret Shop ran at 90 fps (2026-12-30) |
| 0026 | The player's height per title, live, from `XRIZER_HEIGHT_FILE`: lines of `<Steam app id or default> <cm>`. For seated titles that ask for standing poses. Tried worn in Blast the Past with -45 cm; the final value is still open |

0014-0017 come from the 2026-10-12 code review (`docs/147`); they are built and unit-tested.

## Hand pitch

If a game's hands point too low or too high, set `XRIZER_HAND_TILT_FILE` to a file with lines of
`<Steam app id or default> <pitch degrees>`:

```
default 0
587430 50
```

A positive pitch raises the hand, the same for both hands, clamped to +/-120. The line of the app id
wins over `default`. The file is re-read while the game runs. The pivot is the grip pose the runtime
reports, which the WMR driver does not separate from the aim pose.

Worn values: 50 for I Expect You To Die (587430) and Propagation VR (1363430), 0 for Blast the Past
(943170).

## Titles with open xrizer problems (root causes found, not patched)

- **War Robots VR** waited on a "put on your VR helmet" prompt because presence was stubbed.
  0003 and Monado 0075 address it; confirm per title.
- **Poly Runner VR** retried an `IVRCompositor_013` request forever. 0023 adds that interface (header of OpenVR 0.9.18);
  the title has not been tried again.
- **Water Bears VR** recreates its swapchain every frame (`compositor.rs`, "recreating
  swapchain"), so `is_usable_swapchain()` never accepts what the game submits. Probably a
  per-eye bounds mismatch in `swapchain_info_for_texture`. Not root-caused further.

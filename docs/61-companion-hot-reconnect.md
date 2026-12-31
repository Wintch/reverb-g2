# 61 — Surviving the USB2 storm: companion hot-reconnect

**Status: RESOLVED. Built, measured, 13/13 forced re-enumerations recovered (2026-08-19);
natural re-enumerations exercised too (patches
`patches/monado/0090`/`0093`/`0094`).**

## Why this exists

[docs/60](60-windows-usb-storm-control.md) settled who owns the USB2 storm: **the link does.**
Windows takes 3.47 branch drops per minute with ~3 s outages on the same cable, the same
headset and the same machine, while five titles play and the only thing the wearer notices is
audio cutting out. We take the same drops and lose panel control, IPD and
`XR_EXT_user_presence` for the rest of the session.

That difference is not tolerance of a broken handle. It is that the Windows stack **re-opens
the device**. This is that, for us.

## The mechanism, and why the error counter was lying

The companion is `03F0:0580` on the headset's USB2 branch, opened once at startup as a hidraw
node and read from the shared WMR read thread.

**A re-enumeration invalidates that fd permanently.** The kernel tears down the hidraw device
and creates a new one — measured live, the node genuinely moves (`hidraw6` → `hidraw7` →
`hidraw6` …), and it can also come back under the *same name* while still being a different
device. Either way, the fd Monado holds refers to something that no longer exists, every
subsequent `os_hid_read` returns `-1`, and no amount of retrying will ever succeed.

This reframes a number this project has quoted for months. `companion_errors` climbing to
472175 in a session (T188) is **not** a measurement of the storm — past the first
re-enumeration it is a measurement of our own polling of a corpse. It also explains the
observation in T183 that never fitted: read failures continuing at 400-600/s *during stretches
where `lsusb` already showed the branch back at 5/5*. The device was back. Our handle was not.

Everything riding the channel died with it, for the rest of the session:

| what | symptom the project recorded |
|---|---|
| panel control | screen-off at shutdown silently does nothing; a companion re-enumeration after service start left the panel dark until relaunch |
| IPD value | frozen at its pre-outage reading |
| proximity → `XR_EXT_user_presence` | "presence freezes when the storm kills the channel" (T224/T225) |

The only known cure was relaunching the service.

## What patch 0090 does

In `wmr_hmd.c`, on the same read thread:

1. **Notice.** The first failed companion read stamps `companion_dead_since_ns`. A channel
   silent for **500 ms** has stopped looking like a hiccup.
2. **Find the device again.** Scan `/sys/class/hidraw/*/device/uevent` for the companion's
   `HID_ID`, preferring the node whose sysfs path goes through USB interface `:1.0`. The
   VID/PID come from the prober device recorded at creation, **not** a G2 constant — the
   companion's ids differ per WMR headset, and hardcoding ours would have quietly disabled
   recovery for every other model.
3. **Swap.** Open the new node and exchange `hid_control_dev` under `hid_lock`, closing the
   stale handle inside the same critical section. `HID_SEND`/`HID_GET` now evaluate the handle
   *inside* the lock, so no caller can be holding a pointer the reconnect is about to close.
4. **Re-assert the panel.** A companion power cycle is exactly the case where screen-enable is
   lost, and a panel dark until relaunch is the historical symptom. This is the same recovery
   `wmr_hmd_activate_reverb` already performs for the same reason.
5. **Optionally re-sync presence** (off by default since 0094, see below). The proximity message is
   *change-driven*, so after an outage presence stays on its pre-outage value until the sensor next changes.

Retries are every **250 ms** while dead, and both thresholds are **time**, not error counts:
the error count accrues at whatever rate the shared read loop happens to be running, so a count
threshold would make recovery latency depend on unrelated load.

Knobs: `WMR_COMPANION_RECONNECT=0` restores the old behaviour for an A/B;
`WMR_COMPANION_RECONNECT_SCREEN=0` keeps the reconnect without the panel re-assert.

## Measured

`scripts/usb-reset-device.py` issues `USBDEVFS_RESET`, which reproduces the fault on demand —
no root needed (group `plugdev` suffices), so the lab agent can run it unattended.

Session of 2026-08-19, service up on a real G2, 6dof, forced re-enumerations:

| | before 0090 | with 0090 |
|---|---|---|
| recoveries | **never** (relaunch only) | **13 / 13** |
| time channel dead | rest of session | **3.34 s** (3.341-3.352, n=13) |
| companion read errors | unbounded (472175 in 17 min, T188) | **9 for 7 outages** |
| failed opens | — | **0** |
| service / DP lease / tracking | — | survived every one |

The 3.34 s is not our retry loop: halving the retry interval from 1000 ms to 250 ms did not
change it, and every attempt before the successful one failed to *find* the device rather than
to open it (`0 failed opens`). It is how long the kernel takes to make the device available
again after a reset. A natural storm outage is ~2.9 s, so expect the same order.

**We reopen within one retry interval of the device coming back.** That is the honest claim.

## Clock disturbances after a reconnect: caused by our driver, fixed

The first version of 0090 read the proximity value with `os_hid_get_feature` after each reconnect. The device never
answers it (0 successes, 48 failures), so it blocked for the usbhid control-transfer timeout, 1.4-5.0 s, inside
`wmr_run_thread`, which also reads the IMU and cameras; the backlog then pushed the clock-offset filter into a
~3.5 s rejection hole. Patch 0094 turns the read off by default (`WMR_COMPANION_RECONNECT_RESYNC=1` to A/B it) and
patch 0093 makes the IMU offset filter backlog-aware. In one session with 66 natural re-enumerations afterwards:
no rejection, no dropped bundles, no stall above 60 ms except one 3.0 s `open()`. Full chain in
[`docs/06`](06-known-issues.md), "The wearer gets relocated on every companion drop".

## What is NOT covered

* **The dropouts themselves.** They are the link's (docs/60). This makes them survivable, not
  rare. The rev2A cable question stands on its own.
* **Audio.** Not handled by the driver. See [`docs/06`](06-known-issues.md#headset-sound-cuts-out),
  "Headset sound cuts out".
* **The USB3 branch.** Hololens sensors — IMU, cameras, controller tunnel — had never dropped
  in any capture on either OS when this was written; a drop of the whole headset was seen later
  ([06](06-known-issues.md#the-headset-drops-off-usb-while-running)). Nothing that matters for tracking passes through the companion,
  and the reconnect is deliberately scoped so it can never touch that path.
* **Presence re-sync.** This unit answers `-1` to a feature-report read of the IPD/proximity id, so after a
  reconnect presence is wrong until the wearer next moves the headset. The debounce fails toward "worn".

## How to verify it in a session

```bash
~/vr/jack-in-wayland.sh up 1 6dof
./scripts/usb-reset-device.py -n 3 -i 15      # or: sudo ./scripts/usb-companion-reset.sh
grep -E "RECONNECTED|Error reading from companion" ~/vr/jack-in-wayland.log
```

Expect one error line and one `Companion device RECONNECTED on /dev/hidrawN after NNNN ms dead`
per re-enumeration. `USBDEVFS_RESET` does not always tear the device down — when devnum and the
node both stay put and the driver logs nothing, the reset was a no-op and the run tested
nothing. Run it again; that is why the tool prints context and leaves the verdict to the log.

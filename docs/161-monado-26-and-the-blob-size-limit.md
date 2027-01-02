# 161. Monado 26.0.0: our work carried to it, and a size limit that throws bright LEDs away

**Purpose:** say what of this repo now exists for Monado 26.0.0, how far it was tested, and what a replay shows about one rule of the controller tracker.
**For:** whoever builds this stack on the new Monado release, or works on how the controllers are seen.
**Status:** 2027-01-02. The patches apply, build and pass their tests; a build of patch 1, with unpublished changes on top, was worn one night. The size limit was only replayed: **no factor other than the default was worn.**

## What is published

[`patches/monado-v26`](../patches/monado-v26/README.md), two patches on `v26.0.0`:

1. Everything of `patches/monado` and `patches/monado/controllers-6dof` as one change, with the controller tracking ported onto the constellation tracker of 26.0.0.
2. `CONSTELLATION_BLOB_SIZE_LIMIT`, described below. Default 4: no change.

`scripts/bootstrap-lab.sh` does not use them yet. The per-patch series stays on `735e29e4e` until the move is finished.

## What was checked

| Check | Result |
|---|---|
| Both patches on a clean `v26.0.0`, `git am` | clean (`applies-on-base.txt`) |
| Build of that tree, Debian 13, GCC 14, SLAM and the service on, a static Ceres 2.2.0 | builds |
| Its tests (`ctest`) | 48 of 48 pass |
| Worn, 2027-01-02, three sessions, patch 1 with unpublished changes on top | six titles ran; see [docs/18](18-monado-upstreaming.md), status of 2027-01-02 |
| Worn against the old base, blind, three rounds of 45 s | found very similar; too few rounds to name a winner |

Not checked: `scripts/jack-in-wayland.sh` with this build (the worn sessions ran in a container), a session longer than 22 minutes, and anything about `0002` with a headset on.

## The size limit

The controller tracker matches each bright spot ("blob") of a camera picture to one LED of the controller. A blob is **never matched when it is wider or taller than 4 times the radius that the LED
should have in the picture** at the distance the tracker expects (`src/xrt/tracking/constellation/pose_metrics.c`; the rule is on for devices whose first guess comes from outside the tracker, which is how our
controllers run). With the lens of the G2 that limit is about 13 px at 25 cm, 7 px at 45 cm and 5 px at 65 cm.

With no LED command the blobs that get matched measure 4 to 5 px (median), so the limit is rarely in the way. In a worn recording of 2026-12-30 that steps through three LED levels
(`WMR_CONTROLLER_LED_INTENSITY`), the median of all blobs in the pictures, lamps and reflections included, was 10 px at level 60, 13 px at 200 and 17 px at 399; of the blobs that were matched to
an LED, which the limit itself cuts short, 10, 12 and 13 px. The blobs grow with the level number and the tracker discards more of them. Whether level 60 gives more light than the power-on state
is not settled by this: the two come from different sessions. It is a possible reason why level 60 tracked worse worn than the power-on state ([03](03-controllers.md), "Tried and dropped"), and it
means that **no LED level was ever tried with this limit out of the way**.

`CONSTELLATION_BLOB_SIZE_LIMIT` (patch `0002`) sets the factor. Two recordings, replayed offline with `tests/ct_replay` at each factor (one replay each; the tracker code is the one of these patches):

| Factor | LED sweep: good solves at level 60 | at 200 | at 399 | LED sweep: steps over 10 cm | No LED command: good solves | No LED command: steps over 10 cm |
|---|---|---|---|---|---|---|
| 4 (default) | 2988 | 741 | 749 | 66 of 3461 (1.9 %) | 33856 | 47 of 21191 (0.2 %) |
| 6 | 5749 | 3006 | 1876 | 401 of 6921 (5.8 %) | 33729 | 55 of 21130 (0.3 %) |
| 8 | 6266 | 4161 | 2624 | 988 of 8871 (11.1 %) | 34017 | 104 of 21215 (0.5 %) |
| 12 | 6645 | 4800 | 3404 | 2003 of 10449 (19.2 %) | 34688 | 368 of 21451 (1.7 %) |

- **LED sweep** = the worn recording above (165 s, hands about 30 cm from the headset, 40 cm at most for nine solves in ten). **No LED command** = a game session of the same day started with no LED command (181 s); the controllers keep the last level
  they were given until they are switched off, and whether they had been was not noted.
- **Good solve** = position found with 5 or more LEDs matched and under 1.5 px of error, both hands added. **Step over 10 cm** = two delivered positions of one hand less than 50 ms apart and more
  than 10 cm from each other: a jump the wearer would see.

Reading:

- **A looser limit finds many more positions when a level is set, and a growing share of them are wrong.** At 6 the good solves are 1.9, 4.1 and 2.5 times those of the default at levels 60, 200 and 399,
  and the jumps go from 1.9 to 5.8 % of the steps. At 8 and 12 one step in nine and one in five is a jump.
- **With no LED command, 6 changes nothing that this measures** (0.4 % fewer good solves, jumps 0.2 to 0.3 %). 12 adds 2.5 % of good solves and about eight times the jumps.
- So 6 is the value to wear first, with a level set, and the count to watch is the jumps. Nothing here supports changing the default.

What this does not show: it is one sweep of one wearer, with the hands near; the recording was made with the limit at 4, so the tracker's own history in it is the history of that setting;
a replay does not run the driver's later checks on each position; and nobody has seen it in the headset.

## To try it

```bash
CONSTELLATION_BLOB_SIZE_LIMIT=6 WMR_CONTROLLER_LED_INTENSITY=60 monado-service
```

`WMR_CONTROLLER_LED_INTENSITY` (1 to 399) is what changes the LEDs; without it a looser limit gains nothing and may add jumps (see the last two columns). Compare against the same session with neither variable, and count both the
tracked share and the jumps.

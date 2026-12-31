# 125 — Controller 6DoF position: the root cause, and a plan that attacks it

**Report, 2026-09-13:** the controllers do not respect position. In 3DoF they behave well; in
6DoF they still fail quite often.

**Current state, settings and reach: [docs/03](03-controllers.md).** This document keeps the failure analysis and the plan.
Done since it was written: an offline replay tool for recordings (patch 0135), a heading log (0107), tilt correction while
moving (0138, 0145) and leaving a wrong trusted heading (0146), all in
[`patches/monado/controllers-6dof/`](../patches/monado/controllers-6dof/applies-on-series.txt).

This document is a read of the existing record, not new measurement. Everything numbered below
was measured earlier and is cited to where it lives. The point of writing it is
that the constellation work stopped in late August at a **named next lever** that was never
taken, the work since then went to the head (SLAM/prediction), and the reasons the obvious fixes
are dead are spread across six documents. Anyone picking this up again needs all of it in one
place before touching code, or they will re-run an A/B that already has a verdict.

**Read before this:** `docs/58-constellation-range-check-frame-bug.md` (the range-check fix and
its addendum), `docs/40-constellation-search-cpu-blowup.md` (the CPU budget that bounds any
search change), `docs/59-tracking-volume-and-scale-protocols.md` (the fixture protocols, still
unrun). `docs/83-calibration-knobs.md` §2 is the knob catalog.

---

## 1. "3dof works, 6dof fails" is the correct observation, and it is not a regression

In 3DoF the controllers have no position at all: `supported.position_tracking = false`, the pose
is the IMU fusion's orientation plus whatever arm model the application applies. Nothing can be
"wrong" with a position that is synthesised by the game from a stable orientation.

In 6DoF the constellation tracker publishes a real position, solved from the headset's cameras
seeing the controller's LED ring. That position is what is wrong. So the comparison is not
"6DoF broke something 3DoF had" — it is "6DoF adds a measurement, and the measurement is bad".
Any fix lives entirely in the constellation path.

## 2. Four distinct failure classes. Do not conflate them.

The record is explicit that these have different causes and different fixes, and that conflating
them has already cost a wrong call once.

| # | Class | Magnitude | Status |
|---|---|---|---|
| A | Near-pure-yaw ghost | **10-20 cm horizontal**, both hands | Root cause understood, unfixed — §3 |
| B | ~~Visibility cliff~~ **NOT A DISTANCE EFFECT** | same distance gave 380 samples, then 0, then 0 after a restart | docs/126 retraction — it is blob→device ownership, all-or-nothing, and detection is healthy throughout |
| C | ~~Absolute scale never validated~~ **CLOSED** | control arm reads **0.490 m** at a 0.50 m tape and **0.767 m** at 0.75 m | Scale is sound to ~2%, docs/126 §5 — retire this suspect |
| D | High-frequency jitter | **~1 cm**, both hands | Different class (re-triangulation "breathe"), never worked |

A wearer feels all four as "the hands are in the wrong place". B is the one most likely to
dominate the *felt* complaint: an arm's reach is ~70 cm, and past ~50-75 cm the tracker receives
**no camera samples at all** — not bad solves, none — so the hand stops being measured and coasts.
That is a showcase-grade limit and is not what the same hardware does on Windows.

> **2026-09-13, class B is not what this document says it is.** The "visibility cliff" was
> remeasured with pre-gate blob telemetry (patch 0111) and does not survive: the same distance
> that yielded 380 constellation samples yielded **zero** fifteen minutes later, and zero again
> after a full Monado restart, with the operator stationary. Blob *detection* is healthy in every
> window including the zeros — 4-15 blobs per frame, ~20-22 px, brightness ~0.45, and at 1 m the
> cameras saw *more* and *brighter* blobs than at 75 cm.
>
> The failure is that the device owns **zero of them**: `blob ownership: device 0 holds 0 of 15
> blobs this frame (BELOW the 4-blob floor tryDeviceBlobRecovery needs)`. With only one controller
> registered, so not a two-hand competition — and note the deadlock, since a device at 0 can
> never climb to the 4 that recovery requires.
>
> So class B collapses into the same area as class A: **correspondence**, not optics, not range,
> not light. Anything in this document that treats "past ~70 cm the tracker receives no samples"
> as a separate optical limit should be read with that in mind. See docs/126 §1-2.

## 3. Class A, stated precisely: a circular dependency, broken by gyro drift

The chain, each link measured:

1. The LED ring has **32 LEDs, ~11° apart**. A 1-2 LED slip in the blob↔LED correspondence
   produces a rotation of the solved pose about the vertical axis, which at ~0.45 m radius is a
   **10-20 cm purely horizontal displacement** — exactly the signature the wearer describes.

   > **CORRECTED 2026-09-13 from the dumped factory geometry (patch 0110, docs/126 §6).** It is
   > not a ring and they are not 11° apart. The 32 emitters sit on **two concentric shells on the
   > two faces of a shallow cone**: 18 facing outward at 51-59 mm radius, 14 facing inward at
   > 44-51 mm. Within a shell the angular gaps are **irregular** — outward 16.5°-25.9° (mean
   > 20.0°), inward 21.0°-30.4° (mean 25.7°). Nearest-neighbour distance in 3D is 12.4-20.4 mm,
   > median 14.6 mm.
   >
   > The conclusion survives but the arithmetic inverts. At a real ~20° spacing, **one** slip —
   > not one to two — displaces the hand by 2 × 0.45 × sin(10°) ≈ **16 cm**, landing squarely in
   > the observed 10-20 cm. The reported symptom is a *single* correspondence slip, not a
   > multi-LED one.
   >
   > It also weakens link 3 below. Against 20-26° of real spacing, the 10-30° heading noise is
   > roughly **one** spacing, not "two to three". The circle is still a circle; its margin is less
   > desperate than this section claims.
2. Choosing the right correspondence needs a trusted heading. The only heading available is the
   controller's own IMU fusion.
3. **That heading's noise under worn motion is 10-30°** — two to three LED spacings. The pool the
   heading can narrow to is therefore wider than the ambiguity it is meant to resolve.
4. The heading is corrected back from the constellation solve (`WMR_CONTROLLER_SOLVE_YAW_CORRECT`,
   patches 0066/0067). **So the solve needs the heading and the heading is fixed by the solve.**

That circle is the root cause. Everything that has been tried so far attacks it from inside the
circle, which is why none of it worked.

> **The "near-symmetric ring" premise does not survive contact with the geometry (docs/126 §7).**
> This document explains the yaw-flip ghost by the ring being near-symmetric under a half turn, so
> that a wrong-yaw correspondence fits as well as the true one. Tested directly on the dumped
> positions — rotate the pattern about its axis, measure how far each LED lands from the nearest
> original — **no rotation maps the pattern onto itself, and 180° is among the worst** (8.5 mm mean
> displacement, against 7.1 mm at both 100° and 260°). The layout is deliberately irregular, which
> is what a constellation designed for unique correspondence looks like.
>
> The margin is thin, though, and that is the actual finding: 8.5 mm is 58% of the median spacing,
> which is a yaw-flip discriminant of only **4.6 px at 50 cm and 2.3 px at 1 m** — and the tracker
> only ever sees the subset of emitters facing it, which is far more ambiguous than the whole.
>
> So the ghost is **not** forced by symmetry. It is a signal-to-noise problem in correspondence,
> and that reframing changes the plan: better blob centroiding, more correspondences carried into
> the fit, or rejecting solves resting on too few of them are all live. "The geometry is ambiguous
> and we are stuck" was not.

**Why the heading is noisy, from the code (`wmr_controller_base.c:1289`,
`m_imu_3dof.c:gyro_bias_auto`):** the fusion is a 3DoF complementary filter. Gravity observes
pitch and roll; **nothing observes yaw**, so yaw is a pure gyro integration. Gyro bias is
estimated by `M_IMU_3DOF_USE_GYRO_BIAS_AUTO`, which by construction only fires **while the
controller is still** — its whole basis is that a stationary gyro reads its own bias. Bias
measured on this hardware at rest: **72 °/min left, 20 °/min right**. Under motion — which is
when the wearer is looking at their hands — the bias is not re-estimated and the yaw integrates
freely. The class-A ghost is therefore worst exactly when it is most visible.

## 4. What is already dead. Do not re-run these.

Each of these was measured, and the measurement is in the record:

- **Tuning the gravity gate.** Blind to yaw by construction — yaw does not move the down vector.
  Also: at its suggested 14° it is a **net negative** (right hand presence 47.2% → 1.8%, delivery
  cut 4×) because that default came from a *static desk* capture. Worn value is
  `WMR_CONSTELLATION_TRACKER_GRAVITY_GATE_DEG=30`, via patch 0084 (`patches/monado/controllers-6dof/`).
- **Tuning the yaw prior.** It is **provably inert** — zero rejections across a whole session
  while 3900 solve-yaw corrections ran with errors up to 22.8°. It cannot be tuned into
  usefulness: 98.8% of samples sit below 30°, and the ghost's own error lives inside the same
  band as the legitimate population (0-10° 8.2%, 10-20° 62.0%, 20-30° 27.8%). **No single global
  threshold can separate two populations that occupy the same band.** The yaw prior is the wrong
  instrument, not a mistuned one.
- **`WMR_CONSTELLATION_SEED_FIRST`.** A measured negative: a failing seeded attempt strips blob
  associations the ordinary path needs.
- **Waiting for `solve_yaw_locked`.** The lock is not the blocker; it forms under motion on both
  hands. Note also that it is **monotonic** — it means "has ever converged", never "is converged
  now", so it is not usable as a live trust signal without changing it. (Patch 0146 changed this: 8 agreeing frames to
  trust a heading, and a wrong one is replaced.)
- **"The left hand is worse."** Long carried, now destabilised: the hands **invert** between
  consecutive windows on identical config with the wearer changing nothing (L 3.6/R 62.1, then
  L 74.5/R 0.0). A blob-ownership competition was proposed as the explanation and **refuted by
  its own instrument** (the per-device ownership log showed ~30 blobs sitting unclaimed while
  neither hand reached the 4-blob floor). Treat per-hand asymmetry as unexplained, not as a property of a hand.

## 5. Class B (RETRACTED: not a distance effect, see docs/126 §2)

Measured once, headset aimed at two HID-verified-awake controllers:

| distance | camera samples reaching the tracker |
|---|---|
| 50 cm | healthy — 118 poses / 20 s |
| 75 cm | ~~**zero**~~ |
| 100 cm | **zero** |

> **CORRECTED 2026-09-13, then RETRACTED the same day — see docs/126 §2; the numbers below are
> confounded and are kept only to show what was measured.** Remeasured with `WMR_CONSTELLATION_RAW_SAMPLES_LOG`,
> counting samples *before* every gate rather than poses after them: **50 cm → 610 / 20 s,
> 75 cm → 634 / 20 s, 100 cm → 0.** 75 cm is not merely non-zero, it is indistinguishable from
> 50 cm. The wall sits between **77 cm and 1 m**, and it is a wall — 31.7/s to zero with no
> degradation in between, which is the shape of an angular-resolution limit rather than a
> photometric one. Whether the older table measured a different quantity (delivered poses, after
> the gates) or a different geometry (worn, so a different camera cone) was not established;
> either way the raw-sample numbers above are the ones to plan against.

`WMR_CONTROLLER_CAM_GAIN=255` turns the 75 cm zero into **87 poses**, so the lever exists — but
those poses read 0.556 m for a tape-measured 0.75 m, and the other hand 0.057 m, i.e. gain buys
detections of poor quality — `docs/58`'s addendum reads this as the known correlation between
over-bright LEDs and ghost solves.

**A confound that invalidates any gain/exposure result taken carelessly:** the LEDs are powered
by the controller's own battery, and `docs/46` measured the cell sagging to ~79 (from a settled
~110-115) **under sustained constellation LED load**. Brightness is therefore a function of
charge state, and two runs at different battery levels are not comparable. `docs/59` §2 already
makes battery control a precondition of all three protocols — honour it.

**The trap this creates, already paid for once:** *no blobs at all is indistinguishable from a
dead pipeline* in every counter available. A blackout was diagnosed and retracted here.

`docs/59` designed three protocols for exactly this (absolute scale, visibility-cliff mapping,
gain sweep scored on solve quality) and **none has ever been run**, because all three need a
fixture that holds a controller at exact repeatable distances. A hand and a tape cannot resolve
scale better than ±3 cm — two placements a human called "50 cm" differed by 26 mm.

## 6. The enabler: there is no offline path for controllers, and that is what to build first

The head's equivalent problem was closed in a day once configs could be swept **without a
wearer** (`docs/124`): record one dataset, replay it through the real tracker, compare. The same
move is what makes class A tractable, because a heading/correspondence change needs many
iterations and each one currently costs a donning.

> **Correction, 2026-12-30:** part of this path does exist. Monado's constellation tracker has its own recorder
> (`CONSTELLATION_TRACKER_DATA_RECORDER_OUTPUT=<file>`) and a player in `monado-gui`
> (`CONSTELLATION_TRACKER_DATASET_FILENAME`). The EuRoC recorder described below is a different one, and what is said
> about it still holds. Worn sessions are recorded this way, and patch 0135
> replays them without a GUI, which covers items 2 and 3 of the list below.

**The EuRoC datasets are not that path, and one assumption to the contrary is wrong.** The G2 runs two separate
camera streams with different exposures — `cam_sinks` for SLAM frames and `ctrl_cam_sinks` for
controller-tracking frames (`wmr_camera.c:222-223`, pushed at :683 and :718-719). The EuRoC
recorder is created **inside `t_tracker_slam.cpp`** (:2697), so it records the SLAM stream and
the headset IMU only. **The recorded datasets do not contain the controller-exposure frames, and
the controller LEDs are not in them.** They also contain no controller IMU, which arrives over
HID/Bluetooth and never passes through the tracker.

So the offline path needs, in order:

1. **A recorder on `ctrl_cam_sinks`** — the same `euroc_recorder_create` plumbing, attached to
   the controller frame stream instead of the SLAM one. Mechanically small; the recorder is
   already generic over sinks.
2. **A controller IMU log** alongside it, timestamped in the same clock. This is the part with no
   precedent in the tree and needs care: the constellation solve is only meaningful against the
   fusion state that existed at that frame.
3. **A headless driver** for the constellation tracker equivalent to `monado-cli slambatch`, so a
   recorded pair (frames + IMU) can be re-solved with different correspondence logic.
4. **A `predict-error.py` analogue** for controllers. The existing tool is generic in method
   (interpolate a reference at the sample's timestamp, express the error in body-local axes); it
   needs a controller reference, which is the open question of §7.

## 7. The honest hard part: there is no ground truth for a hand

The head instrument works because `tracking.csv` — Basalt's own later, unextrapolated estimate —
is a fair *local* reference over a ~150 ms horizon. A controller has no equivalent second
estimate. Candidates, none free:

- **A fixture** (`docs/59`): exact, but static only — it answers classes B and C, not A, which is
  a dynamics problem.
- **Solve self-consistency** (reprojection residual of the accepted correspondence): available
  per-frame and cheap, but a confidently wrong correspondence has a *low* residual — that is what
  makes it a ghost. Necessary, not sufficient.
- **Temporal consistency**: a 15 cm step in one frame is not a hand movement. This is the most
  promising instrument *and* the most promising fix, because the same signal serves both.
- **Ride-along with the head**: a controller held rigidly against the headset has a known relative
  pose. Awkward, but it turns a controller into something the SLAM pipeline can reference, and it
  is the only idea here that gives a real dynamic ground truth without new hardware.

## 8. Candidate root fixes, ranked

Everything here attacks the circle in §3 rather than thresholding inside it.

1. **Make yaw observable, so the fusion stops integrating blind.** The bias-under-motion gap is
   the named lever and is the most principled fix. Options: estimate bias during motion from the
   solve-yaw residual itself (a slow observer, not the current per-sample correction); or widen
   `gyro_bias_auto`'s stillness window so it fires more often in real use; or a temperature model,
   since the code already notes bias moves with temperature. Cheapest first experiment: log bias
   and heading residual over a worn session and see how much of the 10-30° is a slowly-varying
   bias (correctable) versus white noise (not).
2. **Temporal correspondence.** Once a correspondence is right, carry it forward and require
   evidence to change it, instead of re-solving blind every frame. Attacks the problem where it
   is decidable and is cheap in CPU — which matters, because `docs/40` showed the search has a
   real CPU budget problem and a 3 ms cap cuts real matches.
3. **Photometric / structural LED identification.** A per-device, per-blob brightness log was
   added during the investigation (patch 0111, in `patches/monado/controllers-6dof/`); nobody has looked at whether it
   discriminates. If LEDs are distinguishable by
   anything other than geometry, the ambiguity that creates class A disappears entirely. Highest
   payoff, least evidence so far.
4. **Seeding from the trusted heading** — generate the assignment *from* it rather than
   judging blind candidates. Recorded as the next lever in late August, then refined by a later reading:
   *"seeding narrows the pool; it cannot choose inside it"*, because the heading noise (10-30°)
   exceeds the LED spacing (20-26° irregular, §3). **So this is downstream of fix 1** and should not be attempted
   before the heading is better — it would inherit the same noise.

## 9. Proposed order of work

| Step | Cost | What it answers | Wearer time |
|---|---|---|---|
| 1. Build the fixture from `docs/59` Option A (string-and-knots) | ~15 min | Removes the orientation confound for any further geometry or range measurement (class B and C were retracted/closed in docs/126) | none |
| 2. Why does a device own zero blobs? (ownership assignment, 4-blob recovery floor; docs/126 §9) | small | The remaining open question behind the former "cliff" | none |
| 3. Instrument the heading: log gyro bias + solve-yaw residual over a worn session | small patch | How much of the 10-30° is correctable bias? Decides whether fix 1 is real | one normal session, no extra donning |
| 4. Controller-frame EuRoC recorder + controller IMU log | medium patch | Makes every later iteration wearer-free | none after the first recording |
| 5. Headless constellation replay + error tool | larger | Turns class A into an offline sweep, as `docs/124` did for the head | none |
| 6. Attack class A per §8, ranked | — | — | one confirmation each |

Steps 1-3 are cheap, answer independent questions, and none of them needs the offline path to
exist. Step 2 in particular could change the priority order: blob ownership going to zero is
the dominant failure in docs/126, so class A is a later fight than first thought. The scale
protocol was dropped because scale is closed (docs/126 §5).

**Do not start at step 6.** The record's own lesson from this problem, earned four times over:
*a window with sleeping controllers or a headset on the desk is not a control, and its zeros are
not a result.* Every claim here that came from a measurement survived; every claim that came from
reasoning about the code was retracted.

---

## 10. First usable worn result (2026-12-30)

Setup: Monado `735e29e4e` with the applied series and the controller patches of the time (now `patches/monado/controllers-6dof/`), both controllers on
a host Bluetooth adapter (`docs/136`), head in 6DoF at 90 Hz. Settings: `WMR_CONSTELLATION_CONTROLLERS=1`,
`WMR_CONSTELLATION_TRACKER_GRAVITY_GATE_DEG=30`, `WMR_CONTROLLER_SOLVE_YAW_CORRECT=0.05`,
`WMR_CONSTELLATION_YAW_PRIOR_DEG=60`, `WMR_CONSTELLATION_SEED_PRIOR=1`. One wearer, one room.

| Session | What the wearer reported |
|---|---|
| Test scene | Smooth in gentle turns. In very fast motion, and with the hands behind the back, both hands jump to one point low on the left. A hand held still jitters by about 0.5 mm |
| Test scene, plus holding the last seen position and smoothing it | Much better, less jitter |
| Propagation VR, about 4 minutes, same settings | Right hand almost perfect: picking up weapons and shooting worked, although it sometimes jumped by about 20 cm and recovered by itself. Left hand almost not seen. A slight forward pitch, and a very mild latency |

- In the first session position was tracked in about 80 % of the samples while the hands were in use. Monado used 240 to
  355 % of a CPU core.
- **The left hand of this session is not explained.** A later case of a hand that never appears had a wrong trusted
  heading, fixed by patch 0146; whether this session had the same cause is not known. The recording shows no swap with the right
  hand and no wrong place. In steady play
  the left had no solve for more than 0.5 s during 7.6 % of the time (right: 1.5 %), with gaps of up to 3 s, and the
  driver's gravity gate dropped 7.9 % of its solves (right: 0.2 %). It was also low, more than 40 degrees below the cameras in
  81 % of its solves (right: 59 %). That makes it worse than the right hand, but not enough to say "almost not seen". The
  driver's log only printed the right hand, so what the game received for the left one is not known.
- **The forward pitch is not in the orientation fusion.** Against the optical solve it leans the other way for the right hand,
  2 to 3 degrees nose up. The driver reports the same pose for grip and aim, and xrizer applies its Oculus Touch grip offset
  (20.6 degrees) to it. That is a candidate, not a finding.
- In steady play, the right hand's jumps of 10 cm and more came after gaps in the solves, not inside continuous tracking.
- The jump to a common point is the placeholder used once the last optical sample is too old. The hold and the smoothing
  are two options, off by default (patch 0118).
- **Hand lag, estimated offline.** The position the game gets is about 40 ms old and was not predicted. Replaying the
  recorded solves of three sessions through the filter at that age, against the later solves (an offline estimate; the
  settings in docs/03 use the 50 ms cap):

  | Median error at hand speed | below 0.1 m/s | 0.1 to 0.5 | 0.5 to 1.5 | above 1.5 |
  |---|---|---|---|---|
  | Smoothing at 2 Hz, no prediction (as worn) | 3.0 mm | 9.3 mm | 32.0 mm | 50.9 mm |
  | Smoothing at 2 Hz, prediction capped at 50 ms | 2.1 mm | 4.9 mm | 12.5 mm | 31.4 mm |

  The prediction (patch 0122) is adapted from patch 0117 of the fork `pingpongcat/reverb-g2`. That fork's own smoothing values (0.7 Hz, beta 3)
  lag more on these recordings: 27.2 mm at 0.5 to 1.5 m/s with the same prediction.
- Not known: whether this repeats in another room or light, and the cause of the pitch.

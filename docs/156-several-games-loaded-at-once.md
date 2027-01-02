# 156 — Several games loaded at once: changing title in about a tenth of a second (2026-12-31)

Purpose: change from one VR game to another without waiting, and without the game in use losing frames. For: whoever runs
several titles in a row on Monado, and whoever maintains patches 0161 and 0162. Status: works in the lab, on one machine and with
one wearer. On 2026-12-31 rounds of two to six titles were played; three stay loaded at a time on an 8 GB card.

**What is published:** patches 0161 and 0162, in [`patches/monado/controllers-6dof/`](../patches/monado/README.md#0161-0162-several-apps-loaded). **The default
build does not apply that series**: without `CONTROLLERS_6DOF=1` the variables below do nothing. With them and `monado-ctl` several titles can be
loaded and changed by hand, see [How to use it](#how-to-use-it). **What is not:** our own scripts, which open the next title, freeze the one that was left, choose which one to close and
read the button. Their rules are described here so that they can be written again.

## Result

Measured on 2026-12-30 (RTX 3060 Ti 8 GB at a 200 W limit, Ryzen 5 5600X, 24 GB of RAM, 90 Hz, 4 ms pacer margin):

| Way of changing | From one title to the next | What the wearer keeps |
|---|---|---|
| Restart Monado and the title | 30-35 s | nothing |
| Keep Monado, close the title, open the next | 7.7-15 s until it draws, mostly 8-12 | tracking, controllers, centre |
| The same, with the next title's Wine prefix already up | 5.1 s (SUPERHOT VR), 8.8 s (Interkosmos), 7.2 s (Blast the Past); one run each | the same |
| **Two or three titles loaded, patch 0161** | **33-44 ms** between the last refresh of one and the first of the other (9 changes, nobody wearing the headset; worn, see the next table) | the same, and each game where it was left |

## The worn rounds (all on 2026-12-31, one wearer)

These names are used in this document and in [docs/158](158-changing-games-elsewhere.md). Gap = time without a new picture.

| Round | Titles | Changes measured | Gap |
|---|---|---|---|
| **six titles** (12 min) | Blast the Past, SUPERHOT VR, I Expect You To Die, Interkosmos, Droid Repair Bay, Propagation VR; two loaded at a time | 11 | 33-89 ms, median 45 |
| **three frozen** (5 min) | SUPERHOT VR, Interkosmos, I Expect You To Die, all loaded | 16 | 33-56 ms, median 44 |
| **five titles** | the six without Propagation VR | 9 | 33-78 ms in seven; 1.3 and 1.5 s to [I Expect You To Die](#one-title-that-is-slow-the-first-time) |
| **with Propagation VR** (10 min) | SUPERHOT VR, Propagation VR, Interkosmos | 17 | 33-56 ms, median 44 |
| **with `0162`** (8.5 min) | the same three | 21 | 33-89 ms, median 45 |
| **two titles** (4 min) | SUPERHOT VR, Propagation VR, with `0162` | 11 | 33-67 ms, median 44 |

## The six-title round

One wearer, 12 minutes, six titles, each visited twice: Blast the Past, SUPERHOT VR, I Expect You To Die, Interkosmos, Droid Repair Bay and
Propagation VR. Only the title in use and the next one were loaded: after each change the old one was closed and the next opened behind.
Same machine and settings as above. Gap = last refresh of one title to the first refresh of the other, from `XRT_METRICS_FILE`:

| Change | Gap |
|---|---|
| Blast the Past to SUPERHOT VR | 89 and 67 ms |
| SUPERHOT VR to I Expect You To Die | 33 and 33 ms |
| I Expect You To Die to Interkosmos | 44 and 44 ms |
| Interkosmos to Droid Repair Bay | 45 and 56 ms |
| Droid Repair Bay to Propagation VR | 45 and 67 ms |
| Propagation VR to Blast the Past | 44 ms; the second time there was no change to measure, see below |

- **Eleven changes, 33 to 89 ms, median 45 ms.**
- The first time I Expect You To Die was shown, its picture stopped once more, for 0.9 s, 0.4 s after it appeared: it opened a new session.
- Propagation VR was closed from its own menu before the next title was loaded. The headset had no new picture for 24 s.
- The first 5 minutes 50 s after the first title was ready are not part of the 12 minutes.

What loading the next title costs the one in use, as refreshes that repeat the previous picture (all titles together):

| Stage | Repeated |
|---|---|
| next title loaded and hidden | 2.1 % |
| closing the previous one, and settling | 8.8 % |
| reading the next one's files | 6.9 % |
| opening it | 10.8 % |
| it loads its first scene | 7.8 % |

It depends on the title in use: Droid Repair Bay repeated 15-21 % while something else loaded, Blast the Past 1-5 % except for one read (47 %).

## Why it is this quick

One `monado-service` owns the headset, the controllers and the centre of the room for every app. It accepts several apps and
shows one, the *primary*. Changing the primary (`monado-ctl -p <id>`) starts nothing and tracks nothing again.

Without the patch this has two problems:

- **A new app takes the display** at its first frame, in the middle of the game in use.
- **A hidden app draws at full speed.** With SUPERHOT VR in front and Propagation VR hidden the card went from 62 W to 199 W.

Patches [0161 and 0162](../patches/monado/README.md#0161-0162-several-apps-loaded) add three options to `monado-service`, off by default:

| Variable | Effect |
|---|---|
| `IPC_NEW_APP_BEHIND=true` | an app that starts while another is in use stays hidden until it is made primary |
| `IPC_HIDDEN_APP_INTERVAL_MS=1000` | a hidden app gets one frame per second; its first 200 frames come every 100 ms, so that it can load |
| `IPC_PAUSE_HIDDEN_APP=true` (0162) | an app that was shown and is hidden now gets half a second to let go, then one frame per minute |

## How to use it

0. Build Monado with the series that has these patches: `CONTROLLERS_6DOF=1 scripts/bootstrap-lab.sh sources`, then `scripts/bootstrap-lab.sh build`.
   It also changes how the controllers are tracked, see [`patches/monado/README.md`](../patches/monado/README.md).
1. Start `monado-service` with the three variables, then the first title.
2. Start the others, one after another. **Do it before playing**, see the next section.
3. `monado-ctl` lists the apps (`id`, `act`, `disp`, `pid`); `monado-ctl -p <id>` shows that one.
4. Mute the hidden titles in the sound server (`pactl set-sink-input-mute`): hidden does not mean silent. PulseAudio remembers
   the mute for the next launch, so undo it at the end.

## What it costs the game in use

Repeated refreshes per second (of 90) in SUPERHOT VR, from `XRT_METRICS_FILE`:

| Moment | Repeated |
|---|---|
| alone | 0-3, single seconds up to 8 |
| two more titles hidden, 1 frame per second | 0-3, single seconds up to 12 |
| **while another title starts** | **10-20, for about 6 s** |

The loss while loading did not go away with low CPU and disk priority, nor by keeping the loading title on 2 of 12
threads. Its cause was not found. So load everything first and play afterwards.

## What fits together

| Titles | Video memory in use, all of the card | Result |
|---|---|---|
| SUPERHOT VR | 2.7 GB | |
| SUPERHOT VR + Propagation VR | 4.6 GB | changed back and forth |
| SUPERHOT VR + Blast the Past | 4.3 GB | loaded together in this memory test, not changed as a pair here; in the later round of six titles the change between them took 89 and 67 ms |
| SUPERHOT VR + Blast the Past + Propagation VR | 6.1 GB | six changes, all alive |

- About 1.7 GB per title here. Three fit on an 8 GB card, a fourth does not.
- A title that needs other `monado-service` settings (The Lab's pacer margin) cannot share the session.
- SUPERHOT VR + Interkosmos + I Expect You To Die: 5.4 GB, with a small OpenXR scene also open.

## Freezing the title you leave

`SIGSTOP` on the title's process leaves it where it was, with no CPU use; `SIGCONT` before showing it again. It keeps its video memory.
First tried with nobody wearing the headset:

| Title | Result |
|---|---|
| SUPERHOT VR (Unity) | resumed after 26 s; an earlier test came back in 110 ms |
| Interkosmos (Unreal 4.14) | resumed after 9.6 minutes |
| I Expect You To Die (Unity) | resumed after 9.7 minutes |
| **Propagation VR (Unreal 4.24)** | **closed when resumed** after about 10 s, with a Direct3D device error (`887A0007`): use `IPC_PAUSE_HIDDEN_APP`, see [below](#a-title-that-cannot-be-frozen-0162) |
| **Blast the Past (Unreal)** | **closed when resumed** after 12.5 minutes, worn, with `LowLevelFatalError` in `RenderingThread.cpp` line 1107 (2027-01-02); loaded behind and left hidden without freezing it, it was shown twice with no trouble; coming back to it after playing it was not tried |
| Droid Repair Bay | not tried |

**Then worn, the "three frozen" round**, for about 5 minutes: SUPERHOT VR, Interkosmos and I Expect You To Die, all loaded and two of them frozen, five
times round. The wearer's verdict: everything worked well.

| Measured, worn | Value |
|---|---|
| Changes | 16, the shortest visit 3 s |
| Gap between titles | 33 to 56 ms, median 44 ms |
| New frames in the first second after the change | 77 to 89 of 87 to 91 |
| Repeated refreshes | SUPERHOT VR 2.8 %, Interkosmos 2.8 %, I Expect You To Die 0.4 % |
| Holes of more than 100 ms | none |

Nothing was loading in those minutes, which is the difference with the six-title round: once every title of a round is open, changing costs the title
in use nothing measurable. The price is video memory, about three titles on an 8 GB card.

In the table of the tests with nobody wearing it, "resumed" means that the process and its OpenXR session went on and it was shown; nobody looked at the picture. The three together, with a
small OpenXR scene, used 5.4 GB of video memory. A frozen title is lost when it is closed or the machine is turned off.

### Which frozen title is closed when memory runs out (2026-12-31)

Five titles do not fit in 8 GB; about three do. The first rule closed the one frozen longest. In a round, that is the one that comes back
soonest, so almost every game started from zero: in the "five titles" round that happened in six of its ten changes (the first one, into the first title, is not in the table). The rule now closes **the one
whose turn is furthest away**, and asks for the memory each title really takes (1.2 to 2.5 GB) instead of 2.6 GB for all of them.
The same round was repeated with nobody wearing the headset: SUPERHOT VR stayed open through both laps, and its two returns took 33 and 44 ms.
With five titles, the others still start from their own save when their turn comes. A round of three keeps them all.

**Then worn, the round "with Propagation VR"**, for 10 minutes: SUPERHOT VR, Propagation VR, SUPERHOT VR again, Interkosmos. Seventeen changes, 33 to 56 ms, median 44 ms; no title was
closed for memory. The wearer found it fluid. The records also show a cost: Propagation VR cannot be frozen, and hidden behind the others
it still uses the card. In three of the four returns from it to SUPERHOT VR the picture hardly moved for the first second (5 to 7 new frames of 91; the other one, 74), and
SUPERHOT VR repeated 11 to 26 % of its refreshes per visit, against 2.8 % when the others were frozen. Video memory was nearly full too (7.7 of 8 GB), so which of the two matters is not known.
Patch 0162 answers this.

**Freeze at once.** The title that was left used to be frozen after 8 s. Hidden, it went on: in a recording of ours (not published), the enemies of SUPERHOT VR had taken
several steps. It is frozen after 1 s now.

### A title that cannot be frozen (`0162`)

Propagation VR closes when it is resumed from `SIGSTOP`, so it stayed hidden at one frame per second, and it went on: its enemies walked up to
a player who was in another game. `IPC_PAUSE_HIDDEN_APP=true` stops it from inside Monado instead, by not giving it frames. Three things were learned
on the way, each from a failed test:

- **Stopped at once, it blocks the others.** It is a full screen window; without frames it never answers the desktop and keeps the focus. SUPERHOT VR came back
  without the focus and paused itself, and Interkosmos did not open. It gets half a second of frames first.
- **Stopped for good, it closes.** Unreal ends a game after 120 s with "GameThread timed out waiting for RenderThread". It gets one frame per minute.
- **If the title is closed while it waits**, Monado has to look at the socket itself, because the waiting thread is the one that would notice.

The same measure in each round that has Propagation VR: SUPERHOT VR when it comes back from Propagation VR. "New frames" are the different ones among the about 91 refreshes of the
first second, counted from its first picture.

| Round | Propagation VR while hidden | Returns | New frames in the first second | Repeated refreshes in the visit |
|---|---|---|---|---|
| "with Propagation VR", worn | one frame per second | 4 | 74, 7, 5, 5 | 11 to 26 % |
| a test, nobody wearing | paused: 7 frames in 167 s, 4 of them in the first half second | 1 | 78 | 3 % |
| "with `0162`", worn | paused | 5 | 77, 89, 86, 74, 63 | 6 to 16 % |
| "two titles", worn | paused | 5 | 86, 81, 87, 85, 87 | 4 to 8 % |

In the test Propagation VR stayed hidden for 2 min 48 s and was shown again in 56 ms.

**Then worn, the round "with `0162`"** (8.5 minutes, SUPERHOT VR, Propagation VR, SUPERHOT VR, Interkosmos, a little over five laps): 21 changes, 33 to 89 ms without a new
picture, median 45 ms, and no title closed or loaded again. Hidden, Propagation VR made at most 5 frames per visit elsewhere. Over all its visits,
also those after Interkosmos, SUPERHOT VR repeated 4 to 16 % of its refreshes: less than before, but more than with nobody wearing it. Why is not known.

A frame per minute still moves the game a little: one step, however long the pause was. A title that can be frozen is better frozen.

### Where the time goes (2026-12-31)

Counted from the moment the round decides to change, average of 27 worn changes to a title that was frozen, in the rounds "five titles", "with Propagation VR"
and "with `0162`" (65 to 128 ms, half of
them 82 ms or less). The button is not included: it waits 0.6 s to see whether it is pressed again. The times are Monado's own frame records
(`XRT_METRICS_FILE`) set against the log of our script that asks for the change
(not published).

| Stage | ms |
|---|---|
| Unfreeze the title (`SIGCONT`) | 5 |
| Tell Monado (`monado-ctl -p`, a new process each time) | 28 |
| The title wakes up and starts a frame | 26 |
| It draws the frame, processor and graphics card | 15 |
| Monado takes it and it reaches the panels | 11 |
| **Total** | **85** |

The previous title stays on the display during the first part, which is why the gap without a new picture is shorter, 49 ms on average. The largest part is
starting a program to send one message: a connection that stays open would save most of it. The last step ends at the predicted display time, not
measured on the panels. Titles that waited hidden took 73 ms on average (18 changes, 48 to 96 ms), I Expect You To Die apart.
The later "two titles" round gave 67 ms for its 5 changes to a frozen title (50 to 78) and 74 ms for the 6 to a hidden one. For comparison, a blink of the eye takes
[100 to 400 ms](https://bionumbers.hms.harvard.edu/bionumber.aspx?id=100706).

**The hands come along.** The controllers are tracked by Monado, not by the title, so the hands are where they were when the next title appears. In the
"two titles" round, recorded for this, both hands were in the same place before and after in the ten changes that were compared by eye. Interkosmos shows its hands about 0.3 s after its first picture.

### One title that is slow the first time

I Expect You To Die took 1.3 to 1.6 s to show its first picture, three times out of three, and only the first time it is shown after being loaded. Waiting 10 s more
before the change did not help. When it becomes visible it makes its swapchains again, so it seems to finish loading only then (not proven).
To try: keep the previous game on screen until the new one has delivered a picture.

### What survives

| | Closing the round or making the container again | Turning the machine off |
|---|---|---|
| The exact moment (frozen title) | lost | lost |
| The title's own save, in its Wine prefix on disk | kept | kept |
| Paired controllers | kept | kept |

SUPERHOT VR does write a save (`VRsuper.hot`); how exact it is has not been looked at. To count on the exact moment between sessions, the machine
would have to sleep with the titles frozen, which has not been tried with VR. A copy of the saves outside the prefixes is still to be made.

## Open

- A title that is neither frozen nor paused with `0162` goes on in slow motion, so an enemy can still reach the player.
- `0162` was tried worn with one title that needs it, Propagation VR.
- The picture changes at once, without a fade.
- Nothing knows yet when a title has passed its logos and reached the menu.
- Closing a title costs the one in use repeated refreshes (8.8 % while it closes and settles, in the six-title round). Closing one that is frozen was not
  measured apart.
- Freezing for more than about 20 minutes, or through a suspend of the machine, has not been tried.
- What others do, what the wearer notices, and the limits of these figures: [docs/158](158-changing-games-elsewhere.md).
- Where the time of a change goes, the black in between, and the memory each waiting game takes: [docs/159](159-where-the-change-of-game-spends-its-time.md).
- The standby room, the way out of any game and the sound: [docs/157](157-standby-leaving-a-game-and-sound.md).

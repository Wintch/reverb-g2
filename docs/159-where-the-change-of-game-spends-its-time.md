# Where the change of game spends its time, and the black in between

Purpose: a starting point to compare against, before anything is optimised. For: whoever works on the change of game next. Status: measured 2026-12-31 from the
frame records of rounds played with the headset on; the improvements below are **not built yet**, and their gains are estimates.

Same machine as [docs/156](156-several-games-loaded-at-once.md): RTX 3060 Ti 8 GB at a 200 W limit, Ryzen 5 5600X, 24 GB of RAM, 90 Hz (11.1 ms per refresh).
Both games were already loaded. The clock starts when the script gives the order; the 0.6 s that the button waits for another press come before and are not counted.

## Today: 75 ms, of which 34 ms are black

Average of 19 changes between SUPERHOT VR and Propagation VR (50 to 96 ms). The 85 ms of [156](156-several-games-loaded-at-once.md) is the average of 27 changes over all its titles:

| Stage | Time |
|---|---|
| 1. The order reaches Monado (starts a program each time) | 34 ms |
| 2. The next game wakes up | 14 ms |
| 3. It prepares its picture | 5 ms |
| 4. The card draws it | 10 ms |
| 5. It waits for the next refresh and reaches the screen | 12 ms |
| **Total** | **75 ms** |

The old game is still on the screen during most of stage 1. What the wearer sees as empty is the time between the last picture of one game and the first of the other,
less one normal refresh: 34 ms in these 19 changes. In four worn rounds, one other title included,
it is 37 ms, or 3.3 refreshes (62 changes, recounted on 2027-01-01): 2 refreshes in 12 changes, 3 in 27, 4 in 17, 5 in 4, 6 in 1 and 7 in 1. In those same 62, a frozen game and a
hidden one hardly differ: 38 ms (42 changes) and 36 ms (20 changes, 17 of them to Propagation VR).

### The frame gap: 45 ms

**Frame gap** is the time from the last frame of the old game to the first frame of the new one, on the headset's screen. It is what the wearer can notice. The same 19 changes, 33 to 67 ms:

| Part of the gap | Time |
|---|---|
| The old game's last frame, one normal refresh | 11 ms |
| The new game wakes up (its first, empty picture is lost here) | 14 ms |
| It prepares its first frame | 5 ms |
| The card finishes it | 10 ms |
| It waits for the next refresh | 5 ms |
| **Total** | **45 ms**, 34 of them black |

## Why it is black

- Monado stops showing the old game at the first refresh after the order. The new one has nothing to show yet, because the pictures of a hidden game are thrown away. Until
  it delivers one, the refreshes are cleared to black.
- The first picture of the new game is always empty. In 73 of 73 changes it was discarded: the game asked "should I draw?" before it knew that it was visible again. That costs about one refresh.

75 ms is not a floor, and neither is the black.

## What is worth attacking, in this order

| Change | Black | Total | Size | Risk |
|---|---|---|---|---|
| Keep the old game's last picture until the new one delivers | 34 ms to about 0 | the same | 60 to 90 lines in Monado's multi compositor | the picture turns with the head, but the hands in it stay still for 3 to 5 refreshes; needs a limit of about 100 ms |
| Do not waste the first picture | about -11 ms | about -11 ms | a few lines in xrizer | a hidden game would copy one more picture; the two changes touch each other and must be tested together |
| Keep a connection open instead of starting a program per order | 0 | up to -20 or -25 ms | small helper | has to survive a restart of Monado |

With the last two, the total would be about 40 to 50 ms. Waking the next game earlier gains nothing: it already wakes at once. Waiting for refreshes is at most 5 ms and is delicate work.

Not solved by any of them:

- **A second stop just after the change.** Going to Propagation VR, a picture is held for 43 to 50 ms, shortly after the first one, in 27 of 27 changes. It is inside the
  game's own frame, not in Monado's wait. One cheap thing to try: the script raises the new game's window on the desktop at that moment. Apart from that, the compositor itself was late 36 times within 300 ms after a change (22 to 66 ms). Cause unknown.
- Stage 4 is probably not drawing. In 46 of 73 first pictures it lasted almost the same, 10.7 to 11.3 ms, and it is as long during normal play. A trace has to say what it waits for.
- I Expect You To Die took 1.3 and 1.5 s to draw when it had just been loaded.
- Closing the game in use, instead of changing, leaves 1.0 to 1.5 s of black before the waiting room.
- In one build (before patch 0162) SUPERHOT VR showed its first picture on time and then stood still for almost 1 s in 3 of 4 returns. In the ten changes recorded after that
  patch the longest wait was 78 ms.

## What it costs to keep a game waiting

What has to stay in memory for a game to continue where it was:

| Title | Video memory | RAM | Both |
|---|---|---|---|
| SUPERHOT VR | about 1,700 MB | about 1,200 MB | about 2,900 MB |
| Propagation VR | about 1,700 MB | about 1,000 MB | about 2,700 MB |

- Video memory was read per process; RAM from a few samples, so it is rougher. A title that was loaded but not played yet uses less video memory (SUPERHOT VR: 700 MB).
- Freezing a game stops its processor use. It does not give memory back.
- On an 8 GB card three stay ready at the same time (measured). By calculation only, about 5 on 12 GB, 7 on 16 GB and 10 on 24 GB, the last one also limited by 24 GB of RAM.
- A round can have any number of titles: the one needed last is closed, and the next one loads while you play, in 14 to 27 s.
- Waiting games live in memory. They are lost when the round ends or the machine is turned off. Saving one to disk, video memory included, has not been tried.

Disk is the smaller cost: 1 to 4 GB per title installed (The Lab 16 GB) and 2.2 GB once for Proton and its runtime.

## Other limits

- Propagation VR cannot be frozen: it stays hidden and draws now and then.
- Titles whose hands are turned the wrong way (Interkosmos) keep that error after the change.
- The headset's sound card and wear sensor can drop out during a round; the change itself does not depend on them.

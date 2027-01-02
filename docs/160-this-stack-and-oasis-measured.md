# 160 — This stack and Oasis on the same machine, measured (2026-12-31 and 2027-01-01)

Purpose: what each piece does in both ways of using a Reverb G2 on Linux, what it costs and how late it is. For: whoever has to choose, and whoever works on
what we lack. Status: measured on one machine, by one wearer, mostly in one game (SUPERHOT VR, which both run through OpenXR). Each side has its own meter, so read the differences, not the decimals.

Machine: RTX 3060 Ti 8 GB at a 200 W limit, Ryzen 5 5600X, 24 GB of RAM, 90 Hz, both controllers on a host Bluetooth adapter. Our side ran patch 0163 (the
lenses, published with this chapter) and **three lab settings that differ from the published ones**: head prediction up to 100 ms (published 60), an assumed panel delay of 10 ms (Monado's default, 4) and hand prediction up to 35 ms (published 50).

## The pieces

### This repository: Monado and Basalt
```mermaid
flowchart TB
  V["<b>Headset</b><br/>4 cameras and a motion sensor"] -->|USB| D["<b>Monado: reading</b><br/>cameras and sensors"]
  M["<b>Controllers</b><br/>lights, sensor and buttons"] -->|Bluetooth| D
  D -->|pictures and motion| B["<b>Basalt</b><br/>finds where the head is<br/>about 25 ms from picture to position<br/>in these rounds"]
  D -->|pictures and motion| H["<b>Monado: hands</b><br/>looks for the lights in the pictures<br/>last position seen: about 50 ms old"]
  B -->|head| F["<b>Monado: filter and prediction</b>"]
  H -->|hands| F
  F -->|OpenXR games| J["<b>Game</b><br/>Windows, through Proton"]
  F -.->|OpenVR games| X["<b>xrizer</b><br/>OpenVR to OpenXR"] -.-> J
  J -->|one picture per eye| C["<b>Monado: compositor</b><br/>lens correction, picks the frame<br/>0.5 to 0.8 ms of GPU per frame"]
  C --> P["<b>Panel</b><br/>90 frames per second"]
```

### Oasis and SteamVR
```mermaid
flowchart TB
  V["<b>Headset</b><br/>4 cameras and a motion sensor"] -->|USB| O["<b>Oasis</b><br/>a Windows driver inside Wine<br/>finds head and hands"]
  M["<b>Controllers</b><br/>lights, sensor and buttons"] -->|Bluetooth| O
  O -->|head and hands| S["<b>SteamVR: server</b>"] -->|OpenXR and OpenVR games| J["<b>Game</b><br/>Windows, through Proton"]
  J -->|one picture per eye| C["<b>SteamVR: compositor</b><br/>lens correction, picks the frame<br/>0.6 to 0.8 ms of GPU per frame"] --> P["<b>Panel</b><br/>90 frames per second"]
```

## Measured

| | This stack | Oasis and SteamVR |
|---|---|---|
| A moving hand in the same place as in the frame before (worn, same gestures) | 35-36 % of the frames | 0 % |
| Time with the position of the hands tracked (same rounds) | 62 and 91 % | 100 % |
| Head position against its own rotation, while turning | 19 to 25 ms late (two rounds) | 5 to 9 ms ahead (one round) |
| From the wake of the game to the refresh that shows its frame | 18.5 ms | 14.0 ms |
| Refreshes of the panel without a new frame of the game, worn | 0.5 to 2.6 % (17 rounds, several settings; 1.1 to 2.6 % in the three with the settings above) | 0.01 to 0.7 % (four rounds) |
| Lost frames when a test program stalls on purpose, 12 stalls of 50 ms | 46 | 47 |
| Processor, headset still, nobody wearing, no controllers, game's Wine included, our side with the earlier lenses and a head prediction of 60 ms | 195 % of a core | 55 % of a core |
| Processor, worn, with controllers | not measured | 115 % of a core |
| Memory, without game or Steam, same test | 0.2 GB | 1.7 GB |
| Change of game, from the order to the first frame of the next | 75 ms, both loaded ([159](159-where-the-change-of-game-spends-its-time.md)) | 9.4 and 11.2 s, of which 3.2 and 5.0 s with no game frame at all: it closes one game and opens the other (one run each, nobody wearing). Corrected on 2027-01-02: the 6.7 and 10.5 s given before are when the next game first shows up in the compositor's records (`pid` column of its frame timing), and its first frame comes later |

*Hands* means the controllers. *Worn*: somebody had the headset on and played. *62 and 91 %*: one figure per hand. *Wake*: the moment the runtime lets the game start a frame.

**What the wearer said.** Oasis was never judged blind; several of our rounds were. Oasis: everything right, the controllers' lights clearly brighter, and hands that looked as if they had a pleasant motion blur. This stack:
mostly good when slow, though in some rounds small jumps were visible even then; hands jump when they move fast or far. We think the motion blur is this, and not an effect
added by Oasis: its hand advances in every frame and ours stands still in one of three. Nobody has filmed the panel to confirm it.

## How each figure was taken
- **Hands per frame:** an OpenXR layer that writes what the game receives, the same file on both sides, 2 minutes of the same gestures. Counted while the hand moves 3 to 12 mm per frame.
- **Head position against rotation:** when the head turns, the eye travels on an arm from the neck. The delay is the shift between turn and travel that fits best. Moving the
  data 20 ms on purpose moves the answer by 16 to 23 ms. **It is not the same question on both sides:** ours is the
  pose predicted for the moment the frame is seen, Oasis' is the pose at the moment of asking. That can make ours look later than it is; how much is not measured. Of four Oasis rounds
  one had enough turning and a good fit; another, with a poorer fit, gave 11 to 17 ms ahead. Two rounds of ours with older settings gave 21 to 35 ms late.
- **Wake to refresh:** Monado's metrics file, and SteamVR's frame timing. Different meters.
- **Refreshes without a new frame:** the same count on both sides, without the first 30 s and the last 5 s of each round. Ours from Monado's metrics file; Oasis' from the times of
  SteamVR's frames, which agrees with its own counters (dropped plus extra presents). SteamVR's asynchronous reprojection and motion smoothing were off; Monado's rotational timewarp was on, as by default.

The OpenXR layer that records the hands, the test program that stalls on purpose and the scripts that do the sums are not in this repository yet, so a reader cannot repeat these measurements as they are.

## Not measured
- How long Oasis takes from a picture to a position: it gives no times.
- From a movement to the light of the panel, on either side: it needs a 240 fps camera or a photodiode, and we have neither ([32](32-measurement-toolkit.md)). Oasis declares 15.6 ms from refresh to light.
- Windows itself.

## What we take from it
1. The hand that stands still has a likely cause, reproduced in a simulation, and a candidate fix ([03](03-controllers.md#open)), not worn yet.
2. Large jumps of the hand are lost tracking. Windows adjusts the controllers' lights about 15 times a second; we send nothing ([re-windows/04](re-windows/04-led-model.md)). Other drivers
   read one field of that command as the time of the next picture, but in our capture of Windows it did not behave like a time, so how the lights follow the cameras is not settled. We tried
   sending the command with that field at zero and tracking got much worse ([126](126-constellation-blob-ownership.md), which also found that brightness was not the limit near the headset).
   Lights that are always on have never been tried here.
3. The head's position is late, we think, mostly because of our own filter (the delivered position against the raw tracker: 48 ms behind at its usual setting, 16 with a faster one; a different measure from the one in the table). The wearer preferred the slow one in both blind pairs: the noise has to go down first.
4. Keeping several games loaded, and the memory, are where this stack is ahead.

# 157 — Standby room, leaving any game, and a silent headset (2026-12-31)

Purpose: keep the headset ready between games, give every game the same way out, and explain why a whole round had no sound.
For: whoever runs a round of games on [docs/156](156-several-games-loaded-at-once.md). Status: works in the lab. The changes between games
were worn, and so was leaving to the room, with four short presses of the Windows button.

**What is published:** patch 0026 of [`patches/hello_xr-player`](../patches/hello_xr-player/README.md) (the room and the wear sensor), the Monado patches of
[docs/156](156-several-games-loaded-at-once.md), which need a build with `CONTROLLERS_6DOF=1`, and `monado-ctl`. **What is not:** the program that reads the buttons, the return to the room, the automatic
switch-off and the volume control. They are scripts of our own lab, described here as a design that worked, not as something this repository installs.

## The buttons

They are read from the controllers' own reports, next to Monado, so they work the same in every game, native OpenXR or not.

| Button, either controller | What happens |
|---|---|
| Windows, one short press | recentre the view |
| Windows, two or three short presses | the next game |
| Menu (three lines), short press | the game's own menu, untouched |
| **Windows, four short presses** | **leave the game, back to the standby room** (worn 2026-12-31). Holding Menu 1.2 s did this before; it is now off, and can be turned back on in the button script, which is not in this repository yet |

- **Do not hold the Windows button**: that switches the controller off.
- SUPERHOT VR: its pause menu is the menu button of the *left* controller. This was confirmed worn through xrizer, and has not been
  checked again since the game runs on OpenXR directly.
- Known problem: Monado's Touch remap also sends the Windows button as the game's menu click (`wmr_controller_hp.c`), so a press on the
  left controller to change games may open the pause menu of the game in use. Not measured, not patched.

## The standby room

A small OpenXR scene (`hello_xr`, patch 0026) that shows the controllers and eight cubes 4 m away. It is always the first app, so there
is something with tracking to look at before, between and after games.

| Step, nobody wearing the headset | Measured |
|---|---|
| from nothing to the room open and a first game loaded behind it | 42-45 s |
| from closing a game to the room | 0.8 s |
| three games and the room, video memory of the whole card | 5.4 GB of 8 |

With nobody wearing the headset it switches itself off, after 5 minutes in the room or 10 in a game (the exit was tested with 60 s).
Monado reads the wear sensor only while the app in front asks for `XR_EXT_user_presence`; without patch 0026 the room never knew.

Leaving a game freezes it, so coming back continues where it was. Three games, each left and one entered again, with the commands sent from a terminal: all worked.
Propagation VR is hidden and not frozen, because it closes when it is resumed ([docs/156](156-several-games-loaded-at-once.md)).

## A round with almost no sound

**Symptom:** the games played, the outputs were connected and not muted, the headset card had a normal level, and almost nothing was heard.

**Cause:** the sound server remembers a volume for each output *name* and applies it a moment after the output appears. Both outputs of the
chain (`reverb`, where the games play, and `reverb_usb`, the headset) had come back at 15 %, which is -49 dB each.

| SUPERHOT VR, first output back at 100 %, second still at 15 % | Level |
|---|---|
| at `reverb` | -36.5 dB |
| at `reverb_usb`, what goes to the headset | -85.9 dB, 49.4 dB less |

With both at 15 % the loss doubles, about 99 dB: silence. After the fix a test tone reached both outputs at the same level (-25.0 dB).

**Fix, in this order:** headset off the head; the headset's own card turned down; then both outputs to 100 % (`pactl set-sink-volume reverb 100%`, the
same for `reverb_usb`); then the card up slowly, to 80 % at most. From there on the volume is set only in the card. After each reconnection the
outputs are checked again, always with the card down first, so that a correction never arrives as a blast.

A silent game is not always a fault: Interkosmos and I Expect You To Die play nothing on their first screen until a button is pressed.
[`container-test/headset-audio.sh`](../container-test/headset-audio.sh) does not hold the volumes yet.

## Loud noise

A loud noise was heard twice in the headset, once after its USB branch dropped and came back. **The cause is not proven.** What is done meanwhile:
the card never goes above 80 % (-11.6 dB), it is silent after each reconnection and while nobody wears the headset, and it rises over 1.5 s.
Do not wear the headset for a first test of a new sound setup.

## Does the view creep?

A wearer noticed the view settling or moving slowly. With the headset off the head for 2 min 45 s after the "three frozen" round of
[docs/156](156-several-games-loaded-at-once.md#the-worn-rounds-all-on-2026-12-31-one-wearer), not touched as far as we know, the
reported position (means of 5 s) wandered within 4 to 7 cm on each axis, and ended 6 cm away in one horizontal direction. So part of it is
the tracking itself, also at rest. How much is added in motion was not separated from the wearer's own movement.
Next test: the same scene in bright and in dim light.

## Open

- Leaving with the button, worn, in each title; the pause menu and the exit of each title, written down one by one.
- Waking all this with one press while everything is off.
- Loading the next title still costs the game in use 7-11 % repeated refreshes, against 2 % when nothing is loading.
- A loading screen with a percentage was built and never worn; it is not published.

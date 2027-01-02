# 158 — Changing games: this project and others (2026-12-31)

Purpose: say what is and is not special about the quick change of [156](156-several-games-loaded-at-once.md), with sources. For: whoever compares
it with what they already use. Status: our own column is measured; the others come from the press and project pages, read on 2026-12-31, and were not measured by us.

| Where | What happens when you change games | Time |
|---|---|---|
| **This project**, next game already loaded | the next one is shown; the one you leave is frozen where it was, or hidden | 33-89 ms without a new picture, in [six worn rounds](156-several-games-loaded-at-once.md#the-worn-rounds-all-on-2026-12-31-one-wearer); one title took 1.3-1.5 s the first time it was shown. From the order to the new picture: [85 ms on average](156-several-games-loaded-at-once.md#where-the-time-goes-2026-12-31) |
| This project, preparing the next game behind | files read into memory, then the game opens | 18-22 s, three titles |
| Oasis + SteamVR on Linux, same headset | one game closes, the next opens | 9.4 and 11.2 s from the order to the first frame of the next game, with 3.2 and 5.0 s in which no game hands in a frame; one run each, same PC as ours, nobody wearing the headset (2027-01-01, [160](160-this-stack-and-oasis-measured.md)). Until 2027-01-02 this row said 6.7 and 10.5 s: that is when the next game first shows up in the compositor's records, before it has a frame. Older, from our logs of 2026-10-03: 11-19 s from the start of the process until the game reaches the SteamVR compositor (7 starts, 5 titles), on another PC, without closing the previous game |
| Windows, same headset | | no measurement of ours found |
| Xbox Series, Quick Resume | several games are saved to disk and come back where they were | [about 6.5 s](https://www.videogameschronicle.com/news/xbox-series-xs-quick-resume-feature-supports-at-least-3-games/), [8.1 s](https://kotaku.com/how-the-xbox-series-x-s-quick-resume-feature-works-and-1845578017) |
| PlayStation 5 | [one game open at a time](https://screenrant.com/how-ps5s-switcher-is-different-from-xbox-series-xs-quick-resume/); the other one is closed | one game's start: [4 to 11 s](https://www.resetera.com/threads/ps5-loading-times-round-up-cold-boot-resume-next-gen-games.320380/), depending on who timed it |
| GeForce NOW, Xbox Cloud Gaming | | no timed change found, so no figure here |

## Limits of these figures

- **The next game has to be loaded already.** The time was not removed: it was moved to while you play. It costs video memory (about three
  titles on 8 GB) and, while it loads, some repeated pictures in the game in use.
- It is not a comparison of speed with Windows or a console: nothing was timed in the same conditions. Oasis was timed on the same PC with the same two games, once in each direction.
- Quick Resume survives turning the console off. This does not.

## Is it new?

- **Freezing a game is not new.** [Pause Games](https://github.com/popsUlfr/SDH-PauseGames) for the Steam Deck uses the same signals on several games, and
  [Nyrna](https://github.com/Merrit/nyrna) freezes programs on Linux and Windows. Neither gives the memory back. [Deep Pause](https://steamdeckhq.com/news/deep-pause-give-steam-deck-quick-resume/)
  promises to, and was not public in October 2026.
- **Showing one of several OpenXR apps is not new** either: it is Monado's own `monado-ctl -p`.
- In VR, we searched and found no other project that keeps several games loaded, freezes them and changes between them like this. That is a search,
  not a proof.

## What the wearer notices

- A short black blink, and nothing else, in the wearer's own words. In a recording of ours (not published) the first picture of Interkosmos is black.
- **The position does not reset.** One tracker serves every game. No change of game recentres the view by itself. Over the 16 changes of the
  ["three frozen" round](156-several-games-loaded-at-once.md#freezing-the-title-you-leave) (5 minutes) the largest step between two position
  readings (30 per second) was 1 cm, inside the wearer's normal movement. But each game puts the player at its own place and height.
  Apart from the changes, the wearer pressed the recentre button six times in that round; whether because of that or of slow drift is not known.
- In the second after the change, 9 of the 11 changes of the "six titles" round gave 84 to 91 new pictures; one gave 81. The other one, the first time I Expect You To
  Die appeared, stopped for almost a second more.

## What it is good for

Stuck in a hard part: leave it frozen, play something else for a while, come back to the same moment without a menu or a load. It works in any game that
survives being frozen, with or without its own pause.

**After turning the machine off:** we know of no way to save a Windows game with its graphics state. CRIU says that programs using
[hardware devices](https://criu.org/What_cannot_be_checkpointed) cannot be saved; the tools that save the card's state are for compute. Suspending the
whole machine with the games frozen should keep them; it has not been tried with VR.

## Flat games in a headset: what was tried

Only Crysis 2, in August 2026: its own side-by-side 3D worked on the monitor and never reached the headset. A virtual screen exists for
video ([docs/02](02-player-360.md)), not for games. Not tried: WayVR, UEVR on Linux, VRto3D with this headset.

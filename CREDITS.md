# Credits

**Purpose:** name what this project uses and whose work it rests on. **For:** users, the authors named here and anyone reusing
the code. **Status:** state of 2027-01-02; a missing or wrong entry gets fixed through an
[issue](https://github.com/Wintch/reverb-g2/issues).

Scripts and docs here are under the MIT [LICENSE](LICENSE), except the Basalt configuration files and the Hyprland diff in
`scripts/`, which follow those projects' licences ([`LICENSES/`](LICENSES/), which also holds the texts for Monado (BSL-1.0), xrizer (GPL-3.0) and hello_xr (Apache-2.0)). Each patch under `patches/` is under the licence of the project it
patches; authors are in the patch headers. `patches/monado-v26/0001` is the whole Monado series as one change: its message and the
[README](patches/monado-v26/README.md) beside it name whose work it carries. Third-party material inside patches and configs keeps its own terms. Being named
here does not imply endorsement or any connection with this project. Upstream contributor lists:
[`web/index.html`](web/index.html).

## Code we patch or carry

| Project | Authors | Licence | What we use | Ours or carried |
|---|---|---|---|---|
| [Monado](https://gitlab.freedesktop.org/monado/monado) | Collabora and contributors; WMR driver by Jan Schmidt, Nima01, Jakob Bornecrantz, Mateo de Mayo, Rylie Pavlik, Christoph Haag, Moshi Turner and others | BSL-1.0 | OpenXR runtime, `wmr` driver | [`patches/monado/`](patches/monado/README.md). 0095 folds in upstream commits by Mateo de Mayo and Christoph Haag; the same series on 26.0.0 as one change, [`patches/monado-v26`](patches/monado-v26/README.md) |
| [Monado constellation tracker](https://gitlab.freedesktop.org/monado/monado/-/tree/main/src/xrt/tracking/constellation) | Beyley Cardellio, Jan Schmidt and Philipp Zabel (file headers), with Christoph Haag | BSL-1.0 | controller LED tracking | wired to the G2 and modified in `patches/monado/`; on the tracker of 26.0.0, in `patches/monado-v26/` |
| [thaytan/monado](https://gitlab.freedesktop.org/thaytan/monado), `dev-constellation-controller-tracking` | Jan Schmidt | BSL-1.0 | the idea for WMR, the LED packet function, camera slot reference | `controllers-6dof/0108` ports the function; 0015, 0016; the ported function is in `patches/monado-v26/0001` too |
| [Project-VR](https://github.com/AshishKumar4/Project-VR) | Ashish Kumar Singh | patches: those of the patched projects (its README) | NVIDIA 90 Hz groundwork, DRM lease, frame interval | `patches/nvidia/0001-0003` (0002 modified here), `patches/monado/0018`; 0018 is inside `patches/monado-v26/0001` too |
| [pingpongcat/reverb-g2](https://github.com/pingpongcat/reverb-g2) | Marcin Zając | patch: BSL-1.0 (Monado) | controller prediction, tracker prior velocity, IMU bridge | `patches/monado/controllers-6dof/0122-0124`, their work; all three are inside `patches/monado-v26/0001` too |
| [Basalt, Monado fork](https://gitlab.freedesktop.org/mateosss/basalt) of [Basalt](https://gitlab.com/VladyslavUsenko/basalt) | Vladyslav Usenko, Nikolaus Demmel; fork by Mateo de Mayo | BSD-3-Clause ([text](LICENSES/basalt.txt)) | SLAM head tracking; `scripts/basalt-g2-config*.json` and `scripts/basalt-variants/` are configurations for it | [`patches/basalt/`](patches/basalt/README.md) |
| [xrizer](https://github.com/Supreeeme/xrizer) | Supreeeme and contributors | GPL-3.0 | OpenVR on OpenXR | [`patches/xrizer/`](patches/xrizer/README.md) |
| [OpenVR SDK](https://github.com/ValveSoftware/openvr) header 0.9.18 | Valve Corporation | BSD-3-Clause ([text](LICENSES/openvr.txt)) | generated API header | carried whole inside `patches/xrizer/0023` |
| [OpenXR-SDK-Source](https://github.com/KhronosGroup/OpenXR-SDK-Source) | The Khronos Group | Apache-2.0 | OpenXR loader, `hello_xr` | [`patches/hello_xr-player/`](patches/hello_xr-player/README.md), the 360/VR180 player |
| [stb_image](https://github.com/nothings/stb) 2.30 | Sean Barrett and contributors | MIT or public domain | photo loading | carried inside `patches/hello_xr-player/0001`, with its licence text |
| [NVIDIA open-gpu-kernel-modules](https://github.com/NVIDIA/open-gpu-kernel-modules) | NVIDIA | MIT / GPL-2.0 | display driver | [`patches/nvidia/`](patches/nvidia/README.md); 0004 is ours |
| [Hyprland](https://github.com/hyprwm/Hyprland) | hyprwm | BSD-3-Clause ([text](LICENSES/hyprland.txt)) | build fix for the DRM lease test script, which also runs [labwc](https://github.com/labwc/labwc) | `scripts/hyprland-v0.50.1-debian13.diff` |

## Tools and libraries we build or run

Not redistributed here, apart from what the table above says. Each is under its own licence.

| Use | Projects |
|---|---|
| Games on Linux | [Steam, SteamVR and Steam Linux Runtime](https://github.com/ValveSoftware/steam-runtime) (Valve), [Proton](https://github.com/ValveSoftware/Proton) (Valve, with Wine), [GE-Proton](https://github.com/GloriousEggroll/proton-ge-custom) (GloriousEggroll) |
| Oasis comparison | [Oasis Driver for Windows Mixed Reality](https://github.com/mbucchia/Oasis-Driver-for-Windows-Mixed-Reality) (Matthieu Bucchianeri; closed source), [Ignition](https://github.com/BnuuySolutions/Ignition) (Bnuuy Solutions, MIT), with Supremium's Wine USB bring-up ([140](docs/140-games-and-approach-comparison.md)) |
| Driver and containers | NVIDIA user-space driver (proprietary), [NVIDIA Container Toolkit](https://github.com/NVIDIA/nvidia-container-toolkit), Docker |
| Player, audio, Bluetooth | [FFmpeg](https://ffmpeg.org), [PipeWire](https://gitlab.freedesktop.org/pipewire/pipewire), [BlueZ](https://github.com/bluez/bluez), [yt-dlp](https://github.com/yt-dlp/yt-dlp), [Depth Anything V2](https://github.com/DepthAnything/Depth-Anything-V2) (in a separate 2D-to-3D tool, [02](docs/02-player-360.md)) |
| Spoken alerts | [Piper](https://github.com/rhasspy/piper) (now [piper1-gpl](https://github.com/OHF-Voice/piper1-gpl)) and [piper-voices](https://huggingface.co/rhasspy/piper-voices) (each voice has its own terms), [eSpeak NG](https://github.com/espeak-ng/espeak-ng) |
| Analysis and tracing | [OpenCV](https://github.com/opencv/opencv), [NumPy](https://github.com/numpy/numpy), [SciPy](https://github.com/scipy/scipy), [Pillow](https://github.com/python-pillow/Pillow), [Ceres Solver](https://github.com/ceres-solver/ceres-solver), [Tracy](https://github.com/wolfpld/tracy), [Perfetto](https://github.com/google/perfetto) |
| Protocol and Windows traces | [Wireshark](https://www.wireshark.org), [USBPcap](https://github.com/desowin/usbpcap), Sysinternals Process Monitor (Microsoft), [procmon-parser](https://github.com/eronnen/procmon-parser) |
| Reading Windows binaries | [Ghidra](https://github.com/NationalSecurityAgency/ghidra) (NSA), [ILSpy](https://github.com/icsharpcode/ILSpy) |
| Remote access | [Sunshine](https://github.com/LizardByte/Sunshine), Moonlight |
| Base system | Debian, the Linux kernel and the build dependencies listed in `scripts/bootstrap-lab.sh` |

Many patches carry `Co-Authored-By` lines naming AI coding assistants; they are kept in the patch headers.

## People and reports we relied on

| Who | What they contributed | Where |
|---|---|---|
| Jan Schmidt (thaytan) | wrote WMR driver code that several of our first fixes correct; the LED and timesync command; [wmr-utilities](https://gitlab.freedesktop.org/thaytan/wmr-utilities), the reference for controller pairing | [21](docs/21-project-retrospective.md), [126](docs/126-constellation-blob-ownership.md), [03](docs/03-controllers.md); the ported command is in `patches/monado-v26/0001` |
| Ashish Kumar Singh | the original G2 work on NVIDIA | patches `nvidia/0001-0003`, `monado/0018`, [04](docs/04-lab-90hz.md), `monado-v26/0001` |
| Marcin Zając (pingpongcat) | controller motion prediction and IMU bridge | patches `controllers-6dof/0122-0124`, `monado-v26/0001` |
| [Faulto](https://github.com/Faulto/reverb-g2-linux) | a community fork whose review led to two divergence guards and forwarding head angular velocity, reimplemented here | [85](docs/85-faulto-patch-review-and-two-divergence-guards.md), patches `monado/0098`, `0099` |
| [hare_ware](https://gitlab.freedesktop.org/hare_ware/monado) | a new constellation tracking branch that we built and tested; our exposure and LED runs were reported on their tracker | [129](docs/129-phase-a-exposure-led-ab-2026-09-23.md), [135](docs/135-hare-ware-new-constellation-branch-first-test.md), [143](docs/143-hare-ware-clock-fix-desk-ab.md) |
| NVIDIA developer forum reporters; `abchauhan` (NVIDIA) | the [60 Hz bug report](https://forums.developer.nvidia.com/t/reverb-g2-unable-to-drive-more-than-60hz-mode-on-nvidia/337744); reproduction and NVIDIA bug 5923212 | [19](docs/19-nvidia-bug-5923212-followup.md) |
| `dimitriscr` | [Monado issue #332](https://gitlab.freedesktop.org/monado/monado/-/issues/332), where an AMD card drove the G2 at 90 Hz | [12](docs/12-g2-protocol.md) |
| Rylie Pavlik | a comment on !2967 that G2 controllers can use the system Bluetooth | [136](docs/136-g2-controllers-system-bluetooth.md) |
| `xytovl` | Monado [MR !2872](https://gitlab.freedesktop.org/monado/monado/-/merge_requests/2872), which we benchmarked | [141](docs/141-monado-mr2872-fence-benchmark.md) |
| Jakob Bornecrantz (wallbraker) | a review suggestion whose effect we tested | [145](docs/145-prober-string-descriptor-ab.md) |
| [Linux VR Adventures](https://wiki.vronlinux.org/docs/hardware/) | community review and compatibility information | [29](docs/29-source-map.md) |

## Vendor and reference material

| Material | Use |
|---|---|
| [OpenHMD](https://github.com/OpenHMD/OpenHMD) (BSL-1.0), including Jan Schmidt's WMR work | protocol reference: activation command ([10](docs/10-resources.md), [12](docs/12-g2-protocol.md)), LED packet constant ([126](docs/126-constellation-blob-ownership.md), [LED model](docs/re-windows/04-led-model.md)) |
| [Toemmsen96/oasis-bt-patch](https://github.com/Toemmsen96/oasis-bt-patch), [PSVR2Toolkit](https://github.com/BnuuySolutions/PSVR2Toolkit) | read; no code used |
| Microsoft's Windows Mixed Reality driver and the Oasis driver | behaviour studied on Windows for interoperability ([09](docs/09-oasis-driver-re.md), [re-windows](docs/re-windows/README.md)) |
| Articles, datasheets and pages | cited where used; see [10](docs/10-resources.md) and [29](docs/29-source-map.md) |

## Games played for Release 1

SUPERHOT VR, Propagation VR, The Lab, Star Wars: Droid Repair Bay, I Expect You To Die, Blast the Past and Aircar. Other
titles tried are in [23](docs/23-game-compatibility.md), with links, and in [140](docs/140-games-and-approach-comparison.md).

Games and trademarks belong to their owners. This project is not affiliated with HP, Microsoft, NVIDIA, Valve or any studio.

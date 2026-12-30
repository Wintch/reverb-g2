# 24 — Keeping this install up to date without losing VR

The goal: stay on the latest packages, not fall behind out of fear of breaking things —
but never lose a working VR stack to an update with no way back. This chapter is the
procedure, plus two scripts (`scripts/pre-update-check.sh`,
`scripts/post-update-verify.sh`) that do the checking so it isn't done from memory each time,
plus a guard (`scripts/nvidia-patch-guard.sh`) for the one failure those two did not
catch on their own: a driver *package* change that silently drops the patches
(`docs/153-nvidia-patch-loss-2026-11-18.md`).

**Debian 13 (trixie) specific.** Every path, package name, and mechanism here (DKMS,
`/etc/kernel/postinst.d/dkms`, the exact `dkms.conf` PATCH[] convention, GRUB's "Advanced
options" submenu) was checked against this exact install. Never tried on another
distro/release — don't assume it transfers as-is.

**This procedure did not originally check for silent on-disk drift** — files dpkg still
believes it owns but that no longer exist, invisible to `apt`/`dkms status`/`dpkg --audit`
alike. `docs/73-nvidia-symlink-drift.md` found four such missing NVIDIA symlinks (GLX,
NVDEC, VDPAU, CUDA) with zero warning from any of those. `pre-update-check.sh` now runs
`dpkg -V` as a standard section to catch this before it's mistaken for update fallout.

## Why this needs its own procedure at all

Almost everything on this machine is safe to update anytime — desktop apps, codecs,
`jq`, `udisks2`, browsers. None of it touches the GPU/display/USB stack this project
depends on.

**Two categories are not "just update them" territory:**

1. **The kernel** (`linux-image-amd64`, `linux-headers-amd64`, `linux-libc-dev`). A kernel
   bump triggers a DKMS rebuild of the patched NVIDIA module — the same rebuild mechanism
   already confirmed present and working (`/etc/kernel/postinst.d/dkms` hook, standard
   Debian DKMS integration). This is **not inherently risky** — the `PATCH[]` lines in
   `/usr/src/nvidia-<ver>/dkms.conf` (`<ver>` = the installed driver version, see
   `dpkg-query -W nvidia-kernel-open-dkms`; the patches you chose, by default all 4: the DisplayID/VESA fix, the Wayland
   DRM lease enable, the forced max link config (a no-op, see `patches/nvidia/README.md`), and the load-bearing 6bpc-clamp fix that makes
   90Hz possible at all) get reapplied automatically on every rebuild *of that same driver
   version*. A rebuild for a new kernel keeps the patches; a new driver *package version*
   does not (next section). The risk is
   **trusting it blindly** — this project has already lost a session once to exactly that
   (assuming a rebuild did what the tracked patches say, without checking the actual build
   log).
2. **NVIDIA/EGL/Wayland userspace packages** (anything starting `nvidia-`, `libnvidia-`,
   `libegl-nvidia`). **Any change here, even to a driver version you already patched once,
   can silently drop the patches** (see "A driver package change resets the patches" below).
   These need to move in lockstep with the kernel module version, and one
   of them (`libnvidia-egl-wayland*`) is directly in the path GNOME/mutter uses to publish
   the `wp_drm_lease_device_v1` global this entire project's Wayland pipeline depends on
   (it came up mid-diagnosis of a DRM lease issue once, for unrelated reasons, and turned
   out fine, but it is a real dependency to be aware of).

## A driver package change resets the patches

The `PATCH[]` lines and the `.patch` files live inside the package's own source tree,
`/usr/src/nvidia-<ver>/` (`dkms.conf` plus a `patches/` directory, see
`patches/nvidia/README.md`). Installing, upgrading, downgrading or reinstalling
`nvidia-kernel-open-dkms` (also reached through `nvidia-driver-pinning-<ver>`,
`nvidia-open` and similar packages) lays down a fresh stock tree with no `PATCH[]` lines. DKMS
then builds the stock source without any error, and the driver looks perfectly healthy: no
warning from `apt`, `dkms status`, `dpkg -V` or `nvidia-smi`. The only symptom is that the G2
no longer reaches 90 Hz, which nothing but a headset session shows.

This happened on 2026-11-18 (595.71.05 to 595.112.07) and was found three weeks later
(`docs/153-nvidia-patch-loss-2026-11-18.md`).

**After ANY apt change that touches an `nvidia-*` package, run the guard:**

```bash
./scripts/nvidia-patch-guard.sh        # exit 0 = patched, 1 = patches missing, 2 = cannot tell
```

If it reports missing patches, re-apply them for the installed version (root, run by hand;
it builds first and installs only if the build log shows every chosen patch applied):

```bash
./scripts/install-patched-nvidia.sh --check   # every non-mutating step, no root
sudo ./scripts/install-patched-nvidia.sh
./scripts/verify-patched-nvidia.sh     # does the module on disk / in the initrd / loaded carry 0004 (no headset)
                                       # exit 3 = patched on disk and in the initrd, reboot to load it
```

then reboot and finish with the physical check (`scripts/verify-bpc.sh` and a human looking
at the panel at 90 Hz). The install script builds for the running kernel only by default; the
rollback kernel keeps the stock build until it is rebuilt (`ALL_KERNELS=1`, or
`dkms install nvidia/<ver> -k <kernel>` plus `update-initramfs -u -k <kernel>`), and its initrd
can still embed an older driver version (see "Keep the rollback kernel actually working"). Read each script's header for its exact options.

**Optional, recommended: an apt hook** so the guard runs by itself after every dpkg
transaction and prints a warning at the moment the patches are lost, instead of three weeks
later (it only warns and never edits or rebuilds anything; run as root it also writes a syslog line and
the marker file `/var/lib/reverb-g2/nvidia-patch-missing`):

```bash
sudo install -m 0755 scripts/nvidia-patch-guard.sh /usr/local/sbin/reverb-g2-nvidia-guard
sudo install -m 0644 scripts/apt/99reverb-g2-nvidia-guard.conf /etc/apt/apt.conf.d/99reverb-g2-nvidia-guard
```

Check both file headers before installing: the snippet's command path and the installed script
name must match. Not installed by default, and not wired into `bootstrap-lab.sh`.

## Keep the rollback kernel actually working

A healthy state looks like this: `dkms status` shows the nvidia module installed for both
the current kernel and the previous one (kept alongside it, Debian's normal behavior), and
the previous kernel's headers package is present. (A manual `dpkg -l` check once gave a
false negative here for reasons not fully tracked down. Lesson kept on purpose:
**trust `pre-update-check.sh`'s own output over a one-off manual command**, and re-run it
if something here ever looks stale.)

**This isn't self-maintaining, though** — a DKMS build only exists for a kernel that had
headers installed *at the time* something triggered the build. If a future update ever
removes the second-newest kernel's headers, or the second-newest kernel itself gets
purged, the rollback quietly stops being real again until fixed:

```bash
sudo apt install linux-headers-<OLD_KERNEL_VERSION>   # check with: dpkg -l 'linux-image-*'
sudo dkms install nvidia/<ver> -k <OLD_KERNEL_VERSION>   # <ver>: see 'dkms status'
/usr/sbin/dkms status   # should show BOTH kernels as "installed"
```

`pre-update-check.sh`'s "rollback kernel readiness" section checks exactly this — trust
its verdict, don't re-derive it by hand.

**A second way the rollback stops being real: a stale initrd.** `dkms status` can say
"installed" for the old kernel while that kernel's initrd still embeds the nvidia modules of an
*earlier* driver version, because `/etc/initramfs-tools/modules` lists `nvidia`,
`nvidia_modeset` and `nvidia_drm` and the initrd is only regenerated when something runs
`update-initramfs` for that kernel. After a driver version change, the old kernel then boots an
old module against new userspace libraries (found 2026-12-09, `docs/153`). Check it without
booting:

```bash
mkdir -p /var/tmp/irfs && cd /var/tmp/irfs && unmkinitramfs /boot/initrd.img-<OLD_KERNEL_VERSION> .
xz -dc "$(find . -name nvidia.ko.xz | head -1)" > n.ko && /usr/sbin/modinfo -F version n.ko   # must equal the installed driver
cd / && rm -rf /var/tmp/irfs
sudo update-initramfs -u -k <OLD_KERNEL_VERSION>      # if it does not
```

(`dkms install` does not touch the initrd; `scripts/install-patched-nvidia.sh` regenerates it
for every kernel it builds for.)

**Whenever a new kernel becomes "current" after an update (see procedure below), the kernel
that was current a moment ago becomes the new fallback — repeat this for whichever
kernel is now second-newest**, so there's always exactly one proven-working fallback with
a real DKMS build sitting ready, not just an installed-but-untested kernel image.

## The procedure

### 1. Before running `apt upgrade`

```bash
./scripts/pre-update-check.sh
```

Records the current known-good state (kernel, driver version, confirms the chosen patches (all 4 by default) are
applied cleanly in the *current* build log) and flags loudly if the pending upgrade queue
touches the kernel or anything NVIDIA/EGL-related — that's the signal to actually read the
rest of this chapter instead of just running `apt upgrade` on autopilot.

### 2. Run the upgrade

```bash
sudo apt update && sudo apt upgrade
```

Ordinary desktop-package-only upgrades: nothing else needed, go about your day.

**If the kernel or an nvidia-/libnvidia-/libegl-nvidia- package was in the list:**

### 3. Reboot

The DKMS postinst hook builds the new module automatically at this point — no manual
`dkms install` needed, it's already wired up (`/etc/kernel/postinst.d/dkms`). For a kernel
bump the patches are re-applied from the same driver tree. If the list also changed the
*driver* package, run `./scripts/nvidia-patch-guard.sh` **before** rebooting: if it reports
missing patches, fix them first (previous section) so the one reboot already loads the
patched module.

### 4. After rebooting, before trusting VR again

```bash
./scripts/post-update-verify.sh
```

Checks, in order, refusing to say "OK" if any of them fails:

1. The running kernel actually matches the newest installed one (i.e., the reboot really
   picked it up — a stale GRUB default can leave the old kernel booting).
2. `dkms status` shows the nvidia module **installed for the currently running kernel**,
   not just installed for some kernel.
3. The freshest DKMS `make.log` shows **every chosen patch** (all 4 by default) applied with no `FAILED`/reject —
   the same check that used to be done by hand, now scripted.
4. `scripts/verify-bpc.sh` — the bpc-specific check (this is the one load-bearing patch
   for 90Hz existing at all; the other three matter but this one is the whole ballgame).
5. `scripts/preflight.sh` — USB/controllers/HMD connector, the same check used before
   every test session.

If you did not use `pre-update-check.sh`/`post-update-verify.sh` (for example a direct
`apt install nvidia-...`), the guard above is still the minimum check; the update scripts do
not run themselves.

**Then — this doesn't get automated, per this project's core rule** — put the headset on
and run a real `jack-in-wayland.sh 1 6dof` session, confirm 90Hz with real content, before
considering the update fully trusted. Logs passing is necessary, not sufficient.

### 5. If step 4 fails anything

**Rollback**: reboot, pick "Advanced options for Debian" at the GRUB menu, boot the
previous kernel entry (the one made a real fallback in 'Keep the rollback kernel actually working' above). VR should
work immediately on that kernel — no rebuild needed under pressure, because the DKMS build
for it was already proven working beforehand. Debug the new kernel/driver combination at
leisure from there, not from a broken VR stack with the clock running.

## Notes from the first end-to-end run

`post-update-verify.sh` caught a bug in itself: step 3's `reject|FAILED` grep on the
fresh `make.log` false-positived on mangled C++ symbol names (`messageFailed`,
`RejectedByHW`, ...) inside harmless `objtool` "naked return" warnings — nothing to do with
whether the patches applied. The script now checks for real patch-reject markers and the
build's own `# exit code: 0` line instead of a bare keyword grep.

One side note, not a regression: NVDEC rejects a 4320 px video width
(`Video width 4320 not within range from 48 to 4096`) and falls back to software decode,
which still reaches roughly 55-60 fps with no visible impact.

## General rule: verify a handoff bundle before trusting it

Moving a branch between two machines as a `git bundle` is safe against the "patch no
longer applies" failure class, but a bundle file does not carry its own HEAD or date, so a
stale one looks exactly like a fresh one. A stale bundle once made a finished fix look
broken: the receiving side built it, concluded "not quite working", and the one commit
that completed the job was never in the file.

- Before handing off: `git rev-parse <branch>`, then `git bundle create handoff.bundle <branch>`
  and `git bundle verify handoff.bundle` (confirms a complete, self-contained history).
- After fetching: `git fetch handoff.bundle <branch>:<branch>` and compare
  `git log -1 --oneline <branch>` with the SHA the source side reported.
- Always state the exact commit SHA that was tested when reporting a result. "I tried the
  branch" is not verifiable later; "I tried `abc1234`" is.
- Prefer a bundle over loose `.patch` files for machine-to-machine handoffs: `git am` needs
  matching context, a bundle fetch does not.

## What NOT to do

- Don't run `apt upgrade` mid-VR-test-session (confounds any debugging already in
  progress — if something breaks, you won't know if it's the update or whatever you were
  already chasing).
- Don't assume a driver *version* change keeps the patches because the previous version had
  them (`docs/153`): check `PATCH[]` and the build log for the new version every time.
- Don't assume a clean `apt upgrade` exit code means the DKMS rebuild also succeeded
  cleanly — DKMS failures during a kernel postinst don't always fail the whole `apt`
  transaction loudly. Always check the make.log, don't infer it from apt's own output.
- Don't purge old kernels (`apt autoremove --purge` on old `linux-image-*` packages)
  until confident the new one is solid — that's deleting the rollback.

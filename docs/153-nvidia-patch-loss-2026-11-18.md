# 153 — The NVIDIA patches were silently lost on 2026-11-18 and nobody noticed for three weeks

**Found 2026-12-09** on iashur. The module running since 2026-11-18 was the **stock**
595.112.07 build: none of the four patches in `patches/nvidia/` (DisplayID fixes `0001`,
HMD lease enablement `0002`, the no-op `0003`, the 90 Hz fix `0004`) was in it. Nothing
complained, because every check that would have caught it is a manual script that nothing
calls. Recovered the same day (build, install, load verified). **The physical 90 Hz wear test
on the rebuilt driver is NOT done yet; until it is, nothing here claims 90 Hz works on
595.112.07.**

Read this together with `docs/24-safe-system-updates.md` (the update procedure, now amended
by this incident), `docs/13-bug-6bpc.md` (what `0004` fixes) and `patches/nvidia/README.md`.

## What happened

All times are the machine's local time, taken from `/var/log/apt/history.log` and
`/var/log/apt/term.log` on iashur (2026-11-18):

| Time | Transaction | Effect |
|---|---|---|
| 03:11:49 | `apt install nvidia-driver-pinning-595.112.07 ...` | installs the 595.112.07 pinning package and removes `nvidia-driver-pinning-595.71.05` |
| 03:15:08-03:17:57 | `apt install nvidia-open nvidia-driver-libs:i386 nvidia-opencl-icd` | upgrades `nvidia-kernel-open-dkms` 595.71.05 to 595.112.07 (plus the userspace libraries). `term.log` shows DKMS removing 595.71.05 and then `Building initial module nvidia/595.112.07` for 6.12.111 and for 6.12.115 |
| 03:19:45 | a new boot starts (`journalctl --list-boots`) | the freshly built stock module is loaded |

A package change to the driver, even to a version you had already patched once, installs a
fresh `/usr/src/nvidia-<ver>/` tree from the package. The `PATCH[]` lines that make DKMS apply
our series live in that tree's `dkms.conf`, so they are gone, and the `.patch` files we had
copied into the old version's `patches/` directory are not carried over. DKMS then builds the
stock source without error. The result is a perfectly healthy-looking driver at a newer
version.

Consequence for the headset: no `0004` (the DP link is driven at 6 bpc again, so no 90 Hz,
`docs/13`), no `0002` (no Wayland HMD lease from the patched path, and the RandR-preferred
native mode hunk), no `0001` DisplayID/DSC fixes. The patched series (`0001`-`0004`) had
only ever been installed for 595.71.05.

## Evidence (commands to run on the machine)

Run with `ssh iashur '<cmd>'`; none needs root. The first two show the state as it was found
on 2026-12-09, before the recovery; the DKMS build log keeps showing it today for the kernel
that was not rebuilt.

```bash
# 1. The 03:16 DKMS build log of the stock tree: zero patches applied.
f=/var/lib/dkms/nvidia/595.112.07/6.12.111+deb13-amd64/x86_64/log/make.log
ls -l --time-style=long-iso $f ; grep -c "Applying patch" $f
#   -rw-r--r-- ... 2026-11-18 03:16 ...      0

# 2. The dkms.conf of the package tree: before the recovery it had no PATCH[] lines.
grep -c '^PATCH\[' /usr/src/nvidia-595.112.07/dkms.conf
#   found 2026-12-09 (before the recovery): 0 ; after the recovery: 4

# 3. Which driver is loaded, which sources exist.
cat /proc/driver/nvidia/version | head -1
ls /usr/src | grep nvidia
# /usr/src/nvidia-595.71.05 held only its patches/ directory (the package tree was gone)

# 4. The apt side.
zcat -f /var/log/apt/history.log.1.gz | grep -n 'Start-Date: 2026-11-18' -A3 | cut -c1-200
zcat -f /var/log/apt/term.log.1.gz | grep -n 'Building initial module nvidia/595.112.07'
```

**Caution, a trap in check 2's neighbour.** `grep -n 'bpc < 8'
/usr/src/nvidia-<ver>/src/nvidia-modeset/src/nvkms-dpy.c` is **not** a discriminating test
once the series is installed through DKMS: the patches are applied to a *copy* at build time and
the tree under `/usr/src` stays stock on purpose (`scripts/verify-bpc.sh` says the same). On
2026-12-09 the stock `bpc < 8` line (`nvkms-dpy.c`, line 3457 in 595.112.07) was there both
before and after the recovery, and after the recovery it is still the unpatched text in
`/usr/src`. What discriminates is (a) the `PATCH[]` lines, (b) `Applying patch ...` plus
`# exit code: 0` in the build log of the kernel you run, and (c) the machine code of the
loaded `nvidia-modeset.ko` (below).

## Why the existing checks did not catch it

What can be proven from the scripts as they were on 2026-12-09 and from the logs:

- **Nothing runs them.** `scripts/pre-update-check.sh` and `scripts/post-update-verify.sh`
  (`docs/24`) are invoked by hand. `/etc/apt/apt.conf.d/` on iashur has no hook of ours. The
  2026-11-18 change was an explicit `apt install` of a pinning package, not the
  `apt upgrade` flow the procedure describes. `pre-update-check.sh` decides "is this
  risky" from `apt list --upgradable`, which does not model a pinning-package switch.
- **Whether `post-update-verify.sh` was run after the 03:19 boot cannot be established**:
  the script writes no log. Reading it, its step 3 (`make.log` of the running kernel must
  contain all four `Applying patch` lines) and step 4 (`verify-bpc.sh` looks for the `0004`
  `PATCH[]` line in `dkms.conf`) would both have failed on the stock build, so the loss was
  detectable at that point had it been run.
- **A latent weakness in `pre-update-check.sh`**: it picks "the current build log" with
  `find /var/lib/dkms/nvidia -iname make.log | sort | tail -1`. `sort` is lexical, so
  `595.71.05` sorts after `595.112.07` (`printf '/x/595.71.05/a\n/x/595.112.07/a\n' | sort | tail -1`
  prints the 595.71.05 path). While both version directories exist it reports on the older
  build. (Observation about the script as it was on 2026-12-09; the same change that added the
  guard made `pre-update-check.sh` and `post-update-verify.sh` read only the installed
  version's log for the running kernel.)
- **`verify-bpc.sh` accepts a patch found in *any* `/usr/src/nvidia-*/dkms.conf`** (a glob),
  not the one of the installed package, so a leftover patched tree of another version can
  satisfy it. Again an observation, not something that happened here: the 595.71.05 tree
  was already stripped.
- **Docs hard-coded `595.71.05`** (`docs/24`, `bootstrap-lab.sh`'s `NVIDIA_VER`), so a driver
  version change moved the whole procedure off the version the checks look at.
- **No visible symptom without the headset.** `nvidia-smi`, the desktop, Steam and Monado all
  work with the stock module. 90 Hz only fails when the G2 is connected, and the project's
  rule is that visual quality is checked with a human looking in (`CLAUDE.md`); logs and fps
  counters show a clean 90 fps with a dark panel. Whether any headset session took place during
  those three weeks was not checked.

## Recovery done on 2026-12-09

1. **Patches vs sources (no machine state involved).** All four patches applied cleanly
   (`patch -p1`, the way DKMS applies them; offsets only, no fuzz, no rejects) to the stock
   595.112.07 tree and to upstream tag 595.71.05.
2. **Full module build succeeded** on a scratch copy, both with plain `make` and with a
   DKMS-native build (rc=0).
3. **Install, as root, by the install script** (`scripts/install-patched-nvidia.sh`, below).
   `make.log` for 6.12.115 now has four `Applying patch ...` lines each followed by
   `# exit code: 0`, and `dkms.conf` has `PATCH[0]`..`PATCH[3]`:

   ```bash
   ssh iashur 'grep -c "Applying patch" /var/lib/dkms/nvidia/595.112.07/6.12.115+deb13.1-amd64/x86_64/log/make.log'   # 4
   ssh iashur 'grep -n "^PATCH" /usr/src/nvidia-595.112.07/dkms.conf'                                              # 0001..0004
   ssh iashur '/usr/sbin/dkms status'
   ```

   The modules were installed for the **running kernel only** (6.12.115). The rollback
   kernel 6.12.111 still holds the stock 03:16 build (check 1 above), **and its initrd is
   older than that build**: `unmkinitramfs` on `/boot/initrd.img-6.12.111+deb13-amd64`
   (2026-10-28) shows an embedded `nvidia.ko` of version **595.71.05** (the earlier patched
   build), while the DKMS module on disk and the userspace libraries are 595.112.07. Booting
   that kernel therefore loads a kernel module and userspace libraries of different versions,
   which NVIDIA's stack does not support, so **it is likely not a working fallback for the
   GPU at all** (not booted: this is read from the files). `ALL_KERNELS=1` on the install
   script, or `dkms install nvidia/<ver> -k <kernel>` followed by `update-initramfs -u -k
   <kernel>`, makes the fallback consistent again (with the series applied, or stock if you
   rebuild without it); the `PATCH[]` lines now apply to any new build.
4. **initrd regenerated.** `/etc/initramfs-tools/modules` lists `nvidia`, `nvidia_modeset` and
   `nvidia_drm`, so the initrd carries copies of the modules and a stale initrd would load the
   old stock ones before the root filesystem is mounted. The regenerated initrd was
   byte-identical to the installed module (the recovery session's comparison, not
   re-measured here).
5. **After the reboot** (the recovery session's checks): the loaded `nvidia-modeset`
   build-id equals the on-disk file; `nvidia-drm` srcversion is the patched build's (re-read
   while writing this: `/sys/module/nvidia_drm/srcversion` equals `modinfo -F srcversion
   nvidia-drm`, and likewise for `nvidia-modeset`; that proves loaded == on disk, **not**
   patched: `scripts/verify-patched-nvidia.sh` notes that the `nvidia-modeset` srcversion was
   identical for the stock and the patched 595.112.07 build, so only the machine code
   discriminates); the machine code of
   `nvidia-modeset.ko` shows `test %al,%al; je` guarding the 6-bpc clamp, which is `0004`'s
   `bpc != 0` condition compiled in (the stock code has no such test there); the separate
   DKMS module `gpu-unlock` loads fine.

What this proves: the series applies, compiles, installs and loads on 595.112.07, and the
code of `0004` is in the running module. What it does **not** prove: that the panel runs at
90 Hz with 8 bpc, that the HMD lease works from the patched `0002`, or anything about
flicker. Those are physical checks.

### Still pending: the wear test

`scripts/verify-bpc.sh` on the rebuilt driver: byte 18 of `DEVICE_STATUS` must read `08`
**and** a human has to look at the panel in the headset at 90 Hz (`docs/13`, "How to verify the patch took effect",
records why "byte reads 08" alone is not enough). Not done as of this writing. Until it is, 595.112.07 is
"patched and loaded", not "verified". Also still owed: the lease cycle check
(`scripts/lease-test.sh`) on the new build, which `patches/nvidia/README.md` records for
595.71.05 only.

## Prevention

Scripts added with this incident (`scripts/`; read their headers for the exact behaviour):

- **`scripts/install-patched-nvidia.sh`**: (re)applies the series to whatever driver version
  `nvidia-kernel-open-dkms` currently provides (nothing is hard-coded to one version). Refuses
  if the running module and the installed package differ, dry-runs every patch first, edits
  `dkms.conf` only if it has no `PATCH[]` lines (backup kept), builds first and installs only if
  the build log shows an `Applying patch` line per patch and exit code 0, regenerates the initrd,
  and does not reboot or reload modules. `--check` runs every non-mutating step without root.
  Run as root, by the user; it never calls sudo itself.
- **`scripts/verify-patched-nvidia.sh`**: read-only check, no headset needed, that the
  `nvidia-modeset` module on disk, in the initrd and loaded carries `0004` (machine-code
  pattern of `nvDpyGetOutputColorFormatInfo()`; the pattern was compared between a stock and
  a patched 595.112.07 build only, so on another driver version a "cannot find the function"
  result means the check does not apply, not that the module is stock).
- **`scripts/nvidia-patch-guard.sh`**: the automation of "check after every apt change":
  compares the *installed* package's `dkms.conf` and the build logs of the running and the newest
  installed kernel against the four patch names, exit 1 if any is missing, 2 if it cannot tell.
  An older kernel whose build is stock is reported as a note only (`GUARD_STRICT_ALL=1` makes it
  fail); see the rollback-kernel caveat above. It only warns and never edits or rebuilds
  anything; run as root (the apt hook) or with `GUARD_RECORD=1` it also writes a syslog line and
  the marker file `/var/lib/reverb-g2/nvidia-patch-missing`, which it removes once all is patched.
- **`scripts/apt/99reverb-g2-nvidia-guard.conf`**: an optional `apt.conf.d` snippet that runs
  the guard after every dpkg transaction, so the next package change prints a warning at the
  time it happens (`docs/24`, "A driver package change resets the patches").
- `scripts/bootstrap-lab.sh patch-nv` now patches the DKMS tree of the installed driver
  (detected with `dpkg-query`) instead of the hard-coded `NVIDIA_VER`, and
  `pre-update-check.sh` / `post-update-verify.sh` call the guard and compare the installed
  package with the running module.

The rule, restated in `docs/24`: **after any apt change that touches an `nvidia-*` package,
run the guard (or `post-update-verify.sh`)**; an apt hook makes that automatic.

## Upstream status (so the dependency on local patches is clear)

Checked 2026-12-09:

- [NVIDIA/open-gpu-kernel-modules#1275](https://github.com/NVIDIA/open-gpu-kernel-modules/pull/1275)
  is still open and unmerged; the only comment is the CLA bot's (2026-08-05).
- Forum thread 337744 (`docs/19`): NVIDIA staff wrote on 2026-08-28 that engineering was
  reviewing the patches; a new "any updates?" post by a user on 2026-11-21 has no reply.
- The 6-bpc clamp is still in upstream tag 621.73.03 (`nvkms-dpy.c`, `if (info->input.u.digital.bpc < 8)`
  at line 3710).
- The 615-port commit `d2028a13` (the head of PR 1275, branch `fix-dp-6bpc-clamp-undefined-edid-depth` of
  `Wintch/open-gpu-kernel-modules`, dated 2026-09-17) cherry-picks cleanly onto tags 615.78.08, 620.85.02
  and 621.73.03. This was an apply-only test; **nothing was built** on those versions.
- The four-patch 595 series does not apply to 615+ (`0001`, `0002` and `0004` fail there),
  which is why the 615 port exists.

So on any driver version the project still depends on its own patches, and the same
"package change resets the DKMS source tree" trap applies to every version.

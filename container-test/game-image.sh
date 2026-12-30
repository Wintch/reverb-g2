#!/bin/bash
# game-image.sh <SteamLinuxRuntime_4 folder> [tag, default reverb-game:4]: Steam's own runtime as the image for game.sh.
# Steam downloads that folder with any Proton 11 title. Nothing is fetched here and the image is not for redistribution.
# TMPDIR must have room for about 1 GB.
set -euo pipefail
R=$(ls -d "${1:?the SteamLinuxRuntime_4 folder}"/steamrt4_platform_*/ | tail -1); T=${2:-reverb-game:4}; W=$(mktemp -d); trap 'rm -rf "$W"' EXIT
# The folder holds some files under names taken from their checksum, and links and empty files only in its list.
python3 -I - "$R" "$W/root.tar" <<'P'
import gzip, hashlib, io, os, re, sys, tarfile
R, out = sys.argv[1:3]; F = os.path.join(R, "files"); n = {}
un = lambda s: re.sub(r"\\([0-7]{3})", lambda x: chr(int(x[1], 8)), s)
with tarfile.open(out, "w") as t:
    def add(name, kind, mode=0o755, link="", data=b""):
        i = tarfile.TarInfo(name); i.type = kind; i.mode = mode; i.linkname = link; i.size = len(data)
        t.addfile(i, io.BytesIO(data)); n[kind] = n.get(kind, 0) + 1
    for d in ("usr", "etc", "tmp", "proc", "sys", "dev", "run", "steam", "games", "proton", "prefix", "xrizer", "monado"): add(d, tarfile.DIRTYPE)
    for l in ("bin", "sbin", "lib", "lib64"): add(l, tarfile.SYMTYPE, link="usr/" + l)
    for l in gzip.open(os.path.join(R, "usr-mtree.txt.gz"), "rt"):
        if not l.startswith("./"): continue
        w = l.split(); p = un(w[0])[2:]; a = dict(x.split("=", 1) for x in w[1:] if "=" in x)
        name = p if p.startswith("etc/") else "usr/" + p; mode = int(a.get("mode", "755"), 8)
        if p == "etc": continue
        if a["type"] == "dir": add(name, tarfile.DIRTYPE)
        elif a["type"] == "link": add(name, tarfile.SYMTYPE, link=un(a["link"]))
        elif a["type"] == "file":
            b = b"" if a.get("size", "0") == "0" else open(os.path.join(F, un(a["contents"]) if "contents" in a else p), "rb").read()
            if "sha256" in a and hashlib.sha256(b).hexdigest() != a["sha256"]: sys.exit("checksum differs: " + p)
            add(name, tarfile.REGTYPE, mode, data=b)
    add("etc/passwd", tarfile.REGTYPE, 0o644, data=b"root:x:0:0:root:/root:/bin/sh\nvr:x:10099:10099::/prefix/home:/bin/bash\n")
    add("etc/group", tarfile.REGTYPE, 0o644, data=b"root:x:0:\nvr:x:10099:\n")
    add("etc/nsswitch.conf", tarfile.REGTYPE, 0o644, data=b"passwd: files\ngroup: files\nhosts: files\n")
print("files %d, links %d, folders %d" % (n[tarfile.REGTYPE], n[tarfile.SYMTYPE], n[tarfile.DIRTYPE]))
P
docker import -c 'ENV PATH=/usr/bin:/bin LANG=C.UTF-8' "$W/root.tar" "$T-base" >/dev/null
printf 'FROM %s\nRUN ["/usr/sbin/ldconfig"]\nUSER 10099:10099\n' "$T-base" | docker build -q -t "$T" -; docker rmi "$T-base" >/dev/null
docker run --rm --network none --cap-drop ALL --security-opt no-new-privileges --read-only "$T" bash -c '. /etc/os-release; echo "$PRETTY_NAME, $(python3 --version), user $(id -u)"'

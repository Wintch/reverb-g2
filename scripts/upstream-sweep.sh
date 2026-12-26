#!/bin/bash
# upstream-sweep.sh - read-only "what changed upstream since last time" report.
#
#   scripts/upstream-sweep.sh [--no-save]
#
# Looks at the few upstream facts this project depends on and prints only what moved since the
# previous run (the first run prints everything and sets the baseline):
#
#   * Monado `main` head and the head of each merge request listed in MRS
#   * NVIDIA open-gpu-kernel-modules: newest release tags, state of pull request 1275
#   * NVIDIA forum thread 337744: number of posts and the last poster
#   * Basalt and xrizer `main` heads (both carry a patch series here)
#   * forks of this repository on GitHub: who, and when they last pushed
#
# Not covered: comments on the Monado merge requests (reading them needs a token).
#
# It only reads public endpoints (git ls-remote, the GitHub REST API without a token, the forum's
# public JSON). It never posts, comments, pushes, or touches this machine's driver or services.
# The unauthenticated GitHub API is rate limited (60 requests/hour); this uses two.
#
# State lives in ${XDG_STATE_HOME:-$HOME/.local/state}/reverb-g2/upstream-sweep.state (plain
# text, safe to delete). Override the list of Monado MRs with MRS="2967 2968 ...".
#
# Exit status: 0 nothing moved, 10 something moved, 2 an endpoint could not be read (so the
# report is incomplete and the baseline is NOT updated).

set -u

MRS="${MRS:-2967 2968 2969 3004 3020}"
MONADO_URL="${MONADO_URL:-https://gitlab.freedesktop.org/monado/monado.git}"
NV_URL="${NV_URL:-https://github.com/NVIDIA/open-gpu-kernel-modules.git}"
NV_PR="${NV_PR:-1275}"
FORUM_TOPIC="${FORUM_TOPIC:-337744}"
BASALT_URL="${BASALT_URL:-https://gitlab.freedesktop.org/mateosss/basalt.git}"
XRIZER_URL="${XRIZER_URL:-https://github.com/Supreeeme/xrizer.git}"
OWN_REPO="${OWN_REPO:-Wintch/reverb-g2}"
SAVE=1
[ "${1:-}" = "--no-save" ] && SAVE=0

STATE_DIR="${XDG_STATE_HOME:-$HOME/.local/state}/reverb-g2"
STATE="$STATE_DIR/upstream-sweep.state"
NEW="$(mktemp)"; trap 'rm -f "$NEW"' EXIT
incomplete=0

kv() { printf '%s=%s\n' "$1" "$2" >>"$NEW"; }

# --- Monado: main and MR heads (git ls-remote exposes refs/merge-requests/N/head) ---
want=(refs/heads/main)
for m in $MRS; do want+=("refs/merge-requests/$m/head"); done
refs=$(timeout 90 git ls-remote "$MONADO_URL" "${want[@]}" 2>/dev/null)
if [ -z "$refs" ]; then
	echo "!! could not read $MONADO_URL" >&2; incomplete=1
else
	kv monado.main "$(echo "$refs" | awk '$2=="refs/heads/main"{print $1}')"
	for m in $MRS; do
		h=$(echo "$refs" | awk -v r="refs/merge-requests/$m/head" '$2==r{print $1}')
		# A merged or closed MR may lose its ref; record that as "gone" rather than failing.
		kv "monado.mr$m" "${h:-gone}"
	done
fi

# --- NVIDIA open-gpu-kernel-modules: newest tags ---
tags=$(timeout 90 git ls-remote --tags --refs "$NV_URL" 2>/dev/null | awk '{sub("refs/tags/","",$2); print $2}' | sort -V | tail -3 | paste -sd, -)
if [ -z "$tags" ]; then echo "!! could not read $NV_URL" >&2; incomplete=1; else kv nvidia.tags "$tags"; fi

# --- NVIDIA PR state ---
pr=$(curl -s -m 30 -H 'Accept: application/vnd.github+json' "https://api.github.com/repos/NVIDIA/open-gpu-kernel-modules/pulls/$NV_PR" |
	python3 -I -c 'import sys,json
d=json.load(sys.stdin)
print("%s merged=%s comments=%s" % (d["state"], d.get("merged"), d["comments"]+d["review_comments"]))' 2>/dev/null)
if [ -z "$pr" ]; then echo "!! could not read PR $NV_PR (rate limit?)" >&2; incomplete=1; else kv "nvidia.pr$NV_PR" "$pr"; fi

# --- forum thread ---
fo=$(curl -s -m 30 "https://forums.developer.nvidia.com/t/$FORUM_TOPIC.json" |
	python3 -I -c 'import sys,json
d=json.load(sys.stdin)["post_stream"]["posts"]
print("posts=%d last=%s@%s" % (len(d), d[-1]["username"], d[-1]["created_at"][:10]))' 2>/dev/null)
if [ -z "$fo" ]; then echo "!! could not read forum topic $FORUM_TOPIC" >&2; incomplete=1; else kv "forum.$FORUM_TOPIC" "$fo"; fi

# --- Basalt and xrizer main ---
for pair in "basalt $BASALT_URL" "xrizer $XRIZER_URL"; do
	name=${pair%% *}; url=${pair#* }
	h=$(timeout 90 git ls-remote "$url" refs/heads/main 2>/dev/null | cut -f1)
	if [ -z "$h" ]; then echo "!! could not read $url" >&2; incomplete=1; else kv "$name.main" "$h"; fi
done

# --- forks of this repository (an empty list is a valid answer, an error object is not) ---
if fk=$(curl -s -m 30 -H 'Accept: application/vnd.github+json' "https://api.github.com/repos/$OWN_REPO/forks?per_page=100" |
	python3 -I -c 'import sys,json
d=json.load(sys.stdin)
assert isinstance(d, list)
print(",".join(sorted("%s@%s" % (r["full_name"], r["pushed_at"][:10]) for r in d)) or "none")' 2>/dev/null); then
	kv repo.forks "$fk"
else
	echo "!! could not read the forks of $OWN_REPO (rate limit?)" >&2; incomplete=1
fi

# --- compare with the previous run ---
moved=0
echo "== upstream sweep =="
while IFS='=' read -r k v; do
	old=$(grep -m1 "^$k=" "$STATE" 2>/dev/null | cut -d= -f2-)
	if [ ! -f "$STATE" ]; then
		echo "  [baseline] $k = $v"
	elif [ "$old" != "$v" ]; then
		echo "  CHANGED $k: ${old:-(new)} -> $v"; moved=1
	fi
done <"$NEW"
[ -f "$STATE" ] && [ "$moved" = 0 ] && echo "  nothing moved since $(date -r "$STATE" +%F)"

if [ "$moved" = 1 ]; then
	echo
	echo "Next, by hand: see docs/18-monado-upstreaming.md (merge status vs main is"
	echo "  git merge-tree --write-tree <up/main> <mr head> in a Monado clone) and docs/153 for the driver side."
fi

if [ "$incomplete" = 1 ]; then echo "report incomplete: baseline not updated" >&2; exit 2; fi
if [ "$SAVE" = 1 ]; then mkdir -p "$STATE_DIR" && cp "$NEW" "$STATE"; fi
[ "$moved" = 1 ] && exit 10
exit 0

#!/usr/bin/env python3
"""controllers-check.py [seconds]: run before playing. Per G2 controller: report rate, longest gap and battery.

Reads the controllers' Bluetooth hidraw nodes (045e:066a), read only; run it as root (or with access to those nodes).
It can run next to Monado. Keep both controllers moving while it measures: a resting one reports at 20 Hz, a moving one
at 200 Hz. Exit status: 0 both fine, 1 a controller is missing or has a warning.

  --low PERCENT   battery warning threshold (default 25, a chosen value, not a measured limit)
  --gap SECONDS   warn above this gap between reports (default 0.1)
  --light FILE    Monado's controller exposure control file (or its .status file): also print the room light value
  --replay FILE   read a recording instead of the controllers: records of <BQB (hand 0 left / 1 right, time in ns,
                  length) followed by the report
"""
import argparse, glob, os, select, struct, sys, time

SIDES = ("left", "right")


class Hand:
    def __init__(self):
        self.n, self.first, self.last, self.gap, self.battery = 0, None, None, 0.0, None

    def report(self, t, data):
        if len(data) != 45 or data[0] != 1:   # only the input report
            return
        if self.last is None:
            self.first = t
        else:
            self.gap = max(self.gap, t - self.last)
        self.n, self.last, self.battery = self.n + 1, t, data[8]


def nodes():
    found = {}
    for path in sorted(glob.glob("/sys/class/hidraw/hidraw*")):
        try:
            with open(path + "/device/uevent") as f:
                uevent = f.read()
        except OSError:
            continue
        if "HID_ID=0005:0000045E:0000066A" in uevent.upper():
            side = 0 if "- Left" in uevent else 1 if "- Right" in uevent else None
            if side is not None:
                found[side] = "/dev/" + os.path.basename(path)
    return found


def live(seconds):
    hands, fds = [Hand(), Hand()], {}
    for side, path in nodes().items():
        try:
            fds[os.open(path, os.O_RDONLY | os.O_NONBLOCK)] = side
        except OSError as e:
            print(f"{SIDES[side]}: cannot open {path}: {e.strerror}")
    start = time.monotonic()
    while fds and time.monotonic() - start < seconds:
        for fd in select.select(list(fds), [], [], 0.2)[0]:
            try:
                data = os.read(fd, 128)
            except BlockingIOError:
                continue
            except OSError:
                data = b""
            if data:
                hands[fds[fd]].report(time.monotonic(), data)
            else:
                os.close(fd)
                del fds[fd]
    end = time.monotonic()
    for fd in fds:
        os.close(fd)
    return hands, start, end


def replay(path):
    hands, start, end = [Hand(), Hand()], None, None
    with open(path, "rb") as f:
        while len(head := f.read(10)) == 10:
            side, ns, length = struct.unpack("<BQB", head)
            data, t = f.read(length), ns / 1e9
            if len(data) != length:
                break
            start, end = t if start is None else min(start, t), t if end is None else max(end, t)
            if side < 2:
                hands[side].report(t, data)
    return hands, start or 0.0, end or 0.0


def summary(hands, start, end, low, max_gap):
    lines, ok = [], True
    for side, h in zip(SIDES, hands):
        if not h.n:
            lines.append(f"{side}: NO REPORTS (not connected, asleep, or no access to its node)")
            ok = False
            continue
        gap = max(h.gap, h.first - start, end - h.last)   # silence at either end counts
        warn = []
        percent = h.battery * 100 / 255
        if percent < low:
            warn.append("LOW BATTERY")
        if gap > max_gap:
            warn.append("GAP")
        ok = ok and not warn
        lines.append(f"{side}: {h.n / max(end - start, 1e-9):.0f} reports/s, longest gap {gap * 1000:.0f} ms, "
                     f"battery {percent:.0f} % (byte {h.battery}){'  WARNING: ' + ', '.join(warn) if warn else ''}")
    return lines, ok


def light(path):
    if not path.endswith(".status"):
        path += ".status"
    try:
        with open(path) as f:
            values = dict(line.split(None, 1) for line in f if " " in line)
        age = time.time() - os.stat(path).st_mtime
        return (f"room light {values['light'].strip()}, controller exposure {values['requested_us'].strip()} us "
                f"({values['mode'].strip()}), written {age:.0f} s ago")
    except (OSError, KeyError) as e:
        return f"room light: cannot read {path} ({e})"


def main():
    p = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    p.add_argument("seconds", nargs="?", type=float, default=10)
    p.add_argument("--low", type=float, default=25)
    p.add_argument("--gap", type=float, default=0.1)
    p.add_argument("--light")
    p.add_argument("--replay")
    a = p.parse_args()
    if a.replay:
        hands, start, end = replay(a.replay)
    else:
        print(f"measuring {a.seconds:.0f} s, keep both controllers moving", flush=True)
        hands, start, end = live(a.seconds)
    lines, ok = summary(hands, start, end, a.low, a.gap)
    print("\n".join(lines))
    if a.light:
        print(light(a.light))
    return 0 if ok else 1


if __name__ == "__main__":
    sys.exit(main())

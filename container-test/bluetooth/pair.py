#!/usr/bin/env python3
"""pair.py [seconds]: pair the two G2 controllers with the adapter in the order that works (docs/136).

The kernel pairs when the HID control channel is opened; `bluetoothctl pair` must not be used first. Controllers are
found by name, and their addresses are printed only by the last two digits. Runs inside the Bluetooth container.
"""
import re, select, socket, struct, subprocess, sys, threading, time

END = time.time() + float(sys.argv[1] if len(sys.argv) > 1 else 300)


def ctl(*a, t=10):
    try:
        return subprocess.run(["bluetoothctl", *a], capture_output=True, text=True, timeout=t).stdout
    except subprocess.TimeoutExpired:
        return ""


def say(side, addr, m):
    print(f"{time.strftime('%H:%M:%S')} {side} (..{addr[-2:]}): {m}", flush=True)


def chan(addr, psm, t):
    s = socket.socket(socket.AF_BLUETOOTH, socket.SOCK_SEQPACKET, socket.BTPROTO_L2CAP)
    s.setsockopt(274, 4, struct.pack("BB", 2, 0))   # SOL_BLUETOOTH, BT_SECURITY, medium
    s.settimeout(t)
    try:
        s.connect((addr, psm))
        return s
    except OSError as e:
        s.close()
        return e


def paired(addr):
    return "Bonded: yes" in ctl("info", addr)


def work(side, addr, done):
    if not paired(addr):
        c = chan(addr, 0x11, 30)
        if isinstance(c, OSError):
            say(side, addr, f"control channel: {c}")
            return
        i = chan(addr, 0x13, 15)
        say(side, addr, f"control open, interrupt {'open' if not isinstance(i, OSError) else i}")
        n, t = 0, time.time() + 6
        if not isinstance(i, OSError):
            while time.time() < t:
                if select.select([i], [], [], 0.5)[0]:
                    try:
                        n += bool(i.recv(256))
                    except OSError as e:
                        say(side, addr, f"closed: {e}")
                        break
            i.close()
        c.close()
        say(side, addr, f"{n} reports in 6 s, bonded={paired(addr)}")
    if paired(addr):
        ctl("trust", addr)
        done.add(side)
        say(side, addr, "BONDED and trusted: switch it off and on")


agent = subprocess.Popen(["bluetoothctl"], stdin=subprocess.PIPE, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
done, busy, scan, others = set(), {}, None, set()
print(time.strftime("%H:%M:%S"), "searching", flush=True)
while time.time() < END and len(done) < 2:
    working = any(b.is_alive() for b in busy.values())
    if working and scan:              # a page and an inquiry fight for the radio
        scan.terminate()
        scan = None
    if not working and (scan is None or scan.poll() is not None):
        scan = subprocess.Popen(["bluetoothctl", "--timeout", "25", "scan", "on"], stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    seen = ctl("devices")
    if (n := len(set(re.findall(r"Device (\S+)", seen)) - others)):
        others |= set(re.findall(r"Device (\S+)", seen))
        print(time.strftime("%H:%M:%S"), f"{n} new device(s) heard, {len(others)} in total", flush=True)
    for addr, side in re.findall(r"Device (\S+) Motion controller - (Left|Right)", seen):
        if side not in done and not (side in busy and busy[side].is_alive()):
            say(side, addr, "seen")
            busy[side] = threading.Thread(target=work, args=(side, addr, done), daemon=True)
            busy[side].start()
    time.sleep(0.5)
if scan:
    scan.terminate()
for b in busy.values():
    b.join(5)
agent.terminate()
print("paired:", sorted(done) or "none")

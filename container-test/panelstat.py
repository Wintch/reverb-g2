"""panelstat.py <seconds>: what the headset itself reports about its panel (DEVICE_STATUS, 0x05, from 03f0:0580).
Byte 5 = refresh, 18 = bits per colour, 19-20 = htotal, 21-22 = vtotal. Read only; follows the node if it moves."""
import glob, os, select, sys, time
def node():
    for u in glob.glob('/sys/class/hidraw/*/device/uevent'):
        try:
            if ':000003F0:00000580' in open(u).read(): return '/dev/' + u.split('/')[4]
        except OSError: pass
t0 = time.time(); fd = None
while time.time() - t0 < float(sys.argv[1]):
    try:
        if fd is None: fd = os.open(node() or '/nonexistent', os.O_RDONLY | os.O_NONBLOCK)
        if not select.select([fd], [], [], 0.3)[0]: continue
        b = os.read(fd, 512)
    except OSError:
        if fd is not None: os.close(fd); fd = None
        time.sleep(0.2); continue
    if len(b) >= 23 and b[0] == 5:
        print(f'{time.time()-t0:6.2f}s panel: backlight={b[1]} refresh={b[5]} bpc={b[18]} htotal={b[19]|b[20]<<8} vtotal={b[21]|b[22]<<8} | {b.hex(" ")}', flush=True)

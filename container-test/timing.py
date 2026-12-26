"""timing.py <dir>...: camera-to-Monado latency and pose rate from the tracker's own timing.csv."""
import sys
for d in sys.argv[1:]:
    try: L = [l.strip().rstrip(',') for l in open(d + '/timing.csv') if l.strip()]
    except OSError as e: print(f'{d}: {e}'); continue
    cols = [c.strip() for c in L[0].lstrip('#').split(',')]
    R = [[int(x) for x in l.split(',')] for l in L[1:]]
    R = [r for r in R if len(r) == len(cols)][30:]                    # the first second is start-up
    if len(R) < 30: print(f'{d}: only {len(R)} poses, columns {cols}'); continue
    a, b = cols.index('sampled') if 'sampled' in cols else 0, cols.index('received_by_monado') if 'received_by_monado' in cols else -1
    q = lambda v, p: sorted(v)[min(len(v) - 1, int(p * len(v)))]
    lat = [(r[b] - r[a]) / 1e6 for r in R]; gap = [(y[a] - x[a]) / 1e6 for x, y in zip(R, R[1:])]
    print(f'{d}: {len(R)} poses, {len(gap) / sum(gap) * 1000:.1f} Hz | latency ms p50 {q(lat, .5):.1f} p90 {q(lat, .9):.1f} p99 {q(lat, .99):.1f} | gap ms p99 {q(gap, .99):.0f} max {max(gap):.0f}')

"""Independently compare REV06 measurements against the archived REV05 workload."""
import csv
import re
import sys
from pathlib import Path

log = Path(sys.argv[1]).read_text()
packed = bool(int(sys.argv[2]))

def fields(line):
    return dict(re.findall(r"([A-Z_]+)=([0-9.]+)",line))

def key(r):
    return tuple(int(r[k]) for k in ("T","P","BW","ARCH"))

with open("docs/benchmarks/rev05_profile.csv", newline="") as f:
    baseline = {key(r): r for r in csv.DictReader(f)}
profiles = {key(r):r for r in (fields(line) for line in log.splitlines() if line.startswith("PROFILE T="))}
benches = {key(r):r for r in (fields(line) for line in log.splitlines() if line.startswith("BENCH T="))}
assert len(baseline) == len(profiles) == len(benches) == 72
assert baseline.keys() == profiles.keys() == benches.keys()
assert sum(line.startswith("PROFILE T=") for line in log.splitlines()) == 72
for case, b in baseline.items():
    t,p,bw,arch=case
    r=profiles[case]
    host=int(benches[case]["HOST"])
    expected=0
    for q in range(24):
        dim=4 if p==0 or (p==3 and q%3==0) else 2
        physical=2 if arch in (1,3) and dim==2 else 4
        k=64 if p==0 else 1+(q*17+29)%64
        expected+=2*physical*(8*((k+7)//8) if packed else 64)
    assert host==expected,(case,host,expected)
    for name in ("USEFUL_MAC","PHYS_MAC"):
        assert int(r[name])==int(b[name]),(case,name,r[name],b[name])
    # All-K64 frames use identical beat order/count; legacy is the baseline.
    if not packed or p==0:
        for name in ("CYCLES","USEFUL_UTIL","PHYS_UTIL"):
            assert float(r[name])==float(b[name]),(case,name,r[name],b[name])
        assert host==int(b["BENCH_HOST"]),(case,host,b["BENCH_HOST"])
    if p==3 and arch==3:
        print(f"MIXED T={t} BW={bw} HOST={host} CYCLES={r['CYCLES']} BASE_CYCLES={b['CYCLES']} SPEEDUP={int(b['CYCLES'])/int(r['CYCLES']):.4f} UTIL={r['USEFUL_UTIL']}")
print(f"REV06 BASELINE COMPARISON PASS 72 CASES PACKED={int(packed)}")

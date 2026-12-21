"""Compare the same packed host workload against REV06."""
import csv
import re
import sys
from pathlib import Path
log = Path(sys.argv[1]).read_text().splitlines()
prefetch = bool(int(sys.argv[2]))
def fields(line):
    return dict(re.findall(r"([A-Z_]+)=([0-9.]+)",line))
def key(r):
    return tuple(int(r[k]) for k in ("T","P","BW","ARCH"))
with open("docs/benchmarks/rev06_packed_profile.csv", newline="") as f:
    baseline = {key(r): r for r in csv.DictReader(f)}
profiles = {key(r):r for r in (fields(line) for line in log if line.startswith("PROFILE T="))}
benches = {key(r):r for r in (fields(line) for line in log if line.startswith("BENCH T="))}
assert len(baseline) == len(profiles) == len(benches) == 72
assert baseline.keys() == profiles.keys() == benches.keys()
assert sum(line.startswith("PROFILE T=") for line in log) == 72
improved=tied=slower=0
for case,b in baseline.items():
    t,p,bw,arch=case
    r=profiles[case]
    host=int(benches[case]["HOST"])
    assert host==int(b["BENCH_HOST"]),(case,host,b["BENCH_HOST"])
    for name in ("USEFUL_MAC","PHYS_MAC"):
        assert int(r[name])==int(b[name]),(case,name,r[name],b[name])
    # All nonmixed and fixed-mode cases do not cross active modes.
    if not prefetch or p!=3 or arch not in (1,3):
        for name in ("CYCLES","USEFUL_UTIL","PHYS_UTIL"):
            assert float(r[name])==float(b[name]),(case,name,r[name],b[name])
    delta=int(b["CYCLES"])-int(r["CYCLES"])
    improved+=delta>0
    tied+=delta==0
    slower+=delta<0
    if p==3 and arch in (1,3):
        print(f"MIXED T={t} BW={bw} ARCH={arch} HOST={host} CYCLES={r['CYCLES']} BASE_CYCLES={b['CYCLES']} SPEEDUP={int(b['CYCLES'])/int(r['CYCLES']):.4f} UTIL={r['USEFUL_UTIL']}")
print(f"REV07 PERF IMPROVED={improved} TIED={tied} SLOWER={slower}")
print(f"REV07 BASELINE COMPARISON PASS 72 CASES PREFETCH={int(prefetch)}")

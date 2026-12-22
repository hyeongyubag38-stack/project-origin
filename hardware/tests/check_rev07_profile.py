"""REV07 baseline gate. Run from repository root; explicit checks also work with python -O."""
import argparse
import csv
import re
from pathlib import Path


def require(condition, detail):
    if not condition:
        raise ValueError(detail)


def fields(line):
    return dict(re.findall(r"([A-Z_]+)=([0-9.]+)", line))


def key(row):
    return tuple(int(row[k]) for k in ("T", "P", "BW", "ARCH"))


def indexed(rows, name):
    result = {}
    for row in rows:
        case = key(row)
        require(case not in result, f"duplicate {name} case {case}")
        result[case] = row
    return result


def check(log, prefetch, baseline_path=Path("docs/benchmarks/rev06_packed_profile.csv")):
    with baseline_path.open(newline="") as f:
        baseline = indexed(csv.DictReader(f), "baseline")
    profiles = indexed((fields(line) for line in log if line.startswith("PROFILE T=")), "PROFILE")
    benches = indexed((fields(line) for line in log if line.startswith("BENCH T=")), "BENCH")
    require(len(baseline) == 72 and baseline.keys() == profiles.keys() == benches.keys(),
            "expected exactly 72 matching baseline/PROFILE/BENCH keys")
    improved = tied = slower = 0
    for case, b in baseline.items():
        t, p, bw, arch = case
        r, bench = profiles[case], benches[case]
        host = int(bench["HOST"])
        clocks, base = int(r["CYCLES"]), int(b["CYCLES"])
        require(clocks > 0 and clocks == int(bench["CYCLES"]), (case, "cycle mismatch"))
        require(float(r["USEFUL_UTIL"]) == float(bench["UTIL"]), (case, "util mismatch"))
        require(host == int(b["BENCH_HOST"]), (case, "host bytes", host))
        for name in ("USEFUL_MAC", "PHYS_MAC"):
            require(int(r[name]) == int(b[name]), (case, name, r[name], b[name]))
        if not prefetch or p != 3 or arch not in (1, 3):
            for name in ("CYCLES", "USEFUL_UTIL", "PHYS_UTIL"):
                require(float(r[name]) == float(b[name]), (case, name, r[name], b[name]))
        require(clocks <= base, (case, "cycle regression over REV06", clocks, base))
        if prefetch and case == (0, 3, 16, 3):
            require(clocks <= 743, (case, "REV07 representative budget", clocks, 743))
        delta = base - clocks
        improved += delta > 0
        tied += delta == 0
        slower += delta < 0
        if p == 3 and arch in (1, 3):
            print(f"MIXED T={t} BW={bw} ARCH={arch} HOST={host} CYCLES={clocks} BASE_CYCLES={base} SPEEDUP={base/clocks:.4f} UTIL={r['USEFUL_UTIL']}")
    print(f"REV07 PERF IMPROVED={improved} TIED={tied} SLOWER={slower}")
    print(f"REV07 BASELINE COMPARISON PASS 72 CASES PREFETCH={int(prefetch)}")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("log", type=Path)
    parser.add_argument("prefetch", type=int, choices=(0, 1))
    args = parser.parse_args()
    try:
        check(args.log.read_text().splitlines(), bool(args.prefetch))
    except (ValueError, KeyError, OSError) as exc:
        parser.exit(1, f"REV07 BASELINE COMPARISON FAIL: {exc}\n")


if __name__ == "__main__":
    main()

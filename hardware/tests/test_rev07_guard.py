"""Negative controls using real PREFETCH=1 output, not synthetic positive baselines."""
import contextlib
import csv
import io
import re
import sys
from pathlib import Path
from check_rev07_profile import check, fields, key

lines = Path(sys.argv[1]).read_text().splitlines()
with open("docs/benchmarks/rev06_packed_profile.csv", newline="") as f:
    baseline = {key(r): r for r in csv.DictReader(f)}
target = (0, 3, 16, 3)
bench = next(line for line in lines if line.startswith("BENCH T=") and key(fields(line)) == target)

def change_cycles(case, cycles):
    result = []
    for line in lines:
        if line.startswith(("BENCH T=", "PROFILE T=")) and key(fields(line)) == case:
            line = re.sub(r"\bCYCLES=\d+", f"CYCLES={cycles}", line)
        result.append(line)
    return result

def reject(name, mutant, expected):
    try:
        with contextlib.redirect_stdout(io.StringIO()):
            check(mutant, True)
    except ValueError as exc:
        if expected not in str(exc):
            raise RuntimeError(f"{name}: rejected for wrong reason: {exc}") from exc
        print(f"NEGATIVE PASS {name}: {exc}")
        return
    raise RuntimeError(f"{name}: mutant incorrectly passed")

with contextlib.redirect_stdout(io.StringIO()):
    check(lines, True)
base = int(baseline[target]["CYCLES"])
reject("representative rollback", change_cycles(target, base), "representative budget")
# Other mixed case must fail even though it has no exact 743 representative budget.
other = (0, 3, 8, 3)
reject("nonrepresentative slowdown", change_cycles(other, int(baseline[other]["CYCLES"]) + 1), "cycle regression")
reject("duplicate benchmark", lines + [bench], "duplicate BENCH")
reject("missing benchmark", [line for line in lines if line != bench], "72 matching")
print("REV07 GUARD NEGATIVE PASS 4 CONTROLS")

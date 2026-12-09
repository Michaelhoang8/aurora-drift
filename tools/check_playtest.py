"""Balance gate for CI: fails the build if the autopilot's playtest drifts outside the target band.

    python tools/check_playtest.py build/playtests/report.json
"""

import json
import sys

# Target band for a skilled player (the autopilot). Too easy is a failure too.
BAND = {"median_wave": (3, 6), "median_seconds": (60, 240), "min_wave": (2, 99)}

report = json.load(open(sys.argv[1]))
failed = False
for key, (lo, hi) in BAND.items():
    value = report[key]
    ok = lo <= value <= hi
    failed |= not ok
    print(f"{'ok  ' if ok else 'FAIL'} {key:15} {value:>8}   target {lo}-{hi}")
print("deadliest:", report["deadliest_counts"], " hit hotspots:", report["hotspot_counts"])
sys.exit(1 if failed else 0)

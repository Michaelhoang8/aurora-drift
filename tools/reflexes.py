"""How far does the bot get when its hands are slow? 100 games for each reaction time, then the same slow hands in calm mode.

    python tools/reflexes.py            runs 1,500 games (about 15 minutes) and writes reflexes/results.json
    python tools/reflexes.py DIR        only gathers reports already in DIR (r0, r50 ... r500 and p0.8 ... p0.5)
"""

import json
import statistics
import subprocess
import sys
import tempfile
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
REACTIONS = range(0, 501, 50)
PACES = [0.8, 0.7, 0.6, 0.5]
SLOW = 250  # what the calm mode runs use: near the usual result of a click-when-it-changes test


def play(folder, name, *extra):
    if not (folder / name / "report.json").exists():
        subprocess.run(["godot", "--headless", "--path", str(ROOT), "--", "--playtest=100", f"--out={folder / name}", *extra], check=True, stdout=subprocess.DEVNULL)
    runs = json.loads((folder / name / "report.json").read_text())["per_run"]
    seconds = sorted(r.get("played_seconds", r["seconds"]) for r in runs)
    return {"seconds": round(statistics.median(seconds), 1), "low": seconds[10], "high": seconds[89], "wave": statistics.median_low([r["wave_reached"] for r in runs]), "past_first": sum(r["wave_reached"] > 1 for r in runs), "games": len(runs)}


folder = Path(sys.argv[1] if len(sys.argv) > 1 else tempfile.mkdtemp())
out = {
    "reactions": [{"ms": ms, **play(folder, f"r{ms}", f"--reaction={ms}")} for ms in REACTIONS],
    "slow": SLOW,
    "paces": [{"pace": 1.0, **play(folder, f"r{SLOW}")}] + [{"pace": p, **play(folder, f"p{p}", f"--reaction={SLOW}", f"--pace={p}")} for p in PACES],
}
(ROOT / "reflexes").mkdir(exist_ok=True)
(ROOT / "reflexes" / "results.json").write_text(json.dumps(out, indent=1) + "\n")
for row in out["reactions"] + out["paces"]:
    print(row)

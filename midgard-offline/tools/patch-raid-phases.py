"""Exact native Enemy.hurt gate for the active local raid boss only."""
from pathlib import Path

ANCHOR = "\thp -= amount\n"
GATE = ('\tif has_meta("svv_raid_hp_floor") and amount > 0.0:\n'
        '\t\tamount = minf(amount, maxf(0.0, hp - float(get_meta("svv_raid_hp_floor"))))\n')

def transform(source: str) -> str:
    if source.count(ANCHOR) != 1:
        raise ValueError("Native Enemy.hurt HP subtraction drift")
    if GATE + ANCHOR in source:
        return source
    if "svv_raid_hp_floor" in source:
        raise ValueError("Partial local raid phase damage gate")
    return source.replace(ANCHOR, GATE + ANCHOR, 1)

def apply(project: Path) -> None:
    path = project / "scripts/core/enemy.gd"
    path.write_text(transform(path.read_text(encoding="utf-8")), encoding="utf-8", newline="\n")

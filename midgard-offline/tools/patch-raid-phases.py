"""Exact native Enemy.hurt gate for the active local raid boss only."""
from pathlib import Path
import re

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

STATS_GUARD = ('\tvar svv_raid_activity: Node = get_node_or_null("/root/SVVCoopActivities")\n'
               '\tif is_instance_valid(svv_raid_activity) and svv_raid_activity.suppress_native_raid_stats():\n'
               '\t\treturn\n')

def transform_stats(source: str) -> str:
    """No ordinary adventure stat credit in the dedicated local raid.

    The separate atomic receipt updates the profile directly and is unaffected.
    Verify the native setter is a void instance method before inserting a guard.
    """
    headers = list(re.finditer(r"(?m)^func\s+add_stat\([^\n]*\)\s*(?:->\s*void\s*)?:[ \t]*\n", source))
    if len(headers) != 1:
        raise ValueError("Native Save.add_stat void contract drift")
    index = headers[0].end()
    if source[index:].startswith(STATS_GUARD) and source.count(STATS_GUARD) == 1:
        return source
    if "suppress_native_raid_stats" in source:
        raise ValueError("Partial raid stats guard")
    return source[:index] + STATS_GUARD + source[index:]

def apply(project: Path) -> None:
    enemy = project / "scripts/core/enemy.gd"
    save = project / "scripts/autoload/save.gd"
    changed_enemy = transform(enemy.read_text(encoding="utf-8"))
    changed_save = transform_stats(save.read_text(encoding="utf-8"))
    enemy.write_text(changed_enemy, encoding="utf-8", newline="\n")
    save.write_text(changed_save, encoding="utf-8", newline="\n")

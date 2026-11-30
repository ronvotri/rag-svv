"""Exact native Enemy.hurt gate for the active local raid boss only."""
from pathlib import Path
import re
import json

ANCHOR = "\thp -= amount\n"
GATE = ('\tif has_meta("svv_raid_guard") and amount > 0.0:\n'
        '\t\t# Soft burst resistance. Do not drain the pool on a blocked shield hit.\n'
        '\t\tif not has_meta("svv_raid_hp_floor") or hp > float(get_meta("svv_raid_hp_floor")):\n'
        '\t\t\tvar svv_guard: Dictionary = get_meta("svv_raid_guard")\n'
        '\t\t\tvar svv_full_damage: float = minf(amount, maxf(0.0, float(svv_guard.remaining)))\n'
        '\t\t\tsvv_guard.remaining = maxf(0.0, float(svv_guard.remaining) - svv_full_damage)\n'
        '\t\t\tamount = svv_full_damage + (amount - svv_full_damage) * clampf(float(svv_guard.overflow), 0.001, 1.0)\n'
        '\tif has_meta("svv_raid_hp_floor") and amount > 0.0:\n'
        '\t\tamount = minf(amount, maxf(0.0, hp - float(get_meta("svv_raid_hp_floor"))))\n')

def transform(source: str) -> str:
    if source.count(ANCHOR) != 1:
        raise ValueError("Native Enemy.hurt HP subtraction drift")
    if GATE + ANCHOR in source:
        return source
    if "svv_raid_hp_floor" in source or "svv_raid_guard" in source:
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
    # An unannotated method may still return a value. Do not silently
    # change that contract to a bare return in the scoped raid.
    tail = source[index:]
    boundary = re.search(r"(?m)^\S", tail)
    body = tail[:boundary.start()] if boundary else tail
    if re.search(r"(?m)^[ \t]+return[ \t]+[^#\s]", body):
        raise ValueError("Native Save.add_stat returns a value")
    if source[index:].startswith(STATS_GUARD) and source.count(STATS_GUARD) == 1:
        return source
    if "suppress_native_raid_stats" in source:
        raise ValueError("Partial raid stats guard")
    return source[:index] + STATS_GUARD + source[index:]

def review_stats(source: str) -> tuple[str, dict]:
    """Optional preventive guard, never a reason to bypass Save acceptance.

    Only install when the recovered method can accept a bare return. A
    different return contract stays untouched and must still pass the
    unchanged native progress regression before any release.
    """
    definitions = list(re.finditer(
        r"(?m)^(?:(static)\s+)?func\s+add_stat\s*\([^\n]*\)\s*(?:->\s*([A-Za-z_][A-Za-z_0-9]*))?\s*:[ \t]*\n",
        source))
    metadata = {"method_count": len(definitions), "return_type": None,
                "static": None, "guard_installed": False, "runtime_verified": False}
    if len(definitions) == 1:
        metadata["static"] = bool(definitions[0].group(1))
        metadata["return_type"] = definitions[0].group(2) or "unannotated"
    # A partially installed guard is never silently accepted.
    if "suppress_native_raid_stats" in source:
        changed = transform_stats(source)
        metadata["guard_installed"] = True
        metadata["reason"] = "verified_existing_guard"
        return changed, metadata
    try:
        changed = transform_stats(source)
    except ValueError as exc:
        if str(exc) not in ("Native Save.add_stat void contract drift",
                            "Native Save.add_stat returns a value"):
            raise
        metadata["reason"] = "incompatible_return_contract"
        return source, metadata
    metadata["guard_installed"] = True
    metadata["reason"] = "compatible_void_contract"
    return changed, metadata


def apply(project: Path) -> None:
    enemy = project / "scripts/core/enemy.gd"
    save = project / "scripts/autoload/save.gd"
    # The actual damage-floor gate is mandatory and still fails closed.
    changed_enemy = transform(enemy.read_text(encoding="utf-8"))
    original_save = save.read_text(encoding="utf-8")
    changed_save, review = review_stats(original_save)
    print("SVV_RAID_STATS_CONTRACT " + json.dumps(review, sort_keys=True), flush=True)
    enemy.write_text(changed_enemy, encoding="utf-8", newline="\n")
    if review["guard_installed"] and changed_save != original_save:
        save.write_text(changed_save, encoding="utf-8", newline="\n")

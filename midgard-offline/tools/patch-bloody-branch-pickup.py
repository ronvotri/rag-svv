#!/usr/bin/env python3
"""Bind only the audited native _collect -> use_branch callsite.

No copied upstream implementation. The original summon still runs. Fail closed
if the recovered signatures, kind discriminator or pickup identity drift.
"""
from pathlib import Path
import re

WRAPPER = '''
# Local offline admission credit; preserve the native branch summon.
func _svv_collect_branch(pickup: Variant, kind: String, by: Player = null) -> void:
	use_branch(kind, by)
	SVVCoopActivities.credit_bloody_branch_pickup(self, pickup, kind, by)
'''
NAME = "_svv_collect_branch"


def method(source: str, name: str):
    matches = list(re.finditer(r"(?m)^func\s+" + re.escape(name) + r"\(([^\n]*)\)\s*(?:->\s*\w+\s*)?:[ \t]*\n", source))
    if len(matches) != 1:
        raise ValueError("Branch collection method contract: " + name)
    m = matches[0]
    tail = re.search(r"(?m)^(?:static\s+)?func\s+", source[m.end():])
    stop = m.end() + tail.start() if tail else len(source)
    return m, stop


def transform(source: str):
    if NAME in source:
        if source.count(WRAPPER) == 1 and source.count(NAME + "(") == 2:
            return source, {"hook_count": 1, "idempotent": True}
        raise ValueError("Partial branch collection hook")
    collect, end = method(source, "_collect")
    use, use_end = method(source, "use_branch")
    if not re.fullmatch(r"\s*kind\s*:\s*String\s*,\s*by\s*:\s*Player\s*=\s*null\s*", use.group(1)):
        raise ValueError("Native use_branch arguments changed")
    if "->" in use.group(0) and "void" not in use.group(0):
        raise ValueError("Unexpected use_branch return contract")
    body = source[use.end():use_end]
    if "BLOODY_BOSSES" not in body or not re.search(r"\bspawn_enemy\s*\(", body):
        raise ValueError("Native branch no longer implements audited summon")
    if re.search(r"\bSave\s*\.\s*(?:add_material|use_material)\s*\(", body):
        raise ValueError("Native branch inventory contract needs review")
    # The known native drop and summon routines must confirm the 'bloody'
    # discriminator before the adapter may classify it.
    drop, drop_end = method(source, "_drop_specials")
    drop_body = source[drop.end():drop_end]
    if not re.search(r'["\']bloody["\']', body + drop_body) or "item_bloody_branch" not in drop_body:
        raise ValueError("Bloody Branch native discriminator not verified")
    params = []
    for raw in collect.group(1).split(","):
        match = re.fullmatch(r"\s*([A-Za-z_]\w*)(?:\s*:\s*([A-Za-z_]\w*))?(?:\s*=\s*[^,]+)?\s*", raw)
        if not match:
            raise ValueError("Native _collect parameter needs review")
        name, typ = match.groups()
        if typ == "Dictionary" or (name in ("p", "pickup", "drop", "item", "pick") and typ in (None, "Variant", "Object", "Node", "Node3D", "Dictionary")):
            params.append(name)
    if len(params) != 1:
        raise ValueError("Native pickup identity not unique")
    pickup = params[0]
    collect_body = source[collect.end():end]
    # Only an actual indented statement, not a comment/string or arbitrary
    # native use_branch invocation elsewhere, is accepted.
    matches = list(re.finditer(r"(?m)^[ \t]+(?:self\.)?use_branch\s*\((?=[^\n]*\S)", collect_body))
    if len(matches) != 1 or len(re.findall(r"\buse_branch\s*\(", collect_body)) != 1:
        raise ValueError("Expected exactly one direct pickup call")
    if len(re.findall(r"\buse_branch\s*\(", source)) != 2:
        raise ValueError("Unexpected additional native branch callers")
    call = matches[0]
    absolute = collect.end() + call.start()
    opening = source.index("use_branch", absolute)
    after = source.index("(", opening) + 1
    if re.match(r"\s*\)", source[after:]):
        raise ValueError("Native pickup has no branch argument")
    changed = source[:opening] + NAME + "(" + pickup + ", " + source[after:] + "\n" + WRAPPER
    return changed, {"hook_count": 1, "pickup_parameter": pickup,
                     "preserves_native_summon": True, "kind": "bloody",
                     "idempotent": False}


def inspect(project: Path):
    main = (project / "scripts/core/main.gd").read_text(encoding="utf-8")
    data = (project / "scripts/autoload/game_data.gd").read_text(encoding="utf-8")
    declaration = re.search(r"(?m)^const\s+MATERIALS\b", data)
    if not declaration:
        raise ValueError("Native material dictionary needs review")
    tail = data[declaration.end():]
    next_declaration = re.search(r"(?m)^(?:const\s+|var\s+|(?:static\s+)?func\s+)", tail)
    materials = tail[:next_declaration.start()] if next_declaration else tail
    if re.search(r'(?<![\w])(?:bloody_branch|item_bloody_branch)(?:["\']\s*:|\s*=)', materials):
        raise ValueError("Prefer native Bloody Branch material to shadow balance")
    return transform(main)


def apply(project: Path):
    changed, info = inspect(project)
    (project / "scripts/core/main.gd").write_text(changed, encoding="utf-8", newline="\n")
    return info

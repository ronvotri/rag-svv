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
QUEUED_MARKER = "# SVV queued native branch pickup credit"


def method(source: str, name: str):
    matches = list(re.finditer(r"(?m)^func\s+" + re.escape(name) + r"\(([^\n]*)\)\s*(?:->\s*\w+\s*)?:[ \t]*\n", source))
    if len(matches) != 1:
        raise ValueError("Branch collection method contract: " + name)
    m = matches[0]
    tail = re.search(r"(?m)^(?:static\s+)?func\s+", source[m.end():])
    stop = m.end() + tail.start() if tail else len(source)
    return m, stop


def transform(source: str):
    if QUEUED_MARKER in source:
        if source.count(QUEUED_MARKER) != 1 or source.count("SVVCoopActivities.credit_bloody_branch_pickup(") != 1:
            raise ValueError("Partial queued branch collection hook")
        return source, {"hook_count": 1, "queued": True, "idempotent": True}
    if NAME in source:
        if source.count(WRAPPER) == 1 and source.count(NAME + "(") == 2:
            return source, {"hook_count": 1, "idempotent": True}
        raise ValueError("Partial branch collection hook")
    collect, end = method(source, "_collect")
    use, use_end = method(source, "use_branch")
    horde = use.group(1).strip() == "kind: String, by: Player = null, count: = 1"
    if not horde and not re.fullmatch(r"\s*kind\s*:\s*String\s*,\s*by\s*:\s*Player\s*=\s*null\s*", use.group(1)):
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
    if "_branch_queue.append" in collect_body:
        # 0.3.6.1 stacks real pickups, then summons at a bounded cadence.
        # Leave that queue and its consumer untouched. Credit the actual stack
        # once, atomically, at collection rather than for each queue tick.
        queue_pattern = (r'(?m)^(?P<indent>[ \t]+)for i in maxi\(1, int\('
                         + re.escape(pickup) + r'\.get\("value", 1\)\)\):\n'
                         r'(?P=indent)\t_branch_queue\.append\(\[str\('
                         + re.escape(pickup) + r'\.id\), by\]\)')
        queue_matches = list(re.finditer(queue_pattern, collect_body))
        tick, tick_end = method(source, "_branch_tick")
        tick_body = source[tick.end():tick_end]
        if horde and ('while b[0] == "dead"' not in tick_body or 'is_instance_valid(hb) else null, count)' not in tick_body):
            raise ValueError("Horde branch queue contract changed")
        if (len(queue_matches) != 1 or collect_body.count("_branch_queue.append") != 1
                or "_branch_queue.pop_front()" not in tick_body
                or len(re.findall(r"\buse_branch\s*\(", tick_body)) != (2 if horde else 1)
                or len(re.findall(r"\buse_branch\s*\(", source)) != (3 if horde else 2)):
            raise ValueError("Queued branch collection/consumer contract changed")
        queue = queue_matches[0]
        hook = ('\n' + queue.group('indent') + QUEUED_MARKER + '\n'
                + queue.group('indent') + 'SVVCoopActivities.credit_bloody_branch_pickup(self, '
                + pickup + ', str(' + pickup + '.id), by, maxi(1, int('
                + pickup + '.get("value", 1))))')
        at = collect.end() + queue.end()
        return source[:at] + hook + source[at:], {"hook_count": 1, "queued": True, "idempotent": False}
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


QA_DROP_NAME = "_svv_qa_spawn_native_branch"

def _split_arguments(raw: str):
    """Split one native call/signature without exporting its source."""
    parts, start, depth, quote, escaped = [], 0, 0, "", False
    for i, ch in enumerate(raw):
        if quote:
            if escaped:
                escaped = False
            elif ch == "\\":
                escaped = True
            elif ch == quote:
                quote = ""
        elif ch in "\"'":
            quote = ch
        elif ch in "([{":
            depth += 1
        elif ch in ")]}":
            depth -= 1
        elif ch == "," and depth == 0:
            parts.append(raw[start:i].strip())
            start = i + 1
        if depth < 0:
            raise ValueError("Native drop argument grouping drift")
    if quote or depth:
        raise ValueError("Native drop argument grouping drift")
    parts.append(raw[start:].strip())
    if any(not value for value in parts):
        raise ValueError("Empty native drop argument")
    return parts


def qa_drop_fixture(source: str):
    """Return ephemeral helper based on actual authored native drop calls.

    This bypasses ONLY randomized drop selection in the test. It never calls
    _collect, use_branch or the admission-credit hook. The actual game must
    create a pickup and collect it through its ordinary update loop.
    """
    if QA_DROP_NAME in source:
        raise ValueError("Unexpected retained native QA drop helper")
    drop, end = method(source, "_drop_specials")
    native, _ = method(source, "_drop_item")
    params = _split_arguments(native.group(1))
    pos_indexes = []
    for i, param in enumerate(params):
        declaration = param.split("=", 1)[0].strip()
        if re.fullmatch(r"[A-Za-z_]\w*\s*:\s*Vector3", declaration):
            pos_indexes.append(i)
    if not pos_indexes:
        pos_indexes = [i for i, param in enumerate(params)
                       if re.fullmatch(r"(?:pos|position|at|where|point|p)(?:\s*:\s*Vector3)?",
                                       param.split("=", 1)[0].strip())]
    if len(pos_indexes) != 1:
        raise ValueError("Native drop position contract not unique")
    pos = pos_indexes[0]
    body = source[drop.end():end]
    calls = {}
    # Single-line native calls with both the branch icon and discriminator.
    # Other arguments must be pure literal values or constant references.
    for kind in ("bloody", "dead"):
        matches = [m.group(1) for m in re.finditer(r"(?m)^[ \t]*_drop_item\(([^\r\n]*)\)[ \t]*(?:#.*)?$", body)
                   if re.search(r'["\']item_' + kind + r'_branch["\']', m.group(1))]
        if len(matches) != 1:
            raise ValueError("Native " + kind + " drop call not unique")
        args = _split_arguments(matches[0])
        if pos >= len(args) or len(args) > len(params):
            raise ValueError("Native drop argument count drift")
        if not any(value in ('"' + kind + '"', "'" + kind + "'") for value in args):
            raise ValueError("Native drop discriminator drift")
        args[pos] = "player.position"
        for i, value in enumerate(args):
            if i == pos:
                continue
            if not re.fullmatch(r"""(?:"[^"\\]*"|'[^'\\]*'|[+-]?\d+(?:\.\d+)?|true|false|null|[A-Z_][A-Z_0-9]*|(?:GameData|Vector3|Color)\.[A-Z_][A-Z_0-9]*)""", value):
                raise ValueError("Native drop requires unverified fixture argument")
        calls[kind] = "_drop_item(" + ", ".join(args) + ")"
    return '''
# Ephemeral candidate QA only; removed byte-for-byte before export.
func _svv_qa_spawn_native_branch(kind: String) -> bool:
	if OS.has_feature("web") or Save._name != "profile_offline_test" or not OS.get_cmdline_user_args().has("--native-activity-gameplay-qa") or not OS.get_cmdline_user_args().has("--offline-test") or not running or training or festival_mode or net.mode != "" or not is_instance_valid(player):
		return false
	match kind:
		"bloody":
			''' + calls["bloody"] + '''
		"dead":
			''' + calls["dead"] + '''
		_:
			return false
	return true
'''

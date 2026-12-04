"""W46 support slice: preserve actual native damage call, no guessed APIs."""
from pathlib import Path
import re

def once(source, old, new):
    if source.count(old) != 1:
        raise ValueError("W46 support anchor drift: " + old[:80])
    return source.replace(old, new, 1)

def patch_heal(source):
    anchor = "\tvar recovered: float = ceilf(recipient.max_hp * 0.17)\n"
    return once(source, anchor, anchor + '''\tvar svv_bond_runtime := world.get_node_or_null("SVVW46Party/SVVW46Support6")
\tif is_instance_valid(svv_bond_runtime):
\t\trecovered = float(svv_bond_runtime.call("mira_heal", acolyte, recipient, recovered))
''')

# Source contracts observed in native audit 47239721539. Only synchronous,
# direct damage_enemy(e, ...) calls on the same typed Enemy parameter are
# eligible. No source inference from array slots, tags, pet ownership,
# arbitrary callbacks, or a null/default argument.
ATTACK_CONTEXTS = ("_hitscan_hit", "_combo_hits", "backstab_hit", "charge_attack", "hitscan")

def function_match(source, name):
    return re.search(r"(?ms)^func " + re.escape(name) + r"\((.*?)\)(?:\s*->\s*[\w.]+)?[ \t]*:\s*\n(.*?)(?=^func |^static func |\Z)",source)

def typed_params(args, kind):
    return re.findall(r"\b([A-Za-z_]\w*)\s*:\s*" + kind + r"\b",args)

def bind_attack_contexts(source):
    import json
    matches = {}
    for name in ATTACK_CONTEXTS:
        method = function_match(source,name)
        if not method:
            continue
        args, body = method.groups()
        players, enemies = typed_params(args,"Player"), typed_params(args,"Enemy")
        if len(players)!=1 or len(enemies)!=1:
            continue
        player, enemy = players[0], enemies[0]
        # Only a standalone synchronous call. Never wrap await, return,
        # deferred invocation, branches on a single line, or lambda bodies.
        pattern = re.compile(r"(?m)^([ \t]+)(?:(?:var\s+\w+(?:\s*:\s*[\w.]+)?\s*[:=]=?\s*|\w+\s*=\s*))?damage_enemy\(\s*" + re.escape(enemy) + r"\s*,[^\n]*\)[ \t]*$")
        found = list(pattern.finditer(body))
        if not found:
            continue
        patched = body
        for m in reversed(found):
            line = m.group(0)
            indent = m.group(1)
            if "await " in line or ";" in line or "#" in line:
                continue
            prefix = indent + "_svv_w46_push_hit_source(" + enemy + ", " + player + ")\n"
            suffix = "\n" + indent + "_svv_w46_pop_hit_source()"
            patched = patched[:m.start()] + prefix + line + suffix + patched[m.end():]
        count = patched.count("_svv_w46_push_hit_source(")
        if count:
            source = source[:method.start(2)] + patched + source[method.end(2):]
            matches[name]=count
    print("W46_OUTGOING_CONTEXT " + json.dumps(matches,sort_keys=True),flush=True)
    return source, matches

def patch_damage(source):
    if "svv_w46_support_damage" in source:
        raise ValueError("W46 damage already patched")
    method = function_match(source,"damage_enemy")
    if not method:
        raise ValueError("No native damage_enemy method")
    args, body = method.groups()
    enemies = typed_params(args,"Enemy")
    players = typed_params(args,"Player")
    if len(enemies)!=1 or len(players)>1:
        raise ValueError("Unverified native enemy/source parameters")
    enemy = enemies[0]
    if players:
        player = players[0]
    else:
        # Do not guess by/null/slot attribution: derive only from verified
        # attack call sites with typed actor and target.
        source, contexts = bind_attack_contexts(source)
        if not contexts:
            raise ValueError("No verified synchronous native attack call site")
        method = function_match(source,"damage_enemy")
        args, body = method.groups()
        player = "_svv_w46_hit_source(" + enemy + ")"
    calls = list(re.finditer(r"(?m)^([ \t]+)(?:(?:var\s+\w+(?:\s*:\s*\w+)?\s*[:=]=?\s*|\w+\s*=\s*))?" + re.escape(enemy) + r"\.hurt\(\s*([A-Za-z_]\w*)(?=\s*[,)])[^\n]*$", body))
    if len(calls) != 1:
        raise ValueError("Unverified native hurt amount expression")
    m = calls[0]
    indent, amount = m.groups()
    # Preserve the original native hurt invocation and argument list.
    # Capture the source once; unrelated hits cannot inherit a different
    # target's scoped source. Only this exact original HP-debit call changes.
    line = m.group(0).lstrip()
    old = re.compile(re.escape(enemy) + r"\.hurt\(\s*" + re.escape(amount) + r"(?=\s*[,)])")
    call = old.sub(enemy + ".hurt(svv_w46_support_damage(" + enemy + ", svv_w46_actor, " + amount + ")",line,count=1)
    if call == line:
        raise ValueError("W46 original hurt call replacement failed")
    patched = [
        f"var svv_w46_actor: Variant = {player}",
        f"var svv_w46_before: float = {enemy}.hp if is_instance_valid({enemy}) else -1.0",
        call,
        f"if svv_w46_before >= 0.0 and is_instance_valid({enemy}):",
        f"\tsvv_w46_support_mark({enemy}, svv_w46_actor, svv_w46_before)",
    ]
    result = source[:method.start(2)] + body[:m.start()] + "\n".join(indent + l for l in patched) + body[m.end():] + source[method.end(2):]
    return result + '''
var _svv_w46_hit_contexts: Array = []

func _svv_w46_push_hit_source(enemy: Variant, actor: Variant) -> void:
	_svv_w46_hit_contexts.append({"enemy":enemy,"actor":actor})

func _svv_w46_pop_hit_source() -> void:
	if not _svv_w46_hit_contexts.is_empty():
		_svv_w46_hit_contexts.pop_back()

func _svv_w46_hit_source(enemy: Variant) -> Variant:
	if _svv_w46_hit_contexts.is_empty():
		return null
	var context: Dictionary = _svv_w46_hit_contexts.back()
	return context.get("actor") if context.get("enemy") == enemy else null

func svv_w46_support_damage(enemy: Variant, source: Variant, base: Variant) -> Variant:
	var adapter := get_node_or_null("SVVW46Party/SVVW46Support6")
	return adapter.call("bonus_damage", enemy, source, base) if is_instance_valid(adapter) else base

func svv_w46_support_mark(enemy: Variant, source: Variant, before: float) -> void:
	var adapter := get_node_or_null("SVVW46Party/SVVW46Support6")
	if is_instance_valid(adapter):
		adapter.call("mark_after_hit", enemy, source, before)
'''

def install(project: Path, include_damage: bool = True):
    project = Path(project).resolve()
    if "work" not in project.parts or not (project / "project.godot").is_file():
        raise ValueError("W46 support requires disposable work project")
    main = project / "scripts/core/main.gd"
    assistant = project / "addons/svv_offline/offline_assistant.gd"
    # Compute both patches before writing either.
    main_text = patch_damage(main.read_text(encoding="utf-8")) if include_damage else None
    assistant_text = patch_heal(assistant.read_text(encoding="utf-8"))
    if main_text is not None:
        main.write_text(main_text,encoding="utf-8",newline="\n")
    assistant.write_text(assistant_text,encoding="utf-8",newline="\n")

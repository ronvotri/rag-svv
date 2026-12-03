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

def patch_damage(source):
    if "svv_w46_support_damage" in source:
        raise ValueError("W46 damage already patched")
    method = re.search(r"(?ms)^func damage_enemy\((.*?)\)(?:\s*->\s*[\w.]+)?\s*:\s*\n(.*?)(?=^func |^static func |\Z)", source)
    if not method:
        raise ValueError("No native damage_enemy method")
    args, body = method.groups()
    enemies = re.findall(r"\b(\w+)\s*:\s*Enemy\b", args)
    players = re.findall(r"\b(\w+)\s*:\s*Player\b", args)
    candidates = players or re.findall(r"(?:^|,)\s*(\w+)\s*(?::=|=)\s*null\s*(?=,|$)", args)
    if len(enemies) != 1 or len(candidates) != 1:
        raise ValueError("Unverified native source attribution")
    enemy, player = enemies[0], candidates[0]
    calls = list(re.finditer(r"(?m)^([ \t]+)(?:(?:var\s+\w+(?:\s*:\s*\w+)?\s*[:=]=?\s*|\w+\s*=\s*))?" + re.escape(enemy) + r"\.hurt\(([A-Za-z_]\w*)(?=,|\))[^\n]*$", body))
    if len(calls) != 1:
        raise ValueError("Unverified native hurt amount expression")
    m = calls[0]
    indent, amount = m.groups()
    line = m.group(0).lstrip()
    # Only replace the first bare argument, retain all other original args.
    call = line.replace(enemy + ".hurt(" + amount, enemy + ".hurt(svv_w46_support_damage(" + enemy + ", " + player + ", " + amount + ")", 1)
    patched = [
        f"var svv_w46_before: float = {enemy}.hp if is_instance_valid({enemy}) else -1.0",
        call,
        f"if svv_w46_before >= 0.0 and is_instance_valid({enemy}):",
        f"\tsvv_w46_support_mark({enemy}, {player}, svv_w46_before)",
    ]
    result = source[:method.start(2)] + body[:m.start()] + "\n".join(indent + l for l in patched) + body[m.end():] + source[method.end(2):]
    return result + '''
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

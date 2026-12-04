"""W46 defense: strictly scoped native Player HP-debit patch.

Do not guess an API or rewrite recovered scripts on ambiguous matches.
Only report allowlisted contract categories, not recovered source bodies.
"""
from pathlib import Path
import re
import json

HEADER = re.compile(r"(?ms)^func _take_damage\(([^\n]*)\)(?:\s*->\s*[\w.]+)?[ \t]*:\s*\n(.*?)(?=^func |^static func |\Z)")
DEBIT = re.compile(r"(?m)^(\t+)(?:self\.)?hp\s*-=\s*([A-Za-z_]\w*)[ \t]*$")
CLAMPED = re.compile(r"(?m)^(\t+)(?:self\.)?hp\s*=\s*maxf?\(\s*0(?:\.0)?\s*,\s*(?:self\.)?hp\s*-\s*([A-Za-z_]\w*)\s*\)[ \t]*$")

def contract(source):
    methods = list(HEADER.finditer(source))
    if len(methods) != 1:
        return {"hurt_methods": len(methods), "enemy_parameters":0, "debit_matches":0, "other_hp_debits":0}
    args, body = methods[0].groups()
    typed = re.findall(r"\b([A-Za-z_]\w*)\s*:\s*Enemy\b",args)
    # Pinned 0.2.13 audit 47239721539: _take_damage(amount: float, world: World, from: Enemy, ...) has one HP debit.
    # Only an explicit Enemy parameter may be used as attack attribution.
    matches = list(DEBIT.finditer(body)) + list(CLAMPED.finditer(body))
    potential = re.findall(r"(?m)^[ \t]+(?:self\.)?hp\s*(?:-=|=\s*(?:maxf?\s*\([^,\n]+,\s*)?(?:self\.)?hp\s*-)", body)
    return {"hurt_methods":1, "enemy_parameters":len(typed), "debit_matches":len(matches), "other_hp_debits":max(0,len(potential)-len(matches))}

def patch_player(source):
    if "svv_w46_defend" in source:
        raise ValueError("W46 defense already installed")
    report = contract(source)
    print("W46_DEFENSE_CONTRACT " + json.dumps({"method":"_take_damage",**report},sort_keys=True), flush=True)
    if report != {"hurt_methods":1,"enemy_parameters":1,"debit_matches":1,"other_hp_debits":0}:
        raise ValueError("W46 incoming damage contract not verified")
    method = HEADER.search(source)
    args, body = method.groups()
    enemy = re.findall(r"\b([A-Za-z_]\w*)\s*:\s*Enemy\b",args)[0]
    if len(re.findall(r"\b[A-Za-z_]\w*\s*:\s*World\b",args)) != 1:
        raise ValueError("W46 native World parameter contract not verified")
    m = (list(DEBIT.finditer(body)) + list(CLAMPED.finditer(body)))[0]
    amount = m.group(2)
    at = m.start(2)
    body = body[:at] + "svv_w46_defend(" + enemy + ", " + amount + ")" + body[m.end(2):]
    return source[:method.start(2)] + body + source[method.end(2):] + '''
func svv_w46_defend(attacker: Variant, base: Variant) -> Variant:
	if not is_inside_tree():
		return base
	var adapter := get_tree().get_first_node_in_group("svv_w46_support6_adapter")
	return adapter.call("incoming_damage", self, attacker, base) if is_instance_valid(adapter) else base
'''

def install(project: Path):
    project = Path(project).resolve()
    if "work" not in project.parts or not (project / "project.godot").is_file():
        raise ValueError("W46 defense requires disposable work project")
    player = project / "scripts/core/player.gd"
    output = patch_player(player.read_text(encoding="utf-8"))
    player.write_text(output,encoding="utf-8",newline="\n")

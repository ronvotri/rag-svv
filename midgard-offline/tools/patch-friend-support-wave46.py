"""W46 support slice: preserve actual native damage call, no guessed APIs."""
from pathlib import Path
import importlib.util
import json
import re

ROOT = Path(__file__).resolve().parents[1]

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

# Explicit source forwarding for the synchronous native attack paths observed
# by audit 47303817890. The actor is a real typed Player parameter (or self
# inside Player._basic_attack), never a guessed class/element/tag/array slot.
# Unattributed pooled, projectile, periodic and summon damage stays unchanged.
ROUTES = {
    "main": {"pool_basic","_ki_chain","aspersio_burst","_asp_bounce","auto_counter",
             "_combo_hits","_combo_finish","backstab_hit","_blink_step","_charge_landed",
             "spear_boomerang","gungnir_strike","_wiz_react","sightrasher","gravitation",
             "kunai_explosion","kaihou","forge_break","axe_tornado","_cannon_boom",
             "spiral_drill","jupitel","pierce_shot","falcon_strike","line_shot"},
    "player": {"_basic_attack"},
    "skills": {"cast","_melee_arc","_bowl_chain","_melee_wave","_meteor_assault",
               "_aoe_self","_ignition","acid_hit","_soul_strike","_steal","_kick",
               "_tornado","_holy_burst"},
}

def _load_audit(name):
    spec = importlib.util.spec_from_file_location(name.replace("-","_"), ROOT / "tools" / (name+".py"))
    mod = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(mod)
    return mod

def _explicit_damage_entry(source, audit, api):
    # Keep the six existing arguments, defaults, native method body and
    # return contract. Add one optional actor; old callers stay unattributed.
    method = function_match(source,"damage_enemy")
    rows = [(params,start,end) for name,params,start,end,_ in audit.outgoing_methods(source,api)
            if name=="damage_enemy"]
    # Call sites are forwarded before the wrapper is declared; the name
    # appearing in a call is not evidence of an already installed entry.
    if method is None or len(rows)!=1 or re.search(r"(?m)^func[ \t]+svv_w46_damage_from\s*\(",source):
        raise ValueError("Explicit outgoing entry contract drift")
    params,_,_ = rows[0]
    if len(params)!=6 or params[0][1:]!=("Enemy","required") or params[1][1:]!=("float","required") or any(p[2]=="required" for p in params[2:]) or any(not p[0] or p[1]=="Player" for p in params):
        raise ValueError("Expected audited six-argument native damage entry")
    names = [p[0] for p in params]
    if len(set(names))!=len(names):
        raise ValueError("Duplicate native damage arguments")
    # Recovered declarations can contain empty lines after the colon.
    # The hurt matcher deliberately consumes them; do not confuse layout
    # whitespace with a changed return contract. Find the exact balanced
    # argument list and match only the header, independently of that body.
    masked=api._masked_gd_code(source)
    headers=list(re.finditer(r"(?m)^func[ \t]+damage_enemy[ \t]*\(",masked))
    parsed=audit.split_arguments(masked,headers[0].end()) if len(headers)==1 else None
    if parsed is None:
        raise ValueError("Native damage balanced declaration drift")
    _,closing=parsed
    suffix_match=re.match(r"\s*(?:->\s*([A-Za-z_]\w*(?:\[[A-Za-z_0-9, \t]+\])?))?\s*:[ \t]*\r?\n",masked[closing:])
    if suffix_match is None or method.end(1)!=closing-1:
        raise ValueError("Native damage return declaration drift")
    return_type=suffix_match.group(1)
    args=source[headers[0].end():closing-1].rstrip()
    if not args or args.endswith(","):
        raise ValueError("Native damage argument declaration drift")
    suffix=(" -> "+return_type if return_type else "")+":\n"
    print("W46_DAMAGE_ENTRY_CONTRACT "+json.dumps({"parameters":len(params),"typed_return":return_type is not None,"void_return":return_type=="void","balanced_header":True}),flush=True)
    # Source belongs to this invocation only, not a global hit context.
    source=source[:closing-1]+", svv_w46_source_actor: Player = null"+source[closing-1:]
    source=patch_damage(source)
    prefix="" if return_type=="void" else "return "
    source += "\nfunc svv_w46_damage_from(svv_w46_source: Player, "+args+")"+suffix
    source += "\t"+prefix+"damage_enemy("+", ".join(names)+", svv_w46_source)\n"
    return source

def _stable_binding(body, name, audit, declaration=None):
    """Prove no local or lambda parameter shadows/rebinds this actor/World.
    GDScript lambdas retain lexical Player identity; self cannot be rebound.
    Reject ambiguous bindings rather than attributing an attack by its tag.
    """
    if not name or name=="self":
        return name=="self"
    probe=body
    if declaration is not None:
        probe=probe[:declaration[0]]+" "*(declaration[1]-declaration[0])+probe[declaration[1]:]
    ident=re.escape(name)
    if re.search(r"\b(?:var|for)\s+"+ident+r"\b",probe) or re.search(r"(?m)^[ \t]*"+ident+r"\s*(?:[+\-*/%]?=)(?!=)",probe):
        return False
    for header in re.finditer(r"\bfunc(?:[ \t]+[A-Za-z_]\w*)?[ \t]*\(",probe):
        parsed=audit.split_arguments(probe,header.end())
        if parsed is None:
            return False
        spans,_=parsed
        if any(re.match(r"^\s*"+ident+r"\b",probe[a:b]) for a,b in spans):
            return False
    return True

def _world_receivers(body, worlds, audit):
    if len(worlds)!=1 or not _stable_binding(body,worlds[0],audit):
        return set()
    names={worlds[0]}
    # Accept only a one-time exact alias of the typed World argument.
    for m in re.finditer(r"(?m)^[ \t]*var[ \t]+([A-Za-z_]\w*)[ \t]*(?::[ \t]*World[ \t]*)?(?::?=)[ \t]*"+re.escape(worlds[0])+r"[ \t]*$",body):
        alias=m.group(1)
        if alias not in names and _stable_binding(body,alias,audit,(m.start(),m.end())):
            names.add(alias)
    return names

def _forward_verified_calls(source, kind, audit, api):
    if kind not in ROUTES:
        raise ValueError("Unknown outgoing source file")
    if kind=="player" and not re.search(r"(?m)^class_name[ \t]+Player\b",source):
        raise ValueError("Player identity declaration drift")
    replacements=[]
    counts={}
    diagnostics={}
    for name,params,start,end,masked in audit.outgoing_methods(source,api):
        if name not in ROUTES[kind]:
            continue
        actors=[p for p,t,_ in params if t=="Player"]
        worlds=[p for p,t,_ in params if t=="World"]
        actor="self" if kind=="player" else actors[0] if len(actors)==1 else ""
        body=masked[start:end]
        receivers={None,"self"} if kind=="main" else _world_receivers(body,worlds,audit)
        row={"calls":0,"receiver_rejected":0,"shape_rejected":0,"await_rejected":0,
             "actor_stable":_stable_binding(body,actor,audit),"world_verified":bool(receivers),
             "contains_lambda":bool(re.search(r"\bfunc\b",body))}
        diagnostics[name]=row
        if not actor or not receivers or not row["actor_stable"]:
            continue
        # Explicit actor identity is preserved in lexical closures whose
        # bindings are unambiguous. Never guess a pooled/deferred actor.
        for call in audit.OUTGOING_CALL.finditer(masked,start,end):
            row["calls"]+=1
            receiver=call.group("receiver")
            if receiver not in receivers:
                row["receiver_rejected"]+=1
                continue
            parsed=audit.split_arguments(masked,call.end())
            if parsed is None:
                row["shape_rejected"]+=1
                continue
            spans,stop=parsed
            if stop>end or len(spans)<2 or len(spans)>6:
                row["shape_rejected"]+=1
                continue
            line_start=max(start,masked.rfind("\n",start,call.start())+1)
            line=masked[line_start:call.start()]
            if re.search(r"\bawait\b",line):
                row["await_rejected"]+=1
                continue
            prefix=(receiver+"." if receiver else "")+"svv_w46_damage_from("+actor+", "
            replacements.append((call.start(),call.end(),prefix))
            counts[name]=counts.get(name,0)+1
    for first,last,replacement in reversed(sorted(replacements)):
        source=source[:first]+replacement+source[last:]
    if kind=="player":
        print("W46_BASIC_ROUTE_CONTRACT "+json.dumps(diagnostics,sort_keys=True),flush=True)
    return source,counts

def patch_explicit_project(main_source,player_source,skills_source):
    audit=_load_audit("audit-combat-contract-wave46")
    api=_load_audit("audit-world-boss-maps")
    # Forward original calls before adding the wrapper. The wrapper itself
    # must call the unmodified native entry name, not recursively wrap it.
    main, main_counts=_forward_verified_calls(main_source,"main",audit,api)
    player, player_counts=_forward_verified_calls(player_source,"player",audit,api)
    skills, skills_counts=_forward_verified_calls(skills_source,"skills",audit,api)
    # Bounded authored route names/counts help diagnose a failed gate
    # without ever exposing recovered source or argument expressions.
    print("W46_EXPLICIT_OUTGOING "+json.dumps({"main":main_counts,"player":player_counts,"skills":skills_counts},sort_keys=True),flush=True)
    if not main_counts or player_counts.get("_basic_attack",0)<1 or not skills_counts:
        raise ValueError("Missing verified basic/skill outgoing routes")
    main=_explicit_damage_entry(main,audit,api)
    return main,player,skills

def install(project: Path, include_damage: bool = True):
    project = Path(project).resolve()
    if "work" not in project.parts or not (project / "project.godot").is_file():
        raise ValueError("W46 support requires disposable work project")
    main = project / "scripts/core/main.gd"
    assistant = project / "addons/svv_offline/offline_assistant.gd"
    # Compute every patch before writing any file. Source attribution is
    # installed only on the isolated candidate/support QA project.
    assistant_text = patch_heal(assistant.read_text(encoding="utf-8"))
    if include_damage:
        player=project/"scripts/core/player.gd"
        skills=project/"scripts/core/skills.gd"
        outputs=patch_explicit_project(main.read_text(encoding="utf-8"),player.read_text(encoding="utf-8"),skills.read_text(encoding="utf-8"))
        for path,content in zip((main,player,skills),outputs):
            path.write_text(content,encoding="utf-8",newline="\n")
    assistant.write_text(assistant_text,encoding="utf-8",newline="\n")

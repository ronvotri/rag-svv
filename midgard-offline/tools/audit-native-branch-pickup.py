#!/usr/bin/env python3
"""Identify the pinned native branch pickup contract, metadata only."""
from pathlib import Path
import re

FUNCTION = re.compile(r"(?m)^(?:static )?func\s+([A-Za-z_]\w*)\s*\(")
CUE = re.compile(r"\b(?:bloody[_ -]?branch|dead[_ -]?branch|blood[_ -]?branch|boss[_ -]?branch|mvp[_ -]?branch|branch[_ -]?mvp|branch[_ -]?boss|bloody|deadbranch|bloodybranch)\b", re.I)
IDENTIFIER = re.compile(r"\b[A-Za-z_]\w*\b")
CUES = ("pickup", "collect", "loot", "drop", "summon", "spawn", "queue_free", "erase", "remove", "inventory", "material", "stat", "setting", "save", "branch", "bloody", "mvp", "raid", "reward", "activate", "use", "consume", "grab", "bank")

def inspect(root: Path) -> dict:
    matches = []
    for path in sorted((root / "scripts").rglob("*.gd")):
        if path.stat().st_size > 2_000_000:
            continue
        relative = path.relative_to(root).as_posix()
        if not re.fullmatch(r"scripts/[A-Za-z0-9_./-]+\.gd", relative):
            continue
        source = path.read_text(encoding="utf-8", errors="replace")
        methods = list(FUNCTION.finditer(source))
        for i, method in enumerate(methods):
            stop = methods[i + 1].start() if i + 1 < len(methods) else len(source)
            body = source[method.start():stop]
            found = list(CUE.finditer(body))
            if not found:
                continue
            ids = sorted(set(v for v in IDENTIFIER.findall(body) if len(v) <= 70 and any(c in v.lower() for c in CUES)))[:70]
            matches.append({"path": relative, "method": method.group(1),
                "line": source.count("\n", 0, method.start()) + 1,
                "branch_terms": sorted(set(m.group(0).lower() for m in found)),
                "branch_lines": [source.count("\n", 0, method.start() + m.start()) + 1 for m in found[:30]],
                "relevant_identifiers": ids})
    return {"scope": "private recovered source, identifiers and line numbers only",
            "method_count": len(matches), "methods": matches[:100],
            "binding_verified": False}


def rare_reward_contract(root: Path) -> dict:
    """Only allowlisted method/field names; never publish recovered source."""
    cue = re.compile(r"\b(?:[A-Za-z_]\w*(?:card|loot|reward|equip|storage|inventory|material|drop|bank)[A-Za-z_0-9]*|cards?|loot|rewards?|storage|inventory|materials?|drops?)\b", re.I)
    match_name = re.compile(r"card|loot|reward|equip|storage|inventory|material|drop|bank", re.I)
    rows = []
    for path in sorted((root / "scripts").rglob("*.gd")):
        if path.stat().st_size > 2_000_000:
            continue
        relative = path.relative_to(root).as_posix()
        if not re.fullmatch(r"scripts/[A-Za-z0-9_./-]+\.gd", relative):
            continue
        if not any(word in relative for word in ("save", "hero", "main", "raid", "drop", "loot", "data")):
            continue
        source = path.read_text(encoding="utf-8", errors="replace")
        methods = list(FUNCTION.finditer(source))
        for i, method in enumerate(methods):
            name = method.group(1)
            if not match_name.search(name):
                continue
            stop = methods[i + 1].start() if i + 1 < len(methods) else len(source)
            identifiers = sorted(set(m.group(0) for m in cue.finditer(source[method.start():stop]) if len(m.group(0)) <= 70))[:35]
            rows.append({"path": relative, "method": name,
                         "line": source.count("\n", 0, method.start()) + 1,
                         "identifiers": identifiers})
    return {"scope": "metadata only; rare item binding not verified",
            "method_count": len(rows), "methods": rows[:80]}


def pickup_route_contract(root: Path) -> dict:
    """Locate the real collection call site, without exporting native source.

    use_branch is known from the prior 0.2.13 audit. Trace all exact calls,
    including calls whose enclosing method contains no Bloody Branch literal.
    The method itself may implement immediate summon rather than inventory.
    """
    routes = []
    contracts = []
    allowed_literals = {"bloody", "dead", "bloody_branch", "dead_branch",
                        "item_bloody_branch", "item_dead_branch", "branch"}
    for path in sorted((root / "scripts").rglob("*.gd")):
        if path.stat().st_size > 2_000_000:
            continue
        relative = path.relative_to(root).as_posix()
        if not re.fullmatch(r"scripts/[A-Za-z0-9_./-]+\.gd", relative):
            continue
        source = path.read_text(encoding="utf-8", errors="replace")
        methods = list(FUNCTION.finditer(source))
        for i, m in enumerate(methods):
            stop = methods[i + 1].start() if i + 1 < len(methods) else len(source)
            body = source[m.start():stop]
            name = m.group(1)
            header = body.splitlines()[0]
            if name == "use_branch" or (relative.endswith("/save.gd") and re.search(r"material|branch|inventory|bank", name)):
                fields = re.findall(r"\b[A-Za-z_]\w*\b", header.split("(", 1)[-1].split(")", 1)[0])
                contracts.append({"path": relative, "method": name, "line": source.count("\n", 0, m.start()) + 1, "parameter_identifiers": fields[:12]})
            for call in re.finditer(r"\buse_branch\s*\(", body):
                if call.start() < len(header) and name == "use_branch":
                    continue
                # Keep only argument categories and explicit branch literals.
                tail = body[call.end():call.end() + 220]
                depth, args = 1, []
                for char in tail:
                    if char == "(":
                        depth += 1
                    elif char == ")":
                        depth -= 1
                        if depth == 0:
                            break
                    if char == "\n":
                        break
                    args.append(char)
                arg = "".join(args)
                literals = sorted(set(value for value in re.findall(r'["\']([A-Za-z_]+)["\']', arg) if value in allowed_literals))
                nearby = body[max(0, call.start() - 500):call.end() + 300]
                routes.append({"path": relative, "method": name,
                               "line": source.count("\n", 0, m.start() + call.start()) + 1,
                               "complete_call": depth == 0,
                               "argument_literals": literals,
                               "boolean_literal": arg.strip() if arg.strip() in ("true", "false") else None,
                               "argument_identifiers": sorted(set(x for x in IDENTIFIER.findall(arg) if any(k in x.lower() for k in ("branch", "kind", "type", "bloody", "pick", "item"))))[:12],
                               "nearby_contract_identifiers": sorted(set(x for x in IDENTIFIER.findall(nearby) if any(k in x.lower() for k in ("pickup", "collect", "branch", "queue_free", "erase", "remove", "owner", "hero", "player", "summon", "client", "material", "training", "festival"))))[:35]})
    data = root / "scripts/autoload/game_data.gd"
    tables = {}
    if data.is_file():
        source = data.read_text(encoding="utf-8", errors="replace")
        for table in ("MATERIALS", "STATS", "ITEMS", "POWER_DROPS"):
            matches = list(re.finditer(r"(?m)^const\s+" + table + r"\b", source))
            if len(matches) != 1:
                tables[table] = None
                continue
            tail = source[matches[0].start():]
            nxt = re.search(r"(?m)^(?:const\s+|(?:static\s+)?func\s+|var\s+)", tail[1:])
            block = tail[:nxt.start() + 1] if nxt else tail
            tables[table] = sorted(set(x for x in allowed_literals if re.search(r'["\']' + re.escape(x) + r'["\']', block)))
    return {"scope": "metadata-only exact native use_branch callsites and known table keys",
            "native_storage_table_candidates": tables, "method_contracts": contracts[:40],
            "callsite_count": len(routes), "callsites": routes[:40], "binding_verified": False}


def raid_phase_contract(root: Path) -> dict:
    """Metadata only: verify candidate mob IDs and native combat anchors."""
    candidates = {
        "baphomet": ("baphomet_jr", "deviruchi", "wraith"),
        "osiris": ("mummy", "isis", "matyr", "minorous"),
        "eddga": ("bigfoot", "smokie", "wolf"),
        "mistress": ("hornet", "mantis", "argiope"),
        "maya": ("andre", "deniro", "piere", "vitata"),
        "dark_lord": ("evil_druid", "wraith", "ghoul", "khalitzburg"),
    }
    data = (root / "scripts/autoload/game_data.gd").read_text(encoding="utf-8", errors="replace")
    declarations = list(re.finditer(r"(?m)^const\s+([A-Z_][A-Z_0-9]*)\b", data))
    tables = []
    for i, item in enumerate(declarations):
        end = declarations[i + 1].start() if i + 1 < len(declarations) else len(data)
        body = data[item.start():end]
        if not all(re.search(r'["\']' + re.escape(boss) + r'["\']\s*:', body) for boss in candidates):
            continue
        hits = {boss: [x for x in ids if re.search(r'["\']' + re.escape(x) + r'["\']\s*:', body)]
                for boss, ids in candidates.items()}
        tables.append({"constant": item.group(1), "candidate_ids": hits, "has_all_rosters": all(hits.values())})
    main = (root / "scripts/core/main.gd").read_text(encoding="utf-8", errors="replace")
    spawn = re.search(r"(?m)^func\s+spawn_enemy\s*\([^\n]*", main)
    refs = []
    if spawn:
        end = re.search(r"(?m)^func\s+", main[spawn.end():])
        body = main[spawn.end():spawn.end() + end.start()] if end else main[spawn.end():]
        refs = sorted(set(re.findall(r"\bGameData\.([A-Z_][A-Z_0-9]*)\b", body)))
    raid = (root / "scripts/core/mvp_raid.gd").read_text(encoding="utf-8", errors="replace")
    enemy = (root / "scripts/core/enemy.gd").read_text(encoding="utf-8", errors="replace")
    return {"scope": "metadata only; not runtime proof", "candidate_tables": tables[:20],
            "spawn_enemy_constant_refs": refs[:40],
            "raid_method_names": [m.group(1) for m in FUNCTION.finditer(raid) if re.search(r"tick|phase|summon|spawn|add|enrage|attack|mechanic", m.group(1))][:50],
            "enemy_hp_subtraction_count": enemy.count("\thp -= amount\n"), "binding_verified": False}

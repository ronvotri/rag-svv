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

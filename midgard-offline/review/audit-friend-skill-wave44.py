"""Bounded review of missing combat text and the native party appearance contract.
Only the hash-pinned local recovery is inspected; no recovered code, assets or
save are uploaded. Exact English review keys are limited to the requested UI.
"""
from pathlib import Path
import json
import re
import tempfile
import subprocess
import importlib.util
import ast

ROOT = Path(__file__).resolve().parents[1]


def load(name):
    spec = importlib.util.spec_from_file_location(name.replace("-", "_"), ROOT / "tools" / (name + ".py"))
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


FUNC = re.compile(r"(?m)^(?:static )?func\s+(\w+)\s*\([^\n]*\)[^\n]*:")
LOOK = re.compile(r"\b(?:look|looks|gender|hair|hair_color|cloth|headgear|appearance|style|styled_character|bot|BotHero|_add_party_hero)\b", re.I)
COMBAT = re.compile(r"\b(?:skill|passive|cooldown|recharge|damage|autocast|barrier|buff|heal|healing|attack speed|regeneration|duration|critical|status effect|defense|attack|projectile|chance|cast|SP|HP|ASPD|DEX|STR|VIT|AGI|INT|LUK)s?\b", re.I)
LITERAL = re.compile(r'"(?:\\.|[^"\\])*"')


def method_blocks(source):
    matches = list(FUNC.finditer(source))
    for i, m in enumerate(matches):
        yield m.group(1), m.group(), source[m.end():matches[i+1].start() if i+1 < len(matches) else len(source)]


def native_contract(project):
    result = {}
    for path in (project / "scripts").rglob("*.gd"):
        if path.name not in {"main.gd", "player.gd", "hero_input.gd", "run_save.gd", "ro_assets.gd", "net_sync.gd", "save.gd", "game_data.gd"}:
            continue
        source = path.read_text(encoding="utf-8", errors="replace")
        rel = path.relative_to(project).as_posix()
        methods = {}
        for name, header, body in method_blocks(source):
            if not (name == "_add_party_hero" or
                    (re.search(r"look|style|sprite|appearance|hero|player|setup|spawn|snapshot|apply|character", name, re.I) and LOOK.search(body))):
                continue
            if path.name == "game_data.gd":
                continue
            # Identifiers, calls and assignment shapes only, not function bodies.
            calls = sorted(set(re.findall(r"\b([A-Za-z_]\w*(?:\.[A-Za-z_]\w*)*)\s*\(", body)))
            hits = []
            for line in body.splitlines():
                if not LOOK.search(line):
                    continue
                code = line.strip()
                if code.startswith("#"):
                    continue
                # Keep property/argument names and small look-key literals only;
                # suppress all unrelated quoted text and values.
                code = LITERAL.sub(lambda m: m.group() if m.group() in {'"gender"', '"hair"', '"hair_color"', '"cloth"', '"headgear"', '"look"', '"m"', '"f"'} else '"..."', code)
                # A short method call/assignment cue, not complete source.
                if re.search(r"=|\.call\(|\.get\(|\.set\(|\.setup\(|styled_character\(|_add_party_hero\(", code):
                    hits.append(code[:200])
            methods[name] = {"signature": header[:200], "calls": calls[:36], "appearance_cues": hits[:12]}
        fields = []
        for line in source.splitlines():
            if re.match(r"^(?:static )?var\s+\w+", line) and LOOK.search(line):
                fields.append(line.split("=")[0].strip()[:120])
        if methods or fields:
            result[rel] = {"fields": fields[:30], "methods": dict(list(methods.items())[:35])}
    return result


def descriptions(project):
    loc = load("localize_original")
    entries = loc.read_po(project / "locale/en.po")
    translations = loc.load_translations(ROOT / "patches/vi-ui.json")
    preserve = loc.protected_names(project)
    sources = {row.get("en") or row["id"] for row in entries}
    by_id = {row["id"]: row.get("en") or row["id"] for row in entries}
    missing = {s for s in sources if s not in preserve and not translations.get(s) and len(s) >= 12 and len(s.split()) >= 3 and COMBAT.search(s)}
    # Find display-string references in data and actual skill/upgrade UI.
    # Only exact known English keys or catalog IDs used as literals are included.
    referenced = set()
    direct = set()
    for p in (project / "scripts").rglob("*.gd"):
        if not re.search(r"game_data|skill|level|upgrade|stat|card|tooltip|menu", p.name, re.I):
            continue
        source = p.read_text(encoding="utf-8", errors="replace")
        for match in LITERAL.finditer(source):
            try:
                literal = ast.literal_eval(match.group())
            except (ValueError, SyntaxError):
                continue
            if not isinstance(literal, str):
                continue
            en = by_id.get(literal, literal)
            if en in missing:
                referenced.add(en)
            if en not in sources and en not in preserve and en not in translations and len(en) >= 25 and len(en.split()) >= 5 and COMBAT.search(en):
                prefix = source[max(0, match.start()-35):match.start()]
                if re.search(r'(?:tr\(\s*|(?:description|desc|tooltip|hint)\s*["\x27]?\s*[:=]\s*)$', prefix, re.I):
                    direct.add(en)
    # Prefer phrases actually referenced by the requested game screens.
    selected = sorted(missing, key=lambda s: (s not in referenced, not bool(re.search(r"passive|skill|cooldown|recharge|DEX", s, re.I)), s.lower()))
    selected = [s for s in selected if len(s) <= 500]
    result = {"catalog_ids": len(entries), "protected_names": len(preserve),
              "combat_candidates": len(missing), "referenced_candidates": len(referenced),
              "direct_display_candidates": len(direct), "review_limit": 100,
              "catalog_review": selected[:100],
              "direct_review": sorted(s for s in direct if len(s) <= 500)[:30],
              "reported_keys": [{"key": s, "catalog_matches": sum((r.get("en") or r["id"]) == s for r in entries)} for s in loc.SKILL_UI_KEYS_WAVE44]}
    return result


def main():
    cloud = load("cloud-build-original")
    cfg = json.loads((ROOT / "config/cloud-tools.json").read_text())
    pck = ROOT / "work/pinned-input/source-0213.pck"
    pin = json.loads((ROOT / "review/upstream-0.2.13-update.json").read_text())["observed_merged_pck"]
    if pck.stat().st_size != pin["size"] or cloud.digest(pck) != pin["sha256"]:
        raise ValueError("Pinned input mismatch")
    with tempfile.TemporaryDirectory(prefix="wave44-audit-", dir=ROOT / "work") as folder:
        work = Path(folder)
        # Read only the pinned raw catalog first when present. No raw catalog
        # or recovered resource is uploaded; report only bounded review keys.
        inventory = load("inspect_pck").inspect(pck)
        matches = [e for e in inventory["entries"] if e["path"].removeprefix("res://") == "locale/en.po"]
        if len(matches) == 1:
            import hashlib
            entry = matches[0]
            with pck.open("rb") as stream:
                stream.seek(entry["offset"])
                payload = stream.read(entry["size"])
            if hashlib.md5(payload).hexdigest() != entry["md5"]:
                raise ValueError("Raw locale digest mismatch")
            raw_project = work / "raw-catalog"
            (raw_project / "locale").mkdir(parents=True)
            (raw_project / "scripts").mkdir()
            (raw_project / "locale/en.po").write_bytes(payload)
            preview = descriptions(raw_project)
            print("SVV_WAVE44_RAW_CATALOG " + json.dumps(preview, ensure_ascii=False), flush=True)
        tool = cloud.download(cfg["gdre_linux"], work / "gdre.zip")
        cloud.extract_safe(tool, work / "gdre")
        gdre = cloud.executable(work / "gdre", "gdre")
        project = work / "recovered"
        subprocess.run([str(gdre), "--headless", "--recover=" + str(pck), "--output=" + str(project),
                        "--exclude=res://eos/credentials.cfg"], check=True, timeout=600,
                       stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
        if not (project / "locale/en.po").is_file():
            raise ValueError("Missing recovered catalog")
        report = {"scope": "bounded skill prose and appearance API review", "source_hash_matched": True,
                  "translations": descriptions(project), "native_appearance_contract": native_contract(project)}
        # Review output only; never upload recovered files or project source.
        output = ROOT / "work/wave44-friend-skill-audit.json"
        output.write_text(json.dumps(report, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
        print("SVV_WAVE44_TRANSLATIONS " + json.dumps(report["translations"], ensure_ascii=False), flush=True)
        for path, value in report["native_appearance_contract"].items():
            print("SVV_WAVE44_APPEARANCE " + json.dumps({"path": path, **value}, ensure_ascii=False), flush=True)


if __name__ == "__main__":
    main()

"""W49: audit missing actual skill prose on the pinned recovered 0.2.13 client.

Read-only worklist of missing/ambiguous player-visible descriptions, not a
full catalog dump, asset export, machine translation or gameplay change.
"""
from collections import defaultdict
from pathlib import Path
import argparse
import ast
import importlib.util
import json
import re
import subprocess
import tempfile

ROOT = Path(__file__).resolve().parents[1]
REVIEW = Path(__file__).resolve().parent
DECL = re.compile(r"(?m)^(?:const|(?:static )?var)\s+([A-Za-z_]\w*)\s*(?::[^=\n]*)?=\s*([\[{])")
KEY = re.compile(r'^\s*(?:"([A-Za-z0-9_-]+)"|([A-Za-z_]\w*))\s*[:=]')
LITERAL = re.compile(r'"(?:\\.|[^"\\\n])*"')
FIELD = re.compile(r'(?<![\w])(?:"([A-Za-z_]\w*)"|([A-Za-z_]\w*))\s*[:=]\s*(?:tr\(\s*)?("(?:\\.|[^"\\\n])*")')
DESC = re.compile(r"(?:desc(?:ription)?|tooltip|detail|hint|help|info|effect_text|upgrade_text|flavor|explain|summary|text)(?:_\w+)?$", re.I)
UI_FUNC = re.compile(r"(?m)^(?:static )?func\s+([A-Za-z_]\w*)\s*\(")
UI_SKILL = re.compile(r"skill|passive|evol|level_up|levelup", re.I)
TR_CALL = re.compile(r'\btr\(\s*("(?:\\.|[^"\\\n])*")')
TABLE_NAME = re.compile(r"SKILL|PASSIVE|EVOL", re.I)
OBSERVED = {
    "Provoke": "You provoke every monster around",
    "Sword Mastery": "Passive: more basic attack damage",
}
MAX_REVIEW = 160
# Exact skill name plus numeric counter; not untranslated prose.
NEUTRAL_SKILL_LABELS = {"Plagiarism  %d / %d"}


def load(path):
    spec = importlib.util.spec_from_file_location(path.stem.replace("-", "_"), path)
    mod = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(mod)
    return mod


def decoded(literal):
    try:
        return json.loads(literal)
    except ValueError:
        try:
            value = ast.literal_eval(literal)
            return value if isinstance(value, str) else ""
        except (ValueError, SyntaxError):
            return ""


def prose(value):
    if not isinstance(value, str) or not value.strip() or len(value) > 1400:
        return False
    if value.startswith(("res://", "user://", "http://", "https://")):
        return False
    words = re.findall(r"[^\W\d_]+", value, re.UNICODE)
    return len(words) >= 3 and (len(value) >= 18 or any(c in value for c in ".,:;!?"))


def audit(sources, entries, dictionary, protected, supplemental):
    parser = load(REVIEW / "audit-friend-map-wave45.py")
    by_id = {row["id"]: row.get("en") or row["id"] for row in entries}
    english_catalog = set(by_id.values())
    known = set(protected)
    by_english = defaultdict(set)
    for key, english in by_id.items():
        by_english[english].add(key)
    refs = defaultdict(set)
    origin = defaultdict(set)
    tables = {}
    checked_rows = 0

    def add(literal, where, explicit=False):
        english = by_id.get(literal, literal)
        if english in known or literal in known or not prose(english):
            return
        if not explicit and literal not in by_id and literal not in english_catalog:
            return
        refs[english].add(where)
        origin[english].add(literal)

    # Resolve real data-table rows, not arbitrary dictionary name matches.
    for path, source in sources.items():
        for match in DECL.finditer(source):
            table, bracket = match.groups()
            if not TABLE_NAME.search(table):
                continue
            raw_rows = parser.parts(source, match.start(2))
            table_key = path + ":" + table
            tables[table_key] = len(raw_rows)
            for idx, row in enumerate(raw_rows):
                checked_rows += 1
                row = re.sub(r"(?m)^\s*#[^\n]*\n", "", row).strip()
                key = KEY.match(row)
                row_id = (key.group(1) or key.group(2)) if key else str(idx)
                ref = table_key + ":" + row_id
                name_fields = set()
                for field in FIELD.finditer(row):
                    k = field.group(1) or field.group(2)
                    literal = decoded(field.group(3))
                    if k in ("name", "title", "label"):
                        name_fields.add(literal)
                        name_fields.add(by_id.get(literal, literal))
                        continue
                    if DESC.fullmatch(k):
                        add(literal, ref + ":" + k, explicit=True)
                # Some arrays embed descriptions without a named desc field.
                # Require actual catalog identity for these other strings.
                for token in LITERAL.finditer(row):
                    literal = decoded(token.group())
                    if literal in name_fields or re.match(r"\s*[:=]", row[token.end():]):
                        continue
                    add(literal, ref)
        # Skill-specific native menu strings and dynamic translation calls.
        if "/ui/" not in path and not UI_SKILL.search(Path(path).stem):
            continue
        methods = list(UI_FUNC.finditer(source))
        for i, method in enumerate(methods):
            end = methods[i+1].start() if i+1 < len(methods) else len(source)
            body = source[method.end():end]
            if not UI_SKILL.search(method.group(1)) and not re.search(r"\bGameData\.(?:SKILLS|PASSIVES|EVOLUTIONS)\b",body):
                continue
            for token in TR_CALL.finditer(body):
                add(decoded(token.group(1)), path + ":" + method.group(1))

    # Capture short/long passive descriptions and both reported screenshots
    # even if their source is dynamically indexed rather than a literal table.
    for english in english_catalog:
        if any(english.startswith(prefix) for prefix in OBSERVED.values()):
            add(english, "catalog:reported_skill", explicit=True)
        elif re.match(r"(?i)^passive\s*:", english):
            add(english, "catalog:passive_prefix", explicit=True)

    missing, aliases, verified = [], [], 0
    neutral = []
    for english, where in sorted(refs.items()):
        if english in protected:
            continue
        literals = origin[english]
        value = dictionary.get(english)
        src_ids = sorted(by_english.get(english, ()))
        record = {
            "english": english, "source_ids": src_ids[:4],
            "contexts": sorted(where)[:5],
            "catalog_matched": bool(src_ids),
        }
        if english in NEUTRAL_SKILL_LABELS and value == english:
            neutral.append(record)
        elif not value or value == english:
            missing.append(record)
        elif not src_ids and english not in supplemental:
            # A raw literal with an authored translation but no en.po
            # identity may need an explicit supplemental runtime key.
            aliases.append(record)
        elif any(lit not in by_id and lit not in supplemental for lit in literals) and not any(lit in by_id for lit in literals):
            # Advisory only: actual Lang routing needs runtime verification.
            if any(c != "catalog:reported_skill" and not c.startswith("catalog:") for c in where):
                aliases.append(record)
            else:
                verified += 1
        else:
            verified += 1

    observed = {}
    for name, prefix in OBSERVED.items():
        matches = sorted({e for e in refs if e.startswith(prefix)} | {e for e in english_catalog if e.startswith(prefix)})
        observed[name] = [{
            "english": e, "source_ids": sorted(by_english[e])[:4],
            "authored_translation": bool(dictionary.get(e) and dictionary[e] != e),
            "supplemental_key": e in supplemental,
            "contexts": sorted(refs.get(e, ()))[:5],
        } for e in matches[:6]]
    def order(row):
        hit = any(row["english"].startswith(x) for x in OBSERVED.values())
        priority = any(not c.startswith("catalog:") for c in row["contexts"])
        return (not hit, not priority, row["english"])
    missing.sort(key=order)
    aliases.sort(key=order)
    return {
        "scope": "recovered skill/passive/evolution tables, skill UI tr calls, and passive-prefix catalog candidates; not full runtime coverage",
        "table_rows": tables, "checked_rows": checked_rows,
        "distinct_prose_candidates": len(refs),
        "translated_candidates": verified,
        "untranslated_candidates": len(missing),
        "runtime_alias_review_candidates": len(aliases),
        "neutral_skill_labels": neutral,
        "observed": observed,
        "missing": missing[:MAX_REVIEW],
        "alias_review": aliases[:MAX_REVIEW],
        "missing_omitted": max(0, len(missing)-MAX_REVIEW),
        "alias_omitted": max(0, len(aliases)-MAX_REVIEW),
        "complete_translation": False,
    }


def self_test():
    report = audit(
        {"scripts/autoload/game_data.gd": '''const SKILLS: = {"bash": {"name": "Bash", "desc": "击中敌人"}, "master": {"name": "Sword Mastery", "description": "Passive: more basic attack damage and faster blows."}, "raw": {"name": "Heal", "desc": "Restore a little HP."}}
const ITEMS: = {"red": {"desc": "This item restores your health."}}
'''},
        [{"id":"击中敌人","en":"Strike every enemy in front."},
         {"id":"mastery_desc","en":"Passive: more basic attack damage and faster blows."}],
        {"Strike every enemy in front.":"Đánh mọi kẻ địch phía trước.", "Restore a little HP.":"Hồi một ít HP."},
        {"Bash","Sword Mastery","Heal"}, set())
    assert report["checked_rows"] == 3, report
    assert report["untranslated_candidates"] == 1, report
    assert report["missing"][0]["english"].startswith("Passive: more basic attack damage"), report
    assert report["runtime_alias_review_candidates"] == 1, report
    assert report["translated_candidates"] == 1, report
    print("W49_SKILL_AUDIT_SELFTEST PASS")


def main():
    args = argparse.ArgumentParser(description=__doc__)
    args.add_argument("--self-test", action="store_true")
    args.add_argument("--recovered", type=Path)
    parsed = args.parse_args()
    if parsed.self_test:
        self_test()
        return
    locale = load(ROOT / "tools/localize_original.py")
    cloud = load(ROOT / "tools/cloud-build-original.py")
    dictionary = locale.load_translations(ROOT / "patches/vi-ui.json")
    # Existing dictionary conflict and formatting validation before recovery.
    for key, value in dictionary.items():
        if locale.placeholders(key) != locale.placeholders(value):
            raise ValueError("Translation placeholder drift: " + key[:80])
    def inspect(project):
        entries = locale.read_po(project / "locale/en.po")
        sources = {}
        for path in sorted((project / "scripts").rglob("*.gd")):
            rel = path.relative_to(project).as_posix()
            if path.stat().st_size > 8 * 1024 * 1024:
                continue
            if path.name == "game_data.gd" or "/ui/" in rel or UI_SKILL.search(path.stem):
                sources[rel] = path.read_text(encoding="utf-8", errors="replace")
        if not any(path.endswith("/game_data.gd") for path in sources):
            raise ValueError("Recovered GameData not found")
        report = audit(sources, entries, dictionary, locale.protected_names(project), set(locale.SUPPLEMENTAL_UI_KEYS))
        report["catalog_entries"] = len(entries)
        report["source_files_inspected"] = len(sources)
        if not report["table_rows"] or not report["distinct_prose_candidates"]:
            raise ValueError("Skill table audit did not resolve native data")
        return report

    if parsed.recovered:
        report = inspect(parsed.recovered)
        report["source_hash_matched"] = False
    else:
        pck = ROOT / "work/pinned-input/source-0213.pck"
        pin = json.loads((ROOT / "review/upstream-0.2.13-update.json").read_text())["observed_merged_pck"]
        if pck.stat().st_size != pin["size"] or cloud.digest(pck) != pin["sha256"]:
            raise ValueError("Private build input mismatch")
        cfg = json.loads((ROOT / "config/cloud-tools.json").read_text())
        with tempfile.TemporaryDirectory(prefix="w49-skill-audit-", dir=ROOT / "work") as temp:
            work = Path(temp)
            archive = cloud.download(cfg["gdre_linux"], work / "gdre.zip")
            cloud.extract_safe(archive, work / "gdre")
            gdre = cloud.executable(work / "gdre", "gdre")
            recovered = work / "recovered"
            subprocess.run([str(gdre), "--headless", "--recover="+str(pck),
                            "--output="+str(recovered), "--exclude=res://eos/credentials.cfg"],
                           check=True, timeout=600, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
            report = inspect(recovered)
        report["source_hash_matched"] = True
    out = ROOT / "work/w49-skill-localization-review.json"
    out.parent.mkdir(parents=True, exist_ok=True)
    out.write_text(json.dumps(report, ensure_ascii=False, indent=2)+"\n", encoding="utf-8")
    summary = {k:v for k,v in report.items() if k not in ("missing","alias_review")}
    print("W49_SKILL_AUDIT_SUMMARY "+json.dumps(summary, ensure_ascii=False), flush=True)
    for row in report["missing"]:
        print("W49_SKILL_MISSING "+json.dumps(row, ensure_ascii=False), flush=True)
    for row in report["alias_review"][:35]:
        print("W49_SKILL_ALIAS_REVIEW "+json.dumps(row, ensure_ascii=False), flush=True)


if __name__ == "__main__":
    main()

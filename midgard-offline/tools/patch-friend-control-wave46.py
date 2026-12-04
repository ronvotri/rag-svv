"""W46 native control contract. Inspect recovered code in disposable QA only.

Emit just supported-key evidence and actual status-field names. This is a
capability gate, not proof that the status changes movement or attacks.
"""
from pathlib import Path
import json
import re

KEYS = ("stun","slow","blind")
IDENTIFIER = r"[A-Za-z_]\w*"

def method(source,name):
    return re.search(r"(?ms)^func "+re.escape(name)+r"\((.*?)\)(?:\s*->\s*[\w.]+)?[ \t]*:\s*\n(.*?)(?=^func |^static func |\Z)",source)

def inspect(main,enemy):
    world_method = method(main,"apply_status")
    setter = method(enemy,"set_status")
    empty = {"schema":1,"keys":dict.fromkeys(KEYS,False),"state_fields":[]}
    if not world_method or not setter:
        return empty
    args,body = world_method.groups()
    # The verified 0.2.13 World.apply_status contract must still match.
    if len(re.findall(r"\b"+IDENTIFIER+r"\s*:\s*Enemy\b",args)) != 1 or len(re.findall(r"\b"+IDENTIFIER+r"\s*:\s*String\b",args)) != 1 or len(re.findall(r"\b"+IDENTIFIER+r"\s*:\s*float\b",args)) != 1 or not re.search(r"\.set_status\s*\(",body):
        return empty
    args,body = setter.groups()
    kinds = re.findall(r"\b("+IDENTIFIER+r")\s*:\s*String\b",args)
    durations = re.findall(r"\b("+IDENTIFIER+r")\s*:\s*float\b",args)
    if len(kinds)!=1 or len(durations)!=1:
        return empty
    kind,duration=kinds[0],durations[0]
    # Limit reflection to declared member fields with status-relevant names
    # which are assigned by the setter. Do not publish recovered bodies.
    members=set(re.findall(r"(?m)^var\s+("+IDENTIFIER+r")\b",enemy))
    writes=set(re.findall(r"(?m)^[ \t]+(?:self\.)?("+IDENTIFIER+r")(?:\[[^\n]*?\])?\s*(?:=|\+=|-=)(?!=)",body))
    fields=sorted(name for name in members & writes if re.search(r"status|stun|slow|blind|freeze|debuff|ailment",name,re.I))[:20]
    if not fields:
        return empty
    evidence={}
    for key in KEYS:
        literal=r'["\']'+key+r'["\']'
        # Exact native literal evidence, not a substring in a field name.
        # The native probe must subsequently confirm setter readback.
        evidence[key]=bool(re.search(literal,enemy) or re.search(r"\bapply_status\s*\([^;\n]*?"+literal+r"\s*,",main))
    return {"schema":1,"keys":evidence,"state_fields":fields}

def install(project):
    project=Path(project).resolve()
    if "work" not in project.parts or not (project/"project.godot").is_file():
        raise ValueError("W46 controls require disposable work project")
    report=inspect((project/"scripts/core/main.gd").read_text(encoding="utf-8"),(project/"scripts/core/enemy.gd").read_text(encoding="utf-8"))
    print("W46_CONTROL_CONTRACT "+json.dumps(report,sort_keys=True),flush=True)
    (project/"addons/svv_offline/control6_contract.json").write_text(json.dumps(report)+"\n",encoding="utf-8")

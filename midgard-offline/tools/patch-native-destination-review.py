#!/usr/bin/env python3
"""Inject only isolated review hooks into the pinned native client.

Remember the actual class passed to enter_town, and bind the offline MVP
card at the same show_teleporter(class_id) entry used by nearQ's _talk.
Never guess a class or change the original card-building code.
"""
import re

HOOK = '\tSVVOfflineEvents._bind_native_mvp_card.call_deferred(self, class_id)\n'
TOWN_ANCHOR = '\tset_meta("svv_offline_town_place", str(place))\n'
CLASS_STAMP = '\tset_meta("svv_offline_town_class", class_id)\n'

def inject(source):
    headers = list(re.finditer(r"(?m)^func show_teleporter\([ \t]*class_id[ \t]*:[ \t]*String[ \t]*\)(?:[ \t]*->[ \t]*void)?[ \t]*:[ \t]*\n", source))
    if len(headers) != 1 or HOOK.strip() in source:
        raise ValueError("Native teleporter hook anchor not unique or already patched")
    at = headers[0].end()
    if not source[at:].startswith("\t"):
        raise ValueError("Unexpected native teleporter indentation")
    end = re.search(r'(?m)^func ', source[at:])
    stop = at + end.start() if end else len(source)
    body = source[at:stop]
    descriptions = {
        "fest": "Tự tìm party NPC để phá Emperium trong 60 giây tại Comodo. 3 lượt/ngày. Thưởng theo số mục tiêu phá được; tích điểm đổi nguyên liệu.",
        "wb": "Dùng 1 Bloody Branch mỗi lần săn World Boss. Tự ghép NPC, săn Boss mạnh hơn và nhận rương nguyên liệu khi thắng.",
    }
    for variable, description in descriptions.items():
        pattern = r'(\tvar ' + variable + r':\s*=\s*_teleport_card\([^\n]+\n\t\t)tr\("[^"\n]*"\)'
        body, count = re.subn(pattern, lambda match: match.group(1) + '"' + description + '"', body)
        if count != 1:
            raise ValueError("Native destination description anchor changed: " + variable)
    for variable, activity in (("go", "training"), ("fest", "festival"), ("wb", "world_boss")):
        anchor = '\tbody.add_child(%s.card)\n' % variable
        if body.count(anchor) != 1:
            raise ValueError("Native destination card anchor changed: " + activity)
        body = body.replace(anchor, anchor + '\t%s.card.set_meta("svv_destination", "%s")\n\t%s.button.set_meta("svv_destination", "%s")\n' % (variable, activity, variable, activity))
    shop_anchor = '\tbody.add_child(fest.card)\n'
    shop_button = ('\tvar svv_emp_shop := Button.new()\n'
                   '\tsvv_emp_shop.text = "Quầy đổi điểm Emp"\n'
                   '\tsvv_emp_shop.custom_minimum_size.y = 42\n'
                   '\tsvv_emp_shop.pressed.connect(SVVCoopActivities.open_emp_shop)\n'
                   '\tbody.add_child(svv_emp_shop)\n')
    if body.count(shop_anchor) != 1:
        raise ValueError("Emp shop anchor changed")
    body = body.replace(shop_anchor, shop_anchor + shop_button, 1)
    return source[:at] + HOOK + body + source[stop:]

def verify_modern(project):
    """Use the NearqWindow already patched by offline native activities."""
    menus = (project / "scripts/ui/menus.gd").read_text(encoding="utf-8")
    main = (project / "scripts/core/main.gd").read_text(encoding="utf-8")
    nearq = (project / "scripts/ui/nearq_window.gd").read_text(encoding="utf-8")
    expected = r"(?m)^func show_teleporter\(class_id: String\) -> void\s*:\n\tNearqWindow.show\(self, class_id\)\s*$"
    if len(re.findall(expected, menus)) != 1 or main.count(CLASS_STAMP) != 1:
        raise ValueError("The native NearqWindow owner or town class stamp changed")
    if nearq.count('# SVV modern offline destinations') != 1 or any(
        nearq.count('"svv_destination": "' + route + '"') != 1 for route in ("training", "festival", "world_boss")
    ):
        raise ValueError("The modern destination routes were not installed")
    return {"script": "res://scripts/ui/menus.gd", "method": "show_teleporter",
            "parameters": ["class_id: String"], "required": 1}


def inject_town_class(source):
    headers = list(re.finditer(r"(?m)^func enter_town\([ \t]*class_id[ \t]*:[ \t]*String\b[^\n]*\)[ \t]*->[ \t]*void[ \t]*:[ \t]*\n", source))
    if len(headers) != 1 or source.count(TOWN_ANCHOR) != 1 or CLASS_STAMP.strip() in source:
        raise ValueError("Native town class anchor not unique or already patched")
    if not source[headers[0].end():].startswith(TOWN_ANCHOR):
        raise ValueError("Town stamp not at native entry")
    return source.replace(TOWN_ANCHOR, TOWN_ANCHOR + CLASS_STAMP, 1)

def self_test():
    original = ('func show_teleporter(class_id: String) -> void:\n\tbuild_cards()\n'
                '\tbody.add_child(go.card)\n'
                '\tvar fest: = _teleport_card("map", "mob", tr("Festival"), \n\t\ttr("old desc"), callback, true)\n\tbody.add_child(fest.card)\n'
                '\tvar wb: = _teleport_card("", "", tr("Boss"), \n\t\ttr("old desc"), callback, true)\n\tbody.add_child(wb.card)\n'
                '\nfunc other():\n\tpass\n')
    changed = inject(original)
    assert changed.count('set_meta("svv_destination"') == 6
    assert changed.count('svv_emp_shop.pressed.connect(SVVCoopActivities.open_emp_shop)') == 1
    assert '\tbuild_cards()' in changed and '\nfunc other():' in changed
    town = 'func enter_town(class_id: String, place := "prontera") -> void:\n' + TOWN_ANCHOR + '\tpass\n'
    stamped = inject_town_class(town)
    assert stamped.replace(CLASS_STAMP, "") == town
    for transform, invalid in ((inject, changed), (inject, original.replace("class_id: String", "index: int")),
                               (inject, original + original), (inject_town_class, stamped),
                               (inject_town_class, town.replace("class_id: String", "wrong: String"))):
        try:
            transform(invalid)
        except ValueError:
            pass
        else:
            raise AssertionError("Unexpected hook accepted")
    print("NATIVE_DESTINATION_HOOK_SELFTEST PASS")

if __name__ == "__main__":
    self_test()

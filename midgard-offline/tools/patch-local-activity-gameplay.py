"""Scoped, repeatable native Festival changes; no upstream assets in Git."""
from pathlib import Path
import re


def function(source, name, transform):
    header = re.search(r"(?m)^func " + re.escape(name) + r"\([^\n]*\)[^\n]*:\s*\n", source)
    if header is None:
        raise ValueError("Native activity function drift: " + name)
    following = re.search(r"(?m)^func ", source[header.end():])
    end = header.end() + following.start() if following else len(source)
    return source[:header.end()] + transform(source[header.end():end]) + source[end:]


def exact(source, old, new):
    if source.count(old) != 1:
        raise ValueError("Native activity anchor drift: " + old[:75])
    return source.replace(old, new, 1)


def festival(source):
    if "SVVCoopActivities.emp_rebirth(self)" in source:
        required = ("SVVCoopActivities.Emp.hud(self,", "SVVCoopActivities.Emp.position_target(self)",
                    'get_meta("svv_emp_rebirthing", false)', '"svv_target":',
                    "SVVCoopActivities.Emp.mark_current(self)", "_sub.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART")
        if not all(marker in source for marker in required):
            raise ValueError("Partial native Emp objective patch; rebuild from clean recovery")
        return source
    source = function(source, "_refresh_ui", lambda body:
        '\tif SVVCoopActivities.is_current("festival"):\n'
        '\t\tSVVCoopActivities.Emp.hud(self, SVVCoopActivities.entry_balance())\n\t\treturn\n' + body)
    source = function(source, "_rise", lambda body:
        '\tif SVVCoopActivities.is_current("festival"):\n'
        '\t\tSVVCoopActivities.Emp.position_target(self)\n' + body)
    source = function(source, "_build_ui", lambda body: exact(body, '\tcol.add_child(_sub)\n',
        '\t_sub.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART\n'
        '\t_sub.custom_minimum_size.x = RoBasicWindow.BG_SIZE.x - 16.0\n\tcol.add_child(_sub)\n'))
    source = function(source, "_broken", lambda body: exact(body, '\t_rise()\n',
        '\tif SVVCoopActivities.is_current("festival"):\n'
        '\t\tSVVCoopActivities.emp_rebirth(self)\n\telse:\n\t\t_rise()\n'))
    source = function(source, "_broken", lambda body:
        '\tif bool(get_meta("svv_emp_rebirthing", false)):\n\t\treturn\n' + body)
    # Repeated target deaths used six simultaneous fireworks and a full-screen
    # flash on top of the party's skills. Retain the native effects with a
    # smaller burst; this changes Festival only, not global rendering settings.
    source = function(source, "_broken", lambda body: exact(body, '\tfor k in 6:\n', '\tfor k in 2:\n'))
    source = function(source, "_celebrate", lambda body: exact(body, '\tfor k in 10:\n', '\tfor k in 4:\n'))
    source = function(source, "net_event", lambda body: exact(body, '\tmatch str(ev[0]):\n',
        '\tmatch str(ev[0]):\n\t\t"svv_target":\n'
        '\t\t\tif ev.size() == 2 and ev[1] is Vector3 and (ev[1] as Vector3).is_finite():\n'
        '\t\t\t\t_spot = ev[1]\n\t\t\t\tSVVCoopActivities.Emp.mark_current(self)\n'))
    return source


def apply(project: Path):
    path = Path(project) / "scripts/core/festival_run.gd"
    path.write_text(festival(path.read_text(encoding="utf-8")), encoding="utf-8", newline="\n")
    raid = Path(project) / "scripts/core/mvp_raid.gd"
    source = raid.read_text(encoding="utf-8")
    marker = ' and not SVVCoopActivities.is_current("world_boss")'
    anchor = '\tgentle = world.gentle_map() and not world.endless and world.tower == null'
    if source.count(anchor + '\n') == 2:
        for method in ("_spawn_boss", "net_promote"):
            source = function(source, method, lambda body: exact(body, anchor + '\n', anchor + marker + '\n'))
    if anchor + marker not in source:
        source = exact(source, anchor + '\n', anchor + marker + '\n')
    raid.write_text(source, encoding="utf-8", newline="\n")
    hero = Path(project) / "scripts/core/hero_input.gd"
    source = hero.read_text(encoding="utf-8")
    if "SVVCoopActivities.Emp.steer(world, hero)" not in source:
        source = exact(source, '\t\telif raid_goal != Vector3.INF:\n\t\t\tgoal = raid_goal\n',
            '\t\telif raid_goal != Vector3.INF:\n\t\t\tgoal = raid_goal\n'
            '\t\telif SVVCoopActivities.is_current("festival") and is_instance_valid(world.festival):\n'
            '\t\t\treturn SVVCoopActivities.Emp.steer(world, hero)\n')
    hero.write_text(source, encoding="utf-8", newline="\n")
    main = Path(project) / "scripts/core/main.gd"
    source = main.read_text(encoding="utf-8")
    if "SVVCoopActivities.Emp.steer(self, player)" not in source:
        source = function(source, "_autopilot_raw", lambda body: exact(body, '\tvar goal: = raid.autopilot_goal()\n',
            '\tif SVVCoopActivities.is_current("festival") and is_instance_valid(festival):\n'
            '\t\treturn SVVCoopActivities.Emp.steer(self, player)\n\tvar goal: = raid.autopilot_goal()\n'))
    main.write_text(source, encoding="utf-8", newline="\n")

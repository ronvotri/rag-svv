"""Narrow native lifetime/save-directory fixes observed in the local playtest.

No save contents, format, keys, identity, gameplay rules or assets are changed.
"""
from pathlib import Path

SNAPSHOT_ANCHOR = "func _snapshots(newest_first: bool) -> Array:\n"
SNAPSHOT_GUARD = (
    '\t# A fresh profile has no snapshots yet. Do not enumerate a missing directory.\n'
    '\tif not DirAccess.dir_exists_absolute(SNAP_DIR):\n\t\treturn []\n'
)
RAIL_TIMER = '''\t\t\t\tget_tree().create_timer(3.0, true, false, true).timeout.connect( func():
\t\t\t\t\tif is_instance_valid(b) and b.has_meta("sure"):
\t\t\t\t\t\tb.remove_meta("sure")
\t\t\t\t\t\tlab.text = tr("Prontera")
\t\t\t\t\t\tlab.add_theme_color_override("font_color", ink)
\t\t\t\t\t\tb.tooltip_text = "")'''
WEAK_RAIL_TIMER = '''\t\t\t\t# The loading transition frees the rail before this timeout.
\t\t\t\t# Capture WeakRef objects, never the button/label Nodes themselves.
\t\t\t\tvar svv_button_ref: WeakRef = weakref(b)
\t\t\t\tvar svv_label_ref: WeakRef = weakref(lab)
\t\t\t\tget_tree().create_timer(3.0, true, false, true).timeout.connect( func():
\t\t\t\t\tvar live_button: Button = svv_button_ref.get_ref() as Button
\t\t\t\t\tvar live_label: Label = svv_label_ref.get_ref() as Label
\t\t\t\t\tif is_instance_valid(live_button) and is_instance_valid(live_label) and live_button.has_meta("sure"):
\t\t\t\t\t\tlive_button.remove_meta("sure")
\t\t\t\t\t\tlive_label.text = tr("Prontera")
\t\t\t\t\t\tlive_label.add_theme_color_override("font_color", ink)
\t\t\t\t\t\tlive_button.tooltip_text = "")'''


def snapshots(source: str) -> str:
    if source.count(SNAPSHOT_ANCHOR) != 1:
        raise ValueError("Native snapshot function signature drift")
    if SNAPSHOT_GUARD in source:
        if SNAPSHOT_ANCHOR + SNAPSHOT_GUARD not in source or source.count(SNAPSHOT_GUARD) != 1:
            raise ValueError("Partial fresh-profile snapshot guard")
        return source
    return source.replace(SNAPSHOT_ANCHOR, SNAPSHOT_ANCHOR + SNAPSHOT_GUARD, 1)


def rail_timer(source: str) -> str:
    native_town_name = RAIL_TIMER.replace('tr("Prontera")', 'Town.here_name()')
    weak_town_name = WEAK_RAIL_TIMER.replace('tr("Prontera")', 'Town.here_name()')
    if weak_town_name in source:
        if source.count(weak_town_name) != 1 or native_town_name in source:
            raise ValueError("Partial dynamic-town rail timer lifetime patch")
        return source
    if native_town_name in source:
        if source.count(native_town_name) != 1:
            raise ValueError("Dynamic-town confirmation timer drift")
        return source.replace(native_town_name, weak_town_name, 1)
    if WEAK_RAIL_TIMER in source:
        if source.count(WEAK_RAIL_TIMER) != 1 or RAIL_TIMER in source:
            raise ValueError("Partial native rail timer lifetime patch")
        return source
    if source.count(RAIL_TIMER) != 1:
        raise ValueError("Native rail confirmation timer drift")
    return source.replace(RAIL_TIMER, WEAK_RAIL_TIMER, 1)


def apply(project: Path) -> dict:
    project = Path(project)
    save = project / "scripts/autoload/save.gd"
    menus = project / "scripts/ui/menus.gd"
    # Validate both before mutating either file.
    changed_save = snapshots(save.read_text(encoding="utf-8"))
    changed_menus = rail_timer(menus.read_text(encoding="utf-8"))
    save.write_text(changed_save, encoding="utf-8", newline="\n")
    menus.write_text(changed_menus, encoding="utf-8", newline="\n")
    return {"missing_snapshot_directory_guard": True, "rail_timeout_weak_nodes": True}

"""Tune the native touch controls without changing physical gamepad input."""
from pathlib import Path


def transform(source: str) -> str:
    marker = "# SVV mobile stick hit zones"
    if marker in source:
        return source
    changes = (
        (
            "\tif p.distance_to(stick_center()) <= stick_grab():\n",
            "\t" + marker + "\n"
            "\tvar half := get_viewport().get_visible_rect().size.x * 0.5\n"
            "\tvar move_side := p.x >= half if sticks_swapped() else p.x < half\n"
            "\tif not move_side:\n\t\treturn false\n"
            "\tif p.distance_to(stick_center()) <= stick_grab():\n",
        ),
        (
            "\tvar half: = get_viewport().get_visible_rect().size.x * 0.5\n"
            "\treturn p.x >= half if sticks_swapped() else p.x < half\n",
            "\treturn true\n",
        ),
        (
            "\t\t\tif sw != null and not sw.moved",
            "\t\t\tif not event.canceled and sw != null and not sw.moved",
        ),
        (
            "\t\t\t\tif not _cam_moved and Time.get_ticks_msec() - _cam_since < 300:",
            "\t\t\t\tif not event.canceled and not _cam_moved and Time.get_ticks_msec() - _cam_since < 300:",
        ),
    )
    for old, new in changes:
        if source.count(old) != 1:
            raise ValueError("Native touch joystick contract changed: " + old.strip())
        source = source.replace(old, new, 1)
    return source


def apply(project: Path):
    path = Path(project) / "scripts/core/mouse_walk.gd"
    source = path.read_text(encoding="utf-8")
    path.write_text(transform(source), encoding="utf-8", newline="\n")

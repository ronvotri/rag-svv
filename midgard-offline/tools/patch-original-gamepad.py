"""Compose the original controller with authored modals without replacing combat input."""
from pathlib import Path
import re


def transform(source):
    if "SVVUIAccess.pad_targets" in source:
        return source
    targets = re.search(r"(?ms)^func _targets\(\) -> Array\[Control\]:\n.*?(?=^func )", source)
    if not targets or "_buttons_in(root)" not in targets.group():
        raise ValueError("Original gamepad target contract changed")
    result = source[:targets.start()] + "func _targets() -> Array[Control]:\n\treturn SVVUIAccess.pad_targets(self)\n\n\n" + source[targets.end():]
    anchor = "func _menu_open() -> bool:\n"
    if result.count(anchor) != 1:
        raise ValueError("Original gamepad menu contract changed")
    result = result.replace(anchor, anchor + "\tif SVVUIAccess.has_modal():\n\t\treturn true\n", 1)
    anchor = "func _popup_pad() -> bool:\n"
    if result.count(anchor) != 1:
        raise ValueError("Original popup controller contract changed")
    result = result.replace(anchor, anchor + "\tif SVVUIAccess.window_modal_open():\n\t\treturn true\n", 1)
    header = re.search(r"(?m)^func _input\(event: InputEvent\) -> void\s*:\n", result)
    if header is None:
        raise ValueError("Original gamepad input header changed")
    result = result[:header.end()] + '\tif event.has_meta("svv_ui_consumed"):\n\t\tget_viewport().set_input_as_handled()\n\t\treturn\n\tif SVVUIAccess.try_friend_interaction(event, world):\n\t\tget_viewport().set_input_as_handled()\n\t\treturn\n' + result[header.end():]
    anchor = "\tvar b: int = event.button_index\n"
    if result.count(anchor) != 1:
        raise ValueError("Original gamepad button dispatcher changed")
    result = result.replace(anchor, anchor + '''\tif not is_instance_valid(_nav_last) or not _nav_last.is_visible_in_tree():
\t\t_nav_last = null
\tif b == JOY_BUTTON_LEFT_STICK and event.pressed and SVVUIAccess.open_controller_menu():
\t\tget_viewport().set_input_as_handled()
\t\treturn
\tif b == JOY_BUTTON_B and event.pressed and SVVUIAccess.close_modal():
\t\tget_viewport().set_input_as_handled()
\t\treturn
\tif _nav_last is Range and b in [JOY_BUTTON_DPAD_LEFT, JOY_BUTTON_DPAD_RIGHT] and _targets().has(_nav_last):
\t\tif event.pressed:
\t\t\tvar range_control: Range = _nav_last as Range
\t\t\trange_control.value += maxf(range_control.step, 0.01) * (-1 if b == JOY_BUTTON_DPAD_LEFT else 1)
\t\tget_viewport().set_input_as_handled()
\t\treturn
\t# The native selector handles character left/right/confirm as keys.
\t# Once up/down selects a UI control, keep the original spatial navigation.
\tif world != null and world.menus != null and str(world.menus.mode()) == "class_select" and not SVVUIAccess.has_modal() and _nav_last == null:
\t\tif b in [JOY_BUTTON_DPAD_LEFT, JOY_BUTTON_DPAD_RIGHT, JOY_BUTTON_A]:
\t\t\tif event.pressed:
\t\t\t\t_key(KEY_LEFT if b == JOY_BUTTON_DPAD_LEFT else (KEY_RIGHT if b == JOY_BUTTON_DPAD_RIGHT else KEY_ENTER))
\t\t\tget_viewport().set_input_as_handled()
\t\t\treturn
''', 1)
    # Target membership already enforces modal scope. Addon controls must be
    # eligible for the same focus logic as controls under world.menus.
    old = "and (world == null or world.menus == null or (world.menus as Node).is_ancestor_of(f)) and _targets().has(f):"
    if result.count(old) != 1:
        raise ValueError("Original gamepad focus contract changed")
    result = result.replace(old, "and _targets().has(f):", 1)
    anchor = "func _reachable(c: Control, view: Vector2) -> bool:\n"
    if result.count(anchor) != 1:
        raise ValueError("Original gamepad reachability changed")
    result = result.replace(anchor, anchor + "\tif c is Slider or c is SpinBox:\n\t\treturn c.is_visible_in_tree() and c.mouse_filter != Control.MOUSE_FILTER_IGNORE\n", 1)
    anchor = "return Rect2(xf.origin, xf.basis_xform(c.size))"
    if result.count(anchor) != 1:
        raise ValueError("Original gamepad window rectangle changed")
    result = result.replace(anchor, "var offset := Vector2.ZERO\n\tif c.get_viewport() is Window and c.get_viewport() != get_viewport():\n\t\toffset = Vector2((c.get_viewport() as Window).position)\n\treturn Rect2(xf.origin + offset, xf.basis_xform(c.size))", 1)
    anchor = "return get_viewport().get_final_transform() * at"
    if result.count(anchor) != 1:
        raise ValueError("Original gamepad window center changed")
    result = result.replace(anchor, "var offset := Vector2.ZERO\n\tif c.get_viewport() is Window and c.get_viewport() != get_viewport():\n\t\toffset = Vector2((c.get_viewport() as Window).position)\n\treturn get_viewport().get_final_transform() * at + offset", 1)
    return result


def apply(project):
    path = Path(project) / "scripts/core/gamepad.gd"
    if path.exists():
        path.write_text(transform(path.read_text(encoding="utf-8")), encoding="utf-8")

#!/usr/bin/env python3
"""Render both native class-navigation pairs without missing-font glyphs.

The authored Ragnarok picture is used for Web startup and native boot only;
character selection art remains original.
"""
from __future__ import annotations
import argparse
from pathlib import Path
import re
import shutil

ROOT = Path(__file__).resolve().parents[1]
ART = ROOT / "original-addons" / "svv_home_background.jpg"
RESOURCE = "res://assets/svv/svv_home_background.jpg"
BOOT_RESOURCE = "res://assets/svv/svv_loading.png"
NAV_HOOK = 'call_deferred("_svv_fix_class_select_navigation")'

GDSCRIPT = r'''
# Character-class page buttons: use generated raster icons instead of a Unicode
# glyph which was rendered as a missing-glyph square on mobile. Keep original
# Button nodes, layout, navigation signals and focus handling unchanged.
func _svv_class_arrow_texture(point_left: bool) -> Texture2D:
	var size_px: int = 28
	var image: Image = Image.create(size_px, size_px, false, Image.FORMAT_RGBA8)
	image.fill(Color(0, 0, 0, 0))
	var blue: Color = Color("#4762b9")
	for y in range(5, 23):
		var step: int = absi(y - 13)
		if point_left:
			for x in range(5 + step, 22):
				image.set_pixel(x, y, blue)
		else:
			for x in range(6, 23 - step):
				image.set_pixel(x, y, blue)
	return ImageTexture.create_from_image(image)


func _svv_reapply_class_navigation() -> void:
	# Original handlers own the page change. We only restyle the freshly built UI.
	call_deferred("_svv_fix_class_select_navigation")


func _svv_fix_class_select_navigation() -> void:
	if not is_inside_tree():
		if not tree_entered.is_connected(_svv_fix_class_select_navigation):
			tree_entered.connect(_svv_fix_class_select_navigation, CONNECT_ONE_SHOT)
		return
	var viewport: Viewport = get_viewport()
	if viewport == null or _mode != "class_select" or not is_instance_valid(_class_win):
		return
	var page_buttons: Variant = _class_win.get("_page_buttons")
	if not page_buttons is Array or page_buttons.size() != 2 or not is_instance_valid(page_buttons[0]):
		return
	# All four arrows share the original outer navigation button appearance.
	var template: Button = page_buttons[0] as Button
	var shared_styles: Dictionary = {}
	for state in ["normal", "hover", "pressed", "disabled", "focus"]:
		shared_styles[state] = template.get_theme_stylebox(state).duplicate()
	# Interior arrows reorder a character; they are not duplicate page arrows.
	# Use the native owner and preserve its visibility, enabled state and signals.
	for field in ["_page_buttons", "_move_buttons"]:
		var buttons: Variant = _class_win.get(field)
		if not buttons is Array or buttons.size() != 2:
			push_warning("SVV: native class navigation contract changed: " + field)
			continue
		for index in range(2):
			var arrow: Button = buttons[index] as Button
			if not is_instance_valid(arrow):
				continue
			arrow.text = ""
			arrow.icon = _svv_class_arrow_texture(index == 0)
			# Disabled native buttons use wider padding than enabled buttons.
			# A non-expanding, capped icon keeps both directions the same size.
			arrow.expand_icon = false
			arrow.add_theme_constant_override("icon_max_width", 16 if touch_ui() else 12)
			arrow.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
			for state in ["normal", "hover", "pressed", "disabled", "focus"]:
				var style: StyleBox = shared_styles[state].duplicate()
				style.content_margin_left = 4
				style.content_margin_right = 4
				style.content_margin_top = 2
				style.content_margin_bottom = 2
				arrow.add_theme_stylebox_override(state, style)
			arrow.custom_minimum_size = Vector2(38, 30) if touch_ui() else Vector2(30, 20)
			arrow.size = arrow.get_combined_minimum_size()
			arrow.set_meta("svv_class_arrow", field + ("_left" if index == 0 else "_right"))
			if not arrow.pressed.is_connected(_svv_reapply_class_navigation):
				arrow.pressed.connect(_svv_reapply_class_navigation)
	_class_win._place_move_buttons()



'''


def install(project: Path, image_file: Path = ART) -> dict:
    project = Path(project).resolve(strict=True)
    if not image_file.is_file():
        raise FileNotFoundError("Authored start background missing: " + str(image_file))
    if image_file.stat().st_size > 3_000_000:
        raise ValueError("Title image must be optimized below 3MB")
    if image_file.read_bytes()[:3] != b"\xff\xd8\xff":
        raise ValueError("Title image must be JPEG")
    original = project / "scripts/ui/menus.gd"
    text = original.read_text(encoding="utf-8")
    if "_svv_fix_class_select_navigation" in text:
        raise ValueError("Class arrows already installed")
    pattern = re.compile(r"(?m)^func show_class_select\([^\n]*\)[^\n]*:$")
    matches = list(pattern.finditer(text))
    if len(matches) != 1:
        raise ValueError("Expected one show_class_select hook; got " + str(len(matches)))
    # Defer so the actual original UI has been built. Do not override, close,
    # or reconstruct class-selection and character-preview controls.
    anchor = matches[0].group(0)
    patched = text[:matches[0].end()] + "\n\t" + NAV_HOOK + text[matches[0].end():]
    patched = patched.rstrip() + "\n\n" + GDSCRIPT.strip() + "\n"
    original.write_text(patched, encoding="utf-8", newline="\n")
    return {"installed": True, "class_select_background": "original",
            "source_file": "scripts/ui/menus.gd", "nav_hook": NAV_HOOK}


def install_native_splash(project: Path, image_file: Path = ART) -> dict:
    """Use the same authored cover for Godot native boot (PNG is required)."""
    from PIL import Image, ImageOps
    import hashlib
    import importlib.util
    import json

    project = project.resolve(strict=True)
    image_file = image_file.resolve(strict=True)
    if image_file.stat().st_size > 3_000_000 or image_file.read_bytes()[:3] != b"\\xff\\xd8\\xff":
        raise ValueError("Invalid authored JPEG cover")
    config = project / "project.godot"
    text = config.read_text(encoding="utf-8")
    target = project / BOOT_RESOURCE.removeprefix("res://")
    target.parent.mkdir(parents=True, exist_ok=True)
    with Image.open(image_file) as img:
        ImageOps.exif_transpose(img).convert("RGB").save(target, format="PNG", optimize=True)
    spec = importlib.util.spec_from_file_location("offline_settings", ROOT / "tools/prepare-original-offline.py")
    prep = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(prep)
    for key, value in {
        "boot_splash/image": json.dumps(BOOT_RESOURCE),
        "boot_splash/show_image": "true",
        "boot_splash/stretch_mode": "1",
        "boot_splash/use_filter": "true",
    }.items():
        # Platform-specific overrides from the publisher must not restore
        # the previous splash in Android or Windows exports.
        text = re.sub(r"(?m)^" + re.escape(key) + r"\\.[^=\\n]+=[^\\n]*$", "", text)
        text = prep.set_setting(text, "application", key, value)
    config.write_text(text, encoding="utf-8", newline="\\n")
    return {"native_boot_art": BOOT_RESOURCE, "native_boot_source_sha256": hashlib.sha256(image_file.read_bytes()).hexdigest()}


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("project", type=Path)
    args = parser.parse_args()
    print(install(args.project))

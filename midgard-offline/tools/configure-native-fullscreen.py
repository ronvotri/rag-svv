"""Native-only startup fullscreen policy. Never alter the Web build or Save."""
from pathlib import Path
import importlib.util
import re
import shutil

ROOT = Path(__file__).resolve().parents[1]
REGISTRATION = 'SVVNativeFullscreen="*res://addons/svv_offline/native_fullscreen.gd"'
LEGACY_HOOK = '\tif OS.has_feature("windows"):\n\t\tget_node("/root/SVVNativeFullscreen").add_options_button(page)\n'
HOOK = ('\tvar native_fullscreen := get_node_or_null("/root/SVVNativeFullscreen")\n'
        '\tif OS.has_feature("windows") and is_instance_valid(native_fullscreen):\n'
        '\t\tnative_fullscreen.add_options_button(page)\n')


def apply(project, target):
    project = project.resolve(strict=True)
    if target not in ("windows", "android") or not project.is_relative_to(ROOT / "work"):
        raise ValueError("Fullscreen policy is only for prepared native exports")
    config = project / "project.godot"
    presets = project / "export_presets.cfg"
    menu = project / "scripts/ui/menus.gd"
    save = project / "scripts/autoload/save.gd"
    before = save.read_bytes()
    text = config.read_text(encoding="utf8")
    spec = importlib.util.spec_from_file_location("offline", ROOT / "tools/prepare-original-offline.py")
    offline = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(offline)
    text = offline.set_setting(text, "display", "window/size/mode", "3")
    # Platform overrides must not undo the native startup policy.
    text = re.sub(r'(?m)^window/size/mode\.(?:windows|android|mobile|pc)=.*$', lambda m: m.group().split("=")[0] + "=3", text)
    if REGISTRATION not in text:
        if "[autoload]" not in text:
            raise ValueError("Prepared native project missing autoloads")
        start = text.index("[autoload]") + len("[autoload]")
        end = text.find("\n[", start)
        if end < 0:
            end = len(text)
        text = text[:end].rstrip() + "\n" + REGISTRATION + "\n" + text[end:]
    original_menu = menu.read_text(encoding="utf8")
    if LEGACY_HOOK in original_menu:
        original_menu = original_menu.replace(LEGACY_HOOK, HOOK, 1)
    elif HOOK not in original_menu:
        match = re.search(r'(?m)^func _options_game\(page: VBoxContainer\)[^\n]*\n', original_menu)
        if match is None:
            raise ValueError("Native Options/Game contract changed")
        original_menu = original_menu[:match.end()] + HOOK + original_menu[match.end():]
    preset = presets.read_text(encoding="utf8")
    if target == "android":
        # Verify the existing Android export's immersive setting, not a Web preset.
        matches = list(re.finditer(r'(?m)^screen/immersive_mode=(true|false)\s*$', preset))
        if len(matches) != 1:
            raise ValueError("Android immersive export setting missing or ambiguous")
        preset = preset[:matches[0].start()] + "screen/immersive_mode=true" + preset[matches[0].end():]
    shutil.copyfile(ROOT / "original-addons/native_fullscreen.gd", project / "addons/svv_offline/native_fullscreen.gd")
    config.write_text(text, encoding="utf8", newline="\n")
    menu.write_text(original_menu, encoding="utf8", newline="\n")
    if target == "android":
        presets.write_text(preset, encoding="utf8", newline="\n")
    if save.read_bytes() != before:
        raise ValueError("Fullscreen policy changed Save")
    if not re.search(r'(?m)^window/size/mode=3$', config.read_text(encoding="utf8")):
        raise ValueError("Native startup fullscreen setting not retained")
    print("NATIVE_FULLSCREEN_CONFIG_ACCEPTED", target, flush=True)
    return {"native_fullscreen_startup": True, "native_fullscreen_mode": 3,
            "android_immersive_mode": target == "android",
            "windows_fullscreen_toggle": target == "windows"}

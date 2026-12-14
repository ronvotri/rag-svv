"""Install only authored native update UI/config into a private prepared client."""
from pathlib import Path
import re
import shutil

ROOT = Path(__file__).resolve().parents[1]


def apply(project: Path):
    project = project.resolve(strict=True)
    if not project.is_relative_to(ROOT / "work"):
        raise ValueError("Native updater only prepares private client projects")
    addon = project / "addons/svv_offline"
    for name in ("client_updates", "client_update_manifest", "client_update_android", "client_update_delta"):
        shutil.copyfile(ROOT / "original-addons" / (name + ".gd"), addon / (name + ".gd"))
    for name in ("client-updates.json", "client-update-public.pem"):
        shutil.copyfile(ROOT / "config" / name, addon / name)
    menus = project / "scripts/ui/menus.gd"
    source = menus.read_text(encoding="utf-8")
    old_hook = '\tif not OS.has_feature("web"):\n\t\tpage.add_child(_ro_button("Cập nhật game", SVVClientUpdates.open_menu))\n'
    source = source.replace(old_hook, "")
    previous_hook = '\tif not OS.has_feature("web"):\n\t\tpage.add_child(_ro_button("Cập nhật game", func(): get_node("/root/SVVClientUpdates").open_menu()))\n'
    source = source.replace(previous_hook, "")
    hook = ('\tvar svv_updates = get_node("/root/SVVClientUpdates")\n'
            '\tif svv_updates.native_ui_supported():\n'
            '\t\tvar svv_update_entry = _ro_button("Cập nhật game", func(): svv_updates.open_menu())\n'
            '\t\tsvv_update_entry.name = "SVVOptionsUpdate"\n'
            '\t\tpage.add_child(svv_update_entry)\n'
            '\t\tsvv_updates.clean_legacy_options.call_deferred(page)\n')
    if hook not in source:
        header = re.search(r'(?m)^func _options_game\(page: VBoxContainer\)[^\n]*\n', source)
        if header is None:
            raise ValueError("Native Options/Game menu contract changed")
        source = source[:header.end()] + hook + source[header.end():]
    menus.write_text(source, encoding="utf-8", newline="\n")
    config = project / "project.godot"
    text = config.read_text(encoding="utf-8")
    line = 'SVVClientUpdates="*res://addons/svv_offline/client_updates.gd"'
    text = text.replace(line + "\n", "")
    start = text.index("[autoload]") + len("[autoload]")
    end = text.find("\n[", start)
    if end < 0:
        end = len(text)
    text = text[:end].rstrip() + "\n" + line + "\n" + text[end:]
    config.write_text(text, encoding="utf-8", newline="\n")

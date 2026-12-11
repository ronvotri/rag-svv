"""Keep the 0.3.6.1 native destination grid and bind only local activities."""
from pathlib import Path
import re

MARKER = '# SVV modern offline destinations'


def transform(source: str) -> str:
    if MARKER in source:
        if source.count(MARKER) != 1 or source.count('set_meta("svv_destination"') != 2:
            raise ValueError('Partial modern destination hook')
        return source
    for title, identity in [('Jefe del Mundo', 'world_boss'), ('Emperium Festival', 'festival'), ('Campo de entrenamiento', 'training')]:
        anchor = '"title": TranslationServer.translate("' + title + '")'
        if source.count(anchor) != 1:
            raise ValueError('Native destination identity changed: ' + identity)
        source = source.replace(anchor, '"svv_destination": "' + identity + '", ' + anchor, 1)
    callback = '"go": func(): m.show_world_boss(class_id)'
    if source.count(callback) != 1:
        raise ValueError('Native community boss callback changed')
    source = source.replace(callback, '"go": func(): m.get_node("/root/SVVCoopActivities").open_boss_menu()', 1)
    descriptions = {
        'Un MVP gigante contra toda la comunidad. Cambia cada lunes y tu build no se gasta.': 'Dùng 1 Bloody Branch để săn World Boss cùng tổ đội NPC hoặc bạn bè Wi-Fi. Thắng nhận Zeny và nguyên liệu.',
        'Rompe todos los Emperiums que puedas en 60 segundos. Premio una vez al día.': 'Phá Emperium trong 60 giây. Có 3 lượt/ngày; nhận Zeny, nguyên liệu và điểm đổi quà.',
    }
    for old, new in descriptions.items():
        anchor = 'TranslationServer.translate("' + old + '")'
        if source.count(anchor) != 1:
            raise ValueError('Modern activity description changed')
        source = source.replace(anchor, '"' + new + '"', 1)
    # Reward captions are presentation, not grants. Keep their native icons.
    for identity in ['world_boss', 'festival']:
        pattern = (r'("svv_destination": "' + identity + r'",.*?\n\s*"desc":[^\n]*\n\s*"rewards": )\[[^\n]*\](,\s*\n)')
        rewards = ('[["sign_shop", "Zeny"], ["oridecon", "Nguyên liệu"], ["item_emperium", "Điểm Emp"]]'
                   if identity == 'festival' else '[["sign_shop", "Zeny"], ["oridecon", "Nguyên liệu"]]')
        source, count = re.subn(pattern, lambda m: m[1] + rewards + m[2], source, count=1, flags=re.S)
        if count != 1:
            raise ValueError('Modern activity reward caption changed: ' + identity)
    anchor = '\tvar card: = PanelContainer.new()\n'
    if source.count(anchor) != 1:
        raise ValueError('Modern tile builder changed')
    source = source.replace(anchor, anchor + '\t' + MARKER + '\n', 1)
    tile_start = source.index('static func _tile(')
    button = re.compile(r'(?m)^\tvar (\w+): (?:Button|=).*?_ro_button[^\n]*\n').search(source, tile_start)
    if button is None:
        raise ValueError('Modern tile action button changed')
    end = source.index('\n\treturn ', button.end())
    tag = ('\tif o.has("svv_destination"):\n'
           '\t\tcard.set_meta("svv_destination", str(o.svv_destination))\n'
           '\t\t' + button[1] + '.set_meta("svv_destination", str(o.svv_destination))\n')
    source = source[:end] + '\n' + tag + source[end:]
    footer = '\tbody.add_child(footer)\n'
    if source.count(footer) != 1:
        raise ValueError('Modern destination footer changed')
    source = source.replace(footer, footer + '\tfooter.add_child(m._ro_button("Quầy đổi điểm Emp", func(): m.get_node("/root/SVVCoopActivities").open_emp_shop()))\n', 1)
    return source


def apply(project: Path):
    path = Path(project) / 'scripts/ui/nearq_window.gd'
    source = path.read_text(encoding='utf-8')
    path.write_text(transform(source), encoding='utf-8', newline='\n')

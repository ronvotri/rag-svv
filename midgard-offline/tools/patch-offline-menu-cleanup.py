"""Reproduce the owner's offline menu cleanup on the retained original client."""
from pathlib import Path
import re

ROOT = Path(__file__).resolve().parents[1]


# Only explicit monetary-support rows, never generic "support" skills.
DONATION_ROW = re.compile(
    r'(?mi)^\topts\.append\(\[[^\n]*(?:ko[ -]?fi|buy me a coffee|donat(?:e|ion|ions)|donar|donaci[oó]n|ủng hộ|quyên góp|support midgard survivors|support votri valley|apoya(?:r)? a midgard|_open_support|_support_icon)[^\n]*\n(?:.*?^\t*\]\)\n)?',
    re.S,
)


def remove_donation_rows(source: str) -> str:
    # Restrict structural edits to complete menu rows, not arbitrary text
    # in credits, item data, or gameplay skill descriptions.
    lines = source.splitlines(keepends=True)
    result = []
    index = 0
    while index < len(lines):
        line = lines[index]
        if not DONATION_ROW.match(line):
            result.append(line)
            index += 1
            continue
        if line.rstrip().endswith("])"):
            index += 1
            continue
        end = index + 1
        while end < len(lines) and lines[end].startswith("\t\t"):
            if lines[end].rstrip().endswith("])"):
                break
            end += 1
        if end >= len(lines) or not lines[end].rstrip().endswith("])"):
            raise ValueError("Unrecognized monetary-support menu row")
        index = end + 1
    return "".join(result)


def apply(project: Path):
    project = project.resolve(strict=True)
    if not project.is_relative_to(ROOT / "work"):
        raise ValueError("Expected a private prepared client under work/")
    path = project / "scripts/ui/menus.gd"
    source = path.read_text(encoding="utf-8")
    marker = "# SVV unified offline friends/menu"
    if marker not in source:
        match = re.search(r"(?m)^func show_town_menu\(.*?(?=^func |^static var )", source, re.S)
        if match is None:
            raise ValueError("Prontera menu contract changed")
        block = match.group()
        for title in ("Canales", "Reportar un problema"):
            pattern = r'\topts\.append\(\[[^\n]*tr\("' + re.escape(title) + r'"\)[^\n]*\n.*?\]\)\n'
            block, count = re.subn(pattern, "", block, count=1, flags=re.S)
            if count != 1:
                raise ValueError("Missing town menu option: " + title)
        # Keep the original Discord icon/row, with the owner's invite action.
        block, count = re.subn(
            r'(\topts\.append\(\[_discord_icon\(\), tr\("Discord"\), )[^\n]*\n.*?\]\)\n',
            r'\1"Cộng đồng Votri Valley: trò chuyện và góp ý", func():\n\t\tget_node("/root/SVVUIAccess").call("_open_discord")])\n',
            block, count=1, flags=re.S)
        if count != 1:
            raise ValueError("Missing native Discord row")
        block = block.replace('tr("Tu código, tus amigos y quién está conectado")', '"Đồng đội NPC, tình bạn và đội hình phiêu lưu"')
        source = source[:match.start()] + block + source[match.end():]
        # All native entries (rail, character window and town menu) converge.
        for name in ("open_friends", "show_friends"):
            # A function can be followed by a member variable, not only a func.
            pattern = r'(?m)^func ' + name + r'\([^\n]*\n(?:[ \t][^\n]*\n|\n|#[^\n]*\n)*'
            replacement = ('func ' + name + '(back: = Callable()) -> void :\n'
                           '\t' + marker + '\n'
                           '\tget_node("/root/SVVAssistant").call("_open")\n\n\n')
            source, count = re.subn(pattern, replacement, source, count=1, flags=re.S)
            if count != 1:
                raise ValueError("Missing native friends entry: " + name)
    source = remove_donation_rows(source)
    # W48: insert a free gift row beside the native Discord row. Use an
    # authored texture and the same native menu callback contract.
    gift_marker = '# SVV free giftcode'
    if gift_marker not in source:
        anchor = '\topts.append([_discord_icon(), tr("Discord"), '
        if source.count(anchor) != 1:
            raise ValueError("Native giftcode menu anchor changed")
        gift = ('\t' + gift_marker + '\n'
                '\topts.append([get_node("/root/SVVUIAccess").gift_icon(), "Giftcode", "Nhập mã quà tặng cộng đồng miễn phí", func():\n'
                '\t\tget_node("/root/SVVGiftcode").open_menu()])\n')
        source = source.replace(anchor, gift + anchor, 1)
    cloud_hook = '\tget_node("/root/SVVUIAccess").clean_cloud_options.call_deferred(page) # SVV offline cloud UI\n'
    if cloud_hook not in source:
        header = re.search(r'(?m)^func _options_game\(page: VBoxContainer\)[^\n]*\n', source)
        if header is None:
            raise ValueError("Native Options/Game cloud UI contract changed")
        source = source[:header.end()] + cloud_hook + source[header.end():]
    path.write_text(source, encoding="utf-8", newline="\n")
    town = project / "scripts/core/town.gd"
    source = town.read_text(encoding="utf-8")
    hook = '\t_hud.add_child(_hud_chan)\n'
    hidden = hook + '\t_hud_chan.hide() # SVV: no online channels in offline town\n'
    if hidden not in source:
        if source.count(hook) != 1:
            raise ValueError("Town channel HUD contract changed")
        source = source.replace(hook, hidden)
    shop_hook = '\tget_node("/root/SVVUIAccess").retire_town_shop.call_deferred(_hud) # SVV no publisher shop HUD\n'
    if shop_hook not in source:
        if source.count(hidden) != 1:
            raise ValueError("Town HUD shop retirement hook changed")
        source = source.replace(hidden, hidden + shop_hook, 1)
    # Exact owner-reported native tooltip/sign strings only.
    source = source.replace('Guía, personaje, canales, amigos, opciones y salir', 'Hướng dẫn, nhân vật, bạn bè, tùy chọn và thoát')
    source = source.replace('Guía, personaje, amigos, opciones y salir', 'Hướng dẫn, nhân vật, bạn bè, tùy chọn và thoát')
    source = source.replace('"Se busca"', '"Đang tuyển"')
    town.write_text(source, encoding="utf-8", newline="\n")

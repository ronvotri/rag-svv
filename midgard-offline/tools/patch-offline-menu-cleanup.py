"""Reproduce the owner's offline menu cleanup on the retained original client."""
from pathlib import Path
import re

ROOT = Path(__file__).resolve().parents[1]


# Insert immediately after the native Discord option, even on a previously
# prepared 243003 project. Match the authored callback, not publisher code.
DISCORD_ROW = ('\topts.append([_discord_icon(), tr("Discord"), '
               '"Cộng đồng Votri Valley: trò chuyện và góp ý", func():\n'
               '\t\tget_node("/root/SVVUIAccess").call("_open_discord")])\n')
SUPPORT_ROW = ('\topts.append([get_node("/root/SVVUIAccess").call("_support_icon"), '
               '"Ủng hộ", "Ủng hộ Votri Valley · hoàn toàn tự nguyện", func():\n'
               '\t\tget_node("/root/SVVUIAccess").call("_open_support")])\n')


def insert_support_row(source: str) -> str:
    if source.count(DISCORD_ROW) != 1:
        raise ValueError("Expected exactly one prepared Discord menu row")
    if SUPPORT_ROW in source:
        if source.count(SUPPORT_ROW) != 1 or DISCORD_ROW + SUPPORT_ROW not in source:
            raise ValueError("Support menu row duplicated or misplaced")
        return source
    return source.replace(DISCORD_ROW, DISCORD_ROW + SUPPORT_ROW, 1)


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
    source = insert_support_row(source)
    path.write_text(source, encoding="utf-8", newline="\n")
    town = project / "scripts/core/town.gd"
    source = town.read_text(encoding="utf-8")
    hook = '\t_hud.add_child(_hud_chan)\n'
    hidden = hook + '\t_hud_chan.hide() # SVV: no online channels in offline town\n'
    if hidden not in source:
        if source.count(hook) != 1:
            raise ValueError("Town channel HUD contract changed")
        source = source.replace(hook, hidden)
    source = source.replace('Guía, personaje, canales, amigos, opciones y salir', 'Guía, personaje, amigos, opciones y salir')
    town.write_text(source, encoding="utf-8", newline="\n")

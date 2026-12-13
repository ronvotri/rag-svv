"""Reserve native party slots for real peers, retaining the saved bot roster."""
from pathlib import Path


def transform(source: str) -> str:
    old = '\tfor c in coop_classes:\n\t\t_add_party_hero(c, spawn)'
    new = ('\t# SVV local co-op: humans reserve slots; never rewrite saved AI choices.\n'
           '\tvar svv_bot_slots: int = maxi(0, 3 - net.ready_peers().size()) if net.is_host() else 3\n'
           '\tfor c in coop_classes.slice(0, svv_bot_slots):\n'
           '\t\t_add_party_hero(c, spawn)\n'
           '\t\theroes.back().set_meta("svv_bot_class", c)')
    if new in source:
        return source
    if source.count(old) != 1:
        raise ValueError('Native party creation changed: refuse uncertain patch')
    return source.replace(old, new, 1)


def route_lydia(source: str) -> str:
    anchor = "func show_coop() -> void :"
    hook = anchor + '''
	var local := get_node_or_null("/root/SVVLocalCoop")
	if local != null and (world.net.mode == "" or local.active):
		if is_instance_valid(world.town):
			enter_town_mode()
		else:
			close()
		local.call_deferred("open_menu")
		return'''
    if hook in source:
        return source
    previous = hook.replace('if is_instance_valid(world.town):\n\t\t\tenter_town_mode()\n\t\telse:\n\t\t\tclose()', 'close()')
    if previous in source:
        return source.replace(previous, hook, 1)
    if source.count(anchor) != 1:
        raise ValueError("Lydia's party entry point changed")
    return source.replace(anchor, hook, 1)


def apply(project: Path) -> None:
    menus = project / 'scripts/ui/menus.gd'
    menus.write_text(route_lydia(menus.read_text(encoding='utf-8')), encoding='utf-8', newline='\n')
    path = project / 'scripts/core/main.gd'
    path.write_text(transform(path.read_text(encoding='utf-8')), encoding='utf-8', newline='\n')
    path = project / 'scripts/net/net_sync.gd'
    source = path.read_text(encoding='utf-8')
    old = '\tif is_client() and not _welcomed and multiplayer.multiplayer_peer != null:'
    new = old[:-1] + ' and (not multiplayer.multiplayer_peer is WebRTCMultiplayerPeer or _connected()):'
    if new not in source:
        if source.count(old) != 1:
            raise ValueError('Native welcome timeout changed')
        source = source.replace(old, new, 1)
        path.write_text(source, encoding='utf-8', newline='\n')

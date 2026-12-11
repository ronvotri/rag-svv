"""Reproduce path navigation; retain native callbacks, grace and rewards."""
from pathlib import Path
import re
import shutil
ROOT=Path(__file__).resolve().parents[1]
MARKER='# SVV corrupt chest input v3'
LEGACY_MARKER='# SVV corrupt chest input v1'

def transform_menus(source):
    if MARKER in source:
        return source
    if '# SVV corrupt chest input v2' in source:
        source = source.replace('# SVV corrupt chest input v2', MARKER, 1)
        match = re.search(r'(?ms)^func show_corrupt_chest\(.*?(?=^func )', source)
        if not match or match.group().count('\thead.custom_minimum_size.y = 104\n') != 1:
            raise ValueError('Previous chest layout contract changed')
        block = match.group().replace('\thead.custom_minimum_size.y = 104\n',
            '\thead.custom_minimum_size.y = 104\n\tif touch_ui():\n\t\thead.hide() # Give small screens room for descriptions and tap targets.\n', 1)
        return source[:match.start()] + block + source[match.end():]
    if LEGACY_MARKER in source:
        source=source.replace('\t'+LEGACY_MARKER+'\n\tpreload("res://addons/svv_offline/corrupt_chest_input.gd").configure(self, ob, vb)', '\tob.grab_focus.call_deferred()',1)
        source=source.replace('\tvar vb: = _karma_card(row, false,','\t_karma_card(row, false,',1)
        old='\tif event is InputEventKey and preload("res://addons/svv_offline/corrupt_chest_input.gd").handle(self, event):\n\t\tget_viewport().set_input_as_handled()\n\t\treturn\n'
        if source.count(old)!=1:
            raise ValueError('Incomplete legacy corrupt input hook')
        source=source.replace(old,'',1)
    match=re.search(r'(?ms)^func show_corrupt_chest\(.*?(?=^func )',source)
    if not match:
        raise ValueError('Corrupt chest contract changed')
    block=match.group()
    valhalla=re.search(r'(?m)^\t(?:var (\w+): = )?_karma_card\(row, false,',block)
    if not valhalla:
        raise ValueError('Valhalla callback changed')
    valhalla_name=valhalla.group(1) or 'vb'
    if valhalla.group(1) is None:
        block=block[:valhalla.start()]+'\tvar vb: = _karma_card(row, false,'+block[valhalla.end():]
    # The native card and its button share a callback. Closing the modal is
    # also the transaction latch; queued/repeated input must not pay twice.
    pick='\tvar pick: = func(cb: Callable, side: String):\n\t\tif _grace > 0.0:'
    if block.count(pick)!=1:
        raise ValueError('Corrupt native grace/reward contract changed')
    block=block.replace(pick,pick.replace('if _grace', 'if _mode != "corrupt" or _grace'),1)
    anchor='\tob.grab_focus.call_deferred()'
    if block.count(anchor)!=1:
        raise ValueError('Corrupt focus changed')
    block=block.replace(anchor,'\t'+MARKER+'\n\tpreload("res://addons/svv_offline/corrupt_chest_input.gd").configure(self, ob, '+valhalla_name+')')
    compact = '\thead.custom_minimum_size.y = 104\n'
    if compact not in block:
        compact = "\tbody.add_child(head)\n"
    if block.count(compact) != 1:
        raise ValueError("Native chest art size contract changed")
    block = block.replace(compact, compact + (
        '\tif touch_ui():\n'
        '\t\thead.hide() # Give small screens room for descriptions and tap targets.\n'
    ), 1)
    source=source[:match.start()]+block+source[match.end():]
    header=re.search(r'(?m)^func _input\(event: InputEvent\) -> void\s*:\n',source)
    if not header:
        raise ValueError('Menu input changed')
    code='\tif event is InputEventKey and preload("res://addons/svv_offline/corrupt_chest_input.gd").handle(self, event):\n\t\tget_viewport().set_input_as_handled()\n\t\treturn\n'
    return source[:header.end()]+code+source[header.end():]

def transform_pad(source):
    if MARKER in source:
        return source
    if "# SVV corrupt chest input v2" in source:
        return source.replace("# SVV corrupt chest input v2", MARKER, 1)
    if LEGACY_MARKER in source:
        old='\t'+LEGACY_MARKER+'\n\tif world != null and world.menus != null and (event is InputEventJoypadButton or event is InputEventJoypadMotion) and preload("res://addons/svv_offline/corrupt_chest_input.gd").handle(world.menus, event):\n\t\tget_viewport().set_input_as_handled()\n\t\treturn\n'
        if source.count(old)!=1:
            raise ValueError('Incomplete legacy corrupt pad hook')
        source=source.replace(old,'',1)
        source=source.replace('\tif world != null and world.menus != null and str(world.menus.mode()) == "corrupt":\n\t\treturn # stick events own this modal; avoid duplicate mouse navigation\n','',1)
    header=re.search(r'(?m)^func _input\(event: InputEvent\) -> void\s*:\n',source)
    if not header:
        raise ValueError('Pad input changed')
    code='\t'+MARKER+'\n\tif world != null and world.menus != null and (event is InputEventJoypadButton or event is InputEventJoypadMotion) and preload("res://addons/svv_offline/corrupt_chest_input.gd").handle(world.menus, event):\n\t\tget_viewport().set_input_as_handled()\n\t\treturn\n'
    source=source[:header.end()]+code+source[header.end():]
    anchor='\tif _menu_open():\n\t\tvar v: = left'
    if source.count(anchor)!=1:
        raise ValueError('Analog navigation changed')
    return source.replace(anchor,'\tif world != null and world.menus != null and str(world.menus.mode()) == "corrupt":\n\t\treturn # stick events own this modal; avoid duplicate mouse navigation\n'+anchor,1)

def apply(project):
    project=Path(project).resolve(strict=True)
    if not project.is_relative_to(ROOT/'work'):
        raise ValueError('Expected private work project')
    paths=[project/'scripts/ui/menus.gd',project/'scripts/core/gamepad.gd']
    outputs=[transform_menus(paths[0].read_text(encoding='utf-8')),transform_pad(paths[1].read_text(encoding='utf-8'))]
    for path,data in zip(paths,outputs):path.write_text(data,encoding='utf-8',newline='\n')
    dest=project/'addons/svv_offline/corrupt_chest_input.gd';dest.parent.mkdir(parents=True,exist_ok=True)
    shutil.copyfile(ROOT/'original-addons/corrupt_chest_input.gd',dest)

if __name__=='__main__':
    import sys
    apply(Path(sys.argv[1]))

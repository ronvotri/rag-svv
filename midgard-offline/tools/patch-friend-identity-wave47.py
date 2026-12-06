"""Apply canonical friend identity before the genuine Player.setup.

Only the W46 export installer calls this. Use the same verified appearance
resolver as the encounter adapters. Never rename a human, a generic bot,
the shared class definition, or the user's saved character appearance.
"""
from pathlib import Path
import re

MARK = "svv_w47_friend_job"


def once(source, old, new):
    if source.count(old) != 1:
        raise ValueError("Friend identity anchor drift: " + old[:100])
    return source.replace(old, new, 1)


def patch_main(source):
    if MARK in source:
        raise ValueError("Friend identity already installed")
    header = re.search(r"(?m)^func _add_party_hero\(class_id: String, at: Vector3, profile: = \{\}\) -> void\s*:\s*\n", source)
    if not header:
        raise ValueError("Native party setup header changed")
    end = re.search(r"(?m)^(?:static )?func ", source[header.end():])
    stop = header.end() + end.start() if end else len(source)
    body = source[header.end():stop]
    anchor = '\th.setup(class_id, profile)\n'
    addition = '''	# The temporary encounter marker and persistent friend identity are
	# different. Only the first is allowed to affect quest/roster logic.
	var svv_identity: String = str(h.get_meta("svv_w45_guest_job", ""))
	if svv_identity.is_empty() and profile.is_empty() and _svv_w45_runtime_enabled() and net.mode == "" and net.eos() == null and not cloud._enabled():
		for svv_job in SVVAssistant._party_members():
			if preload("res://addons/svv_offline/friend_encounter_catalog.gd").native_job(svv_job) == class_id and SVVAssistant.FRIEND_PROFILES.has(svv_job):
				svv_identity = svv_job
				break
	if not svv_identity.is_empty() and SVVAssistant.FRIEND_PROFILES.has(svv_identity):
		h.set_meta("svv_w47_friend_job", svv_identity)
'''
    return source[:header.end()] + once(body, anchor, addition + anchor) + source[stop:]


def patch_player(source):
    if MARK in source:
        raise ValueError("Player friend identity already installed")
    # The existing native profile_of establishes the name key. Do not guess
    # whether this upstream version calls it name, nick, or char_name.
    keys = re.findall(r'(?m)^\s*look\["([A-Za-z_]\w*)"\]\s*=\s*Save\.char_name\(class_id\)\s*$', source)
    if len(keys) != 1:
        raise ValueError("Native saved character name field unresolved")
    name_key = keys[0]
    if source.count("def = GameData.CLASSES[class_id]") != 1:
        raise ValueError("Native class definition assignment changed")
    anchor = '\tappearance = profile.look\n'
    addition = '''	var svv_w47_job: String = str(get_meta("svv_w47_friend_job", ""))
	if not svv_w47_job.is_empty():
		var svv_look: Dictionary = SVVCompanionTown._resolved_look(svv_w47_job) if svv_w47_job != "doram" else preload("res://addons/svv_offline/friend_lumi_pet_native.gd").look()
		var svv_display: String = str(SVVAssistant._friend_profile(svv_w47_job).get("name", ""))
		if not svv_look.is_empty() and not svv_display.is_empty():
			appearance = appearance.duplicate(true)
			for svv_key in ["gender", "hair", "hair_color", "cloth"]:
				appearance[svv_key] = svv_look[svv_key]
			appearance["__NAME_KEY__"] = svv_display
			# Native class-label fallbacks should use this particular bot's
			# name, never mutate the shared GameData class dictionary.
			def = def.duplicate(true)
			def["name"] = svv_display
			set_meta("svv_w47_display_name", svv_display)
			set_meta("svv_w47_name_key", "__NAME_KEY__")
'''
    return once(source, anchor, anchor + addition.replace("__NAME_KEY__", name_key))


def install(project):
    project = Path(project).resolve()
    if "work" not in project.parts:
        raise ValueError("Identity patch only prepares disposable project")
    main = project / "scripts/core/main.gd"
    player = project / "scripts/core/player.gd"
    staged = [(main, patch_main(main.read_text(encoding="utf-8"))),
              (player, patch_player(player.read_text(encoding="utf-8")))]
    for path, text in staged:
        path.write_text(text,encoding="utf-8",newline="\n")
    print("W47_FRIEND_IDENTITY_INSTALLED canonical_look=true local_friend_only=true",flush=True)

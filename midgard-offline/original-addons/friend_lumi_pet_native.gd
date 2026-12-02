extends RefCounted
## Native pet gate and Doram visual contract. Not installed or scheduled yet.
## A native pet is a RoVisual follower, not a combatant with documented HP.
## W45-17: journal 171/171; pinned pet audit 46838833550 PASS.
const Rescue = preload("friend_lumi_quest.gd")

static func evidence(w: World, serial: int) -> Dictionary:
	if serial <= 0 or not is_instance_valid(w) or not w.running or w.training or w.festival_mode or w.showcase or w.tower_start != 0 or w.raid.active() or w.morroc.active() or w.net.mode != "" or w.net.eos() != null or w.cloud._enabled() or str(w.stage_id) != "payon" or not is_instance_valid(w.player) or w.player.downed:
		return {}
	var id: String = Save.active_pet()
	if id.is_empty() or not GameData.PETS.has(id) or not Save.has_pet(id) or w.player.pet_id != id or w.pet_id != id:
		return {}
	var skin: String = str(w.player.pet_skin)
	if skin.is_empty() or not GameData.PETS.has(skin) or not Save.has_pet(skin):
		return {}
	var follower: RoVisual = w.pet
	if not is_instance_valid(follower) or follower.is_queued_for_deletion() or not follower.is_inside_tree() or not follower.is_visible_in_tree() or not follower.sprite is Sprite3D or follower.sprite.texture == null:
		return {}
	return {"verified_native":true,"pet_id":id,"owned":true,"active":true,"alive":true,"serial":serial,"stage":"payon"}

static func look() -> Dictionary:
	# Candidate from the pinned PCK audit. Never use a human head.
	if not GameData.CLASSES.has("doram") or not RoAssets.has_sprite("head_doram_f_1"):
		return {}
	return {"gender":"f","hair":1,"hair_color":0,"cloth":0,"headgear":"","head_key":"head_doram_f_1"}

static func body_key() -> String:
	# The class ID is doram, while previous native resource audits found
	# summoner_f. Require the original Doram body predicate and actual
	# female source sprite; never fall back to an unrelated human body.
	for candidate in ["summoner", "doram"]:
		if GameData.is_doram_body(candidate) and RoAssets.has_sprite(candidate + "_f"):
			return candidate
	return ""

static func art() -> RoSprite:
	var appearance := look()
	if appearance.is_empty():
		return null
	var weapon: String = str(GameData.CLASSES["doram"].get("weapon", ""))
	if not weapon.is_empty() and not RoAssets.has_sprite(weapon) and not RoAssets.has_sprite(weapon + "_f"):
		weapon = ""
	var body := body_key()
	if body.is_empty():
		return null
	return RoAssets.styled_character(body, weapon, "", [RoVisual.PC_ATTACK], "", appearance, "", [])

static func eligible(w: World, serial: int) -> bool:
	return Rescue.pet_ready(evidence(w, serial), serial, "payon") and Rescue.native_map_contract(GameData.STAGES, GameData.MONSTERS) and not look().is_empty()

extends RefCounted
## Native Emperium damage race: readable goals and successive walkable targets.
## No fabricated score, damage, loot or alternate mini-game.

static func position_target(fest: Node) -> void:
	var w: World = fest.world
	if not is_instance_valid(w) or w.map == null:
		return
	if not fest.has_meta("svv_emp_center"):
		fest.set_meta("svv_emp_center", fest._spot)
	var center: Vector3 = fest.get_meta("svv_emp_center")
	if int(fest.checks) == 0:
		return
	# Three flanks around the original objective. Keep every target on the
	# native map's walkable cells and terrain height; never teleport heroes.
	var angle: float = TAU * float((int(fest.checks) - 1) % 3) / 3.0
	var desired := center + Vector3(cos(angle), 0.0, sin(angle)) * 4.5
	var point: Vector3 = w.map.find_point_around(desired, 0.0, 1.5)
	if point == Vector3.INF or not point.is_finite() or not w.map.is_walkable(point):
		return
	point.y = w.map.height_at(point)
	fest._spot = point

static func telegraph(fest: Node) -> void:
	position_target(fest)
	mark_current(fest)

static func mark_current(fest: Node) -> void:
	var w: World = fest.world
	Vfx.magic_circle(w.fx_root, fest._spot, 1.8, Color(1.0, 0.85, 0.3, 0.9), 1.3, "mvp_rune", 1.2, -1, true)
	w.number(fest._spot + Vector3(0.0, 1.6, 0.0), "Emperium tiếp theo", Color(1.0, 0.9, 0.4), true)

static func steer(w: World, hero: Player) -> Vector2:
	if not is_instance_valid(w.festival) or not is_instance_valid(hero):
		return Vector2.ZERO
	var point: Vector3 = w.festival._spot
	var offset: Vector3 = (point - hero.position) * Vector3(1.0, 0.0, 1.0)
	var ranged: bool = hero.def.basic.get("ranged", false) or hero.def.has("cast")
	if offset.length() <= (4.0 if ranged else 1.2):
		return Vector2.ZERO
	return Bot.steer(w, point, hero)

static func hud(fest: Node, balance: Dictionary) -> void:
	if not is_instance_valid(fest._timer):
		return
	fest._title.text = "Emp · Phá Emperium"
	match str(fest.state):
		"prep":
			fest._timer.text = "Sẵn sàng?"
			fest._score.text = "60 giây · 10 điểm/mục tiêu"
			fest._sub.text = "Gặp nearQ để bắt đầu · Còn %d/3 lượt" % int(balance.emp)
			fest._bar.visible = false
		"count":
			fest._timer.text = "Bắt đầu: %d" % maxi(1, ceili(float(fest.left)))
			fest._score.text = "Đến vòng sáng Emperium"
			fest._sub.text = "Phá mục tiêu, di chuyển tới mục tiêu tiếp theo"
		"fight", "done":
			fest._timer.text = "Còn %.1f giây" % maxf(0.0, float(fest.left)) if fest.state == "fight" else "Hết giờ!"
			fest._score.text = "%d mục tiêu · %d/100 điểm" % [int(fest.checks), mini(100, int(fest.checks) * 10)]
			fest._sub.text = "Sát thương: %s · Còn %d/3 lượt" % [fest.thousands(fest.score()), int(balance.emp)]
			fest._bar.visible = fest.state == "fight"
			fest._bar.value = fest._hp_frac

extends CanvasLayer

const FOUNTAIN := preload("res://scripts/world_events/loot_fountain.gd")
const MOTION := preload("res://scripts/run/loot_motion.gd")
const MATERIALS := preload("res://data/materials/material_data.gd")
const DURATION := 4.18
const BURSTS := [0.06, 0.48, 0.92, 1.38, 1.86]
const GOLD := Color("#ffcf77")
const IVORY := Color("#fff1cc")
var field: Node2D
var origin: Vector2
var age := 0.0
var payout: Dictionary
var fountain: FOUNTAIN
var screen := Node2D.new()
var drops: Array[Dictionary] = []

# Each shuffled round gives one of each so that no pair is starved.
# Re-entering the same run never rerolls the harvest, nor affects combat RNG.
static func manor_harvest(run_seed: int) -> Dictionary:
	var draw := RandomNumberGenerator.new()
	draw.seed = hash(["manor_harvest",run_seed])
	var ids := MATERIALS.MANOR.keys()
	var total := draw.randi_range(5,12)
	var harvest := {}
	@warning_ignore("integer_division")
	var per_kind := total / ids.size()
	for id: String in ids:
		harvest[id] = per_kind
	for extra in total % ids.size():
		var index := draw.randi_range(0,ids.size()-1)
		var id: String = ids.pop_at(index)
		harvest[id] += 1
	return harvest

func setup(owner_field: Node2D, at: Vector2, rewards: Dictionary, seed: int) -> void:
	name = "BossVictoryCeremony"
	layer = 50
	field = owner_field
	origin = at
	payout = rewards.duplicate()
	if is_instance_valid(field.boss) and field.boss.manor != null:
		payout.merge(manor_harvest(seed))
		field.run_manager.ledger.manor_formulas = not field.save.get_value("quality_skills","manor_formulas",false)
	add_child(screen)
	screen.draw.connect(_draw_screen)
	fountain = FOUNTAIN.new()
	fountain.field = field
	add_child(fountain)
	var ids: Array[String] = []
	for id: String in payout:
		if id != "ember_core":
			for _piece in int(payout[id]):
				ids.append(id)
	for _piece in int(payout.get("ember_core", 0)):
		ids.append("ember_core")
	var rng := RandomNumberGenerator.new()
	rng.seed = seed
	var axis := rng.randf_range(0.0, TAU)
	var layout: Array[Dictionary] = []
	var bounds: Rect2 = field.player.movement_bounds.grow(-12.0)
	for i in ids.size():
		var wave := mini(4, floori(float(i * 5) / ids.size()))
		var id: String = ids[i]
		var angle := axis + float(i) * 2.399963 + rng.randf_range(-0.12, 0.12)
		var landing := origin + Vector2.from_angle(angle) * rng.randf_range(112.0, 199.0)
		if bounds.has_area():
			landing = landing.clamp(bounds.position, bounds.end)
		var delay: float = BURSTS[wave] + (i % 3) * 0.085
		var flight := 0.78 + float(wave) * 0.055
		var height := rng.randf_range(158.0, 236.0) + float(wave) * 10.0
		var drop: Dictionary = field.spawn_material_drop(landing, id, 1, false)
		drop.sprite.scale *= 1.46 if id != "ember_core" else 1.80
		MOTION.launch(drop, origin, landing, delay, flight, height)
		drop.gather_after = delay + flight + 0.36
		drops.append(drop)
		layout.append({"material_id":id, "landing":landing, "bearing":angle, "delay":delay,
			"airtime":flight, "peak_height":height, "tier":drop.tier, "wave":wave})
	fountain.play(origin, layout, seed, true)

func advance(delta: float) -> bool:
	age = minf(DURATION, age + maxf(0.0, delta))
	fountain.advance(delta)
	var hero: Vector2 = field.player.position
	for drop in drops:
		if drop.get("gathered", false) or not is_instance_valid(drop.sprite):
			continue
		var airborne := MOTION.advance_flight(drop, delta)
		if not airborne and age >= float(drop.gather_after):
			drop.sprite.position = drop.sprite.position.move_toward(hero, 760.0 * delta)
			drop.height = move_toward(float(drop.height), 21.0, 110.0 * delta)
			if drop.sprite.position.distance_squared_to(hero) <= 9.0 * 9.0:
				drop.sprite.hide()
				drop.gathered = true
		var sprite: Sprite2D = drop.sprite
		sprite.offset.y = -float(drop.height) / maxf(sprite.scale.y, 0.01)
	screen.queue_redraw()
	return age >= DURATION

func shake_offset() -> Vector2:
	var power := 30.0 * pow(1.0 - clampf(age / 0.82, 0.0, 1.0), 2.1)
	return Vector2(cos(age * 42.0) * 0.68, cos(age * 28.0)) * power

func _draw_screen() -> void:
	var viewport := get_viewport().get_visible_rect()
	var size := viewport.size
	var center: Vector2 = field.hd_view.screen_at(origin) if is_instance_valid(field.hd_view) else field.get_global_transform_with_canvas() * origin
	if not center.is_finite():
		center = size * 0.5
	center = center.clamp(size * 0.12, size * 0.88)
	var diagonal := size.length()
	var dim := 0.45 * smoothstep(0.0, 0.16, age) * (1.0 - smoothstep(1.98, 3.65, age))
	screen.draw_rect(viewport, Color(Color("#241826"), dim))
	var flash := 0.50 * pow(1.0 - clampf(age / 0.37, 0.0, 1.0), 1.7)
	screen.draw_rect(viewport, Color(IVORY, flash))
	if field.run_manager.ledger.manor_formulas:
		var opacity := smoothstep(0.65,1.05,age) * (1.0 - smoothstep(3.55,DURATION,age))
		var caption := "获得变剂配方　·　形体　机制　触发"
		var font := preload("res://scripts/hd2d/folio.gd").display_font()
		var font_size := clampi(roundi(size.x/48.0),16,32)
		var at := Vector2(0,roundf(size.y * 0.23))
		screen.draw_string_outline(font,at,caption,HORIZONTAL_ALIGNMENT_CENTER,size.x,font_size,6,Color(Color("#291625"),opacity))
		screen.draw_string(font,at,caption,HORIZONTAL_ALIGNMENT_CENTER,size.x,font_size,Color(GOLD,opacity))
	for i in 3:
		var progress := (age - float(i) * 0.10) / 0.99
		if progress < 0.0 or progress >= 1.0:
			continue
		var radius := diagonal * 0.69 * ease(progress, 0.48) + 24.0
		var alpha := pow(1.0 - progress, 0.58) * (0.94 if i == 0 else 0.44)
		screen.draw_arc(center, radius, 0.0, TAU, 100, Color(GOLD, alpha * 0.24), 28.0, true)
		screen.draw_arc(center, radius, 0.0, TAU, 100, Color(IVORY, alpha), 3.5 if i == 0 else 1.7, true)
	for i in 12:
		var theta := -PI * 0.5 + float(i - 5) * 0.235 + age * 0.08 * (1 if i % 2 == 0 else -1)
		var direction := Vector2.from_angle(theta)
		var strength := pow(1.0 - clampf(age / 1.64, 0.0, 1.0), 1.25)
		var length := diagonal * (0.28 + float(i % 4) * 0.083)
		var far := center + direction * length
		var side := direction.orthogonal() * length * (0.045 + float(i % 3) * 0.017)
		screen.draw_polygon(PackedVector2Array([center + direction * 9.0, far - side, far + side]),
			PackedColorArray([Color(GOLD, strength * 0.48), Color(GOLD, 0.0), Color(GOLD, 0.0)]))

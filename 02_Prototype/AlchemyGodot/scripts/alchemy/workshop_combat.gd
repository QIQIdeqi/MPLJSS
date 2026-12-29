extends RefCounted

const CATALOG := preload("res://scripts/alchemy/workshop_catalog.gd")
const ABILITIES := preload("res://data/alchemy_abilities/alchemy_ability_data.gd")
const MATERIALS := preload("res://data/materials/material_data.gd")

var item_key := "initial"
var item: Dictionary = {}
var elapsed := 0.0
var flawed_started_at := -1.0
var spent := false
var aftershock_used := false
var next_pulse := 0.0
var poison_target: Dictionary = {}
var poison_ticks := 0
var next_poison_tick := 0.0
var tracked_need: Dictionary = {}
var tracking_text := ""

func equip(key: String) -> void:
	item_key = key
	item = CATALOG.item(key) if key != "initial" else {}
	if item.get("quality") != "flawed":
		match String(item.get("base", "")):
			"fire_ring": next_pulse = 8.0
			"venom_wind": next_pulse = 10.0

func active_ability() -> String:
	var base := String(item.get("base", "initial"))
	if ABILITIES.by_id(base).is_empty() or spent:
		return "initial"
	return base

func on_basic_cast() -> void:
	if item.get("quality") == "flawed" and flawed_started_at < 0.0 and active_ability() != "initial":
		flawed_started_at = elapsed

func expire_rune() -> void:
	if flawed_started_at >= 0.0 and elapsed - flawed_started_at >= 6.0:
		spent = true

func update_modifiers(skills: SkillManager) -> void:
	expire_rune()
	skills.ability_id = StringName(active_ability())
	skills.rune_effects = item.get("effects", {})
	skills.active_runes.clear()
	skills.cooldown_scale = cooldown_multiplier()
	skills.damage_scale = damage_multiplier()

func cooldown_multiplier() -> float:
	if elapsed < 16.0 and item.get("stamp") == "tempo":
		return 0.80 if elapsed < 8.0 else 4.0 / 3.0
	if elapsed < 30.0:
		match int(item.get("quench", 0)):
			1: return 0.95
			2: return 0.90
	return 1.0

func damage_multiplier() -> float:
	if elapsed < 16.0 and item.get("stamp") == "rush":
		return 1.15 if elapsed < 8.0 else 0.85
	return 1.0

func on_basic_hit(entry: Dictionary, at: Vector2, field) -> void:
	if aftershock_used or not item.get("aftershock", false):
		return
	aftershock_used = true
	_impact(field, at, 22.0, Color("#9ce9cd"))
	field.strike_enemy(entry, 10.0)

func advance(delta: float, field, skills: SkillManager, apply_modifiers := true) -> void:
	elapsed += delta
	if apply_modifiers:
		update_modifiers(skills)
	else:
		expire_rune()
	if spent:
		return
	var base := String(item.get("base", ""))
	var flawed: bool = item.get("quality", "") == "flawed"
	if base == "venom_wind" and poison_ticks > 0:
		while poison_ticks > 0 and elapsed >= next_poison_tick:
			if not _living(poison_target) or not field.enemies.has(poison_target):
				poison_ticks = 0
				break
			poison_ticks -= 1
			next_poison_tick += 1.0
			_impact(field, poison_target.body.position, 18.0, Color("#83d47d"))
			field.strike_enemy(poison_target, 8.0)
			if field.ended or field.boss_death:
				return
		if poison_ticks == 0:
			poison_target = {}
	if elapsed < next_pulse or field.ended or field.boss_death:
		return
	var origin: Vector2 = field.player.position
	match base:
		"fire_ring":
			var targets: Array = field.enemies.filter(func(e: Dictionary) -> bool:
				return _living(e) and origin.distance_squared_to(e.body.position) <= 96.0 * 96.0)
			if flawed and targets.is_empty():
				return
			spent = flawed
			next_pulse = elapsed + 8.0
			_impact(field, origin, 96.0, Color("#ffad4e"))
			for target in targets:
				field.strike_enemy(target, 24.0 if flawed else 18.0)
				if field.ended or field.boss_death:
					return
		"spark", "venom_wind":
			var target := skills.nearest_enemy(origin, 80.0 if base == "spark" else 160.0, field.enemies)
			if target.is_empty():
				return
			if base == "spark" or flawed:
				spent = true
				_impact(field, target.body.position, 21.0, Color("#f5cc85") if base == "spark" else Color("#83d47d"))
				field.strike_enemy(target, 12.0 if base == "spark" else 16.0)
			else:
				poison_target = target
				poison_ticks = 3
				next_poison_tick = elapsed + 1.0
				next_pulse = elapsed + 10.0
				_impact(field, target.body.position, 24.0, Color("#83d47d"))

func _impact(field, at: Vector2, radius: float, color: Color) -> void:
	field.play_skill_fx({"skill_id":"workshop_impact", "event":"distill_hit", "state":{"pos":at, "form":"impact","number":1 if color.r>color.g else 51,"radius":radius},
		"from":at, "target":at, "radius":radius, "color":color})

func _living(entry: Dictionary) -> bool:
	return float(entry.get("hp", 0.0)) > 0.0 and is_instance_valid(entry.get("body")) and not entry.body.is_queued_for_deletion()

func begin_tracking(profile) -> void:
	tracked_need.clear()
	var recipe := CATALOG.recipe(String(profile.workshop.get("tracked", "")))
	for tag in recipe.get("tags", []):
		tracked_need[tag] = int(tracked_need.get(tag, 0)) + 1
	for id in profile.material_inventory:
		var tag := String(MATERIALS.by_id(id).get("tag", ""))
		if tracked_need.has(tag):
			tracked_need[tag] = maxi(0, int(tracked_need[tag]) - profile.material_count(id))

func refresh_tracking(profile, ledger) -> void:
	var got := {}
	for id in ledger.materials:
		var tag := String(MATERIALS.by_id(id).get("tag", ""))
		got[tag] = int(got.get(tag, 0)) + ledger.count(id)
	var lines := PackedStringArray()
	if not tracked_need.is_empty():
		var missing := PackedStringArray()
		for tag in tracked_need:
			var need := maxi(0, int(tracked_need[tag]) - int(got.get(tag, 0)))
			if need > 0:
				missing.append("%s×%d" % [MATERIALS.tag_name(tag), need])
		lines.append("寻材盘 · " + ("已备齐" if missing.is_empty() else "还缺 " + "、".join(missing)))
	var residue: Dictionary = profile.workshop.get("residue", {})
	if residue.get("state") == "bound" and residue.get("run_id") == ledger.run_id:
		var tag := String(residue.tag)
		lines.append("%s锅气 · 本局带回 %d/1" % [MATERIALS.tag_name(tag), mini(1, int(got.get(tag, 0)))])
	tracking_text = "\n".join(lines)

func snapshot() -> Dictionary:
	return {"elapsed": elapsed, "flawed_started_at": flawed_started_at, "spent": spent,
		"aftershock_used": aftershock_used, "next_pulse": next_pulse, "tracked_need": tracked_need.duplicate()}

func restore(state: Dictionary) -> void:
	elapsed = float(state.get("elapsed", 0.0))
	flawed_started_at = float(state.get("flawed_started_at", -1.0))
	spent = bool(state.get("spent", false))
	aftershock_used = bool(state.get("aftershock_used", false))
	next_pulse = float(state.get("next_pulse", next_pulse))
	tracked_need = state.get("tracked_need", {}).duplicate()

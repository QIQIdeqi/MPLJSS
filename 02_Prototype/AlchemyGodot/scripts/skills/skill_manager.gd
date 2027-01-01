class_name SkillManager
extends RefCounted

signal quality_skill_started(id: String)
signal mist_contact(enemy: Dictionary)
signal basic_crystal_cast
signal basic_skill_cast
signal basic_skill_hit(entry: Dictionary, at: Vector2)

const SKILLS := preload("res://data/skills/skill_data.gd")
const ABILITIES := preload("res://data/alchemy_abilities/alchemy_ability_data.gd")
const COMBO_RULES := preload("res://scripts/skills/skill_combo_rules.gd")
const QUALITY_CATALOG := preload("res://scripts/skills/quality_skill_catalog.gd")
const RECIPE := preload("res://scripts/skills/ability_recipe.gd")
const QUALITY_CASTS := preload("res://scripts/skills/distillery_casts.gd")
const RUNE_CATALOG := preload("res://scripts/skills/quality_rune_catalog.gd")
var quality_mode := false
var quality_state: RefCounted
var quality_runes: Variant
var critical_factor: Callable
var resonance: Variant
var quality_sequence := 0
var _repeat_cast := false
var _repeat_chase := false
var _repeat_branch := 0

var _kill_repeats: Array[Dictionary] = []
var quality_origin := Vector2.ZERO
var quality_context := {}
var quality_enemies: Array = []
var field
var ability_id: StringName = ABILITIES.ABILITY_INITIAL
var rune_effects: Dictionary = {}
var active_runes: Dictionary = {}
var runtimes: Array[SkillRuntime] = []
var max_skill_slots := 6
var active: Array[Dictionary] = []
const PROJECTILE_POOL := preload("res://scripts/run/combat_object_pool.gd")
var projectile_pool: PROJECTILE_POOL
var motions := QUALITY_CASTS.new()

var _path_check := Callable()
var _bounds := Rect2()
var combat_clock := 0.0

var _family_cast: Dictionary = {}
var _battle_generation := 0
var cooldown_scale := 1.0
var damage_scale := 1.0
var combo_rules := COMBO_RULES.new()

var walk_bonus := 0.0
var injury_count := 0
var bolt_count := 0
var _reactive_fields := 0
var last_bolt := Vector2.ZERO

func notify_injury() -> void:
	injury_count += 1

func notify_bolt(enemy: Dictionary, contact := Vector2.INF) -> void:
	if contact.is_finite() or is_instance_valid(enemy.get("body")):
		last_bolt = contact if contact.is_finite() else enemy.body.position
		_notify_attack(last_bolt,0,enemy)
	bolt_count += 1

# Record the actual point of contact, even if the enemy dies before the
# next motion tick. Damage over time and HP edits are not fresh attacks.
func _notify_attack(point: Vector2, source_number: int, victim: Dictionary) -> void:
	if _reactive_fields == 0: return
	for state in active:
		if state.get("finished",false): continue
		if state.get("form") == "fuse_ring" and not state.get("lit",false):
			if point.distance_squared_to(state.pos) <= state.radius*state.radius and QUALITY_CASTS._ground_allowed(quality_context,state.pos,point):
				state.lit = true
		elif state.get("number")==80 and source_number!=80 and state.get("landed",false):
			if is_same(state.target,victim) and not state.has("pop_at"):
				state.pop_at = point
		elif source_number != 90 and state.get("number")==90 and state.get("landed",false):
			try_acid_splash(state,point)

# The first exit or outside attack spends the same splash. Retain the
# impact point even if the enemy dies or its pooled body is recycled.
func try_acid_splash(state: Dictionary, point: Vector2) -> void:
	if state.has("splash_at") or point.distance_squared_to(state.pos)>state.extent*state.extent: return
	if not QUALITY_CASTS._ground_allowed(quality_context,state.pos,point): return
	state.erase("acid_inside")
	state.splash_at = point
	state.splash_age = 0.0
	state.splash_radius = state.extent*1.42
	state.left = maxf(state.left,.60)

func mica_layers() -> int:
	var count := 0
	for s in active:
		if not s.get("finished", false) and s.get("form") == "guard" and s.reform <= s.age:
			count += int(s.get("layers",1))
	return count

func absorb_mica(amount: float, at: Vector2, toward := Vector2.ZERO) -> float:
	var remaining := amount
	for s in active.duplicate():
		if remaining <= 0.0:
			break
		if not s.get("finished",false) and s.get("form") == "guard":
			remaining -= QUALITY_CASTS.absorb(self,s,remaining,at,toward)
	return amount - remaining

func quality_vulnerable_damage(entry: Dictionary, damage: float) -> float:
	# Fracture removes 30% of mitigation. Unarmoured early enemies use a small
	# baseline for the bonus only so their unbroken damage stays unchanged.
	if float(entry.get("fracture_left", 0.0)) <= 0.0:
		return damage
	return damage * (1.0 + float(entry.get("fracture",0.3)) * clampf(float(entry.get("defense_fraction",0.25)),0.0,1.0))

func enable_quality_build() -> void:
	if not quality_mode:
		clear()
		quality_mode = true
	max_skill_slots = 5

func set_quality_run_state(state: RefCounted) -> void:
	quality_state = state
	quality_runes = state.get("runes") if state != null else null
	resonance = state.get("effects") if state != null else null

func get_quality_run_state() -> RefCounted:
	return quality_state

func _can_equip(id: String) -> bool:
	if not id.begins_with("pr1_"):
		return QUALITY_CATALOG.SKILLS.has(id)
	if not is_instance_valid(field):
		return false
	var arena = field.field if "field" in field and not "profile_store" in field else field
	return QUALITY_CATALOG.available_at(id,arena)

func set_quality_skills(ordered_ids: Array) -> void:
	enable_quality_build()
	var wanted: Array[StringName] = []
	for id in ordered_ids:
		if _can_equip(String(id)) and not QUALITY_CATALOG.in_roster(wanted,String(id)) and wanted.size() < 5:
			wanted.append(StringName(id))
	var fifth_progress := -1.0
	if runtimes.size() == 5 and wanted.size() == 5 and runtimes[4].skill_id != wanted[4]:
		var outgoing := runtimes[4]
		if not wanted.has(outgoing.skill_id):
			fifth_progress = clampf(outgoing.cooldown_left / maxf(0.001, outgoing.cooldown_total), 0.0, 1.0)
	for runtime in runtimes.duplicate():
		if not wanted.has(runtime.skill_id):
			runtime.prepared_for = 0.0
			runtimes.erase(runtime)
	for id in wanted:
		if not has_skill(id):
			add_skill(id)
	runtimes.sort_custom(func(a: SkillRuntime, b: SkillRuntime): return wanted.find(a.skill_id) < wanted.find(b.skill_id))
	if fifth_progress >= 0.0 and runtimes.size() == 5:
		var incoming := runtimes[4]
		incoming.cooldown_total = quality_runes.natural_cooldown(incoming.skill_id,incoming.cooldown()) if quality_runes!=null else incoming.cooldown()
		incoming.cooldown_left = incoming.cooldown_total * fifth_progress

func rune_rank(id: StringName, rune: String, serial := 0) -> int:
	return int(quality_runes.rank(String(id), rune, serial)) if quality_runes != null else 0

func stat_factor(runtime: SkillRuntime, rune: String, cast := {}) -> float:
	return (1.0 + RUNE_CATALOG.stat_bonus(rune, rune_rank(runtime.skill_id, rune, int(cast.get("serial", 0))))) * resonance_factor(runtime, rune, cast)

func resonance_factor(runtime: SkillRuntime, key: String, cast := {}) -> float:
	return float(resonance.factor(String(runtime.skill_id), key, cast)) if resonance != null else 1.0

func resonance_event(runtime: SkillRuntime, cast: Dictionary, kind: String, amount: float, enemy := {}) -> void:
	if resonance != null and amount > 0.0:
		resonance.event(String(runtime.skill_id), cast, kind, amount, enemy)

func has_store_slot(id: String) -> bool:
	return quality_mode and quality_runes != null and quality_runes.support.can_store(quality_runes, id)

func try_pull(runtime: SkillRuntime, cast: Dictionary, point: Vector2, step := 0) -> void:
	if quality_mode and quality_runes != null and runtime != null:
		quality_runes.support.pull(quality_runes, runtime.skill_id, int(cast.get("serial", 0)), point, step)

func stat_trigger(runtime: SkillRuntime, rune: String, cast: Dictionary) -> void:
	if resonance != null and rune in ["cast_range","area_up"] and rune_rank(runtime.skill_id,rune,int(cast.get("serial",0)))==0:
		resonance.fringe_receipt(String(runtime.skill_id),cast,rune)
	if quality_runes != null and rune_rank(runtime.skill_id, rune, int(cast.get("serial", 0))) > 0:
		quality_runes.trigger(runtime.skill_id, rune, int(cast.get("serial", 0)))

func restore_quality_progress(runtime: SkillRuntime, saved_config: Dictionary) -> void:
	runtime.config.cast_index = maxi(0,int(saved_config.get("cast_index",0)))
	if rune_rank(runtime.skill_id,"split") > 0 and bool(saved_config.get("repeat_ready",false)):
		runtime.config.repeat_ready = true
		var origin: Dictionary = saved_config.get("repeat_source_cast", {})
		if origin.get("skill_id") == String(runtime.skill_id):
			runtime.config.repeat_source_cast = origin.duplicate()

func quality_status(id: String, include_descriptions := true) -> String:
	const RUNES := preload("res://scripts/skills/quality_rune_catalog.gd")
	if not quality_mode or quality_state == null or quality_runes == null:
		return ""
	var runtime := runtime_for(id)
	if runtime == null:
		return ""
	var lines := PackedStringArray()
	var heal_skill := QUALITY_CATALOG.base_id(id) == "sk_renewal_flask"
	if heal_skill and quality_context.has("missing_health") and float(quality_context.missing_health) <= 0.0 and not has_store_slot(id):
		lines.append("目前满血，治疗尚无可恢复的生命。")
	for uid in quality_runes.slots.get(id,[]):
		if not quality_runes.instances.has(uid):
			continue
		var rune := String(quality_runes.instances[uid].rune)
		var reason := ""
		if quality_runes.spent.has(uid):
			reason = "本轮已触发"
		elif include_descriptions:
			var desc := String(RUNES.DESCRIPTIONS.get(rune,""))
			var sentences := desc.split("。", false)
			reason = String(sentences[-1]) if not sentences.is_empty() else desc
		if not reason.is_empty():
			lines.append("%s　%s" % [RUNES.NAMES.get(rune,rune),reason])
	return "\n".join(lines)

func quality_amount(runtime: SkillRuntime, cast: Dictionary, base: float, _cost: float, _share := 1.0, stat := "") -> Dictionary:
	var strength := float(cast.get("power_factor", 1.0))
	var id := String(runtime.skill_id)
	if not stat.is_empty():
		var use_power := stat == "damage_up" or stat == "heal_up" or stat == "absorb" or stat == "speed" \
			or (stat == "control_time" and QUALITY_CATALOG.base_id(id) == "sk_mist_flask")
		if not use_power:
			strength = 1.0
		strength += RUNE_CATALOG.stat_bonus(stat,rune_rank(runtime.skill_id,stat,int(cast.get("serial",0))))
		strength *= resonance_factor(runtime,stat,cast)
	var normal := base * strength
	return {"base":normal, "total":normal}

func quality_receipt(runtime: SkillRuntime, cast: Dictionary, _result: Dictionary, actual: float, _cost: float, _kind: String) -> void:
	if resonance != null and _kind in ["absorb","movement"] and cast.has("res_stat_receipt"):
		var key := "absorb" if _kind=="absorb" else ("speed" if QUALITY_CATALOG.base_id(runtime.skill_id)=="sk_feather_draught" else "dash")
		var boosted := resonance_factor(runtime,key,cast)
		if boosted>1.0:
			resonance.stat_receipt(String(runtime.skill_id),cast,key,actual,float(_result.base)/boosted)
	if actual > 0.0 and quality_runes != null:
		quality_runes.on_primary_effect(String(runtime.skill_id), int(cast.get("serial", 0)))
		if float(cast.get("follow_distance", 0.0)) >= SKILLS.UNIT * 0.5:
			quality_runes.trigger(runtime.skill_id, "follow", int(cast.get("serial", 0)))

func quality_heal(runtime: SkillRuntime, amount: float, heal: Callable, cast: Dictionary) -> float:
	if not quality_mode:
		return float(heal.call(amount)) if heal.is_valid() else 0.0
	var base_heal := amount * float(runtime.value("power", 1.0))
	var result := quality_amount(runtime, cast, base_heal, 2.0, 1.0, "heal_up")
	var actual := 0.0
	if quality_runes != null:
		actual = float(quality_runes.on_heal(String(runtime.skill_id), result.total, int(cast.get("serial",0)), float(result.base)))
	elif heal.is_valid():
		actual = float(heal.call(result.total))
	quality_receipt(runtime, cast, result, actual, 2.0, "heal")
	if actual > 0.0 and combat_clock >= float(cast.get("next_heal_glint", 0.0)):
		cast.next_heal_glint = combat_clock + 0.18
		_show_contact(runtime, "restore", quality_origin, quality_origin)
	if resonance != null and cast.has("res_stat_receipt"):
		resonance.stat_receipt(String(runtime.skill_id),cast,"heal",actual,float(result.base)/resonance_factor(runtime,"heal",cast))
	resonance_event(runtime, cast, "heal", actual)
	if actual > base_heal * float(cast.get("power_factor", 1.0)):
		stat_trigger(runtime, "heal_up", cast)
	return actual

func quality_move(runtime: SkillRuntime, cast: Dictionary, enemy: Dictionary, offset: Vector2, max_distance := INF) -> float:
	if not _living(enemy):
		return 0.0
	if enemy.get("boss", false) or enemy.get("elite", false) or enemy.get("anchored", false) or enemy.get("rewinding", false) or enemy.get("control_immune", false):
		if quality_runes != null:
			quality_runes.support.on_displace(quality_runes, runtime.skill_id, enemy, offset.length(), int(cast.get("serial", 0)))
		return 0.0
	var body: Node2D = enemy.body
	var origin := body.position
	var base_distance := offset.length() * float(runtime.value("power", 1.0))
	var result := quality_amount(runtime, cast, base_distance / SKILLS.UNIT, 4.0, 1.0, "push_distance")
	var goal := origin + offset.normalized() * minf(max_distance, float(result.total) * SKILLS.UNIT)
	var intended := origin.distance_to(goal)
	var clip: Callable = quality_context.get("clip_walk", Callable())
	goal = clip.call(origin, goal) if clip.is_valid() else _flight_clip(origin, goal)
	if body is CharacterBody2D and body.is_inside_tree():
		body.move_and_collide(goal - origin)
	else:
		body.position = goal
	var moved := origin.distance_to(body.position)
	if resonance != null and cast.has("res_stat_receipt"):
		resonance.stat_receipt(String(runtime.skill_id),cast,"push",moved,float(result.base)*SKILLS.UNIT/resonance_factor(runtime,"push",cast))
	if moved >= 4.0 and int(cast.get("visible_slides", 0)) < 2:
		cast.visible_slides = int(cast.get("visible_slides", 0)) + 1
		_show_contact(runtime, "displace", origin, body.position)
	quality_receipt(runtime, cast, result, moved / SKILLS.UNIT, 4.0, "movement")
	resonance_event(runtime, cast, "move", moved, enemy)
	if quality_runes != null:
		quality_runes.support.on_displace(quality_runes, runtime.skill_id, enemy, moved, int(cast.get("serial", 0)), maxf(0.0, intended - moved))
		if moved > base_distance * float(cast.get("power_factor", 1.0)) + 0.001:
			stat_trigger(runtime, "push_distance", cast)
	return moved

func _slow_immune(enemy: Dictionary) -> bool:
	if quality_mode and quality_runes != null:
		return quality_runes.support.immune(enemy, true)
	return enemy.get("slow_immune", false) or enemy.get("control_immune", false) or (quality_mode and enemy.get("boss", false))

func quality_slow(runtime: SkillRuntime, cast: Dictionary, enemy: Dictionary, fraction: float, seconds: float) -> void:
	var cost := 10.0 * fraction
	var power := float(runtime.value("power", 1.0)) if quality_mode else 1.0
	var result := quality_amount(runtime, cast, seconds * power, cost, 1.0, "control_time")
	if quality_mode and quality_runes != null:
		quality_runes.support.status(quality_runes, runtime.skill_id, int(cast.get("serial", 0)), enemy, "slow", result.total, fraction)
	if quality_mode and _slow_immune(enemy):
		return
	var previous := float(enemy.get("slow_left", 0.0))
	enemy.slow_left = maxf(previous, result.total)
	enemy.slow_factor = minf(float(enemy.get("slow_factor", 1.0)) if previous > 0.0 else 1.0, 1.0 - fraction)
	quality_receipt(runtime, cast, result, maxf(0.0, enemy.slow_left - previous), cost, "control")
	if enemy.slow_left > previous:
		if resonance != null and cast.has("res_stat_receipt"):
			resonance.stat_receipt(String(runtime.skill_id),cast,"control",enemy.slow_left,maxf(previous,float(result.base)/resonance_factor(runtime,"control",cast)))
		resonance_event(runtime, cast, "slow", enemy.slow_left - previous, enemy)
		stat_trigger(runtime, "control_time", cast)
		if quality_mode and QUALITY_CATALOG.base_id(runtime.skill_id) == "sk_mist_flask" and previous <= 0.0:
			var feet: Vector2 = enemy.body.position
			_emit_fx(runtime, "mist_catch", feet, feet, {"fx_id":"quality_contact_fx",
				"attribute":runtime.base.attribute, "body":weakref(enemy.body)})

func setup(p_ability_id: StringName, p_field) -> void:
	ability_id = p_ability_id
	field = p_field
	combo_rules.setup(self)

func has_rune(modifier: StringName) -> bool:
	return not quality_mode and (ability_id == modifier or active_runes.has(modifier))

func add_skill(skill_id: StringName) -> bool:
	if runtimes.size() >= max_skill_slots or has_skill(skill_id) or not _can_equip(skill_id):
		return false
	var runtime := SkillRuntime.new()
	runtime.setup(skill_id, ability_id, [])
	if runtime.base.is_empty():
		return false
	if runtime.base.attribute == SKILLS.ATTRIBUTE_CRYSTAL_CORE:
		runtime.cast_started.connect(basic_crystal_cast.emit)
	runtime.cast_started.connect(basic_skill_cast.emit)
	runtimes.append(runtime)
	return true

func replace_skill(old_id: StringName, new_id: StringName) -> bool:
	var old := runtime_for(old_id)
	if old == null or has_skill(new_id) or not _can_equip(new_id) or SKILLS.by_id(new_id).is_empty():
		return false
	var slot := runtimes.find(old)
	runtimes.remove_at(slot)
	if not add_skill(new_id):
		runtimes.insert(slot, old)
		return false
	var fresh: SkillRuntime = runtimes.pop_back()
	runtimes.insert(slot, fresh)
	return true

func has_skill(skill_id: StringName) -> bool:
	return runtime_for(skill_id) != null

func runtime_for(skill_id: StringName) -> SkillRuntime:
	for runtime in runtimes:
		if runtime.skill_id == skill_id:
			return runtime
	return null

func clear() -> void:
	clear_active()
	runtimes.clear()

func clear_active() -> void:
	_battle_generation += 1
	for runtime in runtimes:
		runtime.prepared_for = 0.0
	_kill_repeats.clear()
	_family_cast = {}
	walk_bonus = 0.0
	injury_count = 0
	bolt_count = 0
	_reactive_fields = 0
	combat_clock = 0.0
	quality_sequence = 0
	quality_context = {}
	quality_enemies = []
	for state in active:
		state.finished = true
		if projectile_pool and state.has("_pool_owner"):
			projectile_pool.release_shot(state)
	active.clear()

func cast_equipped(delta: float, player_pos: Vector2, enemies: Array, apply_hit: Callable,
		context: Dictionary = {}) -> void:
	var generation := _battle_generation
	quality_context = context
	quality_origin = player_pos
	quality_enemies = enemies
	walk_bonus = 0.0
	if quality_runes != null:
		quality_runes.tick(delta, player_pos, enemies)
	if generation != _battle_generation:
		return
	combat_clock += delta
	_path_check = context.get("clip_segment", Callable())
	_bounds = context.get("bounds", Rect2())
	for runtime in runtimes:
		if generation != _battle_generation:
			return
		var rate := float(quality_runes.time_tick_factor(runtime.skill_id)) if quality_runes != null else 1.0
		var base_step := delta * rate / maxf(cooldown_scale, 0.001)
		var factor := float(resonance.cooldown_factor(String(runtime.skill_id))) if resonance != null else 1.0
		var before := runtime.cooldown_left
		runtime.tick(base_step * factor)
		if factor>1.0 and base_step>0.0:
			resonance.cooldown_receipt(String(runtime.skill_id),before,runtime.cooldown_left,base_step,"急流定时提前秒")
		if runtime.ready():
			QUALITY_CASTS.try_cast(self,runtime,player_pos,enemies,context,delta)
	if generation == _battle_generation:
		_update_active(delta, player_pos, enemies, apply_hit, context)
	# Commit only after the full set of hits for this step. Never target a
	# second casualty of the same area attack or mutate its live cast data.
	if generation == _battle_generation and not _kill_repeats.is_empty():
		var pending := _kill_repeats
		_kill_repeats = []
		for repeat in pending:
			if generation != _battle_generation or quality_runes == null:
				return
			if is_instance_valid(field) and (field.get("ended") or field.get("boss_death")):
				return
			if runtime_for(repeat.runtime.skill_id) != repeat.runtime:
				continue
			_family_cast = repeat.family_cast
			QUALITY_CASTS.repeat_cast(self, repeat, player_pos, enemies, context)

func _update_active(delta: float, origin: Vector2, enemies: Array, apply_hit: Callable, context: Dictionary) -> void:
	var generation := _battle_generation
	for i in range(active.size() - 1, -1, -1):
		var s := active[i]
		_family_cast = s.family_cast
		if s.kind == "quality_repeat":
			s.left -= delta
			if s.left > 0.0:
				continue
			active.remove_at(i)
			QUALITY_CASTS.repeat_cast(self,s,origin,enemies,context)
		else:
			if not s.finished:
				motions.advance(self,s,delta,apply_hit)
			if generation != _battle_generation:
				return
			if s.finished:
				if s.get("number") in [18,80,90]: _reactive_fields -= 1
				active.remove_at(i)
				if projectile_pool and s.has("_pool_owner"):
					projectile_pool.release_shot(s)
		if generation != _battle_generation:
			return
	_family_cast = {}

func _add_active(state: Dictionary) -> void:
	state.family_cast = _family_cast
	if resonance != null:
		resonance.prepare_state(state)
	if quality_runes != null and state.kind != "quality_repeat":
		if state.get("area",false):
			quality_runes.support.prepare_area(quality_runes,state,_family_cast)
		quality_runes.paths.arm(quality_runes,state)
	if state.get("number") in [18,80,90]: _reactive_fields += 1
	active.append(state)

func _begin_cast(runtime: SkillRuntime, launch := Vector2.ZERO) -> bool:
	var generation := _battle_generation
	var parent_cast := _family_cast if _repeat_cast and _family_cast.get("skill_id") == String(runtime.skill_id) else {}
	_family_cast = {"attribute":runtime.base.attribute, "skill_id":String(runtime.skill_id), "rolled":{}}
	if quality_mode:
		quality_sequence += 1
		_family_cast.serial = quality_sequence
		_family_cast.power_factor = float(quality_runes.power_factor(runtime.skill_id)) if quality_runes != null else 1.0
		_family_cast.base_damage = runtime.damage()
		if not _repeat_cast:
			runtime.reset_cooldown()
			if quality_runes != null:
				runtime.cooldown_total = quality_runes.natural_cooldown(runtime.skill_id,runtime.cooldown_total)
				runtime.cooldown_left = runtime.cooldown_total
				_family_cast.serial = quality_runes.cast_started(runtime.skill_id)
		elif quality_runes != null:
			_family_cast.serial = quality_runes.start_serial(runtime.skill_id)
			quality_runes.record_repeat(runtime.skill_id,int(parent_cast.get("serial",0)),_family_cast.serial,_repeat_chase)
			_family_cast._split = not _repeat_chase
			_family_cast._chasing = _repeat_chase or parent_cast.get("_chasing",false)
			_family_cast.branch = _repeat_branch
			_family_cast.base_damage = parent_cast.get("base_damage",runtime.damage())
		if quality_runes!=null and (not _repeat_cast or _repeat_chase):
			var copies: int = quality_runes.split_count(runtime.skill_id,_family_cast.serial)
			for i in copies:
				_add_active({"kind":"quality_repeat","runtime":runtime,"left":.045*(i+1),"branch":i+1})
		_family_cast.resonance_serial = int(parent_cast.get("resonance_serial", _family_cast.serial))
		if not parent_cast.is_empty():
			for key in ["res_stat_kind", "res_size", "res_stat_receipt", "res_strong"]:
				if parent_cast.has(key):
					_family_cast[key] = parent_cast[key]
		elif resonance != null:
			resonance.begin_cast(String(runtime.skill_id), _family_cast)
		_family_cast.fx_origin = quality_origin
		quality_skill_started.emit(String(runtime.skill_id))
		if generation == _battle_generation and rune_rank(runtime.skill_id,"orbit")==0:
			var facing: Vector2 = quality_context.get("facing", Vector2.DOWN) if launch.is_zero_approx() else launch
			_show_contact(runtime, "release", quality_origin, quality_origin + facing)
		return generation == _battle_generation
	runtime.reset_cooldown()
	return generation == _battle_generation

func _flight_clip(from: Vector2, to: Vector2) -> Vector2:
	# The live field supplies this exact first branch of combo_rules.clip().
	# Preserve bounds-only clipping for simulations with no segment callback.
	if _path_check.is_valid():
		return _path_check.call(from, to)
	return combo_rules.clip({"bounds":_bounds}, from, to)

func _hit(runtime: SkillRuntime, entry: Dictionary, apply_hit: Callable, ratio := 1.0, slow := 0.0,
		slow_duration := 0.0, primary := true, cast_damage := -1.0, step := 0) -> float:
	if not _living(entry): return 0.0
	var point: Vector2 = entry.body.position
	var generation := _battle_generation
	var base_damage := float(_family_cast.get("base_damage", runtime.damage())) if cast_damage < 0.0 else cast_damage
	var raw := base_damage * ratio * (damage_scale if primary else 1.0)
	var body_id: int = entry.body.get_instance_id()
	var result := {}
	var cast := _family_cast
	if quality_mode and primary and runtime.base.has("balance_revision"):
		# Wheel step identifies the outbound or return leg. Its rim already
		# requires separation before it increments count for another contact.
		var claim_step := step
		var motion := motions.s
		if runtime.base.number == 2 and is_same(motion.get("family_cast"),cast) and motion.get("contacts",{}).has(body_id):
			claim_step = motion.count
		if not RECIPE.claim(cast,body_id,claim_step):
			return 0.0
	var serial := int(cast.get("serial", 0))
	if quality_mode and primary:
		result = quality_amount(runtime, cast, raw, 1.0, float(cast.get("share", 1.0)), "damage_up")
		raw = float(result.base)
	var copy := quality_mode and quality_runes!=null and bool(quality_runes.is_copy(serial))
	if quality_mode and quality_runes!=null and primary:
		raw = quality_runes.direct_amount(runtime.skill_id,serial,entry,raw)
		if raw<=0:
			return 0.0
	var path_base := raw
	var factor := 0.0
	if not copy and critical_factor.is_valid():
		if quality_mode and primary and quality_runes!=null:
			factor = float(critical_factor.call(raw,String(runtime.skill_id),serial))
		elif not quality_mode:
			factor = float(critical_factor.call(raw))
	raw *= maxf(1.0, factor)
	if quality_mode and primary and not copy:
		if quality_runes != null:
			raw = float(quality_runes.before_hit(runtime.skill_id, entry, raw, serial))
		if resonance != null:
			raw = float(resonance.prepare_hit(String(runtime.skill_id), cast, entry, raw))
	if quality_mode and primary and slow > 0.0 and slow_duration > 0.0:
		quality_slow(runtime, cast, entry, slow, slow_duration)
		slow_duration = 0.0
	if not _living(entry):
		return 0.0
	# Side effects above can damage the same target. Only the host hit carries its receipt.
	var hp_before := float(entry.get("hp", 0.0))
	if copy:
		entry._qr_side = true
		entry._qr_source = String(runtime.skill_id)
	elif not cast.is_empty() and (primary or not quality_mode):
		entry["_family_cast"] = cast
	var effective := quality_vulnerable_damage(entry, raw)
	entry["_skill_critical"] = factor > 0.0
	var receipt: Variant = apply_hit.call(entry, raw,
		slow_duration, maxf(0.0, 1.0 - slow), runtime.base.color)
	entry.erase("_skill_critical")
	entry.erase("_qr_side")
	entry.erase("_qr_source")
	entry.erase("_family_cast")
	var has_receipt := typeof(receipt) in [TYPE_FLOAT, TYPE_INT]
	if quality_mode and primary and generation == _battle_generation:
		var actual := float(receipt) if has_receipt else maxf(0.0, hp_before - float(entry.get("hp", hp_before)))
		if actual > 0.0:
			_notify_attack(point,int(runtime.base.number),entry)
			_accent_contact(runtime, cast, body_id, point, actual >= hp_before)
		if quality_runes != null and actual > 0.0:
			stat_trigger(runtime, "damage_up", cast)
			quality_runes.after_hit(runtime.skill_id,entry,hp_before,effective,actual,serial,path_base,factor>0.0,step)
		quality_receipt(runtime, cast, result, actual, 1.0, "damage")
		if actual>0.0 and not copy and runtime.base.has("contact") and generation==_battle_generation:
			RECIPE.contact(self,runtime,cast,entry,generation)
	if primary and not copy and generation == _battle_generation and (not has_receipt or float(receipt) > 0.0):
		basic_skill_hit.emit(entry, point)
	return float(receipt) if has_receipt else 0.0

func _accent_contact(runtime: SkillRuntime, cast: Dictionary, body_id: int, point: Vector2, lethal: bool) -> void:
	# A vial or seal owns its ground burst. Never duplicate it on the first victim.
	# Other skills only leave a small elemental spray at the contact point.
	var number := int(runtime.base.number)
	var ground_burst := (number >= 11 and number <= 20) or (number >= 31 and number <= 40) or (number >= 71 and number <= 80)
	if not ground_burst and combat_clock >= float(cast.get("impact_time", -1.0)):
		cast.impact_time = combat_clock + 0.075
		_emit_fx(runtime,"distill_hit",point,point,{"form":"impact","pos":point,"number":number,"radius":clampf(runtime.radius_px()*.32,14.0,24.0)})
	var accent := "touch"
	if not cast.get("cluster_shown", false):
		var contacts: Array = cast.get("contact_ids", [])
		if not contacts.has(body_id):
			contacts.append(body_id)
			cast.contact_ids = contacts
		if contacts.size() == 3:
			cast.cluster_shown = true
			accent = "cluster"
	# The third foe may also be the first kill. Count both milestones and
	# display just the stronger one, without moving the cluster to foe four.
	if lethal and not cast.get("finish_shown", false):
		cast.finish_shown = true
		accent = "finish"
	if combat_clock >= float(cast.get("next_contact_window", 0.0)):
		cast.next_contact_window = combat_clock + 0.10
		cast.visible_contacts = []
	var visible: Array = cast.visible_contacts
	if accent == "touch" and (visible.size() >= 4 or visible.has(body_id)):
		return
	visible.append(body_id)
	_show_contact(runtime, accent, cast.get("fx_origin", quality_origin), point)

func _show_contact(runtime: SkillRuntime, event: String, origin: Vector2, point: Vector2) -> void:
	var n := int(runtime.base.get("number",0))
	_emit_fx(runtime, event, origin, point, {"fx_id":"quality_contact_fx", "attribute":runtime.base.attribute,
		"acid":n>=81 and n<=90})

func _emit_fx(runtime: SkillRuntime, event_name: String, from: Vector2, target: Vector2, state: Dictionary = {}, impact_radius := -1.0) -> void:
	if field == null or not field.has_method("play_skill_fx"): return
	var info := {"skill_id":state.get("fx_id", runtime.skill_id), "event":event_name,
		"from":from, "target":target, "color":state.get("fx_color", runtime.base.color),
		"radius":state.get("radius", runtime.radius_px()),
		"speed":float(state.get("speed", runtime.config.get("speed", 420.0))), "split_side":int(state.get("split_side", 0))}
	if runtime.base.has("fx_tint"):
		info.fx_tint = runtime.base.fx_tint
	if not state.is_empty():
		info.state = state
	if impact_radius >= 0.0:
		info.impact_radius = impact_radius
	field.play_skill_fx(info)

func _living(entry: Dictionary) -> bool:
	return entry.get("hp", 0.0) > 0.0 and is_instance_valid(entry.get("body")) and not entry.body.is_queued_for_deletion()

func nearest_enemy(at: Vector2, reach: float, enemies: Array, excluded: Array = []) -> Dictionary:
	var closest := {}
	var best := reach * reach
	for entry in enemies:
		if not _living(entry) or excluded.has(entry.body): continue
		var distance := at.distance_squared_to(entry.body.position)
		if distance <= best and (closest.is_empty() or distance < best):
			best = distance
			closest = entry
	return closest

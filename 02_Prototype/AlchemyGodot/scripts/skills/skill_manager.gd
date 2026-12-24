class_name SkillManager
extends RefCounted

signal quality_skill_started(id: String)
signal mist_contact(enemy: Dictionary)
signal basic_crystal_cast
signal basic_skill_cast
signal basic_skill_hit(entry: Dictionary, at: Vector2)

# V2 的逻辑层：投射物、区域、刻印和固定连锁都在这里保有真实寿命，
# 不在施放帧直接结算全部伤害。field 只负责敌人、伤害反馈与视觉桥接。
const SKILLS := preload("res://data/skills/skill_data.gd")
const ABILITIES := preload("res://data/alchemy_abilities/alchemy_ability_data.gd")
const COMBO_RULES := preload("res://scripts/skills/skill_combo_rules.gd")
const EXPANDED := preload("res://scripts/skills/expanded_skill_combat.gd")
const SIMPLE_FAMILY := preload("res://scripts/skills/simple_family_combat.gd")
const BLAST_FLASK := &"sk_blast_flask"
const BRITTLE_FLASK := &"sk_brittle_mark"
const SPLIT_LAUNCH_OFFSET := 16.0
const BOUNCE_RANGE := 150.0
const PIERCE_RANGE := 160.0

const QUALITY_CATALOG := preload("res://scripts/skills/quality_skill_catalog.gd")
const QUALITY_CASTS := preload("res://scripts/skills/quality_skill_casts.gd")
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
var _trap_source := {}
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
var chain_cooldowns: Dictionary = {}
var brittle_marks: Dictionary[int, Dictionary] = {}
var echo: Dictionary = {}
var _path_check := Callable()
var _bounds := Rect2()
var combat_clock := 0.0
var crystal_trait := preload("res://scripts/family_crystal_trait.gd").new()
var _family_cast: Dictionary = {}
var _battle_generation := 0
var cooldown_scale := 1.0
var damage_scale := 1.0
var combo_rules := COMBO_RULES.new()
var expanded := EXPANDED.new()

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

func set_quality_skills(ordered_ids: Array) -> void:
	enable_quality_build()
	var wanted: Array[StringName] = []
	for id in ordered_ids:
		if QUALITY_CATALOG.SKILLS.has(String(id)) and not wanted.has(StringName(id)) and wanted.size() < 5:
			wanted.append(StringName(id))
	var fifth_progress := -1.0
	if runtimes.size() == 5 and wanted.size() == 5 and runtimes[4].skill_id != wanted[4]:
		var outgoing := runtimes[4]
		if not wanted.has(outgoing.skill_id):
			fifth_progress = clampf(outgoing.cooldown_left / maxf(0.001, outgoing.cooldown_total), 0.0, 1.0)
	for runtime in runtimes.duplicate():
		if not wanted.has(runtime.skill_id):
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

func zone_extension(runtime: SkillRuntime, cast: Dictionary) -> float:
	return RUNE_CATALOG.stat_bonus("zone_time", rune_rank(runtime.skill_id, "zone_time", int(cast.get("serial", 0))))

func has_store_slot(id: String) -> bool:
	return quality_mode and quality_runes != null and quality_runes.support.can_store(quality_runes, id)

func try_pull(runtime: SkillRuntime, cast: Dictionary, point: Vector2, step := 0) -> void:
	if quality_mode and quality_runes != null and runtime != null:
		quality_runes.support.pull(quality_runes, runtime.skill_id, int(cast.get("serial", 0)), point, step)

func _zone_distance(state: Dictionary, at: Vector2) -> float:
	var distance := Vector2(state.pos).distance_to(at)
	for trace in state.get("traces", []):
		distance = minf(distance, Vector2(trace.pos).distance_to(at))
	return distance

func stat_trigger(runtime: SkillRuntime, rune: String, cast: Dictionary) -> void:
	if resonance != null and rune in ["cast_range","area_up"] and rune_rank(runtime.skill_id,rune,int(cast.get("serial",0)))==0:
		resonance.fringe_receipt(String(runtime.skill_id),cast,rune)
	if quality_runes != null and rune_rank(runtime.skill_id, rune, int(cast.get("serial", 0))) > 0:
		quality_runes.trigger(runtime.skill_id, rune, int(cast.get("serial", 0)))

func restore_quality_progress(runtime: SkillRuntime, saved_config: Dictionary) -> void:
	if runtime.skill_id == &"sk_soul_needle":
		runtime.config.needle_index = maxi(0,int(saved_config.get("needle_index",0)))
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
	var heal_skill := id in ["sk_renewal_flask","sk_dew_tonic","sk_pulse_bandage","sk_vital_scales"]
	if heal_skill and quality_context.has("missing_health") and float(quality_context.missing_health) <= 0.0 and not has_store_slot(id):
		lines.append("目前满血，治疗尚无可恢复的生命。")
	for uid in quality_runes.slots.get(id,[]):
		if not quality_runes.instances.has(uid):
			continue
		var rune := String(quality_runes.instances[uid].rune)
		var reason := ""
		if quality_runes.spent.has(uid):
			reason = "本轮已触发"
		elif rune == "pierce" and int(runtime.config.get("empty_rear_beat",-1)) == int(quality_state.get("beat")):
			reason = "本轮穿过首敌，沿途未命中后排"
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
		var use_power := (stat=="damage_up" and not id in RUNE_CATALOG.NO_DAMAGE and id!="sk_gravity_stone") \
			or (stat=="control_time" and id in ["sk_mist_flask","sk_frost_powder"]) \
			or (stat=="push_distance" and id in ["sk_gravity_stone","sk_wind_flask"]) \
			or (stat=="heal_up" and id in ["sk_renewal_flask","sk_pulse_bandage","sk_dew_tonic"])
		if not use_power:
			strength = 1.0
		strength += RUNE_CATALOG.stat_bonus(stat,rune_rank(runtime.skill_id,stat,int(cast.get("serial",0))))
		strength *= resonance_factor(runtime,stat,cast)
	var normal := base * strength
	return {"base":normal, "total":normal}

func quality_receipt(runtime: SkillRuntime, cast: Dictionary, _result: Dictionary, actual: float, _cost: float, _kind: String) -> void:
	if resonance != null and _kind in ["absorb","movement"] and cast.has("res_stat_receipt"):
		var key := "absorb" if _kind=="absorb" else ("speed" if runtime.skill_id==&"sk_feather_draught" else "dash")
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
		if runtime.skill_id != &"sk_gravity_stone":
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
		if quality_mode and runtime.skill_id == &"sk_mist_flask":
			var feet: Vector2 = enemy.body.position
			_emit_fx(runtime, "mist_catch", feet, feet, {"fx_id":"quality_contact_fx",
				"attribute":runtime.base.attribute, "body":weakref(enemy.body)})

func quality_freeze(runtime: SkillRuntime, cast: Dictionary, enemy: Dictionary, seconds: float) -> float:
	var result := quality_amount(runtime, cast, seconds * float(runtime.value("power", 1.0)), 10.0, 1.0, "control_time")
	if quality_mode and quality_runes != null:
		var serial := int(cast.get("serial", 0))
		if serial > 0 and not quality_runes.support.immune(enemy):
			var affected: Dictionary = quality_runes.wave(serial).get_or_add("frozen_targets", {})
			var id: int = enemy.body.get_instance_id()
			var limit := 2 if runtime.skill_id == &"sk_frost_powder" else 1
			if not affected.has(id) and affected.size() >= limit:
				return 0.0
			affected[id] = true
		if runtime.skill_id == &"sk_crystal_spring":
			quality_runes.support.status(quality_runes, runtime.skill_id, serial, enemy, "push", stat_factor(runtime, "control_time", cast), 0.3)
		else:
			quality_runes.support.status(quality_runes, runtime.skill_id, serial, enemy, "freeze", result.total)
	if enemy.get("elite", false) or enemy.get("boss", false) or enemy.get("anchored", false) or enemy.get("rewinding", false) or enemy.get("control_immune", false):
		return 0.0
	var previous := float(enemy.get("freeze_left", 0.0))
	enemy.freeze_left = maxf(previous, result.total)
	quality_receipt(runtime, cast, result, maxf(0.0, enemy.freeze_left - previous), 10.0, "control")
	if enemy.freeze_left > previous:
		if resonance != null and cast.has("res_stat_receipt"):
			resonance.stat_receipt(String(runtime.skill_id),cast,"control",enemy.freeze_left,maxf(previous,float(result.base)/resonance_factor(runtime,"control",cast)))
		resonance_event(runtime, cast, "freeze", enemy.freeze_left - previous, enemy)
		stat_trigger(runtime, "control_time", cast)
	return float(result.total)

func mica_layers() -> int:
	return expanded.mica_layers()

func absorb_mica(amount: float, at: Vector2) -> float:
	return expanded.absorb_mica(self, amount, at)

func setup(p_ability_id: StringName, p_field) -> void:
	ability_id = p_ability_id
	field = p_field
	combo_rules.setup(self)

func split_rays() -> int:
	return int(_effects_for(&"split").get("rays", 2))

func split_ratio() -> float:
	return float(_effects_for(&"split").get("damage_scale", 0.7))

func bounce_jumps() -> int:
	return int(_effects_for(&"bounce").get("extra_jumps", 1))

func burst_radius() -> float:
	return 54.0 * float(_effects_for(&"burst").get("radius_scale", 1.5))

func has_rune(modifier: StringName) -> bool:
	return not quality_mode and (ability_id == modifier or active_runes.has(modifier))

func _effects_for(modifier: StringName) -> Dictionary:
	return active_runes.get(modifier, rune_effects if ability_id == modifier else {})

func add_skill(skill_id: StringName) -> bool:
	if runtimes.size() >= max_skill_slots or has_skill(skill_id):
		return false
	var runtime := SkillRuntime.new()
	runtime.setup(skill_id, ability_id, [])
	if quality_mode:
		runtime.base = QUALITY_CATALOG.definition(String(skill_id), runtime.base)
		runtime.config = runtime.base.duplicate(true)
		runtime.fusion_recipe = {}
		runtime.fusion_partner = &""
	if runtime.base.is_empty():
		return false
	if runtime.base.attribute == SKILLS.ATTRIBUTE_CRYSTAL_CORE:
		runtime.cast_started.connect(basic_crystal_cast.emit)
	runtime.cast_started.connect(basic_skill_cast.emit)
	runtimes.append(runtime)
	if not fusion_for(runtime).is_empty():
		for state in active.duplicate():
			var source: SkillRuntime = state.get("runtime")
			if source != null and source.fusion_recipe == runtime.fusion_recipe:
				SIMPLE_FAMILY.release_lifts(state)
				state.finished = true
				active.erase(state)
		if not echo.is_empty() and runtime.fusion_recipe.parents.has(String(echo.source)):
			_clear_echo()
	return true

## Replace only the selected slot. Already-cast effects finish their own lifetimes
## while future casts and combinations use the new roster.
func replace_skill(old_id: StringName, new_id: StringName) -> bool:
	var old := runtime_for(old_id)
	if old == null or has_skill(new_id) or SKILLS.by_id(new_id).is_empty():
		return false
	var slot := runtimes.find(old)
	runtimes.remove_at(slot)
	if not add_skill(new_id):
		runtimes.insert(slot, old)
		return false
	var fresh: SkillRuntime = runtimes.pop_back()
	runtimes.insert(slot, fresh)
	for chain_id in chain_cooldowns.keys():
		if not unlocked_chains().any(func(recipe: Dictionary) -> bool: return StringName(recipe.id) == StringName(chain_id)):
			chain_cooldowns.erase(chain_id)
	return true

func fusion_for(runtime: SkillRuntime) -> Dictionary:
	if not quality_mode and runtime != null and runtime.fusion_partner != &"" and has_skill(runtime.fusion_partner):
		return runtime.fusion_recipe
	return {}

func has_skill(skill_id: StringName) -> bool:
	return runtime_for(skill_id) != null

func runtime_for(skill_id: StringName) -> SkillRuntime:
	for runtime in runtimes:
		if runtime.skill_id == skill_id:
			return runtime
	return null

# 组合从当前拥有的基础技能推导，不加入 runtimes（装备槽）。
func unlocked_chains() -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	if quality_mode:
		return result
	for chain: Dictionary in SKILLS.CHAINS:
		if has_skill(StringName(chain.parents[0])) and has_skill(StringName(chain.parents[1])):
			result.append(chain)
	return result

func clear() -> void:
	runtimes.clear()
	clear_active()
	chain_cooldowns.clear()

func clear_active() -> void:
	_battle_generation += 1
	_kill_repeats.clear()
	_family_cast = {}
	crystal_trait.reset()
	expanded.clear()
	combat_clock = 0.0
	quality_sequence = 0
	quality_context = {}
	quality_enemies = []
	_clear_echo()
	for state in active:
		SIMPLE_FAMILY.release_lifts(state)
		state.finished = true
		if projectile_pool and state.has("_pool_owner"):
			projectile_pool.release_shot(state)
	active.clear()
	for mark: Dictionary in brittle_marks.values():
		mark.finished = true
	brittle_marks.clear()

func cast_equipped(delta: float, player_pos: Vector2, enemies: Array, apply_hit: Callable,
		context: Dictionary = {}) -> void:
	var generation := _battle_generation
	if quality_mode:
		quality_context = context
		quality_origin = player_pos
		quality_enemies = enemies
		if quality_runes != null:
			quality_runes.tick(delta, player_pos, enemies)
	crystal_trait.tick(delta, player_pos, enemies, context)
	combat_clock += delta
	_path_check = context.get("clip_segment", Callable())
	_bounds = context.get("bounds", Rect2())
	if not echo.is_empty() and (combat_clock >= echo.until or not has_rune(&"echo") or not _living(echo.target)):
		_clear_echo()
	if not echo.is_empty():
		echo.pos = echo.target.body.position
		echo.left = echo.until - combat_clock
	for chain_id in chain_cooldowns.keys():
		chain_cooldowns[chain_id] = maxf(0.0, float(chain_cooldowns[chain_id]) - delta)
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
		if not quality_mode:
			SIMPLE_FAMILY.try_recipe(self, runtime, player_pos, enemies, context)
		if generation != _battle_generation:
			return
		if not runtime.ready() or not fusion_for(runtime).is_empty():
			continue
		if _cast_extension(runtime, player_pos, enemies, context):
			continue
		var target: Dictionary
		var reach := runtime.range_px() * stat_factor(runtime, "cast_range")
		if runtime.behavior() == SKILLS.BEHAVIOR_BOTTLE or runtime.skill_id == BRITTLE_FLASK:
			var cluster_radius := runtime.radius_px() * stat_factor(runtime, "area_up") if runtime.skill_id == BRITTLE_FLASK else 96.0
			target = densest_enemy(player_pos, reach, enemies, cluster_radius)
		else:
			target = nearest_enemy(player_pos, reach, enemies)
		if target.is_empty():
			continue # 无有效目标不进入冷却
		if not _begin_cast(runtime):
			return
		if player_pos.distance_to(target.body.position) > runtime.range_px():
			stat_trigger(runtime, "cast_range", _family_cast)
		_cast(runtime, player_pos, target, enemies)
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

# All delayed stages and rune branches of a cast share its per-target roll history.
func _add_active(state: Dictionary) -> void:
	if quality_mode and quality_runes != null and state.kind in ["zone", "renewal_pool", "pull"]:
		quality_runes.support.prepare_area(quality_runes, state, _family_cast)
	if state.get("runtime") != null and not state.has("family_cast"):
		state.family_cast = _family_cast
	if resonance != null:
		resonance.prepare_state(state)
	if quality_mode and quality_runes != null and state.kind == "renewal_pool":
		var interval := maxf(0.001, float(state.runtime.value("tick_interval")))
		var wave: Dictionary = quality_runes.wave(int(_family_cast.get("serial", 0)))
		wave.healing_ticks = maxi(1, floori((float(state.left) + 0.00001) / interval))
	if quality_runes!=null and quality_mode and state.kind!="quality_repeat" and state.has("family_cast"):
		quality_runes.paths.arm(quality_runes,state)
	active.append(state)

func _begin_cast(runtime: SkillRuntime, launch := Vector2.ZERO) -> bool:
	if not _trap_source.is_empty():
		_family_cast = _trap_source
		return true
	var generation := _battle_generation
	var parent_cast := _family_cast if _repeat_cast and _family_cast.get("skill_id") == String(runtime.skill_id) else {}
	_family_cast = {"attribute":runtime.base.attribute, "skill_id":String(runtime.skill_id), "rolled":{}}
	if quality_mode:
		quality_sequence += 1
		_family_cast.serial = quality_sequence
		_family_cast.power_factor = float(quality_runes.power_factor(runtime.skill_id)) if quality_runes != null else 1.0
		if runtime.skill_id == &"sk_soul_needle" and not _repeat_cast:
			var shot := int(runtime.config.get("needle_index", 0))
			runtime.config.base_damage = [7.0, 7.0, 6.0][shot % 3]
			runtime.config.needle_index = shot + 1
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
		if quality_runes!=null and (not _repeat_cast or (_repeat_chase and rune_rank(runtime.skill_id,"trap")==0)):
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
		# Water lash has a directional backswing of its own.
		if generation == _battle_generation and runtime.skill_id != SIMPLE_FAMILY.WASH \
				and rune_rank(runtime.skill_id,"orbit")==0:
			# The player's release stays by the casting hand, even for remote traps.
			var facing: Vector2 = quality_context.get("facing", Vector2.DOWN) if launch.is_zero_approx() else launch
			_show_contact(runtime, "release", quality_origin, quality_origin + facing)
		return generation == _battle_generation
	runtime.reset_cooldown()
	return generation == _battle_generation

# 返回 true 代表此技能走扩展规则，等待触发时也不进入旧的自动索敌流程。
func _cast_extension(runtime: SkillRuntime, from: Vector2, enemies: Array, context: Dictionary) -> bool:
	if quality_mode and _trap_source.is_empty() and QUALITY_CASTS.try_cast(self, runtime, from, enemies, context):
		return true
	if SIMPLE_FAMILY.try_base(self, runtime, from, enemies, context):
		return true
	if expanded.try_cast(self, runtime, from, enemies, context):
		return true
	var split := _supports_modifier(runtime, ABILITIES.ABILITY_SPLIT)
	var facing: Vector2 = context.get("facing", Vector2.DOWN)
	if facing.is_zero_approx():
		facing = Vector2.DOWN
	match runtime.behavior():
		SKILLS.BEHAVIOR_FEATHER_DRAUGHT, SKILLS.BEHAVIOR_WIND_BOOTS, \
		SKILLS.BEHAVIOR_RETURN_WIND_POWDER, SKILLS.BEHAVIOR_DEW_TONIC:
			# 角色移动、闪避与实际治疗条件由玩家侧处理。
			pass
		SKILLS.BEHAVIOR_THUNDER_SALT, SKILLS.BEHAVIOR_FROST_POWDER:
			_cast_extension_toss(runtime, from, enemies, split)
		SKILLS.BEHAVIOR_FIRE_OIL:
			if bool(context.get("moving", false)) and not nearest_enemy(from, runtime.range_px(), enemies).is_empty():
				if not _begin_cast(runtime):
					return true
				_add_active({"kind": "oil_trail", "runtime": runtime, "pos": from,
					"left": float(runtime.value("lay_time")), "sample_distance": 0.0, "lanes": split_rays() if split else 1,
					"lane_hits": {}, "finished": false})
				_emit_fx(runtime, "cast", from, from + facing * 24.0)
		SKILLS.BEHAVIOR_MERCURY_RING:
			var radius := runtime.radius_px() * stat_factor(runtime, "area_up")
			if not nearest_enemy(from, radius, enemies).is_empty():
				if not _begin_cast(runtime):
					return true
				_start_mercury_ring(runtime, from, radius, 0, 0.0)
		SKILLS.BEHAVIOR_WIND_FLASK:
			_cast_wind_flask(runtime, from, facing, enemies, split, context.get("bounds", Rect2()))
		SKILLS.BEHAVIOR_RENEWAL_FLASK:
			var heal: Callable = context.get("heal", Callable())
			if heal.is_valid() and (float(context.get("missing_health", 0.0)) > 0.0 or has_store_slot(runtime.skill_id)):
				if not _begin_cast(runtime):
					return true
				var bounds: Rect2 = context.get("bounds", Rect2())
				if split:
					var hits := {}
					for index in split_rays():
						var next := _clamp_to_bounds(from + facing.normalized() * runtime.radius_px() * index, bounds)
						_start_renewal_pool(runtime, next, split_side(index), hits)
				else:
					_start_renewal_pool(runtime, _clamp_to_bounds(from, bounds), 0)
		_:
			return false
	return true

func _cast_extension_toss(runtime: SkillRuntime, from: Vector2, enemies: Array, split: bool) -> void:
	var frost := runtime.behavior() == SKILLS.BEHAVIOR_FROST_POWDER
	var target := _extension_toss_target(from, runtime.range_px() * stat_factor(runtime, "cast_range"), enemies, frost)
	if frost and target.is_empty() and quality_mode and quality_runes != null and quality_runes.support.targets_immune(quality_runes, runtime.skill_id):
		target = nearest_enemy(from, runtime.range_px() * stat_factor(runtime, "cast_range"), enemies)
	if target.is_empty():
		return
	if not _begin_cast(runtime):
		return
	if from.distance_to(target.body.position) > runtime.range_px():
		stat_trigger(runtime, "cast_range", _family_cast)
	if not split:
		_start_extension_toss(runtime, from, target, frost, Vector2.ZERO, 0)
		return
	var eligible := enemies.filter(func(e): return not e.get("elite", false) and not e.get("boss", false))
	var point: Vector2 = target.body.position
	var direction := from.direction_to(point)
	var lateral := (Vector2.RIGHT if direction.is_zero_approx() else direction).orthogonal()
	var branch := target
	for index in split_rays():
		var offset := lateral * SPLIT_LAUNCH_OFFSET * (float(index) - (split_rays() - 1) * .5)
		var landing_offset := Vector2.ZERO
		if branch.is_empty():
			branch = target
			landing_offset = offset * 2.0
		_start_extension_toss(runtime, from + offset, branch, frost, landing_offset, split_side(index))
		eligible.erase(branch)
		branch = _split_target(from, branch.body.position, runtime.range_px(), branch, eligible)

func _extension_toss_target(from: Vector2, reach: float, enemies: Array, frost: bool,
		excluded: Node2D = null) -> Dictionary:
	var target := {}
	var priority := false
	var best_distance := INF
	for entry: Dictionary in enemies:
		if not _living(entry) or entry.body == excluded:
			continue
		var elite := bool(entry.get("boss", false)) or bool(entry.get("elite", false))
		var distance := from.distance_squared_to(entry.body.position)
		if distance > reach * reach or (frost and elite):
			continue
		if target.is_empty() or (elite and not priority) or (elite == priority and distance < best_distance):
			target = entry
			priority = elite
			best_distance = distance
	return target

func _start_extension_toss(runtime: SkillRuntime, from: Vector2, target: Dictionary, frost: bool,
		landing_offset: Vector2, side: int) -> void:
	var landing: Vector2 = target.body.position
	if frost:
		landing += landing_offset
	var speed := float(runtime.value("speed", 720.0))
	var duration := maxf(.08, from.distance_to(landing) / speed) if frost else float(runtime.value("flight_time", .32))
	duration /= stat_factor(runtime, "shot_speed", _family_cast)
	var state := {
		"kind": "extension_toss", "runtime": runtime, "frost": frost, "pos": from, "origin": from,
		"target": target, "landing": landing, "direction": from.direction_to(landing),
		"left": duration, "duration": duration, "flight_height": 0.0, "speed": from.distance_to(landing) / duration,
		"radius": runtime.radius_px() * stat_factor(runtime, "area_up", _family_cast) * (1.0 if side == 0 else ABILITIES.SPLIT_AREA_RATIO),
		"ratio": 1.0 if side == 0 else split_ratio(), "split_side": side, "finished": false,
	}
	_add_active(state)
	_emit_state_fx(state, "cast", from, landing)

func _start_mercury_ring(runtime: SkillRuntime, at: Vector2, radius: float, side: int, delay: float) -> void:
	var speed := float(runtime.value("speed"))
	var state := {
		"kind": "mercury_ring", "runtime": runtime, "pos": at, "radius": radius,
		"current_radius": 0.0, "speed": speed, "duration": radius / speed, "delay": delay, "hit": {},
		"ratio": 1.0 if side == 0 else ABILITIES.SPLIT_DAMAGE_RATIO, "split_side": side, "finished": false,
	}
	_add_active(state)
	if delay <= 0.0:
		_emit_state_fx(state, "zone_start", at, at)

func _cast_wind_flask(runtime: SkillRuntime, from: Vector2, facing: Vector2, enemies: Array, split: bool,
		bounds: Rect2) -> void:
	var radius := runtime.range_px() * stat_factor(runtime, "area_up")
	var half_angle := deg_to_rad(float(runtime.value("half_angle_degrees")))
	var candidates: Array[Dictionary] = []
	for entry: Dictionary in enemies:
		if not _living(entry) or from.distance_to(entry.body.position) > radius:
			continue
		if quality_mode and quality_runes != null and quality_runes.support.immune(entry):
			if quality_runes.support.targets_immune(quality_runes, runtime.skill_id):
				candidates.append(entry)
		elif not bool(entry.get("boss", false)):
			candidates.append(entry)
	if candidates.is_empty():
		return
	var direction := facing.normalized()
	var best_count := -1
	var best_distance := INF
	for candidate: Dictionary in candidates:
		var point: Vector2 = candidate.body.position
		var aim := from.direction_to(point)
		if aim.is_zero_approx():
			aim = facing.normalized()
		var count := 0
		for entry in candidates:
			if _inside_wind_cone(from, aim, entry.body.position, half_angle):
				count += 1
		var distance := from.distance_squared_to(point)
		if count > best_count or (count == best_count and distance < best_distance):
			direction = aim
			best_count = count
			best_distance = distance
	var secondary := nearest_enemy(from, radius, candidates.filter(func(e): return not _inside_wind_cone(from, direction, e.body.position, half_angle))) if split else {}
	if not _begin_cast(runtime):
		return
	var displaced: Array[Dictionary] = []
	var generation := _battle_generation
	var push := float(runtime.value("push_units")) * SKILLS.UNIT * (split_ratio() if split else 1.0)
	var pushed := {}
	for index in (split_rays() if split else 1):
		var side := split_side(index) if split else 0
		var angle := direction.rotated(float(index) * half_angle)
		if index == 1 and not secondary.is_empty():
			angle = from.direction_to(secondary.body.position)
		_emit_fx(runtime, "impact", from, from + angle * radius, {
			"direction": angle, "radius": radius, "half_angle": half_angle * (.65 if split else 1.0), "split_side": side})
		for entry in candidates:
			if not _living(entry):
				continue
			var body: Node2D = entry.body
			if pushed.has(body) or not _inside_wind_cone(from, angle, body.position, half_angle * (.65 if split else 1.0)):
				continue
			pushed[body] = true
			if not quality_mode and (bool(entry.get("anchored", false)) or bool(entry.get("rewinding", false))):
				continue
			var away := from.direction_to(body.position)
			if away.is_zero_approx():
				away = angle
			if quality_mode:
				var in_extended_area := from.distance_to(body.position) > runtime.range_px()
				if displaced.size() < 5 and quality_move(runtime, _family_cast, entry, away * 1.3 * SKILLS.UNIT) > 0.0:
					if in_extended_area:
						stat_trigger(runtime, "area_up", _family_cast)
					displaced.append(entry)
				continue
			var displacement := away * push * (.5 if bool(entry.get("elite", false)) else 1.0)
			var desired := body.position + displacement
			var clipped := combo_rules.clip({"clip_segment":_path_check, "bounds":bounds}, body.position, desired)
			displacement = _clamp_to_bounds(clipped, bounds) - body.position
			var impact := body.position
			if body is CharacterBody2D:
				body.move_and_collide(displacement)
			else:
				body.position += displacement
			if not body.position.is_equal_approx(impact):
				basic_skill_hit.emit(entry, impact)
				if generation != _battle_generation:
					return
				displaced.append(entry)
	combo_rules.mark_nearest(runtime.skill_id, from, displaced)

func _inside_wind_cone(from: Vector2, direction: Vector2, point: Vector2, half_angle: float) -> bool:
	var toward := from.direction_to(point)
	return toward.is_zero_approx() or direction.dot(toward) >= cos(half_angle)

func _clamp_to_bounds(point: Vector2, bounds: Rect2) -> Vector2:
	return point.clamp(bounds.position, bounds.end) if bounds.has_area() else point

func _start_renewal_pool(runtime: SkillRuntime, at: Vector2, side: int, hits := {}) -> void:
	var duration := float(runtime.value("duration")) + zone_extension(runtime, _family_cast)
	_add_effect_state({
		"kind": "renewal_pool", "shared_hits": hits, "runtime": runtime, "pos": at, "left": duration, "duration": duration,
		"radius": runtime.radius_px() * stat_factor(runtime, "area_up", _family_cast) * (1.0 if side == 0 else ABILITIES.SPLIT_AREA_RATIO), "split_side": side,
		"next_tick": float(runtime.value("tick_interval")),
		"amount": float(runtime.value("heal")) * (1.0 if side == 0 else split_ratio()),
	}, "zone_start")

func _cast(runtime: SkillRuntime, from: Vector2, target: Dictionary, enemies: Array = []) -> void:
	if _supports_modifier(runtime, ABILITIES.ABILITY_SPLIT):
		_cast_split(runtime, from, target, enemies)
	else:
		_cast_branch(runtime, from, target)

func _cast_split(runtime: SkillRuntime, from: Vector2, target: Dictionary, enemies: Array) -> void:
	var point: Vector2 = target.body.position
	if runtime.behavior() == SKILLS.BEHAVIOR_BOUNCE:
		_spawn_projectile(runtime, from, target, "bounce_on_hit", split_ratio(), {"fork_count": split_rays()})
		return
	var direction := from.direction_to(point)
	var lateral := (Vector2.RIGHT if direction.is_zero_approx() else direction).orthogonal()
	var shared_hits := {}
	_emit_fx(runtime, "split_cast", from, point)
	var targets: Array = enemies.duplicate()
	var branch_target := target
	for index in split_rays():
		var side := split_side(index)
		var offset := lateral * SPLIT_LAUNCH_OFFSET * (float(index) - (split_rays() - 1) * .5)
		var landing: Vector2
		if branch_target.is_empty():
			branch_target = target
			landing = from + (point - from).rotated(.28 * side)
		else:
			landing = branch_target.body.position
		_cast_branch(runtime, from + offset, branch_target, {"split_side": side, "shared_hits": shared_hits,
			"ratio": split_ratio(), "split_offset": offset, "landing": landing, "split_index": index})
		targets.erase(branch_target)
		branch_target = _split_target(from, landing, runtime.range_px(), branch_target, targets)

func split_side(index: int) -> int:
	return index * 2 - split_rays() + 1 if split_rays() % 2 == 0 else [-2, 1, 2][index]

func _split_target(from: Vector2, point: Vector2, reach: float, first: Dictionary, enemies: Array) -> Dictionary:
	var closest := {}
	var best := 0.0
	for entry in enemies:
		if not _living(entry) or entry.body == first.body:
			continue
		var position: Vector2 = entry.body.position
		if from.distance_squared_to(position) > reach * reach:
			continue
		var distance := point.distance_squared_to(position)
		if distance > best and distance > 48.0 * 48.0 and absf(from.direction_to(point).angle_to(from.direction_to(position))) > .30:
			best = distance
			closest = entry
	return closest

func _cast_branch(runtime: SkillRuntime, from: Vector2, target: Dictionary, branch: Dictionary = {}) -> void:
	var point: Vector2 = branch.get("landing", target.body.position)
	var ratio := float(branch.get("ratio", 1.0))
	if runtime.skill_id in [BLAST_FLASK, BRITTLE_FLASK]:
		_launch_ground_flask(runtime, from, point, branch)
		return
	var behavior := runtime.behavior()
	match behavior:
		SKILLS.BEHAVIOR_CRYSTAL:
			var direction := from.direction_to(point)
			var radius := 42.0 * _branch_area_ratio(branch) * stat_factor(runtime, "area_up", _family_cast)
			var count := int(runtime.value("count", 5))
			if branch.has("split_side"):
				count = maxi(1, ceili(float(count - int(branch.split_index)) / split_rays()))
			# Active states advance back to front. Keep landings in order even on a long frame.
			for index in range(count - 1, -1, -1):
				_add_active({"kind":"delayed_hit", "runtime":runtime, "left":float(runtime.value("step_delay", .06)) * index,
					"pos":from + direction * (58.0 + index * 46.0), "radius":radius, "ratio":ratio,
					"secondary":false, "step":index,
					"direction":direction, "split_side":int(branch.get("split_side", 0))})
		SKILLS.BEHAVIOR_NEEDLE:
			_spawn_needles(runtime, target, ratio, branch)
		SKILLS.BEHAVIOR_POOL, SKILLS.BEHAVIOR_MIST:
			_spawn_projectile(runtime, from, target, "zone_on_hit", ratio, branch)
		SKILLS.BEHAVIOR_PULL:
			_spawn_projectile(runtime, from, target, "pull_on_hit", ratio, branch)
		SKILLS.BEHAVIOR_BOTTLE:
			_spawn_projectile(runtime, from, target, "blast_on_hit", ratio, branch)
		SKILLS.BEHAVIOR_BOUNCE:
			_spawn_projectile(runtime, from, target, "bounce_on_hit", ratio, branch)
		SKILLS.BEHAVIOR_GEL:
			_spawn_projectile(runtime, from, target, "gel_on_hit", ratio, branch)

func _branch_area_ratio(state: Dictionary) -> float:
	return ABILITIES.SPLIT_AREA_RATIO if int(state.get("split_side", 0)) != 0 else 1.0

func _supports_modifier(runtime: SkillRuntime, modifier: String) -> bool:
	if quality_mode:
		return modifier in ["pierce", "reversal"] and rune_rank(runtime.skill_id, modifier) > 0
	return has_rune(StringName(modifier)) and ABILITIES.supports(modifier, runtime.skill_id)

func _apply_brittle_mark(runtime: SkillRuntime, target: Dictionary, branch: Dictionary, duration_scale := 1.0) -> void:
	if not _living(target):
		return
	var body_id: int = target.body.get_instance_id()
	var duration := float(runtime.value("duration")) * duration_scale
	var cast: Dictionary = branch.get("family_cast", _family_cast)
	var vulnerability := float(runtime.value("vulnerability")) * resonance_factor(runtime,"vulnerability",cast)
	if quality_mode and duration_scale == 1.0:
		var wave: Dictionary = quality_runes.wave(int(cast.get("serial", 0))) if quality_runes != null else cast
		if not wave.has("brittle"):
			var cap_cast := cast.duplicate(false)
			cap_cast.power_factor = 1.0
			wave.brittle = {"remaining":26.0 * float(runtime.value("power")) * float(cast.get("power_factor", 1.0)), "cast":cap_cast}
		branch.brittle = wave.brittle
		if _family_cast.get("_split", false):
			duration *= 0.7
		if quality_runes != null:
			quality_runes.support.status(quality_runes, runtime.skill_id, int(cast.get("serial", 0)), target, "brittle", duration, 0.0,
				{"runtime":runtime, "branch":branch})
	var existing: Dictionary = brittle_marks.get(body_id, {})
	if not existing.is_empty():
		if quality_mode:
			existing.brittle = branch.brittle
			existing.erase("opened")
		existing.left = maxf(float(existing.left), duration)
		existing.vulnerability = maxf(float(existing.vulnerability), vulnerability)
		if duration_scale == 1.0:
			resonance_event(runtime, cast, "vulnerable", duration, target)
			basic_skill_hit.emit(target, target.body.position)
		return
	var point: Vector2 = target.body.position
	var mark := {
		"kind": "brittle_mark", "runtime": runtime, "target": target, "pos": point,
		"left": duration, "vulnerability": vulnerability, "split_side": int(branch.split_side),
		"finished": false,
	}
	if quality_mode:
		mark.brittle = branch.brittle
	brittle_marks[body_id] = mark
	_emit_state_fx(mark, "mark_start", point, point)
	if duration_scale == 1.0:
		resonance_event(runtime, cast, "vulnerable", duration, target)
		basic_skill_hit.emit(target, point)

func _update_brittle_marks(delta: float, enemies: Array) -> void:
	for body_id: int in brittle_marks.keys():
		var mark: Dictionary = brittle_marks[body_id]
		var target: Dictionary = mark.target
		mark.left = float(mark.left) - delta
		if mark.left <= 0.0 or not _living(target) or not enemies.has(target):
			_discard_brittle_mark(body_id)
		else:
			mark.pos = target.body.position

func _discard_brittle_mark(body_id: int) -> void:
	var mark: Dictionary = brittle_marks.get(body_id, {})
	if not mark.is_empty():
		brittle_marks.erase(body_id)
		mark.finished = true

func discard_brittle_mark(entry: Dictionary) -> void:
	if is_instance_valid(entry.get("body")):
		_discard_brittle_mark(entry.body.get_instance_id())

# 单一受伤入口读取倍率，命中和持续伤害都不会消耗脆弱。
func brittle_damage_multiplier(entry: Dictionary) -> float:
	if not _living(entry):
		return 1.0
	var mark: Dictionary = brittle_marks.get(entry.body.get_instance_id(), {})
	return 1.0 + float(mark.get("vulnerability", 0.0))

func quality_vulnerable_damage(entry: Dictionary, damage: float) -> float:
	if entry.get("_quality_reaction_hit", false):
		return damage
	if not quality_mode or not _living(entry):
		return damage * brittle_damage_multiplier(entry)
	var mark: Dictionary = brittle_marks.get(entry.body.get_instance_id(), {})
	if mark.is_empty() or not mark.has("brittle"):
		return damage
	var cap: Dictionary = mark.brittle
	var rt: SkillRuntime = mark.runtime
	var raw := minf(damage * float(mark.vulnerability), float(cap.remaining))
	var result := quality_amount(rt, cap.cast, raw, 1.0)
	var gain := clampf(float(entry.hp) - damage, 0.0, float(result.total))
	if resonance != null and cap.cast.has("res_stat_receipt"):
		var normal_ratio := float(mark.vulnerability)/resonance_factor(rt,"vulnerability",cap.cast)
		var base_gain := minf(damage*normal_ratio,float(cap.remaining))*float(cap.cast.get("power_factor",1.0))
		resonance.stat_receipt(String(rt.skill_id),cap.cast,"vulnerability",gain,base_gain)
	cap.remaining = maxf(0.0, float(cap.remaining) - minf(raw, gain))
	quality_receipt(rt, cap.cast, result, gain, 1.0, "damage")
	if gain > 0.0 and not mark.get("opened", false):
		mark.opened = true
		_show_contact(rt, "brittle_open", entry.body.position, entry.body.position)
	if float(cap.remaining) <= 0.0001:
		for key in brittle_marks.keys():
			if is_same(brittle_marks[key].get("brittle"), cap):
				_discard_brittle_mark(key)
	return damage + gain

func _launch_ground_flask(runtime: SkillRuntime, from: Vector2, landing: Vector2, branch: Dictionary) -> void:
	# 只在范围内选中活目标时出手。药瓶瞄准地面，出手后不再依赖怪物节点。
	var state := {
		"kind": "blast_flask",
		"runtime": runtime,
		"pos": from,
		"origin": from,
		"landing": landing,
		"direction": from.direction_to(landing),
		"radius": runtime.radius_px() * _branch_area_ratio(branch) * stat_factor(runtime, "area_up", _family_cast),
		"ratio": float(branch.get("ratio", 1.0)),
		"split_side": int(branch.get("split_side", 0)),
		"speed": maxf(1.0, float(runtime.config.get("speed", 310.0))) * stat_factor(runtime, "shot_speed", _family_cast),
		"finished": false,
	}
	_add_active(state)
	_emit_fx(runtime, "cast" if runtime.skill_id == BLAST_FLASK else "flight", from, landing, state)

func _spawn_projectile(runtime: SkillRuntime, from: Vector2, target: Dictionary, impact: String,
		ratio := 1.0, branch: Dictionary = {}) -> void:
	if not _living(target):
		return
	var point: Vector2 = target.body.position
	var speed := maxf(1.0, float(runtime.config.get("speed", 420.0)))
	var flight_factor := stat_factor(runtime, "shot_speed", _family_cast)
	var state := _projectile_state(runtime, from, target, point, ratio, speed * flight_factor)
	state.impact = impact
	state.left = maxf(.35, runtime.range_px() * stat_factor(runtime, "cast_range", _family_cast) / speed + .25) / flight_factor
	if impact in ["zone_on_hit", "pull_on_hit", "blast_on_hit"]:
		# 药剂和引力石在出手时锁定地面，目标消失不会中断落地。
		point = branch.get("landing", point)
		state.origin = from
		state.landing = point
		state.direction = from.direction_to(point)
		state.radius = runtime.radius_px() * _branch_area_ratio(branch) * stat_factor(runtime, "area_up", _family_cast)
	state.split_side = int(branch.get("split_side", 0))
	state.cast = branch.get("cast", {})
	state.fork_count = branch.get("fork_count", 1)
	state.shared_hits = branch.get("shared_hits", {})
	_add_active(state)
	_emit_state_fx(state, "flight", from, point)

func _spawn_needles(runtime: SkillRuntime, target: Dictionary, ratio := 1.0, branch: Dictionary = {}) -> void:
	branch = branch.duplicate()
	branch.cast = {}
	for index in int(runtime.value("count", 3)):
		var launch_delay := float(runtime.value("interval", .12)) * index
		_add_active({"kind":"delayed_projectile", "runtime":runtime, "left":launch_delay,
			"target":target, "ratio":ratio, "branch":branch})

func _update_active(delta: float, player_pos: Vector2, enemies: Array, apply_hit: Callable,
		context: Dictionary = {}) -> void:
	var generation := _battle_generation
	_update_brittle_marks(delta, enemies)
	for index in range(active.size() - 1, -1, -1):
		var state := active[index]
		_family_cast = state.get("family_cast", {})
		if quality_mode and quality_runes!=null and quality_runes.paths.waiting(quality_runes,state):
			continue
		var finished := false
		if state.has("follow_offset"):
			var next := player_pos + Vector2(state.follow_offset)
			var before: Vector2 = state.pos
			var returning := state.has("trap_hold")
			if state.has("traces") and quality_runes != null:
				quality_runes.support.move_area(quality_runes, state, next)
			else:
				state.pos = next
			if not returning:
				_family_cast.follow_distance = float(_family_cast.get("follow_distance", 0.0)) + before.distance_to(state.pos)
		match "orbit_end" if state.has("orbit_contact") else String(state.kind):
			"orbit_end":
				finished = true
				if not state.orbit_contact.is_empty():
					var rt: SkillRuntime = state.runtime
					var gel: bool = state.get("impact","") == "gel_on_hit"
					_hit(rt,state.orbit_contact,apply_hit,1.0,
							float(rt.value("slow",.3)) if gel else 0.0,
							float(rt.value("slow_duration",2.0)) if gel else 0.0)
			"quality_repeat":
				state.left -= delta
				if state.left <= 0.0:
					finished = QUALITY_CASTS.repeat_cast(self, state, player_pos, enemies, context)

			"quality_skill":
				finished = QUALITY_CASTS.advance(self, state, delta, player_pos, enemies, apply_hit, context)
			"simple_family":
				finished = SIMPLE_FAMILY.advance(self, state, delta, enemies, apply_hit, context)
			"expanded":
				finished = expanded.advance(self, state, delta, player_pos, enemies, apply_hit, context)
			"extension_toss":
				finished = _advance_extension_toss(state, delta, enemies, apply_hit)
			"oil_trail":
				finished = _advance_oil_trail(state, delta, player_pos, context.get("bounds", Rect2()))
			"oil_patch":
				finished = _advance_oil_patch(state, delta, enemies, apply_hit)
			"mercury_ring":
				finished = _advance_mercury_ring(state, delta, enemies, apply_hit)
			"renewal_pool":
				finished = _advance_renewal_pool(state, delta, player_pos, context.get("heal", Callable()))
			"delayed_projectile":
				state.left = float(state.left) - delta
				if state.left <= 0.0:
					var runtime: SkillRuntime = state.runtime
					if _living(state.target) and player_pos.distance_to(state.target.body.position) <= runtime.range_px() * stat_factor(runtime, "cast_range", _family_cast):
						var branch: Dictionary = state.branch
						var origin: Vector2 = player_pos + (branch.get("split_offset", Vector2.ZERO) as Vector2)
						_spawn_projectile(runtime, origin, state.target, "needle_on_hit",
							float(state.ratio), branch)
					finished = true
			"delayed_hit":
				state.left = float(state.left) - delta
				if state.left <= 0.0:
					try_pull(state.runtime, _family_cast, state.pos, state.step)
					_emit_state_fx(state, "impact", state.pos, state.pos)
					_hit_area(state.runtime, state.pos, float(state.radius), enemies, apply_hit,
						float(state.ratio), 0.0, 0.0, not state.get("secondary", false), state.step)
					finished = true
			"blast_flask":
				var landing: Vector2 = state.landing
				state.pos = (state.pos as Vector2).move_toward(landing, float(state.speed) * delta)
				if state.pos.distance_to(landing) <= float(state.speed) * 0.12:
					try_pull(state.runtime, _family_cast, landing)
				if state.pos == landing:
					var runtime: SkillRuntime = state.runtime
					stat_trigger(runtime, "shot_speed", _family_cast)
					_emit_state_fx(state, "impact", landing, landing)
					if runtime.skill_id == BRITTLE_FLASK:
						for entry: Dictionary in enemies.duplicate():
							if _living(entry) and landing.distance_to(entry.body.position) <= float(state.radius):
								_apply_brittle_mark(runtime, entry, state)
								_area_receipt(runtime, landing.distance_to(entry.body.position), state.radius)
								if state.finished:
									return
					else:
						_hit_area(runtime, landing, float(state.radius), enemies, apply_hit, float(state.ratio))
					if state.finished:
						return
					echo_mark(runtime.skill_id, nearest_enemy(landing, float(state.radius), enemies))
					finished = true
			"projectile":
				if state.has("rune_flight"):
					finished = _advance_rune_flight(state, delta, enemies, apply_hit)
				else:
					finished = _advance_projectile(state, delta, enemies, apply_hit)
			"zone":
				var step := minf(delta, maxf(0.0, float(state.left)))
				state.left = maxf(0.0, float(state.left) - step)
				state.tick_left = float(state.tick_left) - step
				var mist: bool = state.runtime.behavior() == SKILLS.BEHAVIOR_MIST
				if mist and step > 0.0:
					_catch_mist(state, enemies)
					if state.finished:
						return
				while state.tick_left <= 0.00001:
					var tick_at := combat_clock - delta + step + float(state.tick_left)
					var age := float(state.duration) - float(state.left) + float(state.tick_left)
					state.tick_left += .5
					_emit_state_fx(state, "zone_tick", state.pos, state.pos)
					if mist:
						continue # Vapour pulses are visual only.
					var in_zone: Array[Dictionary] = []
					for e: Dictionary in enemies:
						if _living(e) and _zone_distance(state, e.body.position) <= state.radius:
							in_zone.append(e)
					var divisor := maxi(1, mini(3, in_zone.size())) if quality_mode else 1
					if quality_mode:
						_family_cast.share = float(divisor) / maxi(1,in_zone.size())
						in_zone.sort_custom(func(a,b): return state.pos.distance_squared_to(a.body.position) < state.pos.distance_squared_to(b.body.position))
					for entry: Dictionary in in_zone:
						if not _living(entry) or _zone_distance(state, entry.body.position) > state.radius:
							continue
						var id: int = entry.body.get_instance_id()
						if tick_at + .00001 >= float(state.shared_hits.get(id, 0.0)):
							state.shared_hits[id] = tick_at + .5
							var distance: float = _zone_distance(state, entry.body.position)
							if _hit(state.runtime, entry, apply_hit, float(state.ratio) / divisor) > 0.0:
								_zone_receipt(state, distance, age)
							if state.finished:
								return
				if state.left <= 0.0:
					finished = true
			"pull":
				state.left = float(state.left) - delta
				# 两份引力各用一半牵引，重叠时不会把同一目标拉得比原版更快。
				if not state.get("echo_marked", false):
					var victim := nearest_enemy(state.pos, float(state.radius), enemies.filter(func(e): return not e.get("anchored", false) and not e.get("rewinding", false)))
					if not victim.is_empty():
						echo_mark(state.runtime.skill_id, victim)
						state.echo_marked = true
				var strength := 0.5 if int(state.get("split_side", 0)) != 0 else 1.0
				if quality_mode and not state.has("pull_targets"):
					state.pull_targets = []
					state.travel = {}
					state.unused = {}
					state.natural = float(state.runtime.value("duration", 2.4))
					state.extension = zone_extension(state.runtime,_family_cast)
					state.pull_time = maxf(.001,float(state.duration)-float(state.get("final_hold",0.0))-float(state.extension))
					state.pull_claims = quality_runes.wave(int(_family_cast.get("serial", 0))).get_or_add("pull_claims", {}) if quality_runes != null else {}
				var remaining: float = state.left - float(state.get("final_hold", 0.0))
				for entry in enemies:
					if _living(entry) and (quality_mode or (not bool(entry.get("anchored", false)) and not bool(entry.get("rewinding", false)))) \
							and _zone_distance(state, entry.body.position) <= float(state.radius):
						if quality_mode:
							if remaining + delta <= 0.0:
								continue
							var to_center := Vector2(state.pos) - Vector2(entry.body.position)
							if quality_runes != null and quality_runes.support.immune(entry):
								quality_move(state.runtime, _family_cast, entry, to_center)
								continue
							var id: int = entry.body.get_instance_id()
							if not state.pull_claims.has(id) and state.pull_claims.size() < 4:
								state.pull_claims[id] = true
								state.pull_targets.append(entry)
							if state.pull_targets.has(entry):
								# Keep the original pull intact. Only the added duration pays the
								# lighter continuation, never the stationary end of a following zone.
								var active_step := clampf(remaining+delta,0.0,delta)
								var tail := clampf(float(state.extension)-maxf(remaining,0.0),0.0,active_step)
								var step := SKILLS.UNIT * ((active_step-tail)*float(state.natural)/float(state.pull_time)+tail*0.2)
								var moved := quality_move(state.runtime, _family_cast, entry, to_center.limit_length(step), to_center.length())
								if tail > 0.0 and moved > 0.0:
									stat_trigger(state.runtime,"zone_time",_family_cast)
								state.travel[id] = float(state.travel.get(id, 0.0)) + moved
								var distance := quality_amount(state.runtime, _family_cast,
									step * float(state.runtime.value("power", 1.0)), 4.0, 1.0, "push_distance")
								state.unused[id] = float(state.unused.get(id, 0.0)) + maxf(0.0, minf(distance.total, to_center.length()) - moved)
						else:
							entry.body.position = entry.body.position.lerp(state.pos, minf(.12, delta * .55) * strength)
				if quality_mode and remaining <= 0.0 and not state.get("pinned", false) and quality_runes != null:
					state.pinned = true
					for e in state.pull_targets:
						if _living(e):
							var id: int = e.body.get_instance_id()
							quality_runes.support.on_displace(quality_runes, state.runtime.skill_id, e,
								state.travel.get(id, 0.0), int(_family_cast.get("serial", 0)), state.unused.get(id, 0.0))
				if state.left <= 0.0:
					finished = true
		if generation != _battle_generation or state.get("finished", false):
			# 战斗回调可能结束整个场景并清空状态。
			return
		if finished:
			state.finished = true
			active.remove_at(index)
			if projectile_pool and state.has("_pool_owner"):
				projectile_pool.release_shot(state)
		else:
			active[index] = state

func _advance_extension_toss(state: Dictionary, delta: float, enemies: Array, apply_hit: Callable) -> bool:
	var target: Dictionary = state.target
	var frost := bool(state.frost)
	if not frost and (not _living(target) or not enemies.has(target)):
		return true
	var landing: Vector2 = state.landing if frost else target.body.position
	var runtime: SkillRuntime = state.runtime
	state.left = maxf(0.0, float(state.left) - delta)
	var progress := 1.0 - float(state.left) / float(state.duration)
	var origin: Vector2 = state.origin
	state.pos = origin.lerp(landing, progress)
	state.direction = origin.direction_to(landing)
	state.flight_height = 4.0 * float(runtime.value("flight_height")) * progress * (1.0 - progress)
	if state.left <= 0.12:
		try_pull(runtime, _family_cast, landing)
	if float(state.left) > 0.00001:
		return false
	stat_trigger(runtime, "shot_speed", _family_cast)
	_emit_state_fx(state, "impact", landing, landing)
	if frost:
		var duration := float(runtime.value("duration")) * float(state.ratio)
		var frozen := 0
		for entry: Dictionary in enemies.duplicate():
			if not _living(entry) or (not quality_mode and (bool(entry.get("boss", false)) or bool(entry.get("elite", false)))):
				continue
			if landing.distance_to(entry.body.position) <= float(state.radius):
				var previous_freeze := float(entry.get("freeze_left", 0.0))
				if quality_mode:
					if frozen >= 2:
						break
					quality_freeze(runtime, _family_cast, entry, duration)
					if float(entry.get("freeze_left", 0.0)) <= 0.0:
						continue
					if float(entry.freeze_left) > previous_freeze:
						_area_receipt(runtime, landing.distance_to(entry.body.position), state.radius)
					frozen += 1
				else:
					entry.freeze_left = maxf(duration, previous_freeze)
				if float(entry.freeze_left) > previous_freeze:
					_emit_fx(runtime, "freeze_start", landing, entry.body.position, {
						"radius": 24.0, "duration": entry.freeze_left, "freeze_target": entry, "split_side": state.split_side,
					})
				basic_skill_hit.emit(entry, entry.body.position)
				if state.finished:
					return true
	else:
		_hit(runtime, target, apply_hit, float(state.ratio))
		if state.finished:
			return true
		_apply_ability(runtime, landing, enemies, apply_hit, target, state)
	return true

func _advance_oil_trail(state: Dictionary, delta: float, player_pos: Vector2, bounds: Rect2) -> bool:
	var runtime: SkillRuntime = state.runtime
	var origin: Vector2 = state.pos
	var end := origin.lerp(player_pos, minf(1.0, float(state.left) / maxf(delta, .00001)))
	var distance := origin.distance_to(end)
	var direction := origin.direction_to(end)
	var spacing := float(runtime.value("spacing"))
	var traveled := spacing - float(state.sample_distance)
	var lanes := int(state.lanes)
	# 跳转不生成跨场景或跨瞬移位置的油路。
	if distance <= SKILLS.UNIT * 2.0:
		while traveled <= distance:
			for index in lanes:
				var side := split_side(index) if lanes > 1 else 0
				var offset := (float(index) - (lanes - 1) * .5) * SPLIT_LAUNCH_OFFSET * 2.0
				var point := origin + direction * traveled + direction.orthogonal() * offset
				if not bounds.has_area() or bounds.has_point(point):
					var lanes_fx: Dictionary = state.get_or_add("oil_paths",{})
					_start_oil_patch(runtime, point, side, state.lane_hits, lanes_fx.get_or_add(index,{}))
			traveled += spacing
		state.sample_distance = spacing - (traveled - distance)
	else:
		state.sample_distance = 0.0
		state.erase("oil_paths")
	state.pos = player_pos
	state.left = float(state.left) - delta
	return float(state.left) <= 0.00001

func _start_oil_patch(runtime: SkillRuntime, at: Vector2, side: int, lane_hits: Dictionary, oil_path := {}) -> void:
	var duration := float(runtime.value("duration")) + zone_extension(runtime, _family_cast)
	_add_effect_state({
		"kind": "oil_patch", "runtime": runtime, "pos": at, "left": duration, "duration": duration,
		"radius": runtime.radius_px() * stat_factor(runtime, "area_up", _family_cast) * (1.0 if side == 0 else ABILITIES.SPLIT_AREA_RATIO),
		"ratio": 1.0 if side == 0 else split_ratio(), "split_side": side,
		"next_tick": float(runtime.value("tick_interval")), "lane_hits": lane_hits, "oil_path":oil_path,
	}, "zone_start")

func _advance_oil_patch(state: Dictionary, delta: float, enemies: Array, apply_hit: Callable) -> bool:
	var runtime: SkillRuntime = state.runtime
	var interval := float(runtime.value("tick_interval"))
	var step := minf(delta, float(state.left))
	state.left = maxf(0.0, float(state.left) - step)
	var elapsed := float(state.duration) - float(state.left)
	while elapsed + 0.00001 >= float(state.next_tick):
		var age := float(state.next_tick)
		var tick_at := combat_clock - delta + step - (elapsed - age)
		state.next_tick = float(state.next_tick) + interval
		var point: Vector2 = state.pos
		var footprint := _circle_snapshot(enemies, point, float(state.radius))
		var flared := false
		var divisor := maxi(1,mini(3,footprint.size())) if quality_mode else 1
		if quality_mode:
			_family_cast.share = float(divisor) / maxi(1,footprint.size())
		for entry: Dictionary in footprint:
			if not _living(entry) or point.distance_to(entry.body.position) > float(state.radius):
				continue
			var id: int = entry.body.get_instance_id()
			if tick_at + 0.00001 >= float(state.lane_hits.get(id, 0.0)):
				state.lane_hits[id] = tick_at + interval
				var distance := point.distance_to(entry.body.position)
				if _hit(runtime, entry, apply_hit, float(state.ratio) / divisor) > 0.0:
					_zone_receipt(state, distance, age)
					if not flared and not state.finished:
						flared = true
						_emit_state_fx(state, "oil_flare", point, point)
				if state.finished:
					return true
	return float(state.left) <= 0.00001

# A bottle catches each enemy on first contact, even between the visual pulses.
# The split branches of the same throw share this set, independent casts do not.
func _catch_mist(zone: Dictionary, enemies: Array) -> void:
	var radius_sq := float(zone.radius) * float(zone.radius)
	# A trial reaction can kill the target and remove it from the live array.
	for enemy: Dictionary in enemies.duplicate() if mist_contact.has_connections() else enemies:
		if not _living(enemy) or (not quality_mode and enemy.get("slow_immune", false)):
			continue
		var distance_sq := pow(_zone_distance(zone, enemy.body.position), 2.0)
		if distance_sq > radius_sq:
			continue
		var id: int = enemy.body.get_instance_id()
		if zone.shared_hits.has(id):
			continue
		zone.shared_hits[id] = true
		quality_slow(zone.runtime, zone.family_cast, enemy, zone.slow, zone.slow_duration)
		if zone.finished:
			return
		# Immunity blocks control credit, not reagent contact. shared_hits still deduplicates split casts.
		if not _slow_immune(enemy):
			_zone_receipt(zone, sqrt(distance_sq), float(zone.duration) - float(zone.left))
		if quality_mode and zone.runtime.skill_id == &"sk_mist_flask":
			mist_contact.emit(enemy)
			if zone.finished:
				return

func _advance_mercury_ring(state: Dictionary, delta: float, enemies: Array, apply_hit: Callable) -> bool:
	if float(state.delay) > 0.0:
		state.delay = float(state.delay) - delta
		if float(state.delay) > 0.00001:
			return false
		delta = maxf(0.0, -float(state.delay))
		state.delay = 0.0
		_emit_state_fx(state, "zone_start", state.pos, state.pos)
	var previous := float(state.current_radius)
	var radius := float(state.radius)
	var current := minf(radius, previous + float(state.speed) * delta)
	state.previous_radius = previous
	state.current_radius = current
	var point: Vector2 = state.pos
	var struck := []
	if quality_mode and not state.has("group"):
		var count := 0
		for e: Dictionary in enemies:
			if _living(e) and point.distance_to(e.body.position) <= radius:
				count += 1
		state.group = count
	var divisor := maxi(1,mini(3,int(state.get("group",1))))
	if quality_mode:
		_family_cast.share = float(divisor) / maxi(1,int(state.group))
	for entry: Dictionary in enemies.duplicate():
		if not _living(entry):
			continue
		var distance := point.distance_to(entry.body.position)
		if distance < previous or distance > current:
			continue
		var id: int = entry.body.get_instance_id()
		if not state.hit.has(id):
			state.hit[id] = true
			var contact: Vector2 = entry.body.position
			if _hit(state.runtime, entry, apply_hit, float(state.ratio) / divisor) > 0.0:
				_area_receipt(state.runtime, distance, radius)
				# The wake itself is continuous. Throw up droplets only on a paid
				# contact, with a cap for very dense packs.
				if not state.finished and int(state.get("splashes", 0)) < 5:
					state.splashes = int(state.get("splashes", 0)) + 1
					_emit_fx(state.runtime, "ring_hit", point, contact, {"split_side":state.split_side})
			if state.finished:
				return true
			struck.append(entry)
	if not state.get("echo_marked", false):
		var nearest := nearest_enemy(point, radius, struck)
		if not nearest.is_empty():
			echo_mark(state.runtime.skill_id, nearest)
			state.echo_marked = true
	return current >= radius

func _advance_renewal_pool(state: Dictionary, delta: float, player_pos: Vector2, heal: Callable) -> bool:
	var runtime: SkillRuntime = state.runtime
	var step := minf(delta, float(state.left))
	state.left = maxf(0.0, float(state.left) - step)
	var elapsed := float(state.duration) - float(state.left)
	var point: Vector2 = state.pos
	var interval := float(runtime.value("tick_interval"))
	while elapsed + 0.00001 >= float(state.next_tick):
		var age := float(state.next_tick)
		var tick_at := combat_clock - delta + step - (elapsed - age)
		state.next_tick = float(state.next_tick) + interval
		if heal.is_valid() and _zone_distance(state, player_pos) <= float(state.radius) and tick_at >= float(state.shared_hits.get("next", 0.0)) - .00001:
			state.shared_hits.next = tick_at + interval
			var recovered := quality_heal(runtime, float(state.amount), heal, _family_cast)
			if state.finished:
				return true
			if recovered > 0.0:
				_zone_receipt(state, point.distance_to(player_pos), age)
				_emit_state_fx(state, "heal", point, player_pos)
	return float(state.left) <= 0.00001

func _area_receipt(runtime: SkillRuntime, distance: float, radius: float) -> void:
	if resonance != null and _family_cast.has("res_stat_receipt"):
		var resonance_scale := resonance_factor(runtime,"area_up",_family_cast)
		if resonance_scale>1.0 and distance>radius/resonance_scale and distance<=radius:
			resonance.fringe_receipt(String(runtime.skill_id),_family_cast,"area_up")
	var factor := stat_factor(runtime, "area_up", _family_cast)
	if factor > 1.0 and distance > radius / factor:
		stat_trigger(runtime, "area_up", _family_cast)

func _zone_receipt(state: Dictionary, distance: float, age: float) -> void:
	_area_receipt(state.runtime, distance, state.radius)
	if age > float(state.runtime.value("duration")) + 0.00001:
		stat_trigger(state.runtime, "zone_time", _family_cast)

func _advance_projectile(state: Dictionary, delta: float, enemies: Array, apply_hit: Callable) -> bool:
	var ground := state.has("landing")
	var flight_step := delta if ground else minf(delta, maxf(0.0, float(state.left)))
	state.left -= delta
	if not ground and (not _living(state.target) or not enemies.has(state.target)):
		return true
	var goal: Vector2 = state.landing if ground else state.target.body.position
	var old: Vector2 = state.pos
	var dir := old.direction_to(goal)
	if not dir.is_zero_approx():
		state.direction = dir
	elif state.direction.is_zero_approx():
		state.direction = Vector2.RIGHT
	state.pos = old.move_toward(goal, float(state.speed) * flight_step)
	var tolerance := 0.0 if ground else 18.0
	if state.pos.distance_to(goal) <= tolerance + 0.12 * float(state.speed):
		try_pull(state.runtime, _family_cast, goal)
	if state.pos.distance_to(goal) <= tolerance:
		stat_trigger(state.runtime, "shot_speed", _family_cast)
		var contact := goal
		if _supports_modifier(state.runtime, ABILITIES.ABILITY_PIERCE):
			contact = state.pos
		_resolve_projectile(state, contact, enemies, apply_hit)
		return state.finished or not state.has("rune_flight")
	return not ground and state.left <= 0.0

func _flight_clip(from: Vector2, to: Vector2) -> Vector2:
	# The live field supplies this exact first branch of combo_rules.clip().
	# Preserve bounds-only clipping for simulations with no segment callback.
	if _path_check.is_valid():
		return _path_check.call(from, to)
	return combo_rules.clip({"bounds":_bounds}, from, to)

func _advance_rune_flight(state: Dictionary, delta: float, enemies: Array, apply_hit: Callable) -> bool:
	if state.rune_flight == "bounce":
		return _advance_rune_bounce(state, delta, enemies, apply_hit)
	var start: Vector2 = state.pos
	var goal: Vector2 = state.end
	var intended := start.move_toward(goal, float(state.speed) * delta)
	var end := _flight_clip(start, intended)
	state.pos = end
	if not state.hit_secondary and not start.is_equal_approx(end):
		var closest := {}
		var first_distance := INF
		for enemy: Dictionary in enemies:
			if enemy == state.target or not _living(enemy):
				continue
			var point: Vector2 = enemy.body.position
			var offset: Vector2 = point - start
			var along: float = offset.dot(state.direction)
			var lateral := absf(offset.cross(state.direction))
			var radius := _contact_radius(enemy.body) + 4.0
			if along <= 0.0 or lateral > radius:
				continue
			var distance := maxf(0.0, along - sqrt(maxf(0.0, radius * radius - lateral * lateral)))
			if distance <= start.distance_to(end) and distance < first_distance and _flight_clip(start, point).is_equal_approx(point):
				first_distance = distance
				closest = enemy
		if not closest.is_empty():
			state.hit_secondary = true
			_rune_hit(state, closest, start + state.direction * first_distance, apply_hit)
			if state.finished:
				return true
	return not end.is_equal_approx(intended) or end.is_equal_approx(goal)

func _advance_rune_bounce(state: Dictionary, delta: float, enemies: Array, apply_hit: Callable) -> bool:
	if not _living(state.target) or not enemies.has(state.target):
		return true
	var start: Vector2 = state.pos
	var goal: Vector2 = state.target.body.position
	var time_left := maxf(0.0, float(state.duration) - float(state.elapsed))
	state.elapsed += delta
	state.rune_progress = minf(1.0, float(state.elapsed) / float(state.duration))
	state.direction = start.direction_to(goal)
	var step := minf(float(state.speed) * delta, float(state.remaining))
	if time_left > delta:
		step = minf(step, start.distance_to(goal) * delta / time_left)
	var intended := start.move_toward(goal, step)
	var end := _flight_clip(start, intended)
	state.pos = end
	state.remaining = maxf(0.0, float(state.remaining) - start.distance_to(end))
	if not end.is_equal_approx(intended):
		return true
	if end.is_equal_approx(goal):
		if state.rune_progress < 1.0:
			return false
		var generation := _battle_generation
		state.hit_targets[state.target.body.get_instance_id()] = true
		_rune_hit(state, state.target, end, apply_hit)
		if generation == _battle_generation:
			_start_rune_bounce(state.runtime, end, enemies, state.hit_targets, int(state.jumps_left), float(state.ratio))
		return true
	return state.remaining <= .001

func _rune_hit(state: Dictionary, enemy: Dictionary, point: Vector2, apply_hit: Callable) -> void:
	var runtime: SkillRuntime = state.runtime
	var gel := runtime.behavior() == SKILLS.BEHAVIOR_GEL
	_emit_state_fx(state, "impact", point, point)
	_hit(runtime, enemy, apply_hit, state.ratio, float(runtime.value("slow")) if gel else 0.0,
		float(runtime.value("slow_duration")) if gel else 0.0, false)

func _resolve_projectile(state: Dictionary, point: Vector2, enemies: Array, apply_hit: Callable) -> void:
	var runtime: SkillRuntime = state.runtime
	var ratio := float(state.get("ratio", 1.0))
	var radius := float(state.get("radius", runtime.radius_px()))
	var side := int(state.get("split_side", 0))
	var impact_radius := radius * 0.62 if state.impact == "pull_on_hit" else radius
	_emit_fx(runtime, "impact", state.pos, point, state, impact_radius)
	match String(state.impact):
		"blast_on_hit": _hit_area(runtime, point, radius, enemies, apply_hit, ratio)
		"bounce_on_hit":
			_hit_projectile_chain(state, enemies, apply_hit, float(runtime.value("bounce_units", 3.2)) * SKILLS.UNIT)
		"pull_on_hit":
			_hit_area(runtime, point, impact_radius, enemies, apply_hit, ratio)
			if state.finished:
				return
			var lifetime := float(runtime.value("duration", 2.4)) + zone_extension(runtime, _family_cast)
			_add_effect_state({"kind":"pull", "runtime":runtime, "pos":point,
				"left":lifetime, "duration":lifetime, "radius":radius, "split_side":side}, "zone_start")
		"zone_on_hit":
			var duration := float(runtime.value("duration", 3.0)) + zone_extension(runtime, _family_cast)
			var zone := {"kind":"zone", "runtime":runtime, "shared_hits":state.shared_hits, "pos":point,
				"left":duration, "duration":duration, "tick_left":.5,
				"radius":radius, "ratio":ratio, "slow":float(runtime.value("slow", 0.0)),
				"slow_duration":float(runtime.value("slow_duration", 2.0)), "split_side":side}
			_add_effect_state(zone, "zone_start")
			if runtime.behavior() == SKILLS.BEHAVIOR_MIST:
				_catch_mist(zone, enemies)
				return
		"gel_on_hit":
			_hit(runtime, state.target, apply_hit, ratio, float(runtime.value("slow", .3)),
				float(runtime.value("slow_duration", 2.0)))
		"needle_on_hit":
			_hit(runtime, state.target, apply_hit, ratio)
	if state.finished:
		return
	if side == 0:
		if not quality_mode and _supports_modifier(runtime, ABILITIES.ABILITY_PIERCE):
			state.rune_flight = "pierce"
			state.hit_secondary = false
			state.end = state.pos + state.direction * PIERCE_RANGE
			state.ratio *= .9
			_emit_state_fx(state, "pierce_start", state.pos, state.end)
		else:
			_apply_ability(runtime, point, enemies, apply_hit, state.target, state.cast)

func _hit_projectile_chain(state: Dictionary, enemies: Array, apply_hit: Callable, reach: float) -> void:
	var runtime: SkillRuntime = state.runtime
	var used: Array = []
	var current: Dictionary = state.target
	var previous: Vector2 = state.pos
	var hit_order := []
	var origins: Array[Vector2] = []
	var forks := int(state.get("fork_count", 1))
	for turn in maxi(int(runtime.value("targets", 3)), forks + 1):
		if not _living(current):
			break
		var point: Vector2 = current.body.position
		used.append(current.body)
		hit_order.append(current)
		if turn > 0:
			_emit_state_fx(state, "hop", previous, point)
			if quality_mode:
				_family_cast.fx_origin = previous
		var scale := float(state.get("ratio", 1.0))
		if quality_mode:
			var stages := [19.0,12.0,7.0]
			scale *= float(stages[mini(turn,2)]) / float(stages[0])
		_hit(runtime, current, apply_hit, scale, 0.0, 0.0, true, -1.0, turn)
		if state.finished:
			return
		if turn == 0:
			for fork in forks - 1:
				origins.append(point)
		origins.append(point)
		previous = origins.pop_front()
		current = nearest_enemy(previous, reach, enemies, used)
		if current.is_empty() and not origins.is_empty():
			previous = origins.pop_front()
			current = nearest_enemy(previous, reach, enemies, used)
	for index in range(hit_order.size() - 1, -1, -1):
		if _living(hit_order[index]):
			echo_mark(runtime.skill_id, hit_order[index])
			break

# A step is a native strike, not a victim index, a frame or a rune-generated copy.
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
	var effective := raw * brittle_damage_multiplier(entry)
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
			_accent_contact(runtime, cast, body_id, point, actual >= hp_before)
		if quality_runes != null and actual > 0.0:
			stat_trigger(runtime, "damage_up", cast)
			quality_runes.after_hit(runtime.skill_id,entry,hp_before,effective,actual,serial,path_base,factor>0.0,step)
		quality_receipt(runtime, cast, result, actual, 1.0, "damage")
	if primary and not copy and generation == _battle_generation and (not has_receipt or float(receipt) > 0.0):
		if runtime.behavior() not in [SKILLS.BEHAVIOR_POOL, SKILLS.BEHAVIOR_MIST, SKILLS.BEHAVIOR_FIRE_OIL]:
			echo_hit(runtime.skill_id, entry)
		basic_skill_hit.emit(entry, point)
	return float(receipt) if has_receipt else 0.0

# A receipt owns the impact. Bound one dense burst without suppressing later pulses.
func _accent_contact(runtime: SkillRuntime, cast: Dictionary, body_id: int, point: Vector2, lethal: bool) -> void:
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
	_emit_fx(runtime, event, origin, point, {"fx_id":"quality_contact_fx", "attribute":runtime.base.attribute,
			"lash":runtime.skill_id == SIMPLE_FAMILY.WASH})

# Take a fresh ordered snapshot for each pulse. Damage callbacks may kill,
# move or recycle a later target, or enter another area skill recursively.
func _circle_snapshot(enemies: Array, at: Vector2, radius: float) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for entry: Dictionary in enemies:
		if _living(entry) and at.distance_to(entry.body.position) <= radius:
			result.append(entry)
	return result

func _hit_area(runtime: SkillRuntime, at: Vector2, radius: float, enemies: Array, apply_hit: Callable,
		ratio := 1.0, slow := 0.0, slow_duration := 0.0, primary := true, step := 0) -> void:
	var generation := _battle_generation
	var victims := _circle_snapshot(enemies, at, radius)
	var divisor := maxi(1, mini(victims.size(), 3)) if quality_mode else 1
	if quality_mode:
		_family_cast.share = float(divisor) / maxi(1, victims.size())
	for entry in victims:
		if _living(entry):
			var distance := at.distance_to(entry.body.position)
			if _hit(runtime, entry, apply_hit, ratio / divisor, slow, slow_duration, primary, -1.0, step) > 0.0 and primary:
				_area_receipt(runtime, distance, radius)
			if generation != _battle_generation:
				return

	if quality_mode:
		_family_cast.share = 1.0

func _apply_ability(runtime: SkillRuntime, at: Vector2, enemies: Array, apply_hit: Callable, primary_target: Dictionary, cast: Dictionary) -> void:
	if cast.get("used_primary", false):
		return
	var burst := has_rune(&"burst") and ABILITIES.supports(&"burst", runtime.skill_id)
	var bounce := has_rune(&"bounce") and ABILITIES.supports(&"bounce", runtime.skill_id)
	if not (burst or bounce):
		return
	cast.used_primary = true
	if burst:
		var nearby := enemies.duplicate()
		nearby.erase(primary_target)
		var radius := burst_radius()
		var generation := _battle_generation
		_emit_fx(runtime, "impact", at, at, {"fx_id":"sk_alchemy_burst", "radius":radius})
		_hit_area(runtime, at, radius, nearby, apply_hit, .30, 0.0, 0.0, false)
		if generation != _battle_generation:
			return
	if bounce:
		var hit_targets := {}
		var body := primary_target.get("body") as Node2D
		if is_instance_valid(body):
			hit_targets[body.get_instance_id()] = true
			at = body.position
		_start_rune_bounce(runtime, at, enemies, hit_targets, bounce_jumps(), .65 * damage_scale)

func _start_rune_bounce(runtime: SkillRuntime, at: Vector2, enemies: Array, hit_targets: Dictionary, jumps: int, ratio: float) -> void:
	if jumps <= 0:
		return
	var next := {}
	var best := BOUNCE_RANGE * BOUNCE_RANGE
	for entry: Dictionary in enemies:
		if not _living(entry) or hit_targets.has(entry.body.get_instance_id()):
			continue
		var point: Vector2 = entry.body.position
		var distance_sq := at.distance_squared_to(point)
		if distance_sq > best or (distance_sq == best and not next.is_empty()):
			continue
		if _flight_clip(at, point).is_equal_approx(point):
			next = entry
			best = distance_sq
	if next.is_empty():
		return
	var target: Vector2 = next.body.position
	var max_speed := float(runtime.value("speed", 540.0))
	var duration := maxf(.14, at.distance_to(target) / max_speed)
	var state := _projectile_state(runtime, at, next, target, ratio, max_speed)
	state.rune_flight = "bounce"
	state.remaining = BOUNCE_RANGE
	state.elapsed = 0.0
	state.duration = duration
	state.hit_targets = hit_targets
	state.jumps_left = jumps - 1
	state.rune_progress = 0.0
	_add_active(state)
	_emit_state_fx(state, "flight", at, target)

func _projectile_state(runtime: SkillRuntime, at: Vector2, target: Dictionary, point: Vector2, ratio: float, speed: float) -> Dictionary:
	var state: Dictionary = projectile_pool.acquire_shot() if projectile_pool else {}
	state.kind = "projectile"
	state.runtime = runtime
	state.pos = at
	state.target = target
	state.direction = at.direction_to(point)
	state.ratio = ratio
	state.speed = speed
	state.finished = false
	return state

func _add_effect_state(state: Dictionary, event_name: String) -> void:
	state.finished = false
	_add_active(state)
	_emit_state_fx(state, event_name, state.pos, state.pos)

func _emit_state_fx(state: Dictionary, event_name: String, from: Vector2, target: Vector2) -> void:
	_emit_fx(state.runtime, event_name, from, target, state)

func _emit_fx(runtime: SkillRuntime, event_name: String, from: Vector2, target: Vector2, state: Dictionary = {}, impact_radius := -1.0) -> void:
	if field == null or not field.has_method("play_skill_fx"): return
	var info := {"skill_id":state.get("fx_id", runtime.skill_id), "event":event_name,
		"from":from, "target":target, "color":state.get("fx_color", runtime.base.color),
		"radius":state.get("radius", runtime.radius_px()),
		"speed":float(state.get("speed", runtime.config.get("speed", 420.0))), "split_side":int(state.get("split_side", 0))}
	if not state.is_empty():
		info.state = state
	if impact_radius >= 0.0:
		info.impact_radius = impact_radius
	field.play_skill_fx(info)

func _clear_echo() -> void:
	if not echo.is_empty():
		echo.finished = true
		echo = {}

func echo_mark(source_id: StringName, entry: Dictionary) -> void:
	if not has_rune(&"echo") or not ABILITIES.supports(&"echo", source_id) or not _living(entry):
		return
	_clear_echo()
	echo = {"source": source_id, "target": entry, "until": combat_clock + 3.0,
		"pos":entry.body.position, "left":3.0, "finished":false}
	if is_instance_valid(field) and field.has_method("play_skill_fx"):
		field.play_skill_fx({"skill_id":"sk_alchemy_echo", "event":"mark_start", "state": echo, "from":entry.body.position,
			"target":entry.body.position, "color":Color("#94cafe"), "radius":22.0})

func echo_hit(source_id: StringName, entry: Dictionary) -> void:
	if not has_rune(&"echo") or echo.is_empty() or echo.target != entry or echo.source == source_id or combat_clock >= echo.until:
		return
	var source: StringName = echo.source
	_clear_echo()
	var runtime := runtime_for(source)
	if runtime != null:
		runtime.tick(1.0)
	elif chain_cooldowns.has(source):
		chain_cooldowns[source] = maxf(0.0, float(chain_cooldowns[source]) - 1.0)

func _contact_radius(body: Node2D) -> float:
	for child in body.get_children():
		if child is CollisionShape2D and not child.disabled and child.shape is CircleShape2D:
			return child.shape.radius * absf(child.global_scale.x)
	return 9.0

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

func densest_enemy(at: Vector2, reach: float, enemies: Array, cluster_radius := 96.0, neighbours: Array = []) -> Dictionary:
	var best := {}
	var best_score := -INF
	var population := enemies if neighbours.is_empty() else neighbours
	# Target selection is synchronous and read-only. Snapshot valid neighbour
	# positions once instead of re-reading every body for every candidate.
	var points := PackedVector2Array()
	for other in population:
		if _living(other):
			points.append(other.body.position)
	var denominator := maxf(reach, 1.0)
	for candidate in enemies:
		if not _living(candidate):
			continue
		var position: Vector2 = candidate.body.position
		var distance := position.distance_to(at)
		if distance > reach:
			continue
		var score := 0.0
		for point: Vector2 in points:
			if point.distance_to(position) <= cluster_radius:
				score += 1.0
		score -= distance / denominator * .15
		if score > best_score:
			best_score = score
			best = candidate
	return best

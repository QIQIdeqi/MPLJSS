extends RefCounted

const INDEPENDENT_MOVEMENT := preload("res://scripts/skills/skill_independent_movement.gd")
const FEATHER_DRAUGHT := &"sk_feather_draught"
const WIND_BOOTS := &"sk_wind_boots"
const RETURN_WIND := &"sk_return_wind_powder"
const DEW_TONIC := &"sk_dew_tonic"

var _skills: SkillManager
var _player: Node2D
var _play_fx: Callable
var independent: INDEPENDENT_MOVEMENT
var walk_speed_scale := 1.0
var _feather_charge := 0.0
var _feather_left := 0.0
var _feather_walk_scale := 1.0
var _return_left := 0.0
var _may_open_return := false
var _dew_charge := 0.0
var _dew_visual := {}
var _dash_visual := {}
var _return_visual := {}
var _dew_interrupted := false
var _quality_dash := {}
var _quality_feather := {}

func setup(skills: SkillManager, player: Node2D, play_fx: Callable) -> void:
	_skills = skills
	_player = player
	_play_fx = play_fx
	_player.set("track_dodge_motion", _on_dodge_motion)
	_player.set("resolve_gate_dodge", _take_gate)

func clear() -> void:
	for visual in [_dew_visual, _dash_visual, _return_visual]:
		visual.finished = true
	_dew_visual = {}
	_dash_visual = {}
	_return_visual = {}
	walk_speed_scale = 1.0
	_feather_charge = 0.0
	_feather_left = 0.0
	_return_left = 0.0
	_may_open_return = false
	_dew_charge = 0.0
	_dew_interrupted = false
	_quality_dash = {}
	_quality_feather = {}
	if independent != null:
		independent.clear()

func tick(delta: float, at: Vector2, enemies: Array, context: Dictionary) -> void:
	if independent != null:
		independent.tick(delta, at, enemies, context)
	_return_left = maxf(0.0, _return_left - delta)
	var moving := bool(context.get("moving", false))
	if _skills.quality_mode and not _quality_feather.is_empty() and feather_active() and moving:
		_quality_feather.travel += Vector2(context.get("walk_from", at)).distance_to(at) / 64.0
		if not _quality_feather.get("moved", false) and _quality_feather.travel > 0.0 and _skills.quality_runes != null:
			var q = _skills.quality_runes
			_quality_feather.moved = true
			q.support.on_mobility(q, FEATHER_DRAUGHT, _quality_feather.origin, int(_quality_feather.cast.get("serial", 0)))
	_tick_feather(delta, at, moving and (not _skills.quality_mode or not _skills.nearest_enemy(at, 384.0, enemies).is_empty()))
	walk_speed_scale = _feather_walk_scale if feather_active() else 1.0
	if independent != null:
		walk_speed_scale = maxf(walk_speed_scale, independent.player_walk_scale())
	_tick_dew(delta, at, enemies, moving, context)
	_dew_interrupted = false

func interrupt_dew() -> void:
	if _skills != null and _skills.quality_mode:
		for state in _skills.active:
			if state.get("id") == "sk_pulse_bandage":
				state.injured = true
	if not _dew_visual.is_empty():
		var progress := float(_dew_visual.progress)
		_dew_visual.finished = true
		_dew_visual = {}
		var runtime := _skills.runtime_for(DEW_TONIC)
		if runtime != null and _dew_charge > 0.18:
			_emit(runtime, "spill", _player.position, _player.position, 0, 0.17, false, {"progress":progress})
	_dew_charge = 0.0
	_dew_interrupted = true

func dew_is_charging() -> bool:
	return _dew_charge > 0

func cancel_preparation(id: String) -> void:
	match id:
		"sk_dew_tonic":
			_dew_charge = 0
			_dew_visual.finished = true
			_dew_visual = {}
		"sk_return_wind_powder":
			_may_open_return = false
			_return_left = 0
			_return_visual.finished = true
			_return_visual = {}
		"sk_feather_draught":
			_feather_charge = 0

func _available(rt: SkillRuntime) -> bool:
	if rt == null:
		return false
	if rt.ready():
		return true
	var q = _skills.quality_runes
	return _skills.quality_mode and q != null and q.support.movement_ready(q, rt.skill_id)

func _start(rt: SkillRuntime) -> Dictionary:
	if not _skills.quality_mode:
		rt.reset_cooldown()
		return {}
	if not rt.ready() and _skills.quality_runes != null:
		var q = _skills.quality_runes
		var copy: Dictionary = q.support.movement_copy(q, rt.skill_id)
		if not copy.is_empty():
			return copy
	rt.config.erase("repeat_source_cast")
	rt.config.erase("repeat_ready")
	_skills._begin_cast(rt)
	return _skills._family_cast

func _begin_dash(rt: SkillRuntime, at: Vector2, ordinary: float, base_extra: float, base_distance: float) -> float:
	var cast := _start(rt)
	if _skills.quality_runes != null:
		var q = _skills.quality_runes
		base_extra *= float(q.support.movement_scale(q, rt.skill_id, cast))
	var result := _skills.quality_amount(rt, cast, base_extra * float(rt.value("power")) * _skills.resonance_factor(rt,"dash",cast), 8.0)
	_quality_dash = {"runtime":rt, "cast":cast, "origin":at, "travel":0.0, "ordinary":ordinary, "result":result}
	var total := ordinary + float(result.total) * 64.0
	return total / maxf(1.0, base_distance)

func feather_active() -> bool:
	return _feather_left > 0.0

# 返回零表示本帧冷却中，否则返回这次闪避的位移倍率。
func choose_dodge(at: Vector2, heading: Vector2, ordinary_ready: bool, base_distance: float) -> float:
	var return_wind := _skills.runtime_for(RETURN_WIND)
	if _return_left > 0.0 and _available(return_wind):
		_return_left = 0.0
		_return_visual.finished = true
		_return_visual = {}
		_may_open_return = false
		if _skills.quality_mode:
			var scale := _begin_dash(return_wind, at, 0.0, 3.5, base_distance)
			_play_dodge(return_wind, at, at + heading * base_distance * scale)
			return scale
		return_wind.reset_cooldown()
		_play_dodge(return_wind, at, at + heading * base_distance)
		return 1.0
	if not ordinary_ready:
		return 0.0
	_may_open_return = _available(return_wind)
	if independent != null:
		independent.begin_ordinary_dodge(at)
	var boots := _skills.runtime_for(WIND_BOOTS)
	var boosted := _available(boots)
	if not boosted:
		return 1.0
	if _skills.quality_mode:
		var distance_scale := _begin_dash(boots, at, base_distance, 3.0, base_distance)
		_play_dodge(boots, at, at + heading * base_distance * distance_scale)
		return distance_scale
	boots.reset_cooldown()
	var bonus := float(boots.value("dodge_bonus"))
	var scale := 1.0 + bonus
	_play_dodge(boots, at, at + heading * base_distance * scale)
	return scale

func on_dodge_finished(at: Vector2, heading: Vector2) -> void:
	if not _dash_visual.is_empty():
		_dash_visual.tip = at
		_dash_visual.closed = true
		_dash_visual = {}
	if not _quality_dash.is_empty():
		var d := _quality_dash
		_quality_dash = {}
		var actual := maxf(0.0, float(d.travel) - float(d.ordinary)) / 64.0
		_skills.quality_receipt(d.runtime, d.cast, d.result, actual, 8.0, "movement")
		_skills.resonance_event(d.runtime, d.cast, "self", actual)
		if actual > 0.0 and _skills.quality_runes != null:
			var q = _skills.quality_runes
			q.support.on_mobility(q, d.runtime.skill_id, d.origin, int(d.cast.get("serial", 0)))
	if _may_open_return:
		var runtime := _skills.runtime_for(RETURN_WIND)
		if _available(runtime):
			_return_left = float(runtime.value("window")) * _skills.resonance_factor(runtime,"duration")
			_return_visual = {"finished":false}
			_emit(runtime, "ready", at, at + heading, 0, _return_left, true, _return_visual)
	_may_open_return = false
	if independent != null:
		independent.finish_ordinary_dodge(at)

func _on_dodge_motion(from: Vector2, at: Vector2, knocked_back: bool) -> void:
	if not knocked_back and not _quality_dash.is_empty():
		_quality_dash.travel += from.distance_to(at)
	if independent != null:
		independent.observe_dodge_motion(from, at, knocked_back)

func _take_gate(at: Vector2) -> Variant:
	if independent == null:
		return null
	var target: Variant = independent.use_gate(at, true)
	if target is Vector2:
		_return_visual.finished = true
		_return_visual = {}
		_may_open_return = false
		_return_left = 0.0
	return target

func _tick_feather(delta: float, at: Vector2, moving: bool) -> void:
	var runtime := _skills.runtime_for(FEATHER_DRAUGHT)
	if _feather_left > 0.0:
		_feather_left -= delta
		if _feather_left <= 0.0 and not _quality_feather.is_empty():
			var f := _quality_feather
			_quality_feather = {}
			var actual := float(f.travel) * (1.0 - 1.0 / _feather_walk_scale)
			_skills.quality_receipt(f.runtime, f.cast, f.result, actual, 8.0, "movement")
		return
	if not _available(runtime) or not moving:
		_feather_charge = 0.0
		return
	_feather_charge += delta
	if _feather_charge < float(runtime.value("charge_time")):
		return
	_feather_charge = 0.0
	var cast := _start(runtime)
	_feather_left = float(runtime.value("duration")) * _skills.resonance_factor(runtime,"duration",cast)
	_feather_walk_scale = 1.0 + float(runtime.value("speed_bonus"))
	if _skills.quality_mode:
		_feather_left *= float(cast.get("power_factor", 1.0))
		if _skills.quality_runes != null:
			var q = _skills.quality_runes
			_feather_left *= float(q.support.movement_scale(q, runtime.skill_id, cast))
		var unscaled := cast.duplicate(false)
		unscaled.power_factor = 1.0
		var result := _skills.quality_amount(runtime, unscaled, 4.75 * float(runtime.value("power")), 8.0)
		_feather_walk_scale = 1.0 + float(result.total) / 6.25 * _skills.resonance_factor(runtime,"speed",cast)
		_quality_feather = {"runtime":runtime, "cast":cast, "origin":at, "travel":0.0, "result":result}
		_skills.resonance_event(runtime,cast,"self",_feather_walk_scale-1.0)
	_emit(runtime, "buff_start", at, at, 0, _feather_left, true)

func _tick_dew(delta: float, at: Vector2, enemies: Array, moving: bool, context: Dictionary) -> void:
	var runtime := _skills.runtime_for(DEW_TONIC)
	var heal: Callable = context.get("heal", Callable())
	if not _available(runtime) or not heal.is_valid() or not moving or _dew_interrupted \
			or (float(context.get("missing_health", 0.0)) <= 0.0 and not _skills.has_store_slot(runtime.skill_id)) \
			or _skills.nearest_enemy(at, runtime.range_px()*_skills.resonance_factor(runtime,"range"), enemies).is_empty():
		if not _dew_visual.is_empty():
			_dew_visual.finished = true
			_dew_visual = {}
		_dew_charge = 0.0
		return
	_dew_charge += delta
	var duration := float(runtime.value("charge_time"))
	if _dew_charge < duration:
		if _dew_visual.is_empty():
			_dew_visual = {"progress":0.0, "finished":false}
			_emit(runtime, "charge", at, at, 0, duration, true, _dew_visual)
		_dew_visual.progress = _dew_charge / duration
		return
	_dew_visual.finished = true
	_dew_visual = {}
	_dew_charge = 0.0
	_start(runtime)
	var amount := float(runtime.value("heal"))
	_heal_dew(runtime, at, heal, amount, 0)

func _heal_dew(runtime: SkillRuntime, at: Vector2, heal: Callable, amount: float, side: int) -> void:
	var restored := _skills.quality_heal(runtime, amount, heal, _skills._family_cast)
	if restored > 0.0:
		_emit(runtime, "heal", at, at, side, 0.0)

func _play_dodge(runtime: SkillRuntime, from: Vector2, target: Vector2) -> void:
	_dash_visual = {"tip":from, "closed":false}
	_emit(runtime, "dash", from, target, 0, 0.0, true, _dash_visual)

func _emit(runtime: SkillRuntime, event: String, from: Vector2, target: Vector2, side: int, duration: float, follow := false, visual := {}) -> void:
	if _play_fx.is_valid():
		var info := {"skill_id":runtime.skill_id, "event":event, "from":from, "target":target,
			"color":runtime.config.get("color", Color.WHITE), "radius":24.0,
			"duration":duration, "split_side":side}
		if follow:
			info.follow = _player
		if not visual.is_empty():
			info.state = visual
		_play_fx.call(info)

extends RefCounted
## Per battle. Active lists never contain parked bodies. Keep a grace interval
## before reusing an identity, since hit lists and FX may outlive their owner.
const ENEMY := preload("res://scripts/field_enemy.gd")
const MOBS := 300
const SHOTS := 500
const BODY_DELAY := 10.0
const SHOT_DELAY := 5.0
var _clock := 0.0
var _free: Array[ENEMY] = []
var _cooling: Array[ENEMY] = []
var _rounds: Array[Dictionary] = []
var _spent: Array[Dictionary] = []
var created := 0
var reused := 0
var shot_capacity := 0
var shot_returns := 0
var shot_serial := 0


func warm(mobs := MOBS, shots := SHOTS) -> void:
	while created < mobs:
		_free.append(_create_enemy())
	while shot_capacity < shots:
		_rounds.append({})
		shot_capacity += 1


func _create_enemy() -> ENEMY:
	var body := ENEMY.new()
	body.prepare_parts()
	created += 1
	return body


func advance(delta: float) -> void:
	_clock += delta
	while not _cooling.is_empty():
		var body := _cooling[0]
		if not is_instance_valid(body):
			_cooling.pop_front()
			continue
		if body.available_at > _clock:
			break
		_free.append(_cooling.pop_front())
	while not _spent.is_empty() and _spent[0]._available_at <= _clock:
		var shot: Dictionary = _spent.pop_front()
		shot.clear()
		shot.finished = true
		_rounds.append(shot)


func acquire_enemy(parent: Node, kind: int, bounds: Rect2, atlas: Texture2D, at: Vector2) -> ENEMY:
	var body: ENEMY = _free.pop_back() if not _free.is_empty() else _create_enemy()
	if body.parked:
		reused += 1
		body.reset_for_spawn()
	body.position = at
	body.setup(kind, bounds, atlas)
	if not body.get_parent():
		parent.add_child(body)
	else:
		body.reset_physics_interpolation()
	return body


func release_enemy(body: ENEMY) -> void:
	if body.parked or body.is_queued_for_deletion():
		return
	body.park(_clock + BODY_DELAY)
	_cooling.append(body)


func acquire_shot() -> Dictionary:
	var state: Dictionary
	if _rounds.is_empty():
		shot_capacity += 1
		state = {}
	else:
		state = _rounds.pop_back()
		state.erase("finished")
	state._pool_owner = get_instance_id()
	shot_serial += 1
	state._pool_generation = shot_serial
	return state


func release_shot(state: Dictionary) -> void:
	if state.get("_pool_owner", 0) != get_instance_id():
		return
	state.erase("_pool_owner")
	state.finished = true
	state._available_at = _clock + SHOT_DELAY
	_spent.append(state)
	shot_returns += 1


func close() -> void:
	# Only untouched prewarmed bodies are detached. The scene owns the rest.
	for body in _free:
		if is_instance_valid(body) and not body.get_parent():
			body.free()
	_free.clear()
	_cooling.clear()
	_rounds.clear()
	_spent.clear()
	created = 0
	shot_capacity = 0

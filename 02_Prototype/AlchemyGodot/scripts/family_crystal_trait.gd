extends RefCounted

signal created
signal contact(entry: Dictionary)

const VFX := preload("res://scripts/family_trait_vfx.gd")
const COMBO_RULES := preload("res://scripts/skills/skill_combo_rules.gd")
const DATA := preload("res://data/skills/skill_data.gd")

var remaining := 0.0
var _player: Node2D
var _rules := COMBO_RULES.new()


func on_cast(origin: Vector2, enemies: Array, context: Dictionary) -> void:
	if not context.get("force_crystal_proc", false) and randf() >= DATA.TRAIT_CHANCE:
		return
	remaining = DATA.CRYSTAL_GUARD_SECONDS
	_player = context.get("player")
	if is_instance_valid(_player):
		VFX.crystal(_player)
	created.emit()
	_check_contact(origin, enemies, context)


func tick(delta: float, origin: Vector2, enemies: Array, context: Dictionary) -> void:
	if remaining <= 0.0:
		return
	remaining -= delta
	if remaining <= 0.0:
		reset()
	else:
		_check_contact(origin, enemies, context)


func reset() -> void:
	remaining = 0.0
	if is_instance_valid(_player):
		VFX.clear_crystal(_player)
	_player = null


func _check_contact(origin: Vector2, enemies: Array, context: Dictionary) -> void:
	for entry: Dictionary in enemies:
		if _within(entry, origin, DATA.CRYSTAL_CONTACT_RADIUS):
			var player := _player
			reset()
			if is_instance_valid(player):
				VFX.wind(player)
			contact.emit(entry)
			_repulse(origin, enemies, context)
			return


func _within(entry: Dictionary, origin: Vector2, radius: float) -> bool:
	var body = entry.get("body")
	return is_instance_valid(body) and not body.is_queued_for_deletion() and float(entry.get("hp", 0.0)) > 0.0 \
		and origin.distance_squared_to(body.position) <= radius * radius


func _repulse(origin: Vector2, enemies: Array, context: Dictionary) -> void:
	var clip_walk: Callable = context.get("clip_walk", Callable())
	for entry: Dictionary in enemies:
		if not _within(entry, origin, DATA.CRYSTAL_BURST_RADIUS) or entry.get("boss", false) or entry.get("anchored", false) \
				or entry.get("displacement_immune", false) or entry.get("rewinding", false) or entry.has("spawn_grace_left"):
			continue
		var body: Node2D = entry.body
		var direction := origin.direction_to(body.position)
		if direction.is_zero_approx():
			direction = Vector2.RIGHT
		var distance := DATA.CRYSTAL_PUSH_DISTANCE * (0.5 if entry.get("elite", false) else 1.0)
		var target := body.position + direction * distance
		var end: Vector2 = clip_walk.call(body.position, target) if clip_walk.is_valid() else _rules.clip(context, body.position, target)
		if body is CharacterBody2D and body.is_inside_tree():
			body.move_and_collide(end - body.position)
		else:
			body.position = end

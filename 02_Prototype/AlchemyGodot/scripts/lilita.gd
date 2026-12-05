extends CharacterBody2D

signal dodge_finished(at: Vector2, heading: Vector2)
signal footstep

const SHEET := preload("res://art/lilita_motion/sprite_gen_sheet.png")
const FRAME_WIDTH := 160
const FRAME_HEIGHT := 112
const STANDING_HEIGHT := 103
const FEET_OFFSET := 50  # 图集脚底 y=106，帧中心 y=56。
const BATTLE_BOUNDS := preload("res://levels/preset.gd").DEFAULT_PLAYABLE_BOUNDS
const HURT_SOUND := preload("res://audio/S_PlayerHurt.wav")
const Footsteps := preload("res://scripts/lilita_footsteps.gd")
const WALK_SPEED := 200.0
# At 10 fps the six-frame walk makes contact every three frames.
const STEP_DISTANCE := WALK_SPEED * 0.3
const FIRST_STEP_DISTANCE := WALK_SPEED * 0.1
const DODGE_SPEED := 490.0
const DODGE_DURATION := 0.18
const DODGE_COOLDOWN := 0.8

const IDLE_ROWS := [0, 1, 2, 3]
const WALK_ROWS := [4, 5, 6, 7]
const ROW_DEAD := 9
# 同一姿态、方向、帧序，仅替换脸部。背面看不到表情。
const HURT_ROWS := {0: 10, 2: 11, 3: 12, 4: 13, 6: 14, 7: 15}
const HURT_RECOVERY_OFFSET := 6
const HURT_EXPRESSION_STEP := 1.0 / 12.0

enum Facing { DOWN, UP, LEFT, RIGHT }
enum Pose { IDLE, WALK, DEAD, DODGE }
@export var clamp_to_battle_bounds := true

var facing := Facing.DOWN
var pose := Pose.IDLE
var elapsed := 0.0
var hurt_time := 0.0
var hurt_expression_time := 0.0
var dead := false
var dodge := 0.0
var cooldown := 0.0
var direction := Vector2.DOWN
var locked := false
var walked_this_frame := false
var walk_from := Vector2.ZERO
var ordinary_from := Vector2.ZERO
var ordinary_to := Vector2.ZERO
var ordinary_motion := false
var forced_motion := false
var walk_speed_scale := 1.0
var resolve_dodge: Callable
var resolve_gate_dodge: Callable
var track_dodge_motion: Callable
var _dodge_speed_scale := 1.0
var _gate_dodging := false
var movement_bounds := BATTLE_BOUNDS
var knockback := Vector2.ZERO
var knockback_time := 0.0
var hurt_sound: AudioStreamPlayer
var footsteps: Footsteps
var distance_to_step := FIRST_STEP_DISTANCE
var _hurt_base_modulate := Color.WHITE
@onready var art: Sprite2D = $Art

func _ready() -> void:
	art.texture = SHEET
	art.region_enabled = true
	art.region_filter_clip_enabled = true
	art.position.y = -FEET_OFFSET * art.scale.y
	hurt_sound = AudioStreamPlayer.new()
	hurt_sound.name = "HurtSound"
	hurt_sound.stream = HURT_SOUND
	hurt_sound.volume_db = -10.0
	add_child(hurt_sound)
	footsteps = Footsteps.new()
	footsteps.name = "Footsteps"
	add_child(footsteps)
	update_pose(Pose.IDLE, 0.0)

func _exit_tree() -> void:
	if is_instance_valid(hurt_sound):
		hurt_sound.stop()
		hurt_sound.stream = null

func _physics_process(delta: float) -> void:
	walked_this_frame = false
	ordinary_motion = false
	forced_motion = false
	ordinary_from = position
	ordinary_to = position
	if hurt_time > 0.0:
		hurt_time = maxf(0.0, hurt_time - delta)
		if hurt_time <= 0.0:
			art.modulate = _hurt_base_modulate
	hurt_expression_time = maxf(0.0, hurt_expression_time - delta)
	if dead:
		update_pose(Pose.DEAD, delta)
		return
	if locked:
		_update_art()
		return
	var move := Input.get_vector("move_left", "move_right", "move_up", "move_down")
	cooldown = maxf(0, cooldown - delta)
	var was_dodging := dodge > 0.0
	dodge = maxf(0, dodge - delta)
	if was_dodging and dodge == 0.0:
		if not _gate_dodging:
			dodge_finished.emit(position, direction)
		_gate_dodging = false
	if move.length_squared() > 0.01 and dodge == 0:
		direction = move
		if absf(move.x) > absf(move.y):
			facing = Facing.RIGHT if move.x > 0 else Facing.LEFT
		else:
			facing = Facing.DOWN if move.y > 0 else Facing.UP
	if Input.is_action_just_pressed("dodge"):
		if cooldown == 0.0 and dodge == 0.0 and knockback_time <= 0.0 and resolve_gate_dodge.is_valid():
			var destination: Variant = resolve_gate_dodge.call(position)
			if destination is Vector2:
				position = destination
				ordinary_to = position
				forced_motion = true
				_gate_dodging = true
				dodge = DODGE_DURATION
				cooldown = DODGE_COOLDOWN
				velocity = Vector2.ZERO
				update_pose(Pose.DODGE, delta)
				return
		var speed_scale := 1.0 if cooldown == 0.0 else 0.0
		if resolve_dodge.is_valid():
			speed_scale = float(resolve_dodge.call(position, direction, cooldown == 0.0, DODGE_SPEED * DODGE_DURATION))
		if speed_scale > 0.0:
			_dodge_speed_scale = speed_scale
			dodge = DODGE_DURATION
			cooldown = DODGE_COOLDOWN
	if _gate_dodging:
		update_pose(Pose.DODGE, delta)
		return
	velocity = direction * DODGE_SPEED * _dodge_speed_scale if dodge > 0.0 else move * WALK_SPEED * walk_speed_scale
	var knocked_back := knockback_time > 0.0
	if knocked_back:
		velocity = knockback
		knockback_time -= delta
	var before := position
	move_and_slide()
	if clamp_to_battle_bounds:
		position = position.clamp(movement_bounds.position, movement_bounds.end)
	walk_from = before
	ordinary_to = position
	forced_motion = knocked_back
	ordinary_motion = not knocked_back and before.distance_squared_to(position) > 0.01 \
		and (dodge > 0.0 or move.length_squared() > 0.01)
	walked_this_frame = ordinary_motion and dodge == 0.0
	if walked_this_frame:
		distance_to_step -= before.distance_to(position)
		if distance_to_step <= 0.0:
			distance_to_step = STEP_DISTANCE - fposmod(-distance_to_step, STEP_DISTANCE)
			footstep.emit()
	else:
		distance_to_step = FIRST_STEP_DISTANCE
	if dodge > 0.0 and track_dodge_motion.is_valid():
		_track_actual_dodge(before, knocked_back)
	if dodge > 0.0:
		update_pose(Pose.DODGE, delta)
	else:
		update_pose(Pose.WALK if get_real_velocity().length_squared() > 1 else Pose.IDLE, delta)

func play_footstep(surface: StringName) -> void:
	footsteps.play_surface(surface)

func _track_actual_dodge(before: Vector2, knocked_back: bool) -> void:
	if knocked_back:
		track_dodge_motion.call(before, position, true)
		return
	# An angled collision can produce multiple segments in one physics frame.
	var cursor := before
	var collision_at := before
	for index in get_slide_collision_count():
		collision_at += get_slide_collision(index).get_travel()
		var next := collision_at
		if clamp_to_battle_bounds:
			next = next.clamp(movement_bounds.position, movement_bounds.end)
		track_dodge_motion.call(cursor, next, false)
		cursor = next
	track_dodge_motion.call(cursor, position, false)

func show_hurt() -> void:
	if dead:
		return
	if hurt_time <= 0.0:
		_hurt_base_modulate = art.modulate
	hurt_time = 0.1
	art.modulate = _hurt_base_modulate * Color(1.0, 0.38, 0.34, 1.0)
	hurt_sound.play()
	hurt_expression_time = HURT_EXPRESSION_STEP * 2.0
	_update_art()

func show_death() -> void:
	if hurt_time > 0.0:
		art.modulate = _hurt_base_modulate
		hurt_time = 0.0
	hurt_expression_time = 0.0
	dead = true
	update_pose(Pose.DEAD, 0.0)

func update_pose(next: Pose, delta: float) -> void:
	if pose != next:
		elapsed = 0.0
		pose = next
	elapsed += delta
	_update_art()

func _update_art() -> void:
	var row: int = WALK_ROWS[facing]
	var frame: int
	match pose:
		Pose.WALK:
			frame = int(elapsed * 10.0) % 6
		Pose.DODGE:
			frame = int(elapsed * 16.0) % 6
		Pose.DEAD:
			row = ROW_DEAD
			frame = mini(5, int(elapsed * 10.0))
		Pose.IDLE:
			row = IDLE_ROWS[facing]
			frame = int(elapsed * 4.0) % 4
	if hurt_expression_time > 0.0 and HURT_ROWS.has(row):
		row = HURT_ROWS[row]
		if hurt_expression_time <= HURT_EXPRESSION_STEP:
			row += HURT_RECOVERY_OFFSET
	art.region_rect = Rect2(frame * FRAME_WIDTH, row * FRAME_HEIGHT, FRAME_WIDTH, FRAME_HEIGHT)

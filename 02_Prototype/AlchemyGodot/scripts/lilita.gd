extends CharacterBody2D

signal dodge_finished(at: Vector2, heading: Vector2)
signal footstep

# Title, idle, dodge and death keep their original frames.
const SHEET := preload("res://art/lilita_motion/sprite_gen_sheet.png")
const RUN_SHEET := preload("res://art/lilita_motion/run.png")
const FRAME_WIDTH := 160
const FRAME_HEIGHT := 112
const RUN_HEIGHT := 128  # 上下各留 8 像素腾空余量，帧中心到地面仍为 50。
const RUN_FRAMES := 12
const RUN_HURT_ROWS := [4, 1, 5, 6]
const RUN_RECOVERY_ROWS := [7, 1, 8, 9]
const STANDING_HEIGHT := 103
const FEET_OFFSET := 50  # 图集脚底 y=106，帧中心 y=56。
const BATTLE_BOUNDS := preload("res://levels/preset.gd").DEFAULT_PLAYABLE_BOUNDS
const HURT_SOUND := preload("res://audio/S_PlayerHurt.wav")
const Footsteps := preload("res://scripts/lilita_footsteps.gd")
const WALK_SPEED := 200.0
# 一轮左右脚各落地一次，第 3、9 帧首次触地（从 0 计）。
const STEP_DISTANCE := 40.0
const RUN_CONTACT := 3
const FRAMES_PER_STEP := RUN_FRAMES / 2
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
@export_range(1, 8, 1) var dash_capacity := 1

var play_tool: CanvasLayer
var facing := Facing.DOWN
var pose := Pose.IDLE
var elapsed := 0.0
var hurt_time := 0.0
var hurt_expression_time := 0.0
var dead := false
var dodge := 0.0
var cooldown := 0.0
var dash_use_id := 0
var last_dash_slot := -1
var _dash_queue: Array[int] = []
var direction := Vector2.DOWN
var locked := false
var walked_this_frame := false
var walk_from := Vector2.ZERO
var ordinary_from := Vector2.ZERO
var ordinary_to := Vector2.ZERO
var ordinary_motion := false
var forced_motion := false
var walk_speed_scale := 1.0
var talent_walk_scale := 1.0
var dash_recovery := DODGE_COOLDOWN
var resolve_dodge: Callable
var resolve_gate_dodge: Callable
var track_dodge_motion: Callable
var valid_dodge_destination: Callable
var manor_boundary: Callable
var _dodge_speed_scale := 1.0
var _gate_dodging := false
var _phase_endpoint := Vector2.INF
var _phase_start := Vector2.ZERO
var _phase_last_clear := Vector2.ZERO
var movement_bounds := BATTLE_BOUNDS
var knockback := Vector2.ZERO
var knockback_time := 0.0
var hurt_sound: AudioStreamPlayer
var footsteps: Footsteps
var dodge_trail := preload("res://scripts/fx/lilita_afterimage.gd").new()
var _hurt_base_modulate := Color.WHITE
@onready var art: Sprite2D = $Art

func _ready() -> void:
	art.texture = SHEET
	art.region_enabled = true
	art.region_filter_clip_enabled = true
	art.position.y = -FEET_OFFSET * art.scale.y
	dodge_trail.setup(art)
	hurt_sound = AudioStreamPlayer.new()
	hurt_sound.bus = &"SFX"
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
		# 对话锁定时不能停在腾空的半步上。
		update_pose(Pose.IDLE if pose == Pose.WALK else pose, 0.0)
		return
	var move := Input.get_vector("move_left", "move_right", "move_up", "move_down")
	_advance_dash_stamina(delta)
	var was_dodging := dodge > 0.0
	var dash_before := dash_use_id
	dodge = maxf(0, dodge - delta)
	if was_dodging and dodge == 0.0:
		if _phase_endpoint.is_finite():
			# A final fractional step can be shorter than one physics tick.
			_step_phase_dodge(_phase_endpoint)
			_phase_endpoint = Vector2.INF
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
		if has_dash_charge() and dodge == 0.0 and knockback_time <= 0.0 and resolve_gate_dodge.is_valid():
			var destination: Variant = resolve_gate_dodge.call(position)
			if destination is Vector2:
				position = destination
				if manor_boundary.is_valid():
					manor_boundary.call(self)
				ordinary_to = position
				forced_motion = true
				_gate_dodging = true
				dodge = DODGE_DURATION
				_spend_dash_stamina()
				velocity = Vector2.ZERO
				update_pose(Pose.DODGE, delta)
				dodge_trail.segment(art, ordinary_from, position, true, true)
				return
		var ordinary_ready := has_dash_charge() and dodge == 0.0
		var speed_scale := 1.0 if ordinary_ready else 0.0
		if dodge == 0.0 and resolve_dodge.is_valid():
			speed_scale = float(resolve_dodge.call(position, direction, ordinary_ready, DODGE_SPEED * DODGE_DURATION))
		if speed_scale > 0.0:
			_dodge_speed_scale = speed_scale
			dodge = DODGE_DURATION
			_spend_dash_stamina()
			var destination := position + direction * DODGE_SPEED * DODGE_DURATION * speed_scale
			_phase_endpoint = Vector2.INF
			if knockback_time <= 0.0 and valid_dodge_destination.is_valid() \
				and valid_dodge_destination.call(position, destination) and _dodge_feet_clear(destination):
				_phase_endpoint = destination
				_phase_last_clear = position
				_phase_start = position
	if _gate_dodging:
		update_pose(Pose.DODGE, delta)
		dodge_trail.advance(delta, art, position)
		return
	velocity = direction * DODGE_SPEED * _dodge_speed_scale if dodge > 0.0 else move * WALK_SPEED * walk_speed_scale * talent_walk_scale
	if dodge <= 0.0 and is_instance_valid(play_tool) and OS.has_feature("editor") and not OS.has_feature("template") and not Engine.is_editor_hint():
		velocity *= play_tool.walk_factor()
	var knocked_back := knockback_time > 0.0
	if knocked_back:
		velocity = knockback
		knockback_time -= delta
	var before := position
	var phased := _phase_endpoint.is_finite()
	if phased:
		if knocked_back:
			position = _phase_last_clear
			_phase_endpoint = Vector2.INF
			phased = false
			move_and_slide()
		else:
			_step_phase_dodge(position.move_toward(_phase_endpoint, DODGE_SPEED * _dodge_speed_scale * delta))
	else:
		move_and_slide()
	if clamp_to_battle_bounds:
		position = position.clamp(movement_bounds.position, movement_bounds.end)
	if manor_boundary.is_valid():
		manor_boundary.call(self)
	walk_from = before
	ordinary_to = position
	forced_motion = knocked_back
	ordinary_motion = not knocked_back and before.distance_squared_to(position) > 0.01 \
		and (dodge > 0.0 or move.length_squared() > 0.01)
	walked_this_frame = ordinary_motion and dodge == 0.0
	if dodge > 0.0 and not phased and track_dodge_motion.is_valid():
		_track_actual_dodge(before, knocked_back)
	if dodge > 0.0:
		update_pose(Pose.DODGE, delta)
		dodge_trail.advance(delta, art, position)
		if not knocked_back and (not phased or _phase_endpoint.is_finite()):
			dodge_trail.segment(art, before, position, dash_before != dash_use_id)
	elif walked_this_frame:
		# 帧、脚步音和水面反馈共用实际移动距离。转向保留当前步相。
		var previous := _run_tick() if pose == Pose.WALK else 0
		update_pose(Pose.WALK, before.distance_to(position) / WALK_SPEED)
		var next_contact := previous + 1 + posmod(RUN_CONTACT - previous - 1, FRAMES_PER_STEP)
		if _run_tick() >= next_contact:
			footstep.emit()
	else:
		update_pose(Pose.IDLE, delta)
	if dodge <= 0.0:
		dodge_trail.advance(delta, art, position)

func play_footstep(surface: StringName) -> void:
	footsteps.play_surface(surface)

func has_dash_charge() -> bool:
	return _ready_dash_slot() >= 0

func dash_stamina_full() -> bool:
	return cooldown <= 0.0

func dash_slot_fill(index: int) -> float:
	if cooldown <= 0.0:
		return 1.0
	if _dash_queue.is_empty():
		return 1.0 - clampf(cooldown / dash_recovery, 0.0, 1.0) if index == dash_capacity - 1 else 1.0
	if index == _dash_queue[0]:
		return 1.0 - clampf(cooldown / dash_recovery, 0.0, 1.0)
	return 0.0 if _dash_queue.has(index) else 1.0

func _ready_dash_slot() -> int:
	if cooldown <= 0.0:
		return dash_capacity - 1
	for slot in range(dash_capacity - 1, -1, -1):
		if not _dash_queue.has(slot) and (not _dash_queue.is_empty() or slot != dash_capacity - 1):
			return slot
	return -1

func _advance_dash_stamina(delta: float) -> void:
	if cooldown <= 0.0:
		_dash_queue.clear()
		return
	if _dash_queue.is_empty():
		_dash_queue.append(dash_capacity - 1) # Legacy snapshots carry only the timer.
	_dash_queue.assign(_dash_queue.filter(func(slot: int) -> bool: return slot < dash_capacity))
	while not _dash_queue.is_empty() and delta >= cooldown:
		delta -= cooldown
		_dash_queue.pop_front()
		cooldown = dash_recovery
	cooldown = maxf(0.0, cooldown - delta) if not _dash_queue.is_empty() else 0.0

func _spend_dash_stamina() -> void:
	# 每次起步都重置残影间距。主城不占用体力格，也不进入恢复队列。
	dash_use_id += 1
	if dash_recovery <= 0.0:
		return
	if cooldown <= 0.0:
		_dash_queue.clear()
	elif _dash_queue.is_empty():
		_dash_queue.append(dash_capacity - 1)
	var slot := _ready_dash_slot()
	if slot >= 0:
		_dash_queue.append(slot)
		if _dash_queue.size() == 1:
			cooldown = dash_recovery
	else:
		# Return Wind can explicitly grant an extra dodge at zero charges.
		# Keep its existing cost: restart the active recharge, with no debt.
		slot = _dash_queue[0]
		cooldown = dash_recovery
	last_dash_slot = slot

func dash_recharge_slots() -> Array[int]:
	return _dash_queue.duplicate() if cooldown > 0.0 else []

func restore_dash_stamina(timer: float, slots: Array) -> void:
	_dash_queue.clear()
	cooldown = clampf(timer, 0.0, dash_recovery)
	for value: Variant in slots:
		if value is int and value >= 0 and value < dash_capacity and not _dash_queue.has(value):
			_dash_queue.append(value)

## Keep the normal collision mask intact (hazards, Area nodes and ordinary
## walking still use their existing layers). Only the accepted dash uses a
## fixed straight segment; the full feet shape must fit at its destination.
func _dodge_feet_clear(at: Vector2) -> bool:
	var feet: CollisionShape2D = $Feet
	var query := PhysicsShapeQueryParameters2D.new()
	query.shape = feet.shape
	query.collision_mask = collision_mask
	query.exclude = [get_rid()]
	query.transform = feet.global_transform
	query.transform.origin += get_parent().to_global(at) - global_position
	query.margin = 0.15
	return get_world_2d().direct_space_state.intersect_shape(query, 1).is_empty()

func _step_phase_dodge(at: Vector2) -> void:
	var before := position
	var clear := _dodge_feet_clear(at)
	if clear:
		_phase_last_clear = at
	elif at.is_equal_approx(_phase_endpoint):
		# If geometry changed during the dash, never enable walking inside it.
		position = _phase_last_clear if _dodge_feet_clear(_phase_last_clear) else _phase_start
		_phase_endpoint = Vector2.INF
		if track_dodge_motion.is_valid():
			track_dodge_motion.call(before, position, true)
		return
	position = at
	if manor_boundary.is_valid():
		manor_boundary.call(self)
	if track_dodge_motion.is_valid():
		track_dodge_motion.call(before, position, false)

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
	dodge_trail.clear()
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

func _run_tick() -> int:
	return floori(elapsed * WALK_SPEED * FRAMES_PER_STEP / STEP_DISTANCE + 0.0001)

func _update_art() -> void:
	if pose == Pose.WALK:
		var run_row: int = facing
		if hurt_expression_time > 0.0:
			run_row = RUN_HURT_ROWS[facing] if hurt_expression_time > HURT_EXPRESSION_STEP else RUN_RECOVERY_ROWS[facing]
		art.texture = RUN_SHEET
		art.region_rect = Rect2((_run_tick() % RUN_FRAMES) * FRAME_WIDTH, run_row * RUN_HEIGHT, FRAME_WIDTH, RUN_HEIGHT)
		return
	art.texture = SHEET
	var row: int = WALK_ROWS[facing]
	var frame: int
	match pose:
		Pose.DODGE:
			if dash_recovery <= 0.0:
				# 连续闪避可以在同一物理帧交接，按本次剩余时间重播完整六帧。
				frame = clampi(int((1.0 - dodge / DODGE_DURATION) * 6.0), 0, 5)
			else:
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

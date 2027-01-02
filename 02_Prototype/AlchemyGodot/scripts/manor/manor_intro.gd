extends CanvasLayer
## 粮仓点卯。只调度场内实体和机位；不用 Tween、独立过场地图或第二套战斗时钟。
## 进场中退出时检查点仍指向开场前，不能把未到齐的半队存成一波。
const POSE := preload("res://scripts/manor/intro_pose.gd")
const LOOK := preload("res://scripts/manor/manor_art.gd")
const SOUND := preload("res://scripts/manor/manor_intro_audio.gd")
const LENGTH := 14.5
const CALL := 5.5
const INTERVAL := 0.11
# 排序与 manor_combat.SLOT_ROLES 一致：锄、穗、监、锄、穗、锄。
const FILES := [Vector2(-1,36),Vector2(-1,-92),Vector2(1,-92),
		Vector2(1,36),Vector2(1,164),Vector2(-1,164)]
var time := 0.0
var _field
var _arena
var _center: Vector2
var _staff_tip: Vector2
var _call: Dictionary = {}
var _audio: SOUND
var _hint := preload("res://scripts/hd2d/input_line.gd").new()
var _paused := false
var _playing := false

func begin(field, room: Rect2) -> void:
	name = "ManorIntroduction"
	layer = 6
	process_mode = Node.PROCESS_MODE_ALWAYS
	_field = field
	_arena = field.boss
	_center = room.get_center()
	_staff_tip = Vector2(_center.x, room.position.y + 6.0)
	_playing = true
	field.get_node("Interface").hide()
	var player = field.player
	player.locked = true
	player.position = _center + Vector2(0,90)
	player.velocity = Vector2.ZERO
	player.direction = Vector2.UP
	player.facing = player.Facing.UP
	player.dodge_trail.clear()
	player.elapsed = 0.0
	player.update_pose(player.Pose.IDLE, 0.0)
	player.reset_physics_interpolation()
	_arena.body.position = Vector2(_center.x + 22.0, room.position.y + 64.0)
	_arena.body.reset_physics_interpolation()
	_arena.target = player.position
	_arena.manor.state.boss = _arena.body.position
	_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_hint.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	_hint.add_theme_color_override("font_color",Color("fff2d7"))
	_hint.add_theme_color_override("font_outline_color",Color("25141bea"))
	_hint.add_theme_constant_override("outline_size",5)
	_hint.add_theme_font_size_override("font_size",16)
	_hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_hint)
	_hint.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_hint.offset_right = -30
	_hint.offset_bottom = -22
	_refresh_hint()
	_audio = SOUND.new()
	field.add_child(_audio)
	advance(0.0)

func _refresh_hint() -> void:
	var state := "已暂停　　{cap:Esc} 继续" if _paused else "{cap:Esc} 暂停"
	_hint.set_copy(state + "　　{cap:Enter} 跳过")

func _input(event: InputEvent) -> void:
	if not _playing or (get_tree().paused and not _paused):
		return
	# Do not forward E, dodge, the wheel or map shortcuts into the first playable frame.
	get_viewport().set_input_as_handled()
	if event.is_echo():
		return
	if event.is_action_pressed("ui_cancel"):
		_paused = not _paused
		get_tree().paused = _paused
		_refresh_hint()
		_hint.modulate.a = 1.0
	elif event is InputEventKey and event.pressed and (event.keycode in [KEY_ENTER,KEY_KP_ENTER] or event.physical_keycode in [KEY_ENTER,KEY_KP_ENTER]):
		skip()

func advance(delta: float) -> void:
	if not _playing or get_tree().paused:
		return
	var previous_time := time
	time = minf(LENGTH, time + delta)
	_hint.modulate.a = 1.0 - smoothstep(1.7, 2.4, time)
	if time < LENGTH:
		_audio.seek_to(time)
	_arena.preparation = LENGTH - time
	_arena.art.visible = time >= 8.55
	_arena.art.modulate.a = 1.0 if _arena.art.visible else 0.0
	POSE.pose(_arena.art, time)
	if time >= CALL - 1.2 and previous_time < 7.87:
		_form_up()
	if time >= LENGTH:
		_finish()

func _form_up() -> void:
	var room = _arena.manor
	if _call.is_empty():
		var points: Array[Vector2] = []
		for file: Vector2 in FILES:
			points.append(_center + Vector2(file.x * 268.0, file.y))
		# The staff in the doorway is farther back than the actor's feet.
		var pivot := _staff_tip - preload("res://scripts/manor/manor_fx.gd").STAFF
		_call = room._event("lord",pivot,Vector2.DOWN,1.2,1.1)
		_call.points = points
		_call.interval = INTERVAL
		_call.spawned = 0
	_call.time = time - CALL
	# A slow frame or Enter can cross several summon beats. Materialize each slot once.
	while _call.spawned < FILES.size() and _call.time >= _call.spawned * INTERVAL:
		var slot: int = _call.spawned
		room._spawn(slot, _call.points[slot], _field.player.position)
		_call.spawned += 1
	if not room.state.events.is_empty():
		if _call.time >= _call.duration:
			room.state.events.erase(_call)
		_arena.queue_redraw()
		room.front.queue_redraw()
	for member: Dictionary in room.members:
		var mob = member.body
		var i: int = mob.manor_slot
		var file: Vector2 = FILES[i]
		var progress := smoothstep(6.95,7.87,time)
		mob.position = _center + Vector2(file.x * lerpf(268.0,165.0,progress),file.y)
		var age := time - CALL - i * INTERVAL
		mob.art.position.y = -11.0 * sin(PI * clampf(age / 0.22,0.0,1.0))
		if progress > 0.0 and progress < 1.0:
			LOOK.hand_walk(mob.art,mob.role,103.0 * progress,mob.left)
		elif mob.role == "whip" and time >= 6.25 and time < 6.95:
			# Finish the formation signal before the whole file steps forward.
			LOOK.pose(mob.art,"rally",(time-6.25) * 1.6 / 0.7,mob.left)
		else:
			LOOK.pose(mob.art,mob.role,0.0,mob.left)

func skip() -> void:
	if not _playing:
		return
	_resume()
	advance(LENGTH)

func _resume() -> void:
	if _paused:
		get_tree().paused = false
		_paused = false

func _finish() -> void:
	_arena.manor.complete_roll_call()
	_field.player.locked = false
	close()
	_field._start_manor_music_if_ready()
	_field._queue_quality_checkpoint()

func close() -> void:
	_playing = false
	_resume()
	_audio.stop_all()
	_audio.queue_free()
	_field.manor_intro = null
	_field.get_node("Interface").show()
	hide()
	queue_free()

func _exit_tree() -> void:
	_resume()

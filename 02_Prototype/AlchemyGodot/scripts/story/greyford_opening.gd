extends CanvasLayer
## 《终极秘药》已由 P00 播完。保留分镜的绝对秒数，从最后一页淡黑处接到药房外。
const INK := preload("res://scripts/story/greyford_opening_ink.gd")
const STAGE := preload("res://scripts/story/greyford_opening_stage.gd")
const SKIP := preload("res://scripts/ui/skip_button.gd")
const BOTTLE := preload("res://audio/pharmacy_foley/pharmacy_bottle_shelved.wav")
const FOOTFALLS := [14.94, 15.26, 15.58, 15.96, 50.04, 50.35, 50.68, 51.00]
const FADE := Color("#1e1211")

var _field: Node2D
var _stage := STAGE.new()
var _ink := INK.new()
var _skip := SKIP.new()
var _sound := AudioStreamPlayer.new()
var _curtain := ColorRect.new()
var _time := INK.START
var _finishing := false


func begin(field: Node2D) -> void:
	_field = field
	# 与绘本队列共用输入和任务提示屏蔽条件。不暂停音频、场景树或窗口事件。
	name = "StoryQueueOverlay"
	layer = 70
	field.add_child(self)
	field.stage_active = false
	field.player.locked = true
	field.get_node("Interface").hide()
	field.village_view.set_process(false)
	field.village_view.set_process_unhandled_key_input(false)
	_stage.mount(field.village_view.world_view)
	add_child(_ink)
	_skip.name = "Skip"
	add_child(_skip)
	_skip.place_top_right()
	_skip.pressed.connect(_request_skip)
	_sound.bus = &"SFX"
	_sound.volume_db = -11.0
	_sound.stream = BOTTLE
	add_child(_sound)
	_curtain.color = Color(FADE, 0.0)
	_curtain.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_curtain)
	_curtain.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_show_frame()


func _show_frame() -> void:
	_stage.show_frame(_time)
	_ink.show_frame(_time, _field.village_view.world_view.camera, _stage.people)


func _process(delta: float) -> void:
	if _finishing:
		return
	var previous := _time
	_time = minf(_time + delta, INK.END)
	if _time >= INK.END:
		_finishing = true
		_return_to_village()
		return
	_show_frame()
	if DisplayServer.get_name() == "headless":
		return
	for cue: float in FOOTFALLS:
		if previous < cue and cue <= _time:
			_field.player.play_footstep(&"dirt" if cue < 32.5 else &"wood")
	for cue: float in [34.0, 51.3]:
		if previous < cue and cue <= _time:
			_sound.play()


func _input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		_request_skip()


func _request_skip() -> void:
	if _finishing:
		return
	_finishing = true
	_skip.hide()
	_sound.stop()
	var fade := create_tween()
	fade.tween_property(_curtain, "color", FADE, 0.14)
	fade.tween_callback(_return_to_village)


func _return_to_village() -> void:
	_skip.hide()
	_ink.hide()
	_curtain.color = FADE
	# 只交还控制。让玩家进屋接 V01，不代替玩家完成对话或推进存档。
	_field.player.position = _field.spawn_position
	_stage.restore()
	var reveal := create_tween()
	reveal.tween_property(_curtain, "color:a", 0.0, 0.32)
	reveal.tween_callback(_unlock)


func _unlock() -> void:
	_field.village_view.set_process(true)
	_field.village_view.set_process_unhandled_key_input(true)
	_field.stage_active = true
	_field.player.locked = false
	_field.get_node("Interface").show()
	_field.town_escape_guard = 0.2
	queue_free()

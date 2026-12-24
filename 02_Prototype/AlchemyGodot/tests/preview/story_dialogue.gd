extends "res://scripts/hd_village.gd"
## F6 立绘与对话演示。示例台词只在本场景循环，跳过时切到下一组。

const PLAN := preload("res://stories/town_quest_plan.tres")
var samples := [
	{
		"speakers": ["莉莉塔", "格蕾丝", "队长", "莉莉塔"],
		"lines": ["妈妈，这些草药也要晾起来吗？", "嗯，摊开些，别把叶子压坏了。", "两位，借过一下。", "好，我把篮子挪开。"],
	},
	{
		"speakers": ["检察官", "皇家炼金师", "旁白"],
		"lines": ["这瓶药怎么有两种颜色？", "对着光看，底下那层还没摇匀。", "细小的颗粒在瓶中缓缓打着转。"],
	},
	PLAN.find_avg_step("V05"),
	PLAN.find_avg_step("V04"),
]

@onready var _panel := $Interface/TownDialogue
var _group := -1
var _line := 0


func _ready() -> void:
	# 只搭建正式村庄的景物、光照和相机，不启动玩家、任务或存档服务。
	mapping = V2_GAMEPLAY.new()
	environment_setup("VillageWeather", true)
	build_horizon()
	scenery = V2_SCENERY.new()
	add_child(scenery)
	scenery.build()
	mapping.register_floor(scenery.full_layout)
	bind_cottage()
	scenery.bind_outdoor(self)
	focus = mapping.anchors["Well"] + Vector3(0, 0.42, -0.85)
	camera_offset = STREET_OFFSET.lerp(OVERVIEW_OFFSET, 0.32) * 0.86
	camera.position = focus + camera_offset
	camera.look_at(focus)
	focus_play_area(camera_offset.length(), camera_offset.length())
	update_time_of_day(0.0)
	_panel.skip_requested.connect(_next_group)
	_next_group()


func _next_group() -> void:
	_panel.hide()
	_group = (_group + 1) % samples.size()
	_line = 0
	var sample: Dictionary = samples[_group]
	_panel.begin_story(PackedStringArray(sample.speakers), sample.get("id", ""))
	_panel.show_page(sample.speakers[0], sample.lines[0])


func _input(event: InputEvent) -> void:
	var skip := event.is_action_pressed("ui_cancel")
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
		if _panel.is_skip_at(event.position):
			return
	elif not skip and not event.is_action_pressed("interact"):
		return
	get_viewport().set_input_as_handled()
	if skip:
		_next_group()
	elif not _panel.reveal_page():
		var sample: Dictionary = samples[_group]
		_line += 1
		if _line >= sample.lines.size():
			_next_group()
		else:
			_panel.show_page(sample.speakers[_line], sample.lines[_line])

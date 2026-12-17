extends Node

# The town quest and the actual stock remain the only sources of progress.
const SALT := "sk_thunder_salt"
var _cooldown := 0.0
var _step := ""
var _ring: Panel

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS

func _process(delta: float) -> void:
	_cooldown -= delta
	if _cooldown > 0:
		return
	_cooldown = 0.16
	var town = get_tree().current_scene
	var target: Control
	if is_instance_valid(town) and town.has_method("town_done") and not town.combat and town.stage_active and town.story_quest != null and town.profile_store != null:
		target = _update_town(town)
	else:
		_show("")
	_focus(target)

func _update_town(town) -> Control:
	var profile = town.profile_store
	var bench = town.workbench_ui
	if town._bundle_due() or (town._water_due() and town.town_done(&"V04") and not (is_instance_valid(bench) and bench.visible)):
		_show("")
		return null
	if not town.town_done(&"c01_cleared"):
		if not town.quest_ui_suppressed() and profile.save.get_value("trial","foraged",false):
			if town._water_due():
				_show("water","泉水的消息","到广场告诉村民水里有黑斑，再出发追查腐化之源。")
			elif town._town_task_definition().get("optional_mist",false):
				_show("mist","封一瓶带走？","%s 工房可存药。带成药出战可挡 18 点伤害，也可直接出发。"%preload("res://scripts/settings/controls.gd").label("alchemy"))
			else:
				_show("hunt","采药委托已完成","去东侧雾门追查腐化之源。药用完也能出发，在野外调和。")
		else:
			_show("")
		return null
	var learned: bool = profile.has_crafted_skill(SALT)
	if town.quest_ui_suppressed():
		_show("")
		if town.town_done(&"V04") and not learned and is_instance_valid(bench) and bench.visible and bench.stage == "idle" and bench.panel.get_node("Page").is_visible_in_tree():
			if profile.material_count("fire_powder") > 0 and profile.material_count("dew") > 0:
				if bench.selected_skill == SALT:
					return bench.get_node("%Brew")
				for ingredient in ["fire_powder", "dew"]:
					if not bench.selected_materials.has(ingredient) and bench.selected_materials.has("") and bench.material_rows.has(ingredient):
						return bench.material_rows[ingredient].button
		return null
	if not town.town_done(&"V03"):
		_show("report", "带回近郊的消息", "沿东路找队长，告诉他你在采药路上遇到了什么。")
	elif not town.town_done(&"V04"):
		_show("book", "药屋里的声音", "回西北药屋，靠近药台按 %s 听魔法书说话。暂时别开工房。" % preload("res://scripts/settings/controls.gd").label("interact"))
	elif learned:
		if profile.save.get_value("trial","reported",false):
			_show("")
		elif profile.quality_skill_stock().has(SALT):
			if profile.quality_loadout().has(SALT):
				_show("salt_ready", "雷盐已装好", "去格雷弗德外围找雾泉。遇见精英时，留意从天而降的雷光。")
			else:
				_show("salt_pack", "让雷盐上场", "到雾门装入雷盐。选格雷弗德外围，沿方位提示找雾泉。")
		else:
			_show("known", "配方已经记下", "格雷弗德外围的雾泉能蒸出露水和雾苔。循方位找找看。")
	elif profile.material_count("fire_powder") < 1 or profile.material_count("dew") < 1:
		_show("short", "还差一点材料", "在工房追踪缺少的火粉或露水，去格雷弗德外围补齐。")
	else:
		_show("forge", "第一炉有魔法书照看", "打开工房，跟随金框投料。这一炉雷盐必成。")
	return null

func _show(key: String, title := "", body := "") -> void:
	if key == _step:
		return
	var guide = get_node("/root/TrialGuide")
	if not _step.is_empty():
		guide.dismiss("return_" + _step)
	_step = key
	if not key.is_empty():
		guide.hint("return_" + key, title, body, 6.0)

func _focus(target: Control) -> void:
	if is_instance_valid(_ring):
		if _ring.get_parent() == target:
			return
		_ring.queue_free()
		_ring = null
	if target == null:
		return
	_ring = Panel.new()
	_ring.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var border := StyleBoxFlat.new()
	border.draw_center = false
	border.set_border_width_all(2)
	border.border_color = Color("#ffe5a1")
	border.set_corner_radius_all(5)
	border.shadow_color = Color("#ffbd5570")
	border.shadow_size = 4
	_ring.add_theme_stylebox_override("panel", border)
	target.add_child(_ring)
	_ring.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_ring.grow_horizontal = Control.GROW_DIRECTION_BOTH
	if preload("res://scripts/settings/graphics.gd").workshop_low_flash(get_node_or_null("/root/GameSettings")):
		return
	var tween := _ring.create_tween().set_loops().set_trans(Tween.TRANS_SINE)
	tween.tween_property(_ring, "modulate:a", 0.55, 0.75)
	tween.tween_property(_ring, "modulate:a", 1.0, 0.75)

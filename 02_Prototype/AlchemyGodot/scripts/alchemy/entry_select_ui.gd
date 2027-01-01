extends CanvasLayer
## 雾门先选地区，再编辑本次出战的草稿。只有 field 确认新局才会写入库存。
signal confirmed(level_id: StringName, skills: Array)
signal cancelled

const ATLAS := preload("res://scripts/hd2d/regions/entry_folio.gd")
const F := ATLAS.F
const INPUT_LINE := preload("res://scripts/hd2d/input_line.gd")
const SPELL := preload("res://scripts/hd2d/spell_icons.gd")
const SIZE := Vector2(1440,810)

var field
var profile: ProfileStore
var catalog: Resource
var selected_level: StringName = &""
var busy := false
var resuming := false
var level_buttons := {}
var level_list := VBoxContainer.new()
var preview := TextureRect.new()
var destination_title: Label
var destination_description: INPUT_LINE
var feedback: INPUT_LINE
var confirm_button: Button
var back_button: Button
var _wallet: Label
var _heading: Label
var _scroller := ScrollContainer.new()
var _resume := {}
var _first_route := false
var _ignore_double := false
var _mission := {}
var _spring_available := false

@onready var panel: Control = $Panel
@onready var gate: Control = $Panel/Destinations
@onready var skill_page: Control = $Panel/Skills
@onready var skill_list: Control = skill_page.skill_list
@onready var replace_run: ConfirmationDialog = $ReplaceRun


func _ready() -> void:
	hide()
	panel.theme = F.theme()
	F.veil($Shade)
	panel.draw.connect(_draw_steps)
	guide_toggle = Marker.make_toggle(panel,Vector2(963,18),_update_footer)
	_heading = ATLAS.label(panel, Rect2(44,14,565,56), "选择目的地",29)
	_wallet = ATLAS.label(panel, Rect2(1150,17,239,48),"",22,F.HONEY)
	_wallet.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	# Keep the Escape hint clickable, with the same two-step back behaviour.
	back_button = ATLAS.button(panel,Rect2(1274,756,131,48))
	back_button.pressed.connect(_cancel)
	confirm_button = ATLAS.action(panel,Rect2(1108,661,265,57),"选择出战药剂",true,23)
	confirm_button.name = "Confirm"
	confirm_button.pressed.connect(_confirm)
	confirm_button.gui_input.connect(_check_double_click)
	feedback = _copy(panel, Rect2(454,643,615,92), 16)
	_create_gate()
	skill_page.changed.connect(_update_footer)
	replace_run.confirmed.connect(_depart)
	F.attach_dialog(replace_run)
	get_viewport().size_changed.connect(_fit_panel)
	_fit_panel()


func _copy(parent: Control, bounds: Rect2, pixels: int) -> INPUT_LINE:
	var line := INPUT_LINE.new()
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	line.add_theme_font_size_override("font_size", pixels)
	line.add_theme_constant_override("line_spacing", 4)
	line.add_theme_color_override("font_color", F.PAPER)
	line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	line.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	ATLAS.put(parent, line, bounds)
	return line


func _create_gate() -> void:
	gate.draw.connect(_draw_gate)
	ATLAS.put(gate,_scroller,Rect2(48,174,315,531))
	_scroller.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroller.follow_focus = true
	_scroller.add_child(level_list)
	level_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	level_list.add_theme_constant_override("separation",4)
	ATLAS.put(gate,preview,Rect2(455,132,925,363))
	preview.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	preview.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	preview.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	var shade := TextureRect.new()
	var gradient := GradientTexture2D.new()
	gradient.fill_from = Vector2(0,0.38)
	gradient.fill_to = Vector2(0,1)
	gradient.gradient = Gradient.new()
	gradient.gradient.offsets = PackedFloat32Array([0,0.57,1])
	gradient.gradient.colors = PackedColorArray([Color("100e1300"), Color("16141b43"), Color("17141af9")])
	preview.mouse_filter = Control.MOUSE_FILTER_IGNORE
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	shade.texture = gradient
	ATLAS.put(gate,shade,preview.get_rect())
	destination_title = ATLAS.label(gate, Rect2(491,410,855,70), "", 39)
	destination_title.add_theme_font_override("font", F.display_font())
	destination_title.add_theme_color_override("font_shadow_color", F.DEEP)
	destination_title.add_theme_constant_override("shadow_offset_y", 3)
	destination_description = _copy(gate, Rect2(460,515,915,100), 21)


func setup(p_field, p_profile, p_catalog = null) -> void:
	field = p_field
	profile = p_profile
	catalog = p_catalog if p_catalog else load("res://levels/catalog.tres")
	var config := get_node_or_null("/root/RunConfig")
	if config and catalog.find_level(config.selected_level_id):
		selected_level = config.selected_level_id


var novice # Legacy probes check for the retired modal.
var marker:Control
var guide_toggle:Button
const PAIRS=preload("res://scripts/trial_battle.gd")
const SKILL_NAMES=preload("res://scripts/skills/quality_skill_catalog.gd")
const Marker=preload("res://scripts/guide_marker.gd")

func _guided() -> bool:
	return _first_route and _resume.is_empty() and profile != null and profile.save.has_section_key("trial","starter")

func open() -> void:
	panel.show()
	busy = false
	_ignore_double = false
	guide_toggle.set_pressed_no_signal(not profile or not profile.save.get_value("trial","foraged",false))
	_first_route = field != null and field.has_method("town_done") and not field.town_done(&"c01_cleared")
	_resume = field.quality_resume_record() if field else {}
	if not _resume.is_empty():
		selected_level = StringName(_resume.get("entry_level",""))
	elif _first_route:
		selected_level = &"greyford_01"
	elif field and field.has_method("_town_task_definition"):
		var task:Dictionary=field._town_task_definition()
		if task.has("level"): selected_level=StringName(task.level)
		elif task.get("id","") in ["spring","salt_supply"]: selected_level=&"greyford_01"
	visible = true
	_fit_panel()
	build_ui()
	_focus_destination()


func _badge(id: StringName) -> String:
	if _resume.get("entry_level","") == String(id):
		return "继续本局"
	if id==&"patrol_c02": return "再访哨兵" if field and field.town_done(&"c02_cleared") else "寻找队长"
	if id == &"greyford_wilds": return "无限探索"
	if id == &"greyford_01":
		if _mission.get("id") == "spring_report":
			return "已取水样"
		if _first_route:
			return "击败庄园主" if profile and profile.save.get_value("trial","foraged",false) else "采集草药"
		if _spring_available:
			return "查验雾泉"
		if profile and profile.save.has_section_key("trial","starter"): return "白根滴试"
	if String(id)==_mission.get("level",""):
		match _mission.id:
			"road_lead": return "取断层石样"
			"road_retry": return "重取石样"
			_: return "追踪首领"
	return ""


func build_ui() -> void:
	_mission = field._town_task_definition() if field and field.has_method("_town_task_definition") else {}
	_spring_available = profile and profile.save.has_section_key("trial","starter") and not profile.save.has_section_key("trial","spring") and (not _first_route or profile.save.get_value("trial","foraged",false))
	for item in level_list.get_children():
		item.free()
	level_buttons.clear()
	_resume = field.quality_resume_record() if field else {}
	var levels: Array = catalog.selectable_levels() if catalog else []
	if field and field.has_method("route_available"):
		levels=levels.filter(func(e):return field.route_available(e.level_id) or _resume.get("entry_level","")==String(e.level_id))
	else:
		levels=levels.filter(func(e):return e.level_id!=&"patrol_c02")
	if _guided(): levels=levels.filter(func(e):return e.level_id==&"greyford_01")
	var row_height := clampf(floorf(535.0 / maxi(levels.size(),1)) - 4, 68, 106)
	for entry in levels:
		var id: StringName = entry.level_id
		var b := ATLAS.button(level_list,Rect2(0,0,0,row_height))
		b.name = "Level_%s" % id
		b.custom_minimum_size.y = row_height
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.tooltip_text = entry.display_name
		b.pressed.connect(select_level.bind(id))
		b.gui_input.connect(_level_input.bind(id))
		b.draw.connect(_draw_destination.bind(b,id,_title(entry),_badge(id),_picture(entry)))
		level_buttons[id] = b
	if not level_buttons.has(selected_level):
		selected_level = levels[0].level_id if not levels.is_empty() else &""
	skill_page.load_inventory(profile)
	_show_skills(false)


func _focus_destination() -> void:
	if level_buttons.has(selected_level):
		if _guided(): confirm_button.grab_focus()
		else: level_buttons[selected_level].grab_focus()
	else:
		back_button.grab_focus()


func _show_skills(show_rack: bool) -> void:
	gate.visible = not show_rack
	skill_page.visible = show_rack
	_heading.text = "出战药架" if show_rack else "选择目的地"
	back_button.tooltip_text = "返回选关" if show_rack else "返回村庄"
	feedback.position.x = 627 if show_rack else 462
	feedback.size.x = 468 if show_rack else 622
	_wallet.visible = show_rack
	_wallet.text = str(profile.save.get_value("village","coins",0)) if profile else "0"
	panel.queue_redraw()
	_refresh_selection()
	if show_rack:
		if profile and not profile.just_packed.is_empty() and profile.just_packed in skill_page.draft:
			skill_page.play_arrival(profile.just_packed)
			profile.just_packed = ""
		if _guided(): confirm_button.grab_focus()
		else: skill_page.focus_first()


func _level_input(event: InputEvent, id: StringName) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed and event.double_click:
		if not busy and not resuming and selected_level == id and not _pending():
			get_viewport().set_input_as_handled()
			_confirm()


func _check_double_click(event: InputEvent) -> void:
	# 同一位置的两次快速单击只推进一页，不能顺手消耗库存。
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
		_ignore_double = event.double_click and skill_page.visible


func select_level(id: StringName) -> void:
	if busy or not level_buttons.has(id):
		return
	selected_level = id
	_refresh_selection()


# Thumbnails and the selected cover follow the same existing objective.
# Entering a route, resuming it and spending stock remain the field's job.
func _picture(entry) -> Texture2D:
	if entry.level_id == &"trade_road_02" and _mission.get("id") == "hunt_trade_road_02":
		return preload("res://art/hd2d/regions/previews/trade_road_02_boss_tracking.png")
	if entry.level_id == &"greyford_01" and profile:
		var pursuing: bool = _first_route and profile.save.get_value("trial","foraged",false) and _mission.get("id") != "spring_report"
		if pursuing or _resume.get("scene_level") == "greyford_01_boss":
			return preload("res://art/hd2d/regions/previews/greyford_01_manor_pursuit.png")
		if _mission.get("id") in ["spring", "spring_report"] or (not _first_route and _spring_available):
			return preload("res://art/hd2d/regions/previews/greyford_01_mist_spring.png")
		if not _first_route and profile.save.has_section_key("trial","starter"):
			return preload("res://art/hd2d/regions/previews/greyford_01_white_root_test.png")
	return ATLAS.picture(entry.level_id,entry.preview)


func _title(entry) -> String:
	var value: String = entry.display_name
	if value.begins_with("第") and " · " in value:
		return value.get_slice(" · ",1)
	return value.get_slice(" · ",0) if entry.level_id == &"greyford_wilds" else value


static func rack_invitation(save:ConfigFile) -> String:
	var cold:=save.has_section_key("field_assays","seep0")
	var hot:=save.has_section_key("field_assays","seep1")
	if cold and hot: return "在取样架换个方向采第一株，改变粮仓阵地。"
	if cold: return "去冒黑雾的取样架试热滴，在粮仓铺火线。"
	if hot: return "去冒黑雾的取样架试冷滴，在粮仓布霜阵。"
	return "找冒黑雾的取样架，冷滴和热滴任选一种。"

func _refresh_selection() -> void:
	var entry = catalog.find_level(selected_level) if catalog else null
	resuming = not _resume.is_empty() and _resume.get("entry_level","") == String(selected_level)
	for id in level_buttons:
		level_buttons[id].disabled = busy
		level_buttons[id].queue_redraw()
	skill_page.destination = _title(entry) if entry else ""
	destination_title.text = skill_page.destination if entry else "暂无可出发关卡"
	var current: bool = String(selected_level) == _mission.get("level","")
	if selected_level == &"greyford_01":
		current = _mission.get("id") in ["town_c01_gate", "spring", "spring_report"]
	if entry and not resuming and current:
		destination_title.text = _mission.get("title",skill_page.destination)
	preview.texture = _picture(entry) if entry else null
	destination_description.set_copy(_description(entry) if entry else "")
	_update_footer()


func _description(entry) -> String:
	var waves: Dictionary = _resume.get("state",{}).get("outdoor_flow",{}).get("waves",{})
	if resuming and _resume.get("scene_level","")=="greyford_01" and int(waves.get("intro_kills",-1))>=0:
		return "药包已收好，回村交给广场上的村民。" if profile.save.get_value("trial","foraged",false) else "采齐草药，交给村庄广场上的村民。"
	if not resuming and selected_level == &"greyford_01" and _mission.get("id") == "spring_report":
		return _mission.description
	if _guided() and selected_level == &"greyford_01":
		if not profile.save.get_value("trial","foraged",false):
			return PAIRS.missing_herbs(profile.save) + "。采齐后按 {key:herb_return} 回村交药。"
		if profile.save.get_value("trial","retry",false):
			var suggestion := "配好双药，门前取雾露可选凝甲露。" if int(profile.save.get_value("trial","mist_losses",0)) >= 2 else "可先到雾泉取样，或在门前取雾露。"
			return "进场约 8 秒后，首领门自动出现。\n" + suggestion
		return "在冒黑雾的取样架查验白根，追踪庄园主。\n" + ("查完再验雾泉或升到 3 级就能开门。" if _spring_available else "冷滴冻结追兵，热滴烧伤稻草人。")
	if selected_level == &"patrol_c02" and not resuming:
		if field and field.town_done(&"c02_cleared"):
			return "在哨点给伤员换药，清除伏兵。哨点可滴试。"
		return "调查哨点，击退围困队长和小队的魔物。"
	if selected_level == &"greyford_01" and not resuming:
		if _spring_available:
			return "查验雾泉，回村告诉村民。\n也可试白根，完成两个区域的事件再战庄园主。"
		if profile and profile.save.has_section_key("trial","starter"):
			return rack_invitation(profile.save) + "\n在两个不同区域完成事件，再战庄园主。"
	if selected_level == &"trade_road_02" and not resuming:
		match _mission.get("id"):
			"road_lead":
				return "先取石样，再查两个区域。车辙可结霜或点燃。\n也可先带样本撤离，给广场村民看。"
			"road_retry", "hunt_trade_road_02":
				return String(_mission.description).trim_prefix("雾门 → 旧商路。")
	if selected_level == &"manor_03" and not resuming and not _pending():
		return "在不同区域完成世界事件，开启首领传送阵。\n遇到夜灯花，试试留霜护身或用花火接力。"
	match selected_level:
		&"greyford_wilds":
			return "从任意首领门进入废弃粮仓，击败庄园主即可结算。"
		&"greyford_01":
			return "完成世界事件，开启通往废弃粮仓的传送阵。\n击破稻草人能反伤庄园主。喘息时靠近增伤。"
		_:
			return entry.description.get_slice("。",0) + "。完成世界事件，开启首领传送阵。"


func _pending() -> bool:
	return not resuming and profile != null and not profile.pending_star_return().is_empty()


func _update_footer() -> void:
	if not is_node_ready():
		return
	panel.queue_redraw()
	gate.queue_redraw()
	feedback.add_theme_color_override("font_color",F.MUTED)
	confirm_button.disabled = busy or not level_buttons.has(selected_level) or (skill_page.visible and skill_page.editing())
	back_button.disabled = busy
	if busy:
		confirm_button.text = "准备中…"
		feedback.set_copy("正在准备关卡…")
	elif resuming:
		confirm_button.text = "继续本局"
		feedback.set_copy("沿用本局技能和进度，不会再次消耗库存。")
	elif _pending():
		confirm_button.text = "结算上次出战并返村"
		feedback.set_copy("结算后结束上次探索。若想继续，请选回原关卡。")
	elif skill_page.visible:
		confirm_button.text = "确认出发"
		var count: int = skill_page.draft.size()
		var cost := "出发时每招消耗 1 份，共 %d 份。本局可反复施放。" % count if count else "未携带技能，使用魔法弹，不消耗库存。"
		var route := ""
		if not skill_page.missing.is_empty():
			route = "缺货已移出编成　" + "、".join(skill_page.missing) + "\n"
		var pairs:=PAIRS.pair_summary(skill_page.draft)
		if count>=3:
			var pattern:="五槽共鸣替代双药" if count==5 else ("双药："+pairs if pairs!="" else "未组成双药")
			if pairs.contains("、"): pattern=pairs+"共用间隔"
			var kept:=SKILL_NAMES.title(skill_page.draft[0])
			if count==5: kept+="、"+SKILL_NAMES.title(skill_page.draft[1])
			cost="用 %d 瓶　%s\n完成事件或进首领战，结算返还%s。"%[count,pattern,kept]
		elif selected_level!=&"greyford_wilds" and profile and profile.save.has_section_key("trial","starter"):
			if pairs!="":
				cost+="\n双药："+pairs+"，满五槽改为共鸣。"
			elif String(selected_level) in preload("res://scripts/alchemy/quality_gathering.gd").ROUTES:
				cost += "\n野外按 {key:alchemy} 调魂针可回血，调火墙可蒸爆。" if skill_page.draft==["sk_mist_flask"] else "\n野外按 {key:alchemy} 调和，最多补两招，最多四槽。"
			else:
				cost+="\n无双药组合，可试迷雾瓶＋火墙，或带满五招共鸣。"
		if not _resume.is_empty():
			cost += "\n新局将结束上次出战。"
		feedback.set_copy(route + cost)
	else:
		confirm_button.text = "选择出战药剂"
		var note := ""
		if not _resume.is_empty():
			note = "上次出战尚未结束。选回原关卡可继续本局。"
		elif _mission.has("level") and String(selected_level) != _mission.level:
			note = "保留「%s」进度" % _mission.title
		elif _spring_available and selected_level == &"greyford_01":
			note = "雾泉可提炼护膜、材料或强化双药反应，任选其一。"
		feedback.set_copy(note)
	var target:Control
	if _guided() and not busy and not _pending():
		var returning:bool=profile.save.get_value("trial","foraged",false)
		if not skill_page.visible:
			target=confirm_button
			feedback.set_copy("下一步选带成药，也可只用魔法弹。" if returning else "下一步可在药架上换招。确认出发才会消耗库存。")
			if returning and not skill_page.draft.is_empty():
				feedback.set_copy("已预选 %s。可换药，确认出发才消耗。"%SKILL_NAMES.title(skill_page.draft[0]))
		elif not skill_page.editing() and skill_page.draft.size()<3:
			target=_rack_tip(returning)
	marker=Marker.display(guide_toggle,marker,target)
	confirm_button.modulate.a = 0.52 if confirm_button.disabled else 1.0
	confirm_button.queue_redraw()


func _rack_tip(returning:bool) -> Control:
	var ids:Array=skill_page.draft
	var target:Control=confirm_button
	var advice:="招式自动施放，可直接出发。"
	if ids.is_empty():
		advice="空手也能出发，用魔法弹战斗。"
	elif returning and ids==["sk_mist_flask"]:
		advice="进场按 {key:alchemy} 免费调魂针，配迷雾瓶命中同一目标可回血。"
	if ids.size()<2:
		var choices:=["sk_mist_flask","sk_soul_needle","sk_firewall","sk_fireball","sk_condensing_tube","sk_ground_spike"]
		var starter:=String(profile.save.get_value("trial","starter",""))
		if ids.is_empty() and starter in choices:
			choices.erase(starter)
			choices.push_front(starter)
		for id in choices:
			if id in ids or not skill_page.cards.has(id) or not skill_page.cards[id].visible: continue
			if ids.is_empty():
				advice="点左侧「%s」装上药架，也可空手出发。"%SKILL_NAMES.title(id)
			elif PAIRS.can_react(ids+[id]):
				advice="可加「%s」触发%s。也可直接出发。"%[SKILL_NAMES.title(id),PAIRS.pair_summary(ids+[id],true).get_slice("：",1)]
			else: continue
			target=skill_page.cards[id]
			break
	elif PAIRS.can_react(ids):
		advice=PAIRS.pair_summary(ids,true)+"。两招在 4 秒内命中同一目标。"
	if not skill_page.missing.is_empty():
		advice="已用完："+"、".join(skill_page.missing)+"。"+advice
	var effect:="每招消耗 1 瓶，进场自动施放。野外调和不扣库存。"
	if returning and ids.is_empty() and skill_page.cards.is_empty():
		effect="进场后按 {key:alchemy} 免费调和一招，仅本局有效。"
	elif returning and profile.save.get_value("trial","seal",false):
		effect="带药进外围可挡 18 点伤害。每招用 1 瓶，进场自动施放。" if ids.is_empty() else "封签入场抵挡 18 点伤害。出发消耗 %d 瓶，招式自动施放。"%ids.size()
	elif ids.is_empty() and skill_page.cards.is_empty():
		effect="不消耗库存。野外收集余料后按 {key:alchemy} 调和。"
	if returning and ids.is_empty() and profile.save.get_value("trial","retry",false):
		effect="进场按 {key:alchemy} 可一键调两招，选择凝露回血或蒸爆增伤。"
	if returning and ids and not profile.save.get_value("trial","retry",false):
		if PAIRS.MIST in ids and PAIRS.OIL in ids:
			advice+="  白根可试冷滴或热滴。"
		elif PAIRS.MIST in ids:
			advice+="  迷雾瓶能增强白根霜阵。"
		elif PAIRS.OIL in ids:
			advice+="  火墙能增强白根火线。"
	feedback.set_copy(advice+"\n"+effect)
	return target


func _confirm() -> void:
	if _ignore_double:
		_ignore_double = false
		return
	if busy or confirm_button.disabled or replace_run.visible:
		return
	if resuming:
		_depart()
	elif _pending():
		set_busy(true)
		var result: Dictionary = field.settle_previous_departure(profile.pending_star_return())
		set_busy(false)
		if result.ok:
			build_ui()
			feedback.set_copy(result.message)
			gate.queue_redraw()
		else:
			show_error(result.message)
	elif not skill_page.visible:
		_show_skills(true)
	elif not _resume.is_empty():
		replace_run.popup_centered(Vector2i(510,186))
	else:
		_depart()


func _depart() -> void:
	if busy or not visible or confirm_button.disabled:
		return
	set_busy(true)
	confirmed.emit(selected_level, [] if resuming else skill_page.draft.duplicate())


func set_busy(value: bool) -> void:
	busy = value
	skill_page.set_locked(value)
	_refresh_selection()


func show_error(message: String) -> void:
	set_busy(false)
	feedback.set_copy(message)
	gate.queue_redraw()
	feedback.add_theme_color_override("font_color",Color("ffafa0"))


func close() -> void:
	replace_run.hide()
	skill_page.cancel_edit()
	if visible and field != null:
		field.town_escape_guard = 0.2
	hide()
	busy = false


func _cancel() -> void:
	if busy:
		return
	if skill_page.visible:
		if not skill_page.cancel_edit():
			_show_skills(false)
			_focus_destination()
	else:
		close()
		cancelled.emit()


func _input(event: InputEvent) -> void:
	if not visible or replace_run.visible:
		return
	if Marker.toggle_key(guide_toggle,event): return
	if event is InputEventKey and event.pressed and not event.echo and event.keycode in [KEY_ENTER, KEY_KP_ENTER]:
		# Let the focused control finish an edit or choose another destination.
		var focus:=get_viewport().gui_get_focus_owner()
		if skill_page.editing() or focus==back_button or focus==guide_toggle:
			return
		if gate.visible and focus and focus.get_parent()==level_list and focus!=level_buttons.get(selected_level):
			return
		get_viewport().set_input_as_handled()
		_confirm()
	elif event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		_cancel()


func _fit_panel() -> void:
	if not is_inside_tree() or not is_instance_valid(panel):
		return
	var area := get_viewport().get_visible_rect().size
	panel.scale = Vector2.ONE * minf(area.x/SIZE.x, area.y/SIZE.y)
	panel.position = ((area-SIZE*panel.scale)*0.5).round()


func _draw_steps() -> void:
	ATLAS.rule(panel,Vector2(47,73),Vector2(1392,73))
	if _wallet and _wallet.visible:
		var digits := _wallet.get_theme_font("font").get_string_size(_wallet.text,HORIZONTAL_ALIGNMENT_LEFT,-1,22).x
		panel.draw_texture_rect(preload("res://art/ui/combat/icon_coin.png"),Rect2(1356-digits,29,24,24),false)
	var hints := ["左键|选择地区","Enter|确定","Esc|返回村庄"]
	if skill_page.visible:
		if skill_page.editing():
			hints = ["左键|选择位置","Esc|取消换位"]
		else:
			hints = ["左键|选择 / 拖动","右键|卸下","Enter|确认出发","Esc|返回选关"]
	F.keys(panel,hints)


func _draw_gate() -> void:
	ATLAS.rail(gate,398)
	ATLAS.section(gate,Vector2(50,135),"雾门",313)
	if preview.texture:
		var frame := preview.get_rect()
		ATLAS.plate(gate,frame.grow(3),Color("74532f"),F.DEEP,F.BRASS,4,1.6)
		gate.draw_rect(frame.grow(1),F.HONEY,false,1)
		for corner in [frame.position, frame.end, Vector2(frame.position.x,frame.end.y), Vector2(frame.end.x,frame.position.y)]:
			F.diamond(gate,corner,7,F.GOLD)
	ATLAS.rule(gate,Vector2(456,636),Vector2(1378,636))
	if selected_level == &"patrol_c02" and field and not field.town_done(&"c02_cleared") and feedback.text.is_empty():
		_draw_recommendation()


func _draw_recommendation() -> void:
	var couple := [PAIRS.SALT,PAIRS.MIST]
	ATLAS.text(gate,Vector2(463,690),"推荐搭配",18,F.MUTED,HORIZONTAL_ALIGNMENT_LEFT)
	for i in 2:
		var x := 588+i*145
		SPELL.draw_seal(gate,couple[i],Vector2(x,690),54)
		ATLAS.text(gate,Vector2(x+35,690),SKILL_NAMES.title(couple[i]),19,F.PAPER,HORIZONTAL_ALIGNMENT_LEFT)
	ATLAS.text(gate,Vector2(680,690),"＋",20,F.GOLD)
	ATLAS.text(gate,Vector2(860,690),"→",22,F.GOLD)
	ATLAS.text(gate,Vector2(900,690),PAIRS.pair_summary(couple),21,F.HONEY,HORIZONTAL_ALIGNMENT_LEFT)


func _draw_destination(b: Button, id: StringName, title: String, badge: String, cover: Texture2D) -> void:
	var chosen := id == selected_level
	var hot := chosen or b.is_hovered() or b.has_focus()
	var bounds := Rect2(Vector2.ZERO,b.size).grow(-3)
	ATLAS.plate(b,bounds, Color("3a2e2c") if hot else Color("28222bd9"),Color("1a1620bf"), F.BRASS if hot else F.LINE)
	if hot:
		ATLAS.highlight(b,bounds.grow(-2),chosen)
	var center := b.size.y * 0.5
	if cover:
		var extent := Vector2(90, minf(62,b.size.y-22))
		var thumb := Rect2(Vector2(18,center-extent.y*0.5),extent)
		var src := Vector2(cover.get_size().y*extent.aspect(),cover.get_size().y)
		b.draw_rect(thumb.grow(1),F.BRASS if hot else F.LINE)
		b.draw_texture_rect_region(cover,thumb,Rect2((cover.get_size()-src)*0.5,src),Color.WHITE if hot else Color("c4b4b2"))
	ATLAS.text(b,Vector2(122,center if badge.is_empty() else center-13),title,18,F.HONEY if hot else F.PAPER,HORIZONTAL_ALIGNMENT_LEFT)
	if not badge.is_empty():
		ATLAS.text(b,Vector2(122,center+14),badge,15,F.GOLD if chosen else F.MUTED,HORIZONTAL_ALIGNMENT_LEFT)

extends Control

const BINDINGS := preload("res://scripts/settings/controls.gd")
const SKIN := preload("res://scripts/hd2d/skill_folio.gd")
const F := SKIN.F

const SKILLS := preload("res://data/skills/skill_data.gd")
const QUALITY := preload("res://scripts/upgrade/skill_quality_visual.gd")
const ABILITIES := preload("res://data/alchemy_abilities/alchemy_ability_data.gd")
const RUNE_CATALOG := preload("res://scripts/alchemy/workshop_catalog.gd")
const COMBO_TIPS := {
	&"combo_furnace": "靠近三根木桩点亮余火，往想喷火的方向走出火星区域。",
	&"combo_thunder_coat": "测试受击时，金色雷衣破开并显示减伤。附近有攻击者时会回击。",
	&"combo_tide_mirror": "发射测试敌弹，观察青色水镜挡弹、反向推出水浪。",
	&"combo_rewind_anchor": "召出一组测试追兵，观察脚点锚印和追兵退回原位。",
	&"combo_cleanser": "靠近木桩按空格闪避，落地后加速脱离。也可布置孢子区验证净化。",
	&"combo_crystal_gate": "靠近木桩时朝同一方向跑一段。看到出口后，在入口按空格。",
	&"combo_crystal_wall": "把三根木桩放到同一侧可检查墙体生成。绕墙需在实战验证。",
	&"combo_opening_counter": "靠近木桩并显示前摇。脚下亮起金色火星，稍后在角色周围踩踏。",
	&"combo_dew_pickup": "用测试击杀事件生成露滴，缺血时走过去拾取。",
	&"combo_moth_lamp": "布好弯折路线，观察火头沿同一条引线依次烧过三根木桩。",
	&"combo_hot_rivet": "前排挡住母星后，三枚铜星飞向扇形排列的后排。",
	&"combo_polarizer": "站着看三面晶壁在精英脚下合围。靠近它的木桩也会被塌缩击中。",
	&"combo_crystal_rollers": "三根木桩逐个偏离中线，观察长大的晶核能否碾到后两根。",
	&"combo_copy_film": "两根可移动木桩会被拉向同一个缝口。夹合时观察它们的位置与掉血时刻。",
	&"combo_distilling_scales": "布置后会受到一次 18 点测试攻击。观察秤盘承压反倾、蒸汽喷敌，以及实际扣血。",
	&"combo_louver_lamp": "面对木桩站定，看扇形火光一次扫中前方的目标。",
	&"combo_rain_rack": "雨架会自行落雨。可同时观察迷雾瓶铺雾、冷凝管落水和雨架齐落。",
	&"combo_sluice_gate": "看两侧水闸同时合拢，夹在中间的木桩各受一次伤害。",
	&"combo_tilting_slab": "点「布置可移动木桩」，观察一块岩板把多根木桩掀向同一侧。",
	&"combo_soul_record": "选择五根木桩，观察最近三根身上的蜡印同时震响。",
}
const BASE_EXAMPLES := {
	&"sk_flow_baffle": "布置可移动木桩",
	&"sk_crystal_spring": "布置可移动木桩",
	&"sk_effigy_wax": "布置远近与精英",
}
const TEST_CONDITIONS := {
	&"combo_tilting_slab": "布置可移动木桩",
	&"combo_thunder_coat": "测试受击",
	&"combo_tide_mirror": "发射测试敌弹",
	&"combo_rewind_anchor": "模拟追兵靠近",
	&"combo_crystal_wall": "布置两路来敌",
	&"combo_cleanser": "布置测试孢子区",
	&"combo_opening_counter": "显示测试前摇",
	&"combo_dew_pickup": "生成测试露滴",
	&"combo_moth_lamp": "布置弯折引线",
	&"combo_hot_rivet": "布置扇形后排",
	&"combo_polarizer": "布置晶牢内外目标",
	&"combo_crystal_rollers": "布置错列木桩",
	&"combo_copy_film": "布置可牵引双桩",
	&"combo_distilling_scales": "试挡一次攻击",
}

var stage
var _panel: PanelContainer
var _body: VBoxContainer
var _family_options: OptionButton
var _retry_family: Button
var _fold_button: Button
var _status: Label
var _runes: OptionButton
var _example: Button
var _rune_text: Label
var _basic_attack_toggle: CheckButton
var _dummy_options: OptionButton
var _tabs: TabBar
var _scroll: ScrollContainer
var _skills_page: VBoxContainer
var _combos_page: VBoxContainer
var _skill_details: HBoxContainer
var _selected_name: Label
var _cooldown: Label
var _level_controls: HBoxContainer
var _levels: Array[Button] = []
var _skill_names: Dictionary[StringName, Button] = {}
var _skill_toggles: Dictionary[StringName, Button] = {}
var _combo_buttons: Dictionary[StringName, Button] = {}
var _selected_skill: StringName = &""
var _selected_combo: StringName = &""
var _combo_tip: Label
var _test_condition_button: Button
var _refresh_left := 0.0
var _selection_style: StyleBoxFlat
var _illustrated := SKIN.ART.enabled()


func setup(source) -> void:
	stage = source
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_build()
	_refresh()


func toggle_panel() -> void:
	_body.visible = not _body.visible
	_fold_button.text = "收起" if _body.visible else "展开"
	_panel.anchor_bottom = 1.0 if _body.visible else 0.0
	_panel.offset_bottom = -16.0 if _body.visible else 59.0
	_refresh()


func _process(delta: float) -> void:
	if not is_visible_in_tree() or not is_instance_valid(stage) or not _body.visible:
		return
	_refresh_left -= delta
	if _refresh_left <= 0.0:
		_refresh_left = 0.10
		_refresh_status()


func _build() -> void:
	_selection_style = StyleBoxFlat.new()
	_selection_style.bg_color = Color("#593723")
	_selection_style.border_color = Color("#869575")
	_selection_style.set_border_width_all(1)
	_selection_style.set_corner_radius_all(3)
	_selection_style.content_margin_left = 5.0
	_selection_style.content_margin_right = 5.0
	_panel = PanelContainer.new()
	_panel.name = "SkillTestControls"
	add_child(_panel)
	_panel.anchor_bottom = 1.0
	_panel.offset_left = 16.0
	_panel.offset_top = 16.0
	_panel.offset_right = 360.0
	_panel.offset_bottom = -16.0
	if _illustrated:
		SKIN.install(_panel)
		SKIN.panel(_panel, 10)
		_panel.offset_right = 428
		_selection_style.bg_color = F.COPPER
		_selection_style.border_color = F.GOLD
	else:
		_panel.add_theme_stylebox_override("panel", _panel_style())

	var contents := VBoxContainer.new()
	contents.add_theme_constant_override("separation", 9)
	_panel.add_child(contents)
	var header := HBoxContainer.new()
	contents.add_child(header)
	var title := _label("技能测试场", 20)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(title)
	_fold_button = _button(header, "收起", toggle_panel)
	_fold_button.tooltip_text = "Tab 展开或收起测试面板"
	_button(header, "返回菜单", stage.return_to_menu)
	if _illustrated:
		SKIN.heading(title, 20, "laurel", 25)
		SKIN.rule(contents)

	_body = VBoxContainer.new()
	_body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_body.add_theme_constant_override("separation", 8)
	contents.add_child(_body)
	_body.add_child(_label("%s 移动   %s 闪避   Tab 面板" % [BINDINGS.movement(), BINDINGS.label("dodge")], 13, Color("#bfccc1")))
	_button(_body, "五槽构筑 · 炼金反应测试　›", stage.open_quality_test)
	_button(_body, "基础符文试放　›", stage.open_quality_test.bind(true)).name = "OpenBaseRuneTrials"
	_status = _label("", 14, Color("#dbe5d6"))
	_body.add_child(_status)
	_build_arena_controls()

	_tabs = TabBar.new()
	_tabs.focus_mode = Control.FOCUS_NONE
	_tabs.add_tab("基础技能  %d" % SKILLS.ROWS.size())
	_tabs.add_tab("组合技  %d" % SKILLS.CHAINS.size())
	if _illustrated:
		SKIN.tab_bar(_tabs)
	_tabs.tab_changed.connect(_show_page)
	_body.add_child(_tabs)

	_scroll = ScrollContainer.new()
	_scroll.name = "SkillList"
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_scroll.custom_minimum_size.y = 110.0
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.get_v_scroll_bar().focus_mode = Control.FOCUS_NONE
	_body.add_child(_scroll)
	var pages := VBoxContainer.new()
	pages.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_scroll.add_child(pages)
	_skills_page = VBoxContainer.new()
	pages.add_child(_skills_page)
	_combos_page = VBoxContainer.new()
	pages.add_child(_combos_page)
	_build_lists()

	_skill_details = HBoxContainer.new()
	_selected_name = _label("", 15)
	_selected_name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_skill_details.add_child(_selected_name)
	_cooldown = _label("", 13, Color("#bfccc1"))
	_skill_details.add_child(_cooldown)
	_body.add_child(_skill_details)

	_level_controls = HBoxContainer.new()
	_level_controls.add_child(_label("等级", 14))
	for level in range(1, 6):
		var button := _button(_level_controls, str(level), _set_level.bind(level))
		button.name = "Level%d" % level
		button.toggle_mode = true
		button.add_theme_stylebox_override("pressed", _selection_style)
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_levels.append(button)
	_body.add_child(_level_controls)
	_combo_tip = _label("", 14, Color("#f6d38d"))
	_combo_tip.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_body.add_child(_combo_tip)
	_test_condition_button = _button(_body, "", _trigger_test_condition)
	_test_condition_button.name = "TestCondition"
	_show_page(0)


func _build_arena_controls() -> void:
	var presets := HBoxContainer.new()
	_body.add_child(presets)
	presets.add_child(_label("四系触发测试", 14))
	_family_options = OptionButton.new()
	_family_options.add_item("普通测试")
	for attribute: String in stage.FAMILY_PRESETS:
		_family_options.add_item(attribute + " · 一级")
	presets.add_child(_family_options)
	_family_options.item_selected.connect(_choose_family)
	_retry_family = _button(presets, "重试本系", func(): _choose_family(_family_options.selected))
	var options := HBoxContainer.new()
	_runes = OptionButton.new()
	_runes.name = "TestRune"
	_runes.focus_mode = Control.FOCUS_NONE
	_runes.add_item("无符文")
	_runes.set_item_metadata(0, "initial")
	for rune: Dictionary in ABILITIES.ABILITIES:
		var grades := RUNE_CATALOG.GRADES if RUNE_CATALOG.GRADE_EFFECTS.has(rune.id) else ["common"]
		for grade: String in grades:
			var key := RUNE_CATALOG.item_key(rune.id, false, 0, "", false, grade)
			_runes.add_item(RUNE_CATALOG.item(key).name)
			_runes.set_item_metadata(_runes.item_count - 1, key)
			if _illustrated:
				_runes.set_item_icon(_runes.item_count - 1, SKIN.RUNES.texture(rune.id))
	_runes.item_selected.connect(_choose_rune)
	options.add_child(_runes)
	_example = _button(options, "试放示例", _try_rune)
	_basic_attack_toggle = _check_button(options, "魔法弹", stage.set_test_basic_attack)
	_basic_attack_toggle.name = "BasicAttack"
	_body.add_child(options)

	var tools := HBoxContainer.new()
	_dummy_options = OptionButton.new()
	_dummy_options.name = "DummyCount"
	_dummy_options.focus_mode = Control.FOCUS_NONE
	for count in [1, 3, 5]:
		_dummy_options.add_item("%d 根木桩" % count, count)
	_dummy_options.item_selected.connect(_change_dummy_count)
	tools.add_child(_dummy_options)
	if _illustrated:
		for menu: OptionButton in [_runes, _family_options, _dummy_options]:
			SKIN.menu(menu)
			menu.add_theme_font_size_override("font_size", 15)
	_button(tools, "半血", stage.set_test_half_health.bind(true))
	_button(tools, "满血", stage.set_test_half_health.bind(false))
	_body.add_child(tools)

	var actions := HBoxContainer.new()
	_button(actions, "重置冷却", stage.reset_test_cooldowns)
	_button(actions, "清空技能", _clear_skills)
	_body.add_child(actions)

	_rune_text = _label("", 13, Color("#f6d38d"))
	_rune_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_body.add_child(_rune_text)


func _choose_family(index: int) -> void:
	var attribute: String = "" if index == 0 else stage.FAMILY_PRESETS.keys()[index - 1]
	stage.apply_family_preset(attribute)
	_selected_skill = stage.FAMILY_PRESETS.get(attribute, &"")
	_selected_combo = &""
	_tabs.current_tab = 0
	_refresh()


func _choose_rune(index: int) -> void:
	stage.set_test_rune(_runes.get_item_metadata(index))
	_refresh()

func _try_rune() -> void:
	stage.prepare_rune_example()
	_selected_combo = &""
	_selected_skill = stage.test_skills().runtimes[0].skill_id
	_tabs.current_tab = 0
	_refresh()


func _build_lists() -> void:
	for skill: Dictionary in SKILLS.ROWS:
		var id := StringName(skill.id)
		var row := HBoxContainer.new()
		_skills_page.add_child(row)
		if _illustrated:
			row.add_child(SKIN.badge(SKIN.SPELLS.texture(id), 28))
		var name_button := _button(row, "", _select_skill.bind(id))
		name_button.name = "Select_" + String(id)
		name_button.alignment = HORIZONTAL_ALIGNMENT_LEFT
		name_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		name_button.toggle_mode = true
		name_button.add_theme_stylebox_override("pressed", _selection_style)
		name_button.add_theme_font_size_override("font_size", 15)
		name_button.tooltip_text = skill.get("description", "点击选择并调整技能等级")
		var quality_name := QUALITY.quality_label(id)
		if not quality_name.is_empty():
			QUALITY.style_choice_button(name_button, id)
			name_button.icon = QUALITY.icon_for(id)
			name_button.add_theme_constant_override("icon_max_width", 18)
			name_button.tooltip_text = "%s品质\n%s" % [quality_name, name_button.tooltip_text]
			name_button.accessibility_description = name_button.tooltip_text
		_skill_names[id] = name_button
		var toggle := _button(row, "", _toggle_skill.bind(id))
		toggle.name = "Equip_" + String(id)
		toggle.custom_minimum_size.x = 52.0
		_skill_toggles[id] = toggle

	var guidance := _label("点击配方装备两项素材。标有「融合」的配方只施放新招。", 13, Color("#bfccc1"))
	guidance.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_combos_page.add_child(guidance)
	for combo: Dictionary in SKILLS.CHAINS:
		var id := StringName(combo.id)
		var first: Dictionary = SKILLS.by_id(combo.parents[0])
		var second: Dictionary = SKILLS.by_id(combo.parents[1])
		var button := _button(_combos_page, "%s   %s + %s" % [combo.name, first.name, second.name],
			_equip_combo.bind(id))
		button.name = String(id)
		button.alignment = HORIZONTAL_ALIGNMENT_LEFT
		button.add_theme_font_size_override("font_size", 14)
		button.toggle_mode = true
		button.add_theme_stylebox_override("pressed", _selection_style)
		button.tooltip_text = str(COMBO_TIPS.get(id, "")).replace("空格", BINDINGS.label("dodge"))
		_combo_buttons[id] = button


func _show_page(index: int) -> void:
	_skills_page.visible = index == 0
	_combos_page.visible = index == 1
	_level_controls.visible = index == 0
	_skill_details.visible = index == 0
	_combo_tip.visible = index == 1
	_refresh_test_condition_button()
	_scroll.scroll_vertical = 0

func _trigger_test_condition() -> void:
	if _tabs.current_tab == 0 and (_selected_skill == &"sk_mica_armor" or BASE_EXAMPLES.has(_selected_skill)):
		stage.prepare_test_condition(_selected_skill)
		_refresh()
	elif TEST_CONDITIONS.has(_selected_combo):
		stage.prepare_test_condition(_selected_combo)
		_refresh()

func _refresh_test_condition_button() -> void:
	var caption: String = TEST_CONDITIONS.get(_selected_combo, "")
	var manager: SkillManager = stage.test_skills()
	var runtime := manager.runtime_for(_selected_skill)
	if _tabs.current_tab == 0 and BASE_EXAMPLES.has(_selected_skill) and runtime != null and manager.fusion_for(runtime).is_empty():
		_test_condition_button.text = BASE_EXAMPLES[_selected_skill]
		_test_condition_button.visible = true
		return
	if _tabs.current_tab == 0 and _selected_skill == &"sk_mica_armor" and runtime != null and manager.fusion_for(runtime).is_empty():
		_test_condition_button.text = "模拟受击（20 点）"
		_test_condition_button.visible = true
		return
	_test_condition_button.text = caption
	_test_condition_button.visible = _tabs.current_tab == 1 and not caption.is_empty()


func _select_skill(id: StringName) -> void:
	_selected_skill = id
	_refresh()


func _toggle_skill(id: StringName) -> void:
	_selected_skill = id
	_selected_combo = &""
	stage.toggle_test_skill(id)
	_refresh()


func _set_level(level: int) -> void:
	if _selected_skill != &"":
		stage.set_test_skill_level(_selected_skill, level)
		_refresh()


func _equip_combo(id: StringName) -> void:
	_selected_combo = id
	_selected_skill = StringName(SKILLS.combo_by_id(id).parents[0])
	stage.equip_test_combo(id)
	_refresh()


func _clear_skills() -> void:
	_selected_combo = &""
	stage.clear_test_skills()
	_refresh()


func _change_dummy_count(index: int) -> void:
	stage.set_test_dummy_count(_dummy_options.get_item_id(index))


func _refresh() -> void:
	var manager: SkillManager = stage.test_skills()
	for index in _runes.item_count:
		if String(_runes.get_item_metadata(index)) == stage.workshop_combat.item_key:
			_runes.select(index)
	var rune := ABILITIES.by_id(manager.ability_id)
	_example.disabled = rune.is_empty()
	_rune_text.visible = not rune.is_empty()
	if not rune.is_empty():
		_rune_text.text = "%s · %s" % [rune.trait, stage.workshop_combat.item.get("desc", rune.desc)]
	_basic_attack_toggle.set_pressed_no_signal(stage.test_basic_attack)
	_dummy_options.select(_dummy_options.get_item_index(stage.test_dummy_count))
	for skill: Dictionary in SKILLS.ROWS:
		var id := StringName(skill.id)
		var name_button: Button = _skill_names[id]
		var toggle: Button = _skill_toggles[id]
		var runtime := manager.runtime_for(id)
		var equipped := runtime != null
		name_button.text = "%s  ·  %s" % [skill.name, skill.attribute]
		if ABILITIES.supports(manager.ability_id, id) and manager.fusion_for(runtime).is_empty():
			name_button.text += "  ◆"
		if equipped:
			name_button.text += "  Lv.%d" % runtime.level
		name_button.set_pressed_no_signal(id == _selected_skill)
		toggle.text = "移除" if equipped else "装备"
	for id in _combo_buttons:
		var preset := SKILLS.combo_by_id(id)
		var pair: Array = preset.parents
		var label := "融合 · " + String(preset.name) if preset.get("fusion", false) else String(preset.name)
		_combo_buttons[id].text = "%s   %s + %s%s" % [label, SKILLS.by_id(pair[0]).name,
			SKILLS.by_id(pair[1]).name, "  ◆" if ABILITIES.supports(manager.ability_id, id) else ""]
		_combo_buttons[id].set_pressed_no_signal(id == _selected_combo)
	_basic_attack_toggle.text = "魔法弹 ◆" if ABILITIES.supports(manager.ability_id, "magic_bolt") else "魔法弹"
	_combo_tip.text = str(COMBO_TIPS.get(_selected_combo, "装好技能后，仍按原本的条件触发。")).replace("空格", BINDINGS.label("dodge"))
	if _selected_combo == &"combo_crystal_gate" and manager.has_rune(&"reversal"):
		_combo_tip.text += " 穿过去后，在出口再按一次%s可以返回。" % BINDINGS.label("dodge")
	elif _selected_combo == &"combo_hot_rivet" and manager.has_rune(&"bounce"):
		_combo_tip.text += " 碎星打中后，观察侧面木桩能否接到弹射。"
	_refresh_test_condition_button()
	_refresh_status()


func _refresh_status() -> void:
	_family_options.select(stage.FAMILY_PRESETS.keys().find(stage.family_preset) + 1)
	_retry_family.disabled = stage.family_preset.is_empty()
	var manager: SkillManager = stage.test_skills()
	_status.text = "已装备 %d   组合 %d   生命 %.0f / %.0f" % [
		manager.runtimes.size(), manager.unlocked_chains().size(), stage.hp, stage.MAX_HP]
	var runtime := manager.runtime_for(_selected_skill)
	_selected_name.text = SKILLS.by_id(_selected_skill).get("name", "选择技能")
	_cooldown.text = "" if _selected_skill == &"" else "未装备"
	if runtime != null:
		_cooldown.text = "冷却 %.1f 秒" % runtime.cooldown_left if not runtime.ready() else "就绪"
		var fusion := manager.fusion_for(runtime)
		if not fusion.is_empty():
			_cooldown.text = "已融合 · %s" % fusion.name
	if _tabs.current_tab == 0 and _selected_skill == &"sk_mica_armor" and runtime != null and manager.fusion_for(runtime).is_empty():
		var layers := manager.mica_layers()
		_cooldown.text = "剩余 %d 片　%s" % [layers, _cooldown.text]
		_test_condition_button.disabled = layers <= 0
	else:
		_test_condition_button.disabled = false
	for index in _levels.size():
		_levels[index].disabled = runtime == null
		_levels[index].set_pressed_no_signal(runtime != null and runtime.level == index + 1)


func _button(parent: Container, caption: String, action: Callable) -> Button:
	var button := Button.new()
	button.focus_mode = Control.FOCUS_NONE
	button.custom_minimum_size.y = 27.0
	button.add_theme_font_size_override("font_size", 14)
	if _illustrated:
		button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	button.text = caption
	button.pressed.connect(action)
	parent.add_child(button)
	return button


func _check_button(parent: Container, caption: String, action: Callable) -> CheckButton:
	var button := CheckButton.new()
	button.focus_mode = Control.FOCUS_NONE
	button.add_theme_font_size_override("font_size", 14)
	button.text = caption
	button.toggled.connect(action)
	parent.add_child(button)
	return button


func _label(content: String, size: int, color := Color("#f1eadb")) -> Label:
	var label := Label.new()
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", color)
	label.text = content
	return label


func _panel_style() -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = Color("#24150fed")
	style.border_color = Color("#6c8068")
	style.set_border_width_all(1)
	style.set_corner_radius_all(7)
	style.set_content_margin_all(12.0)
	return style

extends Control
## The paused battle's skill desk. Points, random offers and the paid draft belong
## to Field; this view owns only inspection and pending replacement choices.

const SKILLS := preload("res://data/skills/skill_data.gd")
const QUALITY := preload("res://scripts/upgrade/skill_quality_visual.gd")
const RUNES := preload("res://data/alchemy_abilities/alchemy_ability_data.gd")
const INK := Color("#222820")
const RECESS := Color("#191f1a")
const SHEET := Color("#e8dabc")
const PRINT := Color("#3f3827")
const BIRCH := Color("#f1e8cb")
const HUSH := Color("#b5bcac")
const EDGE := Color("#566354")
const BRASS := Color("#d6ad73")
const MINT := Color("#9cc1ab")
const SHADE_MINT := Color("#40564a")
const RUST := Color("#e3a289")
const OUTFIT_ROWS := 6
const CANDIDATE_CARD_MIN_WIDTH := 178.0
const CANDIDATE_CARD_GAP := 11
const MAX_LEVEL := 5
const CARD_META := Color("#5b5140")
const CARD_RULE := Color("#baa783")
const ROSTER_STAMP := preload("res://ui/skill_alchemy/silhouette_ink.gdshader")
const ROSTER_STAMP_TINTS := {
	SKILLS.ATTRIBUTE_STARFIRE: Color("#e2a086"),
	SKILLS.ATTRIBUTE_TIDE: Color("#a2c8bc"),
	SKILLS.ATTRIBUTE_CRYSTAL_CORE: Color("#a7c1db"),
	SKILLS.ATTRIBUTE_AETHER: Color("#cbb7d4"),
}
const CLOCK := preload("res://ui/skill_alchemy/recast.svg")
const ATTRIBUTE_GLYPHS := {
	SKILLS.ATTRIBUTE_STARFIRE: preload("res://ui/skill_alchemy/starfire.svg"),
	SKILLS.ATTRIBUTE_TIDE: preload("res://ui/skill_alchemy/tide.svg"),
	SKILLS.ATTRIBUTE_CRYSTAL_CORE: preload("res://ui/skill_alchemy/crystal_core.svg"),
	SKILLS.ATTRIBUTE_AETHER: preload("res://ui/skill_alchemy/aether.svg"),
}
const CATEGORY_GLYPHS := {
	"进攻": preload("res://ui/skill_alchemy/attack.svg"),
	"控制": preload("res://ui/skill_alchemy/control.svg"),
	"机动": preload("res://ui/skill_alchemy/mobility.svg"),
	"回复": preload("res://ui/skill_alchemy/recovery.svg"),
	"防护": preload("res://ui/skill_alchemy/protection.svg"),
}

signal closed

const OPEN_SECONDS := 0.24
const CLOSE_SECONDS := 0.18
var _transition: Tween
var _reveal := 0.0
var _closing := false
var _shade: ColorRect

var field: Node
var _incoming: StringName
var _outgoing: StringName
var _inspected: StringName
var _message := ""
var _busy := false
var _serif: SystemFont
var _margin: MarginContainer
var _columns: HBoxContainer
var _roster: VBoxContainer
var _desk_scroll: ScrollContainer
var _desk: VBoxContainer
var _detail_actions: HBoxContainer
var _point_badge: Label
var _feedback: Label
var _close: Button
var _preferred_focus: Control
var _return_focus: String = ""
var _cards_grid: GridContainer
var _roll_button: Button
var _confirm: Button
var _legacy_cooldown_line: RegEx
var _roster_stamp_materials: Dictionary = {}

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	z_index = 50
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	focus_mode = Control.FOCUS_NONE
	mouse_filter = Control.MOUSE_FILTER_STOP
	_build_shell()
	hide()

func setup(source: Node) -> void:
	field = source

func open() -> bool:
	if not is_instance_valid(field) or not field.can_open_skill_alchemy():
		return false
	_clear_choice()
	_inspected = &""
	_message = ""
	_return_focus = ""
	_apply_reveal(0.0)
	show()
	refresh()
	_animate(true)
	return true

func close() -> void:
	if visible and not _closing:
		_animate(false)

func reverse_close() -> void:
	if visible and _closing:
		_animate(true)

func is_closing() -> bool:
	return _closing

func is_transitioning() -> bool:
	return _transition != null and _transition.is_running()

func close_immediately() -> void:
	if _transition != null:
		_transition.kill()
		_transition = null
	if not visible:
		return
	_apply_reveal(0.0)
	_finish_close()

func _animate(opening: bool) -> void:
	if _transition != null:
		_transition.kill()
	_closing = not opening
	var target := 1.0 if opening else 0.0
	var duration := (OPEN_SECONDS if opening else CLOSE_SECONDS) * maxf(0.18, absf(target - _reveal))
	_transition = create_tween().set_pause_mode(Tween.TWEEN_PAUSE_PROCESS).set_ignore_time_scale(true)
	_transition.tween_method(_apply_reveal, _reveal, target, duration).set_trans(Tween.TRANS_CUBIC) \
		.set_ease(Tween.EASE_OUT if opening else Tween.EASE_IN)
	_transition.tween_callback(_finish_motion)

func _apply_reveal(value: float) -> void:
	_reveal = value
	var anchor := size * Vector2(0.1, 0.88)
	if is_instance_valid(field):
		var q := field.get_node_or_null("Interface/CombatHUD/Bottom/Alchemy") as Control
		if q != null and q.size.x > 0.0:
			anchor = get_global_transform_with_canvas().affine_inverse() * (q.get_global_transform_with_canvas() * (q.size * 0.5))
	var center := size * 0.5
	_margin.pivot_offset = center
	_margin.position = anchor.lerp(center, value) - center
	_margin.scale = Vector2(lerpf(0.075, 1.0, value), lerpf(0.045, 1.0, value * (0.75 + 0.25 * value)))
	_margin.modulate.a = smoothstep(0.0, 0.55, value)
	_shade.color.a = 0.78 * smoothstep(0.04, 1.0, value)

func _finish_motion() -> void:
	_transition = null
	if _closing:
		_finish_close()

func _finish_close() -> void:
	_closing = false
	_clear_choice()
	_inspected = &""
	_message = ""
	hide()
	closed.emit()

func refresh() -> void:
	if _busy or not visible or not is_instance_valid(field) or _roster == null:
		return
	var held := get_viewport().gui_get_focus_owner()
	var focus_key := _return_focus
	_return_focus = ""
	if focus_key.is_empty() and is_instance_valid(held) and is_ancestor_of(held):
		focus_key = held.get_meta("focus_key", "")
	_synchronize_choices()
	_preferred_focus = null
	_roll_button = null
	_cards_grid = null
	_confirm = null
	_empty(_roster)
	_empty(_desk)
	_empty(_detail_actions)
	_detail_actions.hide()
	_point_badge.text = "%d" % maxi(0, int(field.skill_points))
	_build_roster()
	_build_desk()
	_feedback.text = _message
	_layout()
	_restore_focus.call_deferred(focus_key)

func _input(event: InputEvent) -> void:
	if not visible:
		return
	if event.is_action("alchemy"):
		get_viewport().set_input_as_handled()
		if event.is_pressed() and not event.is_echo():
			_request_close()
		return
	if event.is_action_pressed("ui_cancel") and not event.is_echo():
		get_viewport().set_input_as_handled()
		if is_transitioning():
			if not _closing:
				_request_close()
		elif not _inspected.is_empty():
			_close_details()
		elif not _incoming.is_empty():
			_back_from_replace()
		else:
			_request_close()
		return
	if is_transitioning() and (event is InputEventKey or event is InputEventMouse):
		get_viewport().set_input_as_handled()

func _request_close() -> void:
	if is_instance_valid(field):
		field.toggle_skill_alchemy()
	else:
		close()

func _build_shell() -> void:
	_shade = ColorRect.new()
	_shade.name = "BattleShade"
	_shade.color = Color("#141a16")
	_shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_shade)
	_shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	_margin = MarginContainer.new()
	_margin.name = "WorkbenchMargins"
	add_child(_margin)
	_margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var shell := PanelContainer.new()
	shell.name = "SkillAlchemyDesk"
	shell.add_theme_stylebox_override("panel", _style(INK, EDGE, 1, 4, 23.0))
	_margin.add_child(shell)
	var stack := VBoxContainer.new()
	stack.add_theme_constant_override("separation", 15)
	shell.add_child(stack)

	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 18)
	stack.add_child(header)
	var heading := VBoxContainer.new()
	heading.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	heading.add_theme_constant_override("separation", 2)
	header.add_child(heading)
	_label(heading, "局内炼金手记", 13, BRASS)
	_label(heading, "技能炼金", 36, BIRCH, true)
	var balance := HBoxContainer.new()
	balance.add_theme_constant_override("separation", 10)
	balance.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	header.add_child(balance)
	var balance_label := _label(balance, "可用技能点", 16, HUSH)
	balance_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	var counter := PanelContainer.new()
	counter.custom_minimum_size = Vector2(56, 46)
	counter.add_theme_stylebox_override("panel", _style(Color("#393127"), Color("#826b4b"), 1, 3, 5.0))
	balance.add_child(counter)
	_point_badge = _label(counter, "0", 26, BRASS)
	_point_badge.name = "AvailableSkillPoints"
	_point_badge.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_point_badge.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_close = _button(header, "返回战斗", "close", _request_close)
	_close.custom_minimum_size = Vector2(110, 43)
	_close.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_close.tooltip_text = "关闭后继续战斗；已炼制的候选保留。"
	_rule(stack)

	_columns = HBoxContainer.new()
	_columns.add_theme_constant_override("separation", 22)
	_columns.size_flags_vertical = Control.SIZE_EXPAND_FILL
	stack.add_child(_columns)

	var left := ScrollContainer.new()
	left.name = "RosterScroll"
	left.custom_minimum_size.x = 290.0
	left.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	left.follow_focus = true
	left.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_columns.add_child(left)
	_roster = VBoxContainer.new()
	_roster.name = "OwnedSkills"
	_roster.add_theme_constant_override("separation", 7)
	_roster.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left.add_child(_roster)

	var separator := VSeparator.new()
	separator.add_theme_stylebox_override("separator", _style(EDGE))
	_columns.add_child(separator)
	var right_column := VBoxContainer.new()
	right_column.add_theme_constant_override("separation", 7)
	right_column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right_column.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_columns.add_child(right_column)
	var right := ScrollContainer.new()
	right.name = "AlchemistNotes"
	# A long note or a large font must never increase the width of the
	# full-screen shell. Reflow candidates first; scroll only as a fallback.
	right.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	right.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_RESERVE
	_desk_scroll = right
	right.follow_focus = true
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right.size_flags_vertical = Control.SIZE_EXPAND_FILL
	right_column.add_child(right)
	right.resized.connect(_layout_candidate_columns)
	_desk = VBoxContainer.new()
	_desk.name = "NewSkillDraft"
	_desk.add_theme_constant_override("separation", 12)
	_desk.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_desk.size_flags_vertical = Control.SIZE_EXPAND_FILL
	right.add_child(_desk)
	_detail_actions = HBoxContainer.new()
	_detail_actions.name = "SkillDetailActions"
	_detail_actions.add_theme_constant_override("separation", 9)
	right_column.add_child(_detail_actions)
	_detail_actions.hide()

	_rule(stack)
	var footer := HBoxContainer.new()
	footer.add_theme_constant_override("separation", 12)
	stack.add_child(footer)
	_feedback = _label(footer, "", 15, BRASS)
	_feedback.name = "SkillAlchemyFeedback"
	_feedback.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_feedback.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_feedback.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_key(footer, "Tab")
	_label(footer, "切换焦点", 13, HUSH)
	_key(footer, "Enter")
	_label(footer, "执行", 13, HUSH)
	_key(footer, "Esc")
	_label(footer, "返回", 13, HUSH)
	resized.connect(func() -> void:
		_layout()
		_apply_reveal(_reveal))
	_layout()

func _build_roster() -> void:
	var roster := _runtimes()
	var limit := _limit()
	var section := HBoxContainer.new()
	_roster.add_child(section)
	var title := _label(section, "已装备技能", 23, BIRCH, true)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var count := _label(section, "%d / %d" % [roster.size(), limit], 16, HUSH)
	count.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	var hint := "点技能看详情，点右侧按钮选替换。" if not _incoming.is_empty() else "点技能看详情，点 ＋ 升级。"
	_label(_roster, hint, 14, MINT if not _incoming.is_empty() else HUSH)
	for index in limit:
		if index >= roster.size():
			_empty_slot(index)
		else:
			_roster_row(index, roster[index])

func _roster_row(index: int, runtime: SkillRuntime) -> void:
	var id := StringName(runtime.skill_id)
	var lv := int(runtime.level)
	var row_data := SKILLS.by_id(id)
	var selected := not _outgoing.is_empty() and _outgoing == id
	var inspecting := _inspected == id
	var panel := PanelContainer.new()
	panel.name = "Slot%d" % (index + 1)
	panel.mouse_filter = Control.MOUSE_FILTER_PASS
	panel.custom_minimum_size.y = 52.0
	var row_color := SHADE_MINT if selected else Color("#323022") if inspecting else RECESS
	var row_edge := BRASS if inspecting else MINT if selected else Color("#384237")
	var trim := _style(row_color, row_edge, 1, 3, 8.0)
	if not _incoming.is_empty():
		QUALITY.apply_frame(trim, id, 2)
	trim.set_content_margin(SIDE_TOP, 4.0)
	trim.set_content_margin(SIDE_BOTTOM, 4.0)
	panel.add_theme_stylebox_override("panel", trim)
	_roster.add_child(panel)
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", 7)
	panel.add_child(row)
	var slot := _label(row, "%02d" % (index + 1), 13, BRASS if selected else HUSH)
	slot.custom_minimum_size.x = 24
	slot.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	var inspect := _button(row, "", "inspect:" + String(id), _inspect_skill.bind(id))
	inspect.name = "InspectSlot%d" % (index + 1)
	inspect.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	inspect.custom_minimum_size = Vector2(50, 42)
	inspect.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	inspect.add_theme_stylebox_override("normal", _button_style(Color.TRANSPARENT, Color.TRANSPARENT))
	inspect.add_theme_stylebox_override("hover", _button_style(Color(0.8, 0.70, 0.48, 0.12), Color.TRANSPARENT))
	inspect.add_theme_stylebox_override("pressed", _button_style(Color(0.8, 0.70, 0.48, 0.20), Color.TRANSPARENT))
	inspect.accessibility_name = "查看 %s Lv.%d 详情" % [String(row_data.get("name", id)), lv]
	var details := VBoxContainer.new()
	details.mouse_filter = Control.MOUSE_FILTER_IGNORE
	details.add_theme_constant_override("separation", 1)
	inspect.add_child(details)
	details.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	details.offset_left = 4.0
	details.offset_top = 1.0
	details.offset_right = -4.0
	var skill_name := String(row_data.get("name", id))
	var heading := HBoxContainer.new()
	heading.name = "EquippedSkillHeading"
	heading.mouse_filter = Control.MOUSE_FILTER_IGNORE
	heading.add_theme_constant_override("separation", 5)
	details.add_child(heading)
	var title := _label(heading, skill_name, 17, BIRCH, true)
	title.name = "EquippedSkillName"
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	var rank := _label(heading, "Lv.%d" % lv, 13, BRASS)
	rank.name = "EquippedSkillLevel"
	rank.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	var presentation := _candidate_presentation(id, {})
	var tags := _skill_tags(details, presentation.attribute, presentation.category, true)
	if not _incoming.is_empty():
		_add_quality_badge(tags, id, true)
	panel.tooltip_text = _equipped_skill_tooltip(runtime, skill_name, presentation.effect)
	inspect.tooltip_text = panel.tooltip_text
	if _incoming.is_empty():
		var plus := _button(row, "＋", "upgrade:" + String(id), _upgrade_skill.bind(id))
		plus.name = "UpgradeSlot%d" % (index + 1)
		plus.custom_minimum_size = Vector2(39, 39)
		plus.disabled = not field.can_skill_point_upgrade(id)
		plus.tooltip_text = "已达最高等级" if lv >= MAX_LEVEL else "%s Lv.%d → Lv.%d · 消耗 1 技能点" % [skill_name, lv, lv + 1]
		if not plus.disabled and _preferred_focus == null:
			_preferred_focus = plus
	else:
		var choice := _button(row, "已选" if selected else "替换此栏",
			"replace:" + String(id), _select_outgoing.bind(id), selected)
		choice.name = "ChooseSlot%d" % (index + 1)
		choice.custom_minimum_size = Vector2(82, 39)
		choice.tooltip_text = "标记「%s」Lv.%d 为待替换技能；确认前不消耗也不移除。" % [skill_name, lv]
		choice.accessibility_description = panel.tooltip_text
		if _preferred_focus == null:
			_preferred_focus = choice

func _equipped_skill_tooltip(runtime: SkillRuntime, skill_name: String, effect: String) -> String:
	var heading := "%s · Lv.%d" % [skill_name, runtime.level]
	var tier := QUALITY.quality_label(runtime.skill_id)
	if not tier.is_empty():
		heading += " · " + tier + "品质"
	var fusion: Dictionary = field.alchemy_system.skills.fusion_for(runtime)
	var target := runtime.skill_id
	if not fusion.is_empty():
		target = StringName(fusion.id)
		effect = "当前融合为「%s」，不再单独施放。\n%s" % [fusion.name, fusion.get("description", "")]
	var lines := PackedStringArray([heading])
	if not effect.is_empty():
		lines.append(effect)
	for rune: Dictionary in _active_runes_for(target):
		lines.append("%s · %s" % [rune.name, rune.desc])
	return "\n".join(lines)

func _active_runes_for(id: StringName) -> Array:
	return RUNES.ABILITIES.filter(func(rune: Dictionary) -> bool:
		return field.alchemy_system.skills.has_rune(rune.id) and RUNES.supports(rune.id, id))

func _empty_slot(index: int) -> void:
	var slot := PanelContainer.new()
	slot.custom_minimum_size.y = 45
	slot.add_theme_stylebox_override("panel", _style(INK, Color("#3e493b"), 1, 3, 9.0))
	_roster.add_child(slot)
	_label(slot, "%02d     空技能栏" % (index + 1), 14, Color("#a6ae9c"))

func _build_desk() -> void:
	var inspected: SkillRuntime = _runtime(_inspected) if not _inspected.is_empty() else null
	if inspected != null:
		_build_equipped_details(inspected)
		return
	var offers := _draft()
	var replacing := not _incoming.is_empty()
	var head := HBoxContainer.new()
	_desk.add_child(head)
	var desk_title := _label(head, "替换已装备技能" if replacing else "炼制新技能", 24, BIRCH, true)
	desk_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if not offers.is_empty():
		var eyebrow := _label(head, "已支付 · 学习不再扣点", 14, MINT)
		eyebrow.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	if offers.is_empty():
		_build_empty_draft()
	elif replacing:
		_build_replace_desk()
	else:
		_build_candidates(offers)

func _build_equipped_details(runtime: SkillRuntime) -> void:
	var head := HBoxContainer.new()
	_desk.add_child(head)
	var title := _label(head, "技能详情", 24, BIRCH, true)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var back := "返回替换" if not _incoming.is_empty() else ("返回炼制" if _draft().is_empty() else "返回候选")
	_button(head, back, "details_back", _close_details)
	var paper := PanelContainer.new()
	paper.name = "EquippedSkillDetails"
	var frame := _style(SHEET, CARD_RULE, 1, 3, 21.0)
	QUALITY.apply_frame(frame, runtime.skill_id)
	paper.add_theme_stylebox_override("panel", frame)
	_desk.add_child(paper)
	var content := VBoxContainer.new()
	content.add_theme_constant_override("separation", 12)
	paper.add_child(content)
	var id := runtime.skill_id
	var can_upgrade: bool = _incoming.is_empty() and field.can_skill_point_upgrade(id)
	var heading := HBoxContainer.new()
	content.add_child(heading)
	var name_label := _label(heading, _label_for(id), 28, PRINT, true)
	name_label.name = "InspectedSkillName"
	name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var rank := _label(heading, "Lv.%d" % runtime.level, 18, CARD_META)
	rank.name = "InspectedSkillLevel"
	var presentation := _candidate_presentation(id, {})
	_add_quality_badge(_skill_tags(content, presentation.attribute, presentation.category), id)
	_rule(content, CARD_RULE)
	var fusion: Dictionary = field.alchemy_system.skills.fusion_for(runtime)
	if fusion.is_empty():
		if not can_upgrade:
			var actual_cd: float = runtime.cooldown() * field.alchemy_system.skills.cooldown_scale
			var cooldown := _label(content, "当前等级冷却 · %s 秒" % (("%.2f" % actual_cd).rstrip("0").trim_suffix(".")), 16, CARD_META)
			cooldown.name = "InspectedSkillCooldown"
		_detail_line(content, "InspectedSkillEffect", presentation.effect)
		var combo: Dictionary = field.alchemy_system.upgrades.matching_combo(id)
		if not combo.is_empty():
			_detail_line(content, "InspectedSkillCombo", "已解锁组合「%s」，原技能仍可单独施放。" % combo.name)
	else:
		_detail_line(content, "InspectedSkillFusion", "当前融合：%s。素材不再单独施放。\n%s" % [fusion.name, fusion.get("description", "")])
		_detail_line(content, "InspectedSkillEffect", "素材原效果\n" + String(presentation.effect))
	var active_id := id if fusion.is_empty() else StringName(fusion.id)
	for rune: Dictionary in _active_runes_for(active_id):
		_detail_line(content, "InspectedRune", "%s · %s" % [rune.name, rune.desc])
	if can_upgrade:
		_build_rank_comparison(content, runtime)
	elif runtime.level >= MAX_LEVEL:
		_detail_line(content, "InspectedSkillMaxRank", "已达最高等级")


func _build_rank_comparison(content: VBoxContainer, runtime: SkillRuntime) -> void:
	_rule(content, CARD_RULE)
	var compare := VBoxContainer.new()
	compare.name = "SkillRankComparison"
	compare.add_theme_constant_override("separation", 4)
	content.add_child(compare)
	var top := HBoxContainer.new()
	compare.add_child(top)
	var heading := _label(top, "升级预览", 18, PRINT, true)
	heading.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var rank := _label(top, "Lv.%d → Lv.%d" % [runtime.level, runtime.level + 1], 17, SHADE_MINT)
	rank.name = "InspectedSkillRankProgress"
	var rows: Array[Dictionary] = field.alchemy_system.upgrades.equipped_rank_stats(runtime)
	for stat in rows:
		var line := HBoxContainer.new()
		line.name = "RankStat" + str(stat.key)
		compare.add_child(line)
		var title := _label(line, str(stat.label), 14, CARD_META)
		title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var before := _label(line, str(stat.before_text), 14, CARD_META)
		before.name = "Current"
		before.custom_minimum_size.x = 76
		before.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		var arrow := _label(line, "→", 13, CARD_META)
		arrow.custom_minimum_size.x = 26
		arrow.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		var raised := not is_equal_approx(float(stat.before), float(stat.after))
		var after := _label(line, str(stat.after_text), 14, SHADE_MINT if raised else CARD_META)
		after.name = "Next"
		after.custom_minimum_size.x = 76
		after.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	# The action remains reachable even when longer comparison rows scroll.
	_detail_actions.show()
	var hint := _label(_detail_actions, "伤害为基础数值，不含目标状态及符文效果。", 12, HUSH)
	hint.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hint.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var id := runtime.skill_id
	var upgrade := _button(_detail_actions, "升级 · 1 点", "details_upgrade:" + String(id), _upgrade_skill.bind(id), true)
	upgrade.name = "InspectedSkillUpgrade"
	upgrade.custom_minimum_size = Vector2(108, 36)


func _detail_line(parent: VBoxContainer, node_name: String, copy: String) -> void:
	if copy.strip_edges().is_empty():
		return
	var line := _label(parent, copy, 17, PRINT)
	line.name = node_name
	line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART

func _inspect_skill(id: StringName) -> void:
	if _busy or _runtime(id) == null:
		return
	_inspected = id
	_return_focus = "inspect:" + String(id)
	refresh()

func _close_details() -> void:
	_return_focus = "inspect:" + String(_inspected)
	_inspected = &""
	refresh()

func _build_empty_draft() -> void:
	_label(_desk, "炼制后从未掌握的技能中选一种。", 15, HUSH)
	var space := VBoxContainer.new()
	space.name = "UnrolledDraft"
	space.size_flags_vertical = Control.SIZE_EXPAND_FILL
	space.add_theme_constant_override("separation", 16)
	_desk.add_child(space)
	var top := Control.new()
	top.custom_minimum_size.y = 37
	top.size_flags_vertical = Control.SIZE_EXPAND_FILL
	space.add_child(top)
	var title := _label(space, "炼制台还没有候选", 25, BIRCH, true)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var copy := _label(space, "花费 1 技能点，炼出最多 3 项新技能。", 17, HUSH)
	copy.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_roll_button = _button(space, "炼制 · 1 点", "roll", _roll, true)
	_roll_button.name = "RollDraft"
	_roll_button.custom_minimum_size = Vector2(210, 49)
	_roll_button.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_roll_button.disabled = not field.can_roll_skill_draft()
	if not _roll_button.disabled:
		_preferred_focus = _roll_button
	var below := Control.new()
	below.custom_minimum_size.y = 35
	below.size_flags_vertical = Control.SIZE_EXPAND_FILL
	space.add_child(below)

func _build_candidates(offers: Array) -> void:
	var full := _is_full()
	var info := "技能栏已满。先选新技能，再选要替换的旧栏位。" if full else "选定一项即可学习；关窗不会丢失这组候选。"
	var note := _label(_desk, info, 15, BRASS if full else HUSH)
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_cards_grid = GridContainer.new()
	_cards_grid.name = "CandidateCards"
	_cards_grid.columns = 3
	_cards_grid.add_theme_constant_override("h_separation", CANDIDATE_CARD_GAP)
	_cards_grid.minimum_size_changed.connect(_layout_candidate_columns.call_deferred)
	_cards_grid.add_theme_constant_override("v_separation", 12)
	_cards_grid.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_desk.add_child(_cards_grid)
	var first := true
	for index in mini(3, offers.size()):
		var offer: Dictionary = offers[index]
		if StringName(offer.get("skill_id", "")) == &"":
			continue
		var button := _candidate_card(_cards_grid, offer, index, full)
		if first:
			_preferred_focus = button
			first = false
	var actions := HBoxContainer.new()
	actions.add_theme_constant_override("separation", 12)
	_desk.add_child(actions)
	var message := _label(actions, "重炼会替换当前候选，已花费的点数不退还。", 13, HUSH)
	message.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	message.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	message.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_roll_button = _button(actions, "重新炼制 · 1 点", "roll", _roll)
	_roll_button.name = "RerollDraft"
	_roll_button.disabled = not field.can_roll_skill_draft()
	_roll_button.tooltip_text = "需要额外 1 点；未选候选将被替换。" if not _roll_button.disabled else "暂无可用于重炼的技能点或候选；当前候选仍可学习。"

func _candidate_card(parent: Control, card: Dictionary, index: int, full: bool) -> Button:
	var id := StringName(card.skill_id)
	var paper := PanelContainer.new()
	paper.name = "Candidate%d" % (index + 1)
	paper.custom_minimum_size = Vector2(CANDIDATE_CARD_MIN_WIDTH, 262.0)
	paper.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var frame := _style(SHEET, Color("#b9a179"), 1, 3, 13.0)
	QUALITY.apply_frame(frame, id)
	paper.add_theme_stylebox_override("panel", frame)
	parent.add_child(paper)
	var content := VBoxContainer.new()
	content.add_theme_constant_override("separation", 8)
	paper.add_child(content)
	_skill_card_copy(content, id, card, 23, true)
	var button := _button(content, "选择并替换…" if full else "学习此技能", "learn:" + String(id), _pick.bind(id), true)
	button.name = "PickDraft%d" % (index + 1)
	button.custom_minimum_size.y = 41.0
	button.accessibility_name = "%s · %s" % [button.text, _label_for(id, card)]
	var tier := QUALITY.quality_label(id)
	if not tier.is_empty():
		button.accessibility_description = tier + "品质"
	button.tooltip_text = "不额外消耗技能点。"
	return button

func _skill_card_copy(parent: VBoxContainer, id: StringName, card: Dictionary, points: int, fill_body := false) -> void:
	var presentation := _candidate_presentation(id, card)
	var heading := HBoxContainer.new()
	heading.name = "SkillHeading"
	heading.custom_minimum_size.y = points + 7
	heading.add_theme_constant_override("separation", 5)
	parent.add_child(heading)
	var name_label := _label(heading, _label_for(id, card), points, PRINT, true)
	name_label.name = "SkillName"
	name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	name_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	# Keep the full name accessible even if modded content exceeds the standard width.
	name_label.mouse_filter = Control.MOUSE_FILTER_PASS
	name_label.tooltip_text = name_label.text

	var recast := HBoxContainer.new()
	recast.name = "CooldownField"
	recast.custom_minimum_size.x = 61
	recast.add_theme_constant_override("separation", 3)
	recast.mouse_filter = Control.MOUSE_FILTER_PASS
	recast.tooltip_text = "基础冷却（Lv.1）"
	heading.add_child(recast)
	var cooldown: float = presentation.cooldown
	if cooldown >= 0.0:
		var clock := _card_glyph(recast, CLOCK, 15)
		clock.name = "CooldownGlyph"
	var cooldown_text := "%s 秒" % (("%.2f" % cooldown).rstrip("0").trim_suffix(".")) if cooldown >= 0.0 else "—"
	var seconds := _label(recast, cooldown_text, 14, CARD_META)
	seconds.name = "CooldownValue"
	seconds.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	seconds.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	seconds.vertical_alignment = VERTICAL_ALIGNMENT_CENTER

	var tags := _skill_tags(parent, presentation.attribute, presentation.category)
	_add_quality_badge(tags, id)
	_rule(parent, CARD_RULE)

	var text_block := VBoxContainer.new()
	text_block.add_theme_constant_override("separation", 7)
	if fill_body:
		text_block.size_flags_vertical = Control.SIZE_EXPAND_FILL
	parent.add_child(text_block)
	var effect := _label(text_block, presentation.effect, 16, PRINT)
	effect.name = "SkillEffect"
	effect.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var upgrades: UpgradeManager = field.alchemy_system.upgrades
	var chain := upgrades.matching_combo(id, _outgoing)
	var combo_hint := upgrades.combo_hint(id, chain)
	if not combo_hint.is_empty():
		var note := _label(text_block, combo_hint, 13, CARD_META)
		note.name = "SkillCombinationHint"
		note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		note.mouse_filter = Control.MOUSE_FILTER_PASS
		note.tooltip_text = combo_hint + ("；融合后两项素材不再独立施放。" if chain.get("fusion", false) else "")
	var target := StringName(chain.id) if chain.get("fusion", false) else id
	for rune: Dictionary in _active_runes_for(target):
		var hint := _label(text_block, "%s · %s" % [rune.name, rune.trait], 13, CARD_META)
		hint.name = "ActiveRuneHint"
		hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		hint.mouse_filter = Control.MOUSE_FILTER_PASS
		hint.tooltip_text = rune.desc

func _skill_tags(parent: VBoxContainer, attribute: String, category: String, roster := false) -> HBoxContainer:
	var tags := HBoxContainer.new()
	tags.name = "EquippedSkillTags" if roster else "SkillTags"
	tags.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tags.custom_minimum_size.y = 17 if roster else 19
	tags.add_theme_constant_override("separation", 10 if roster else 13)
	parent.add_child(tags)
	_card_tag(tags, attribute, ATTRIBUTE_GLYPHS.get(attribute), "Attribute", roster)
	_card_tag(tags, category, CATEGORY_GLYPHS.get(category), "Category", roster)
	return tags

func _card_tag(parent: HBoxContainer, text: String, glyph: Texture2D, key: String, roster: bool) -> void:
	if text.is_empty():
		return
	var tag := HBoxContainer.new()
	tag.add_theme_constant_override("separation", 3 if roster else 4)
	tag.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(tag)
	if glyph != null:
		var icon := _card_glyph(tag, glyph, 14 if roster else 17)
		icon.name = key + "Glyph"
		if roster:
			icon.material = _roster_stamp_material(text)
	var copy := _label(tag, text, 12 if roster else 14, HUSH if roster else CARD_META)
	copy.name = key + "Label"
	copy.vertical_alignment = VERTICAL_ALIGNMENT_CENTER

func _add_quality_badge(tags: HBoxContainer, id: StringName, compact := false) -> void:
	var icon := QUALITY.icon_for(id)
	if icon == null:
		return
	var badge := _card_glyph(tags, icon, 15 if compact else 21)
	badge.name = "SlotQualityBadge" if compact else "QualityBadge"
	badge.size_flags_horizontal = Control.SIZE_EXPAND | Control.SIZE_SHRINK_END
	# Compact marks live inside the inspect button; let the button receive the click and show its tooltip.
	if not compact:
		badge.mouse_filter = Control.MOUSE_FILTER_PASS
		badge.tooltip_text = QUALITY.quality_label(id) + "品质"

func _roster_stamp_material(attribute: String) -> ShaderMaterial:
	var tint: Color = ROSTER_STAMP_TINTS.get(attribute, HUSH)
	if not _roster_stamp_materials.has(tint):
		var ink := ShaderMaterial.new()
		ink.shader = ROSTER_STAMP
		ink.set_shader_parameter(&"stamp_ink", tint)
		_roster_stamp_materials[tint] = ink
	return _roster_stamp_materials[tint]

func _card_glyph(parent: HBoxContainer, glyph: Texture2D, edge: float) -> TextureRect:
	var stamp := TextureRect.new()
	stamp.texture = glyph
	stamp.custom_minimum_size = Vector2(edge, edge)
	stamp.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	stamp.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	stamp.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	stamp.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(stamp)
	return stamp

func _candidate_presentation(id: StringName, card: Dictionary) -> Dictionary:
	var authored := SKILLS.by_id(id)
	var category := String(card.get("category", authored.get("category", ""))).strip_edges()
	if category.is_empty() and not authored.is_empty():
		match StringName(authored.get("behavior", "")):
			SKILLS.BEHAVIOR_PULL, SKILLS.BEHAVIOR_MIST, SKILLS.BEHAVIOR_GEL:
				category = "控制"
			_:
				category = "进攻"
	var effect := String(card.get("effect_desc", "")).strip_edges()
	var hint := String(card.get("combo_hint", "")).strip_edges()
	var fuses := hint.contains("融合")
	var legacy_seconds := -1.0
	var old_effect: PackedStringArray = []
	var legacy := String(card.get("desc", ""))
	if effect.is_empty() or not card.has("cooldown_seconds"):
		# Older drafts encoded the seconds on their own line; keep effect duration
		# numbers and inline sentences intact.
		if _legacy_cooldown_line == null:
			_legacy_cooldown_line = RegEx.create_from_string("^冷却[[:blank:]]*([0-9]+(?:[.][0-9]+)?)[[:blank:]]*秒$")
		for raw in legacy.split("\n", false):
			var line := raw.strip_edges()
			if line.is_empty():
				continue
			var matched := _legacy_cooldown_line.search(line)
			if matched != null:
				legacy_seconds = matched.get_string(1).to_float()
			elif line.begins_with("自动解锁组合") or (line.begins_with("与") and line.contains("融合为「")):
				if hint.is_empty():
					hint = line
			elif line == "两项素材停止单独施放":
				fuses = true
			else:
				old_effect.append(line)
	if effect.is_empty():
		# Old fusion descriptions described the fused skill; prefer the material's
		# authored effect so it matches the base cooldown displayed in its header.
		effect = String(authored.get("description", "")) if fuses else "\n".join(old_effect)
		if effect.is_empty() and not authored.is_empty():
			effect = String(authored.get("description", ""))
			if effect.is_empty() and is_instance_valid(field):
				var canonical: Dictionary = field.alchemy_system.upgrades.new_skill_card(authored)
				effect = String(canonical.get("effect_desc", ""))
	var cooldowns: Array = authored.get("cooldowns", [])
	var raw_seconds: Variant = card.get("cooldown_seconds")
	var fallback_seconds := float(cooldowns[0]) if not cooldowns.is_empty() else legacy_seconds
	var seconds := fallback_seconds
	if (raw_seconds is float or raw_seconds is int) and is_finite(float(raw_seconds)) and float(raw_seconds) >= 0.0:
		seconds = float(raw_seconds)
	return {
		"attribute": String(card.get("attribute", authored.get("attribute", ""))).strip_edges(),
		"category": category, "cooldown": seconds, "effect": effect,
		"combo_hint": hint, "fuses": fuses,
	}

func _build_replace_desk() -> void:
	var card := _find_offer(_incoming)
	var notice := _label(_desk, "技能栏已满。用左侧「替换此栏」指定旧技能，再确认。", 16, BRASS)
	notice.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var paper := PanelContainer.new()
	var frame := _style(SHEET, Color("#b9a179"), 1, 3, 19.0)
	QUALITY.apply_frame(frame, _incoming)
	paper.add_theme_stylebox_override("panel", frame)
	_desk.add_child(paper)
	var inside := VBoxContainer.new()
	inside.add_theme_constant_override("separation", 8)
	paper.add_child(inside)
	_skill_card_copy(inside, _incoming, card, 27)
	var remove_label := "还未选择要替换的栏位。"
	if not _outgoing.is_empty():
		var rt = _runtime(_outgoing)
		if rt != null:
			var slot := _runtimes().find(rt) + 1
			remove_label = "将移除 %02d 栏 · %s Lv.%d" % [slot, _label_for(_outgoing), int(rt.level)]
	var loss := _label(_desk, remove_label, 18, RUST if not _outgoing.is_empty() else HUSH)
	loss.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_label(_desk, "确认前不会移除技能；确认时不再扣技能点。", 15, HUSH)
	var actions := HBoxContainer.new()
	actions.add_theme_constant_override("separation", 14)
	_desk.add_child(actions)
	_button(actions, "返回候选", "back", _back_from_replace)
	_confirm = _button(actions, "确认替换", "confirm", _confirm_replacement, true)
	_confirm.name = "ConfirmReplacement"
	var tier := QUALITY.quality_label(_incoming)
	if not tier.is_empty():
		_confirm.accessibility_description = "%s · %s品质" % [_label_for(_incoming, card), tier]
	_confirm.custom_minimum_size.x = 146.0
	_confirm.disabled = _outgoing.is_empty()

func _roll() -> void:
	if _busy or not field.can_roll_skill_draft():
		return
	_busy = true
	var ok: bool = field.roll_skill_draft()
	_busy = false
	if ok:
		_clear_choice()
		var first: Dictionary = _draft().front()
		_return_focus = "learn:" + String(first.skill_id)
		_message = "已支付 1 点。现在选一项，学习不再扣点。"
	else:
		_message = "未能炼制；当前候选与点数未变。"
	refresh()

func _upgrade_skill(id: StringName) -> void:
	if _busy or not _incoming.is_empty() or not field.can_skill_point_upgrade(id):
		return
	_busy = true
	var upgraded: bool = field.spend_skill_point_upgrade(id)
	_busy = false
	if upgraded:
		var now = _runtime(id)
		_message = "%s 已升至 Lv.%d。" % [_label_for(id), int(now.level)] if now != null else "技能已升级。"
		_return_focus = ("details_upgrade:" if _inspected == id else "upgrade:") + String(id)
		if _resume_if_nothing_to_choose():
			return
	else:
		_message = "未能升级；没有扣除技能点。"
	refresh()

func _pick(id: StringName) -> void:
	if _busy or _find_offer(id).is_empty():
		return
	if _is_full():
		_incoming = id
		_outgoing = &""
		_message = "已选新技能。请在左侧选择要替换的栏位。"
		refresh()
		return
	_learn(id)

func _select_outgoing(id: StringName) -> void:
	if _incoming.is_empty() or _runtime(id) == null:
		return
	_outgoing = id
	_inspected = &""
	_message = "替换尚未确认。"
	_return_focus = "confirm"
	refresh()

func _confirm_replacement() -> void:
	if not _incoming.is_empty() and not _outgoing.is_empty():
		_learn(_incoming, _outgoing)

func _back_from_replace() -> void:
	_return_focus = "learn:" + String(_incoming)
	_clear_choice()
	_message = "已返回候选，本次炼制保留。"
	refresh()

func _learn(id: StringName, replacing: StringName = &"") -> void:
	if _busy:
		return
	_busy = true
	var ok: bool = field.learn_draft_skill(id, replacing)
	_busy = false
	if ok:
		_clear_choice()
		_return_focus = "upgrade:" + String(id)
		_message = "已学习 %s。" % _label_for(id) if replacing.is_empty() else "%s 已替换为 %s。" % [_label_for(replacing), _label_for(id)]
		if _resume_if_nothing_to_choose():
			return
	else:
		_message = "未能学习，候选保留。请检查技能栏后重试。"
	refresh()

func _resume_if_nothing_to_choose() -> bool:
	if int(field.skill_points) <= 0 and _draft().is_empty():
		_request_close()
		return true
	return false

func _synchronize_choices() -> void:
	if not _inspected.is_empty() and _runtime(_inspected) == null:
		_inspected = &""
	if not _incoming.is_empty() and (_find_offer(_incoming).is_empty() or not _is_full()):
		_clear_choice()
	if not _outgoing.is_empty() and _runtime(_outgoing) == null:
		_outgoing = &""

func _clear_choice() -> void:
	_incoming = &""
	_outgoing = &""

func _draft() -> Array:
	return field.skill_draft

func _runtimes() -> Array:
	return field.alchemy_system.skills.runtimes

func _limit() -> int:
	var current := int(field.alchemy_system.skills.max_skill_slots)
	return current if current > 0 else OUTFIT_ROWS

func _is_full() -> bool:
	return _runtimes().size() >= _limit()

func _runtime(id: StringName) -> Variant:
	for rt: Variant in _runtimes():
		if StringName(rt.skill_id) == id:
			return rt
	return null

func _find_offer(id: StringName) -> Dictionary:
	for card: Dictionary in _draft():
		if StringName(card.get("skill_id", "")) == id:
			return card
	return {}

func _label_for(id: StringName, offer: Dictionary = {}) -> String:
	var from_data := String(SKILLS.by_id(id).get("name", ""))
	return from_data if not from_data.is_empty() else String(offer.get("label", id))

func _layout() -> void:
	if _margin == null:
		return
	var pad := clampi(roundi(size.x * 0.046), 15, 66)
	var height_pad := clampi(roundi(size.y * 0.052), 15, 43)
	_margin.add_theme_constant_override("margin_left", pad)
	_margin.add_theme_constant_override("margin_right", pad)
	_margin.add_theme_constant_override("margin_top", height_pad)
	_margin.add_theme_constant_override("margin_bottom", height_pad)
	var child := _columns.get_node_or_null("RosterScroll") as ScrollContainer
	if child != null:
		child.custom_minimum_size.x = clampf(size.x * 0.25, 225.0, 312.0)
	_layout_candidate_columns.call_deferred()

func _layout_candidate_columns() -> void:
	if not is_instance_valid(_cards_grid) or not is_instance_valid(_desk_scroll):
		return
	var available := _desk_scroll.size.x - _desk_scroll.get_v_scroll_bar().get_combined_minimum_size().x
	if available <= 0.0:
		return
	var minimum := CANDIDATE_CARD_MIN_WIDTH
	for card: Control in _cards_grid.get_children():
		minimum = maxf(minimum, card.get_combined_minimum_size().x)
	var columns := clampi(floori((available + CANDIDATE_CARD_GAP) / (minimum + CANDIDATE_CARD_GAP)), 1, 3)
	_cards_grid.columns = mini(columns, maxi(1, _cards_grid.get_child_count()))

func _restore_focus(key: String) -> void:
	if not visible or not is_inside_tree():
		return
	var control := _matching_focus(self, key)
	if control == null:
		control = _preferred_focus if is_instance_valid(_preferred_focus) else _close
	if is_instance_valid(control):
		control.grab_focus()

func _matching_focus(parent: Node, key: String) -> Control:
	if key.is_empty():
		return null
	for child in parent.get_children():
		if child is Button and child.get_meta("focus_key", "") == key and not child.disabled:
			return child
		var found := _matching_focus(child, key)
		if found != null:
			return found
	return null

func _empty(node: Node) -> void:
	for child in node.get_children():
		node.remove_child(child)
		child.queue_free()

func _label(parent: Node, copy: String, px: int, color: Color, serif := false) -> Label:
	var result := Label.new()
	result.text = copy
	result.mouse_filter = Control.MOUSE_FILTER_IGNORE
	result.add_theme_color_override("font_color", color)
	result.add_theme_font_size_override("font_size", px)
	if serif:
		if _serif == null:
			_serif = SystemFont.new()
			_serif.font_names = PackedStringArray(["Noto Serif CJK SC", "Source Han Serif SC", "SimSun", "宋体", "Songti SC"])
			_serif.font_weight = 700
		result.add_theme_font_override("font", _serif)
	parent.add_child(result)
	return result

func _button(parent: Node, caption: String, key: String, callback: Callable, primary := false) -> Button:
	var result := Button.new()
	result.text = caption
	result.set_meta("focus_key", key)
	result.custom_minimum_size = Vector2(40.0, 42.0)
	result.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	result.add_theme_font_size_override("font_size", 16)
	var fill := MINT if primary else Color("#34443a")
	var top := Color("#b6d2bf") if primary else Color("#41564a")
	var color := INK if primary else BIRCH
	result.add_theme_color_override("font_color", color)
	result.add_theme_color_override("font_hover_color", color)
	result.add_theme_color_override("font_focus_color", color)
	result.add_theme_color_override("font_pressed_color", color)
	result.add_theme_color_override("font_disabled_color", Color("#adb5a7"))
	result.add_theme_stylebox_override("normal", _button_style(fill, Color("#57806a") if primary else EDGE))
	result.add_theme_stylebox_override("hover", _button_style(top, MINT))
	result.add_theme_stylebox_override("pressed", _button_style(fill.darkened(0.12), MINT))
	result.add_theme_stylebox_override("disabled", _button_style(Color("#40463e"), Color("#60675c")))
	result.add_theme_stylebox_override("focus", _button_style(Color.TRANSPARENT, BRASS, 2))
	result.pressed.connect(callback)
	parent.add_child(result)
	return result

func _button_style(fill: Color, edge: Color, border := 1) -> StyleBoxFlat:
	var compact := _style(fill, edge, border, 3, 10.0)
	compact.set_content_margin(SIDE_TOP, 5.0)
	compact.set_content_margin(SIDE_BOTTOM, 5.0)
	return compact

func _style(fill: Color, edge: Color = Color.TRANSPARENT, border: int = 0, corner: int = 0, padding: float = 0.0) -> StyleBoxFlat:
	var result := StyleBoxFlat.new()
	result.bg_color = fill
	result.border_color = edge
	result.set_border_width_all(border)
	result.set_corner_radius_all(corner)
	for side in [SIDE_LEFT, SIDE_TOP, SIDE_RIGHT, SIDE_BOTTOM]:
		result.set_content_margin(side, padding)
	return result

func _rule(parent: Node, color: Color = EDGE) -> void:
	var line := ColorRect.new()
	line.color = color
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	line.custom_minimum_size.y = 1
	parent.add_child(line)

func _key(parent: Node, caption: String) -> void:
	var outline := PanelContainer.new()
	outline.add_theme_stylebox_override("panel", _style(RECESS, EDGE, 1, 3, 4.0))
	parent.add_child(outline)
	var key := _label(outline, caption, 12, BIRCH)
	key.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER

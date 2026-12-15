extends CanvasLayer
## 村口预览本次携带的技能，field 负责确认入场。

signal confirmed(level_id: StringName, items: Array)
signal cancelled

const SKILL_QUALITY := preload("res://scripts/upgrade/skill_quality_visual.gd")
const QUALITY_PANEL := preload("res://scripts/alchemy/quality_workshop_panel.gd")
const SKILLS := preload("res://scripts/skills/quality_skill_catalog.gd")
const QUALITY_BATTLE := preload("res://scripts/run/quality_battle.gd")
const REACTIONS := preload("res://scripts/run/quality_reactions.gd")
const ART := preload("res://scripts/hd2d/art_direction.gd")
const ATLAS := preload("res://scripts/hd2d/regions/entry_folio.gd")
const GOLD := Color("f0d498")
const MUTED := Color("b4a58b")

var field
var profile: ProfileStore
var catalog: Resource
var selected_level: StringName = &""
var busy := false
var resuming := false
var level_buttons: Dictionary = {}
var skill_page
const STAR := preload("res://scripts/alchemy/workshop_talents.gd")
const STAR_PANEL := preload("res://scripts/alchemy/workshop_talent_panel.gd")
var talent_button := Button.new()
var talent_panel := STAR_PANEL.new()
var talent_options: Dictionary = {}
var _atlas := false

@onready var panel: Control = $Panel
@onready var panel_origin := Vector2(panel.offset_left, panel.offset_top)
@onready var panel_size := Vector2(panel.offset_right, panel.offset_bottom) - panel_origin
@onready var level_list: VBoxContainer = %LevelList
@onready var skill_list: VBoxContainer = %SkillList
@onready var edit_skills: Button = %EditSkills
@onready var preview: TextureRect = %LevelPreview
@onready var destination_title: Label = %DestinationTitle
@onready var destination_description: Label = %DestinationDescription
@onready var destination_summary: Label = %DestinationSummary
@onready var skill_summary: Label = %SkillSummary
@onready var feedback: Label = %Feedback
@onready var confirm_button: Button = %Confirm

func _ready() -> void:
	hide()
	skill_page = QUALITY_PANEL.new()
	panel.add_child(talent_panel)
	talent_panel.dismissed.connect(_close_skills)
	talent_panel.prepared.connect(func(value): talent_options = value; _close_skills())
	edit_skills.get_parent().add_child(talent_button)
	talent_button.text = "天赋备战"
	talent_button.pressed.connect(func(): $Panel/Margin.hide(); talent_panel.open(profile,String(selected_level),talent_options))
	panel.add_child(skill_page)
	skill_page.hide()
	skill_page.back_requested.connect(_close_skills)
	edit_skills.pressed.connect(_open_skills)
	%Cancel.pressed.connect(_cancel)
	%Close.pressed.connect(_cancel)
	confirm_button.pressed.connect(_confirm)
	_atlas = ART.enabled()
	ATLAS.F.veil($Shade)
	# The narrow destination list needs its original 16 px type in classic art.
	var skin := ATLAS.F.theme()
	skin.default_font_size = panel.theme.default_font_size
	panel.theme = skin
	# Five skills add the resonance name to the footer in either style.
	var ability_info := $Panel/Margin/Content/Footer/AbilityInfo as VBoxContainer
	ability_info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ability_info.custom_minimum_size.x = 286
	if _atlas:
		ATLAS.install(panel, talent_button)
	get_viewport().size_changed.connect(_fit_panel)
	_fit_panel()

func setup(p_field, p_profile, p_catalog = null) -> void:
	field = p_field
	profile = p_profile
	catalog = p_catalog if p_catalog else load("res://levels/catalog.tres")
	var run_config := get_node_or_null("/root/RunConfig")
	if run_config and catalog and catalog.find_level(run_config.selected_level_id):
		selected_level = run_config.selected_level_id

func open() -> void:
	talent_options = {}
	busy = false
	%Cancel.disabled = false
	%Close.disabled = false
	build_ui()
	visible = true
	_fit_panel()
	if level_buttons.has(selected_level):
		level_buttons[selected_level].grab_focus()
	else:
		%Cancel.grab_focus()

func close() -> void:
	var was_open := visible
	talent_panel.hide()
	skill_page.hide()
	$Panel/Margin.show()
	visible = false
	if was_open and field != null:
		field.town_escape_guard = 0.2
	busy = false

func show_error(message: String) -> void:
	set_busy(false)
	feedback.text = message
	feedback.add_theme_color_override("font_color", Color("ffafa0"))

func set_busy(value: bool) -> void:
	busy = value
	%Cancel.disabled = value
	%Close.disabled = value
	_refresh_selection()
	if value:
		feedback.text = "正在准备关卡…"
		feedback.add_theme_color_override("font_color", MUTED)

func build_ui() -> void:
	for child in level_list.get_children():
		child.free()
	level_buttons.clear()
	var levels: Array = catalog.selectable_levels() if catalog else []
	if levels.is_empty():
		selected_level = &""
		var empty := _label("暂无可出发关卡\n请检查关卡总表", 16, MUTED)
		empty.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		level_list.add_child(empty)
	elif not levels.any(func(entry): return entry.level_id == selected_level):
		selected_level = levels[0].level_id
	for i in levels.size():
		var entry = levels[i]
		var button := _destination_card(entry.display_name)
		button.name = "Level_%s" % entry.level_id
		button.tooltip_text = entry.description
		if _atlas:
			ATLAS.card(button, entry, i + 1)
		button.pressed.connect(select_level.bind(entry.level_id))
		level_list.add_child(button)
		level_buttons[entry.level_id] = button
	_refresh_skills()
	_refresh_selection()

func _refresh_skills() -> void:
	for child in skill_list.get_children():
		child.free()
	var resume: Dictionary = field.quality_resume_record() if field else {}
	resuming = not resume.is_empty() and resume.get("entry_level", "") == String(selected_level)
	var loadout := profile.quality_loadout() if profile else []
	var stock := profile.quality_skill_stock() if profile else {}
	if resuming:
		var state: Dictionary = resume.get("state", {})
		loadout.assign(QUALITY_BATTLE.saved_slot_order(state.get("quality_battle", {})))
	for i in ProfileStore.QUALITY_SKILL_LIMIT:
		var row := HBoxContainer.new()
		row.name = "SkillSlot%d" % (i+1)
		row.custom_minimum_size.y = 36
		row.add_theme_constant_override("separation", 8)
		skill_list.add_child(row)
		var id := String(loadout[i]) if i < loadout.size() else ""
		var active_label := "已启用" if resuming else "入场启用"
		var activation := _label("第 %d 格" % (i + 1) if id.is_empty() else active_label, 14, MUTED if id.is_empty() else GOLD)
		activation.custom_minimum_size.x = 88
		row.add_child(activation)
		var name_label := _label("空位" if id.is_empty() else SKILLS.title(id), 17, MUTED if id.is_empty() else Color.WHITE)
		name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(name_label)
		if not id.is_empty():
			var mark: Dictionary = SKILL_QUALITY.MARKS[SKILLS.quality(id)]
			var availability := "已携带" if resuming else "库存 %d" % stock.get(id, 0)
			var count := _label("%s　%s" % [mark.label, availability], 14, Color(mark.edge))
			count.custom_minimum_size.x = 96
			count.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
			row.add_child(count)
			if i == 4:
				row.add_child(_label("可催化",13,MUTED))
		if _atlas:
			ATLAS.skill(row, id)
	feedback.text = "空编成出战，使用魔法弹普攻。" if loadout.is_empty() else "携带 %d 份技能，入场全部启用，仅限本局反复施放。" % loadout.size()
	if resuming:
		feedback.text = "继续上次出战，沿用本局携带的技能，无需再消耗库存。"
	elif not resume.is_empty():
		feedback.text = "确认出发将结束上次未完成的出战。" + feedback.text
	feedback.add_theme_color_override("font_color", MUTED)
	if _atlas:
		feedback.add_theme_color_override("font_color", ATLAS.F.MUTED)
		destination_description.get_node("../ChooseHint").visible = not resume.is_empty()
	var recipe := REACTIONS.preview(loadout)
	skill_summary.text = "技能 %d/%d" % [loadout.size(), ProfileStore.QUALITY_SKILL_LIMIT]
	if not recipe.is_empty():
		skill_summary.text += "　" + recipe.label
		skill_summary.tooltip_text = "%s共鸣 · 数量最多的属性优先，同数取靠前者。\n%s\n%s" % [SKILLS.FAMILY_NAMES[recipe.family],recipe.description,recipe.details]
	else:
		skill_summary.tooltip_text = "带满五招后可触发炼金共鸣。"
	var talents := STAR.ranks(profile)
	talent_button.visible = not resuming and (talents.get("w4",0) or talents.get("w7",0) or (talents.get("w8",0) and STAR.can_compass(String(selected_level))))
	if not resuming and profile:
		if int(talents.get("c9",0)) > 0:
			skill_summary.text += "　魔法弹 %d 槽" % STAR.RUNES.socket_count("magic_bolt", loadout.is_empty())
		var prep := STAR.prepare_entry(profile,String(selected_level),loadout,talent_options)
		var details := PackedStringArray()
		if prep.elite_material != "": details.append("精英：" + STAR.MATERIALS.name_of(prep.elite_material))
		if prep.fixed_rune != "": details.append("定纹：" + STAR.RUNES.NAMES[prep.fixed_rune])
		if prep.compass: details.append("罗盘已校准")
		if prep.bounty_skill != "": details.append("试方：" + SKILLS.title(prep.bounty_skill))
		if prep.charged: details.append("携带炉纹")
		if not prep.costs.is_empty():
			var costs := PackedStringArray()
			for id in prep.costs: costs.append("%s ×%d" % [STAR.MATERIALS.name_of(id),prep.costs[id]])
			details.append("入场扣 " + "、".join(costs))
		if not details.is_empty(): feedback.text = "　".join(details)

func select_level(level_id: StringName) -> void:
	if busy:
		return
	var entry = catalog.find_level(level_id) if catalog else null
	if not entry or not entry.enabled or not entry.selectable:
		return
	selected_level = level_id
	_refresh_skills()
	_refresh_selection()

func _refresh_selection() -> void:
	if not is_node_ready():
		return
	var entry = catalog.find_level(selected_level) if catalog else null
	for id in level_buttons:
		_style_card(level_buttons[id], id == selected_level, busy)
	edit_skills.disabled = busy or profile == null or resuming
	destination_title.text = entry.display_name if entry else "暂无可选关卡"
	destination_description.text = entry.description if entry else "请在「Alchemy 关卡」中配置可出发的普通关卡。"
	preview.texture = entry.preview if entry else null
	if _atlas and entry:
		preview.texture = ATLAS.picture(entry.level_id, entry.preview)
	preview.visible = preview.texture != null
	destination_summary.text = entry.display_name if entry else "未选择目的地"
	confirm_button.disabled = busy or entry == null or not entry.enabled or not entry.selectable
	confirm_button.text = "准备中…" if busy else ("继续本局  ›" if resuming else "确认出发  ›")
	if not busy and not resuming and profile and not profile.pending_star_return().is_empty():
		confirm_button.text = "结算上次出战并返村"
		feedback.text = "确认后结束上次探索，结算收益并返回村庄。想续玩请先选回原关卡。"

func _destination_card(title: String) -> Button:
	var button := Button.new()
	button.custom_minimum_size = Vector2(0, 72)
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.text = title.replace(" · ", "\n")
	button.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return button

func _style_card(button: Button, chosen: bool, disabled: bool) -> void:
	button.disabled = disabled
	if _atlas:
		ATLAS.select(button, chosen)
		return
	for state in ["normal", "hover", "pressed", "disabled", "focus"]:
		var style := StyleBoxFlat.new()
		style.bg_color = Color("49351fd9") if chosen else Color("201a16bb")
		style.border_color = Color("efcc81") if chosen else Color("796246")
		style.set_border_width_all(2 if chosen or state == "focus" else 1)
		style.set_corner_radius_all(5)
		if state == "hover" or state == "focus":
			style.border_color = GOLD
			style.bg_color = Color("5a4126e0")
		elif state == "pressed":
			style.bg_color = Color("75512bef")
		button.add_theme_stylebox_override(state, style)
	button.modulate = Color(1, 1, 1, 0.68) if disabled and not busy else Color.WHITE

func _label(text: String, font_size: int, color: Color) -> Label:
	var label := Label.new()
	label.text = text
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	return label

func _confirm() -> void:
	if busy or confirm_button.disabled:
		return
	if not resuming:
		var prep := STAR.prepare_entry(profile,String(selected_level),profile.quality_loadout(),talent_options)
		if not prep.ok:
			show_error(prep.reason)
			return
		var pending := profile.pending_star_return()
		if not pending.is_empty():
			_settle_previous(pending)
			return
		if talent_options != profile.save.get_value(STAR.SECTION,"draft",{}):
			var backup := profile.snapshot()
			profile.save.set_value(STAR.SECTION,"draft",talent_options.duplicate(true))
			if not profile.save_profile():
				profile.restore(backup)
				show_error("备战选择保存失败，材料尚未扣除。")
				return
	set_busy(true)
	confirmed.emit(selected_level, [])

func _settle_previous(checkpoint: Dictionary) -> void:
	set_busy(true)
	# Reuse the real scene's return transaction, including earned material, coins,
	# event progress and the rune that may still be waiting to be shown.
	var stage = field.prepare_stage(StringName(checkpoint.scene_level),checkpoint.state) if field else null
	if stage == null:
		show_error("上次出战暂时无法恢复，请选择原关卡续玩。")
		return
	var ended_ok: bool = stage.run_manager.run_id == checkpoint.run_id and stage.settle_run()
	if ended_ok:
		profile.restore(stage.profile_store.snapshot())
	stage.queue_free()
	if not ended_ok:
		show_error("结算失败，上次出战仍可继续。")
		return
	var tree_service = load("res://scripts/talents/talent_service.gd").new(profile)
	var migrated: bool = tree_service.migrate_in_village()
	set_busy(false)
	build_ui()
	feedback.text = "上次出战已结算。确认出发将开始新局。" if migrated else tree_service.migration_status

func _cancel() -> void:
	if busy:
		return
	close()
	cancelled.emit()

func _input(event: InputEvent) -> void:
	if visible and event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		if skill_page.visible or talent_panel.visible:
			_close_skills()
		else:
			_cancel()

func _open_skills() -> void:
	if not busy and not resuming and profile:
		$Panel/Margin.hide()
		skill_page.open(profile,false)

func _close_skills() -> void:
	talent_panel.hide()
	skill_page.hide()
	$Panel/Margin.show()
	build_ui()
	%Confirm.grab_focus()

func _fit_panel() -> void:
	# A story overlay can resize the root window while an old UI is detaching.
	if not is_inside_tree():
		return
	if not is_instance_valid(panel):
		return
	var viewport_size := get_viewport().get_visible_rect().size
	var factor := minf((viewport_size.x - 40.0) / panel_size.x, (viewport_size.y - 36.0) / panel_size.y)
	panel.size = panel_size
	panel.scale = Vector2.ONE * factor
	panel.position = viewport_size * 0.5 + panel_origin * factor

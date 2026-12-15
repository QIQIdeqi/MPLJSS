extends SceneTree
## Drive the real panel over a live field; use --migration-test for isolation.
const PANEL := preload("res://scripts/upgrade/skill_alchemy_panel.gd")
const SKILL_DATA := preload("res://data/skills/skill_data.gd")
const STAGE := "res://scenes/levels/greyford_01.tscn"

var _checks := 0
var _errors := 0

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	root.size = Vector2i(1280, 720)
	var field: Node2D = (load(STAGE) as PackedScene).instantiate()
	field.field_seed = 49209
	# The Q desk is only available to runs that predate the five-slot rune draft.
	field.incoming_run = preload("res://tests/legacy_combo_checkpoint.gd").create("legacy_skill_desk")
	root.add_child(field)
	current_scene = field
	field.set_physics_process(false)
	field.player.set_physics_process(false)
	field.stage_active = true
	var panel: Control = field.skill_alchemy_panel
	if panel == null:
		push_error("Live field has no skill desk")
		quit(1)
		return
	var manager: SkillManager = field.alchemy_system.skills
	manager.runtimes.clear()
	manager.add_skill(&"sk_thunder_salt")
	field.skill_points = 0
	_check(not field.toggle_skill_alchemy() and not panel.visible and not paused, "Zero without a paid draft never opens an empty skill desk")
	field.skill_points = 2
	var open_key := InputEventKey.new()
	open_key.keycode = KEY_Q
	open_key.physical_keycode = KEY_Q
	open_key.pressed = true
	root.push_input(open_key)
	_check(panel.visible and paused, "Real Q opens the live field desk and pauses combat")
	_check(panel.mouse_filter == Control.MOUSE_FILTER_STOP and panel.process_mode == Node.PROCESS_MODE_ALWAYS,
		"Panel receives paused input and intercepts world clicks")
	var q := field.get_node("Interface/CombatHUD/Bottom/Alchemy") as Control
	var moving := panel.get_node("WorkbenchMargins") as Control
	_check(panel.is_transitioning() and moving.scale.x < 0.2
		and (moving.position + moving.pivot_offset).distance_to(q.get_global_rect().get_center()) < 2.0,
		"first unfolding frame originates from the actual Q slot")
	await _wait_motion(panel)
	_check(moving.scale.is_equal_approx(Vector2.ONE) and moving.position.is_zero_approx(),
		"unfold ends at the unscaled interface layout")
	_check(panel.find_child("CandidateCards", true, false) == null, "No candidate cards before paid roll")
	var inspect := panel.find_child("InspectSlot1", true, false) as Button
	_check(inspect != null, "Equipped skill is selectable separately from its upgrade")
	if inspect != null:
		_click(inspect.get_global_rect().get_center())
	var details := panel.find_child("EquippedSkillDetails", true, false) as Control
	var equipped := manager.runtime_for(&"sk_thunder_salt")
	_check(details != null
		and panel.find_child("InspectedSkillName", true, false).text == equipped.base.name
		and panel.find_child("InspectedSkillEffect", true, false).text == equipped.base.description
		and _stat_values(panel, "Cooldown") == ["4 秒", "4 秒"]
		and _stat_values(panel, "Damage") == ["42 点", "48 点"],
		"Real mouse click opens authored effect and runtime before/after cooldown and damage")
	_check(field.skill_points == 2 and equipped.level == 1 and paused, "Inspecting is free, does not upgrade and keeps the fight paused")
	await process_frame
	var detail_escape := InputEventAction.new()
	detail_escape.action = &"ui_cancel"
	detail_escape.pressed = true
	panel._input(detail_escape)
	_check(panel.find_child("RollDraft", true, false) != null and panel.visible and paused, "Escape from details returns to desk, not to combat")
	var plus := panel.find_child("UpgradeSlot1", true, false) as Button
	_check(plus != null and plus.text == "＋" and not plus.disabled, "Equipped skill shows direct plus")
	if plus != null:
		plus.pressed.emit()
	_check(field.skill_points == 1 and manager.runtime_for(&"sk_thunder_salt").level == 2,
		"Clicking equipped plus upgrades it for exactly one point")
	var roll := panel.find_child("RollDraft", true, false) as Button
	_check(roll != null and roll.text == "炼制 · 1 点", "Player sees roll price before choosing")
	if roll != null:
		roll.pressed.emit()
	_check(field.skill_points == 0 and not field.skill_draft.is_empty() and panel.visible, "Last point buys a retained draft")
	var ids: Array = _ids(field)
	await process_frame
	await process_frame
	_verify_paid_cards(panel, field.skill_draft)
	_verify_legacy_card_copy(panel)
	_check(panel.find_child("PickDraft1", true, false).has_focus(), "Paid roll transfers keyboard focus to a candidate, not another paid reroll")
	var reroll := panel.find_child("RerollDraft", true, false) as Button
	_check(reroll != null and reroll.disabled, "Last-point draft can't be rerolled for free")
	# Pressing Q while the panel has focus closes it; pressing again reverses.
	root.push_input(open_key)
	_check(panel.is_closing() and panel.visible and paused, "Q begins an animated close without releasing pause")
	root.push_input(open_key)
	_check(not panel.is_closing() and paused, "repeated Q reverses without a pause gap")
	await _wait_motion(panel)
	root.push_input(open_key)
	await _wait_motion(panel)
	_check(not panel.visible and not paused and _ids(field) == ids, "Closing resumes combat without discarding paid candidates")
	_check(field.toggle_skill_alchemy() and panel.visible and paused and _ids(field) == ids,
		"At zero points the already-paid draft reopens unchanged")
	var first := panel.find_child("PickDraft1", true, false) as Button
	if first != null:
		first.pressed.emit()
	_check(field.skill_draft.is_empty() and field.skill_points == 0 and manager.has_skill(ids[0]),
		"Learning takes no second point and consumes only the draft")
	await _wait_motion(panel)
	_check(not panel.visible and not paused, "After final paid draft is used, zero-point empty desk closes")

	manager.runtimes.clear()
	for id: StringName in [&"sk_thunder_salt", &"sk_frost_powder", &"sk_feather_draught", &"sk_renewal_flask", &"sk_mica_armor", &"sk_mercury_ring"]:
		manager.add_skill(id)
	manager.runtimes[1].level = 3
	field.skill_points = 2
	field.toggle_skill_alchemy()
	await _wait_motion(panel)
	_verify_equipped_tags(panel, manager.runtimes, false)
	(panel.find_child("RollDraft", true, false) as Button).pressed.emit()
	var prior_draft := _ids(field)
	(panel.find_child("RerollDraft", true, false) as Button).pressed.emit()
	var replacement_draft := _ids(field)
	_check(field.skill_points == 0 and replacement_draft != prior_draft and replacement_draft.size() <= 3,
		"Reroll consumes exactly one point and swaps offers")
	var original_card := panel.find_child("Candidate1", true, false) as PanelContainer
	var original_edge := (original_card.get_theme_stylebox("panel") as StyleBoxFlat).border_color
	var original_badge := original_card.find_child("QualityBadge", true, false) as TextureRect
	var original_icon: Texture2D = original_badge.texture if original_badge != null else null
	var original_quality := original_badge.tooltip_text if original_badge != null else ""
	var original_slots := manager.runtimes.map(func(rt: SkillRuntime) -> StringName: return rt.skill_id)
	(panel.find_child("PickDraft1", true, false) as Button).pressed.emit()
	_check(panel._incoming == replacement_draft[0] and panel._outgoing.is_empty(), "Full roster only arms replacement")
	var peek := panel.find_child("InspectSlot2", true, false) as Button
	peek.pressed.emit()
	var inspected_card := panel.find_child("EquippedSkillDetails", true, false) as PanelContainer
	var inspected_badge := inspected_card.find_child("QualityBadge", true, false) as TextureRect
	_check(inspected_badge != null and inspected_badge.texture == PANEL.QUALITY.icon_for(original_slots[1])
		and (inspected_card.get_theme_stylebox("panel") as StyleBoxFlat).border_width_left == 3,
		"Inspecting a replacement target shows the existing skill's own quality")
	_check(panel._incoming == replacement_draft[0] and panel._outgoing.is_empty() and field.skill_points == 0
		and panel.find_child("InspectedSkillLevel", true, false).text == "Lv.3",
		"Reading details during replacement does not stage a removal or touch the paid draft")
	panel._input(detail_escape)
	_check(panel._inspected.is_empty() and panel._incoming == replacement_draft[0] and _ids(field) == replacement_draft,
		"Leaving details restores the same pending replacement and paid candidates")
	var replacement_effect := panel.find_child("SkillEffect", true, false) as Label
	var replacement_seconds := panel.find_child("CooldownValue", true, false) as Label
	_check(replacement_seconds != null and replacement_effect != null and replacement_effect.text == field.skill_draft[0].effect_desc,
		"Replacement uses the same separated candidate title/cooldown/effect structure")
	var confirm := panel.find_child("ConfirmReplacement", true, false) as Button
	_check(confirm != null and confirm.disabled, "Replacement cannot confirm before choosing exact slot")
	var replacement_badge := panel.find_child("QualityBadge", true, false) as TextureRect
	var replacement_paper: Node = replacement_badge
	while replacement_paper != null and not replacement_paper is PanelContainer:
		replacement_paper = replacement_paper.get_parent()
	_check(original_icon != null and replacement_badge != null and replacement_badge.texture == original_icon
		and replacement_badge.tooltip_text == original_quality and not original_quality.is_empty()
		and replacement_paper != null and ((replacement_paper as PanelContainer).get_theme_stylebox("panel") as StyleBoxFlat).border_color == original_edge
		and confirm.accessibility_description.contains(original_quality),
		"Replacement preview preserves the incoming card's quality icon, border and accessible description")
	(panel.find_child("ChooseSlot4", true, false) as Button).pressed.emit()
	await process_frame
	await process_frame
	confirm = panel.find_child("ConfirmReplacement", true, false) as Button
	_verify_equipped_tags(panel, manager.runtimes, true)
	_check(panel._outgoing == original_slots[3] and not confirm.disabled and confirm.has_focus(),
		"Picking slot 4 stages only that skill and keyboard focuses confirm")
	var roster_scroll := panel.find_child("RosterScroll", true, false) as ScrollContainer
	var bottom_slot := panel.find_child("Slot6", true, false) as Control
	_check(bottom_slot.get_global_rect().end.y <= roster_scroll.get_global_rect().end.y + 0.5,
		"All six replaceable slots fit together at reference 1280×720")
	_check(manager.runtimes.map(func(rt: SkillRuntime) -> StringName: return rt.skill_id) == original_slots,
		"Staging a replacement does not mutate equipped skills")
	var escape := InputEventAction.new()
	escape.action = &"ui_cancel"
	escape.pressed = true
	panel._input(escape)
	_check(panel.visible and paused and _ids(field) == replacement_draft and panel._incoming.is_empty(),
		"Escape backs out of replacement without losing draft or unpausing")
	(panel.find_child("PickDraft1", true, false) as Button).pressed.emit()
	(panel.find_child("ChooseSlot4", true, false) as Button).pressed.emit()
	(panel.find_child("ConfirmReplacement", true, false) as Button).pressed.emit()
	var after := manager.runtimes.map(func(rt: SkillRuntime) -> StringName: return rt.skill_id)
	var expected := original_slots.duplicate()
	expected[3] = replacement_draft[0]
	_check(after == expected and after.size() == manager.max_skill_slots and field.skill_points == 0,
		"Exactly the chosen fourth slot is replaced; no other slot moves and no second cost")
	await _wait_motion(panel)
	_check(field.skill_draft.is_empty() and not panel.visible and not paused,
		"Commit returns to battle with no empty zero-point panel")
	await _verify_rank_comparison(field, panel, manager, open_key)
	await _verify_candidate_width(field, panel, manager)
	root.remove_child(field)
	field.queue_free()
	await process_frame
	print("skill_alchemy_panel_smoke: %d/%d checks passed" % [_checks - _errors, _checks])
	quit(0 if _errors == 0 else 1)

func _verify_candidate_width(field: Node, panel: Control, manager: SkillManager) -> void:
	manager.runtimes.clear()
	for id: StringName in [&"sk_iceland_prism", &"sk_flow_baffle", &"sk_cinder_moths",
			&"sk_furnace_lens", &"sk_shadow_shuttle", &"sk_crystal_growth"]:
		manager.add_skill(id)
	field.skill_points = 0
	field.skill_draft.clear()
	for id: StringName in [&"sk_wind_flask", &"sk_effigy_wax", &"sk_renewal_flask"]:
		field.skill_draft.append(field.alchemy_system.upgrades.new_skill_card(SKILL_DATA.by_id(id)))
	field.toggle_skill_alchemy()
	await _wait_motion(panel)
	await process_frame
	var grid := panel.find_child("CandidateCards", true, false) as GridContainer
	var desk := panel.find_child("AlchemistNotes", true, false) as ScrollContainer
	var shell := panel.find_child("SkillAlchemyDesk", true, false) as Control
	var last := panel.find_child("PickDraft3", true, false) as Button
	var frame := panel.get_global_rect()
	_check(grid.get_child_count() == 3 and grid.columns == 3 and not desk.get_h_scroll_bar().visible
		and desk.get_global_rect().encloses(last.get_global_rect())
		and frame.encloses(shell.get_global_rect()), "Full screenshots' build keeps all three paid candidates and controls on-screen")

	# Reproduce the reported overflow (roughly 432 px per card) independently
	# of the installed CJK font, as if one card had an oversized text minimum.
	var widest := grid.get_child(2) as Control
	widest.custom_minimum_size.x = 432.0
	for i in 6:
		await process_frame
	_check(grid.columns == 1 and frame.encloses(shell.get_global_rect())
		and not desk.get_h_scroll_bar().visible, "A wide card wraps to a new row rather than pushing the right edge off-screen")
	last.grab_focus()
	await process_frame
	_check(desk.scroll_vertical > 0 and desk.get_global_rect().encloses(last.get_global_rect()),
		"Last candidate can be focused and scrolled into view when cards wrap")
	_click(last.get_global_rect().get_center())
	_check(panel._incoming == &"sk_renewal_flask",
		"The third candidate remains clickable when cards wrap and enters the normal replacement flow")
	field.skill_draft.clear()
	panel.close_immediately()

func _stat_values(panel: Control, id: String) -> Array:
	var row := panel.find_child("RankStat" + id, true, false)
	if row == null:
		return []
	return [row.get_node("Current").text, row.get_node("Next").text]

func _verify_rank_comparison(field: Node, panel: Control, manager: SkillManager, q: InputEventKey) -> void:
	manager.runtimes.clear()
	for id: StringName in [&"sk_carbon_paper", &"sk_furnace_lens", &"sk_mist_flask", &"sk_condensing_tube"]:
		manager.add_skill(id)
	var high := manager.runtime_for(&"sk_carbon_paper")
	var low := manager.runtime_for(&"sk_furnace_lens")
	high.level = 2
	field.skill_points = 4
	manager.cooldown_scale = 0.90
	root.push_input(q)
	await _wait_motion(panel)
	panel.find_child("InspectSlot1", true, false).pressed.emit()
	var compare_cta := panel.find_child("InspectedSkillUpgrade", true, false) as Button
	_check(compare_cta != null and panel.find_child("InspectedSkillFusion", true, false).text.contains("百叶焰灯")
		and _stat_values(panel, "ComboRank") == ["1 级", "1 级"]
		and _stat_values(panel, "ComboDamage") == ["65 点", "65 点"]
		and _stat_values(panel, "ComboCooldown") == ["4.9 秒", "4.9 秒"]
		and _stat_values(panel, "Cooldown").is_empty(),
		"Fused high parent shows unchanged effective rank, damage, and actual combo cooldown")
	await process_frame
	if compare_cta != null:
		_click(compare_cta.get_global_rect().get_center())
	_check(high.level == 3 and low.level == 1 and field.skill_points == 3 and panel.visible and paused
		and panel.find_child("InspectedSkillRankProgress", true, false).text == "Lv.3 → Lv.4",
		"Real right-side upgrade consumes one point and refreshes without resuming")
	panel.find_child("InspectSlot2", true, false).pressed.emit()
	_check(_stat_values(panel, "ComboRank") == ["1 级", "2 级"]
		and _stat_values(panel, "ComboDamage") == ["65 点", "76.7 点"],
		"Lower fusion parent increases effective rank and shared runtime damage")
	panel.find_child("InspectedSkillUpgrade", true, false).pressed.emit()
	_check(low.level == 2 and field.skill_points == 2 and panel.visible and paused
		and is_equal_approx(manager.combo_rules.scale(&"combo_louver_lamp"), 1.18),
		"Consecutive right-side upgrade works and combat sees the shown multiplier")
	panel.find_child("InspectSlot4", true, false).pressed.emit()
	_check(panel.find_child("InspectedSkillCombo", true, false).text.contains("行雨架")
		and _stat_values(panel, "Cooldown") == ["2.97 秒", "2.97 秒"]
		and _stat_values(panel, "Damage") == ["26 点", "30 点"]
		and _stat_values(panel, "ComboCooldown") == ["7.2 秒", "7.2 秒"]
		and _stat_values(panel, "ComboDamage") == ["29 点", "29 点"],
		"Independent combo reports separate unchanged bonus cooldown, with actual equipped cooldown and damage")
	var player_skill := manager.runtime_for(&"sk_condensing_tube")
	player_skill.cooldown_left = 1.42
	player_skill.level = PANEL.MAX_LEVEL
	panel.refresh()
	_check(panel.find_child("InspectedSkillMaxRank", true, false) != null
		and panel.find_child("InspectedSkillUpgrade", true, false) == null
		and panel.find_child("SkillRankComparison", true, false) == null
		and is_equal_approx(player_skill.cooldown_left, 1.42),
		"At max rank there is no next-level offer and inspection does not touch cast timers")
	root.push_input(q)
	await _wait_motion(panel)

func _wait_motion(panel: Control) -> void:
	var deadline := Time.get_ticks_msec() + 2000
	while panel.is_transitioning() and Time.get_ticks_msec() < deadline:
		await process_frame
	_check(not panel.is_transitioning(), "motion completes in paused UI")

func _click(p: Vector2) -> void:
	var move := InputEventMouseMotion.new()
	move.position = p
	root.push_input(move, true)
	for down in [true, false]:
		var e := InputEventMouseButton.new()
		e.position = p
		e.button_index = MOUSE_BUTTON_LEFT
		e.pressed = down
		root.push_input(e, true)

func _verify_equipped_tags(panel: Control, equipped: Array, replacing: bool) -> void:
	var correct := true
	var contrast := true
	var attrs := {}
	var cats := {}
	for index in equipped.size():
		var rt: SkillRuntime = equipped[index]
		var row := panel.find_child("Slot%d" % (index + 1), true, false) as PanelContainer
		var heading := row.find_child("EquippedSkillHeading", true, false)
		var title := heading.find_child("EquippedSkillName", true, false) as Label
		var level := heading.find_child("EquippedSkillLevel", true, false) as Label
		var tag_area := row.find_child("EquippedSkillTags", true, false) as HBoxContainer
		var attr := tag_area.find_child("AttributeLabel", true, false) as Label
		var category := tag_area.find_child("CategoryLabel", true, false) as Label
		var attr_icon := tag_area.find_child("AttributeGlyph", true, false) as TextureRect
		var type_icon := tag_area.find_child("CategoryGlyph", true, false) as TextureRect
		var action_prefix := "ChooseSlot" if replacing else "UpgradeSlot"
		var action := row.find_child(action_prefix + str(index + 1), true, false) as Button
		if replacing:
			var badge := row.find_child("SlotQualityBadge", true, false) as TextureRect
			_check(badge != null and badge.texture == PANEL.QUALITY.icon_for(rt.skill_id)
				and (row.get_theme_stylebox("panel") as StyleBoxFlat).border_width_left == 2
				and action.accessibility_description.contains(PANEL.QUALITY.quality_label(rt.skill_id)),
				"Replaceable slot %d shows its base skill quality" % (index + 1))
		attrs[attr.text] = true
		cats[category.text] = true
		correct = correct and title.text == rt.base.name and level.text == "Lv.%d" % rt.level and \
			attr.text == rt.base.attribute and category.text == rt.base.category and \
			attr_icon.texture == PANEL.ATTRIBUTE_GLYPHS[attr.text] and type_icon.texture == PANEL.CATEGORY_GLYPHS[category.text] and \
			row.tooltip_text.contains(rt.base.description) and action != null and not action.disabled and \
			level.get_global_rect().position.y < category.get_global_rect().position.y
		var ink := (attr_icon.material as ShaderMaterial).get_shader_parameter(&"stamp_ink") as Color
		contrast = contrast and ink.get_luminance() > 0.45
	var scroll := panel.find_child("RosterScroll", true, false) as ScrollContainer
	var sixth_slot := panel.find_child("Slot6", true, false) as Control
	_check(correct and attrs.size() == 4 and cats.size() == 5,
		"Equipped roster keeps name and level above shared attribute/type glyphs with correct full effect tooltip and row actions")
	_check(contrast and sixth_slot.get_global_rect().end.y <= scroll.get_global_rect().end.y + 0.5,
		"Equipped stamp ink is legible on dark rows and six slots remain visible")

func _verify_paid_cards(panel: Control, paid_cards: Array) -> void:
	var common_action_y := -1.0
	var shared_clock_inset := -1.0
	var icon_inset := -1.0
	var aligned := true
	for index in paid_cards.size():
		var paid: Dictionary = paid_cards[index]
		var card := panel.find_child("Candidate%d" % (index + 1), true, false) as PanelContainer
		var title := card.find_child("SkillName", true, false) as Label
		var time := card.find_child("CooldownValue", true, false) as Label
		var effect := card.find_child("SkillEffect", true, false) as Label
		var att := card.find_child("AttributeLabel", true, false) as Label
		var cat := card.find_child("CategoryLabel", true, false) as Label
		var att_icon := card.find_child("AttributeGlyph", true, false) as TextureRect
		var cat_icon := card.find_child("CategoryGlyph", true, false) as TextureRect
		var action := card.find_child("PickDraft%d" % (index + 1), true, false) as Button
		_check(title.text == paid.name and title.text != "候选配方" and time.text.ends_with(" 秒") and
			is_equal_approx(time.text.trim_suffix(" 秒").to_float(), float(paid.cooldown_seconds)),
			"Card %d uses the skill name and visible base cooldown" % (index + 1))
		_check(effect.text == paid.effect_desc and not effect.text.contains("\n冷却 "),
			"Card %d effect omits the standalone duplicate cooldown" % (index + 1))
		_check(att.text == paid.attribute and cat.text == paid.category and
			att_icon.texture == PANEL.ATTRIBUTE_GLYPHS[paid.attribute] and
			cat_icon.texture == PANEL.CATEGORY_GLYPHS[paid.category],
			"Card %d pairs authored attribute/type labels with the correct glyphs" % (index + 1))
		var action_y := action.get_global_rect().end.y
		var inset := card.get_global_rect().end.x - time.get_global_rect().end.x
		var clock := card.find_child("CooldownGlyph", true, false) as TextureRect
		var this_icon_inset := card.get_global_rect().end.x - clock.get_global_rect().end.x
		if index > 0:
			aligned = aligned and absf(common_action_y - action_y) < 1.0 and absf(shared_clock_inset - inset) < 1.0 and absf(icon_inset - this_icon_inset) < 1.0
		common_action_y = action_y
		shared_clock_inset = inset
		icon_inset = this_icon_inset
	_check(aligned, "Actions share a bottom baseline and cooldown values a consistent right inset")
	_check(_distinct_glyphs(PANEL.ATTRIBUTE_GLYPHS) == 4 and _distinct_glyphs(PANEL.CATEGORY_GLYPHS) == 5,
		"Four authored attributes and all five authored types have distinct glyph resources")

func _distinct_glyphs(atlas: Dictionary) -> int:
	var unique := {}
	for glyph: Texture2D in atlas.values():
		unique[glyph.resource_path] = true
	return unique.size()

func _verify_legacy_card_copy(panel: Control) -> void:
	var old: Dictionary = panel._candidate_presentation(&"sk_brittle_mark", {
		"desc": "先使敌人虚弱 2.5 秒。\n冷却 3.4 秒\n自动解锁组合「雷衣」",
	})
	_check(old.attribute == "星火" and old.category == "进攻" and is_equal_approx(old.cooldown, 3.4) and
		old.effect == "先使敌人虚弱 2.5 秒。" and old.combo_hint.contains("雷衣"),
		"Legacy cards strip only standalone cooldown while keeping effect timing and combo hint")
	var fused: Dictionary = panel._candidate_presentation(&"sk_magnesium_ribbon", {
		"desc": "与扑灯火蛾融合为「逐火引线」\n融合引线特效\n两项素材停止单独施放",
	})
	_check(fused.fuses and fused.combo_hint.contains("逐火引线") and is_equal_approx(fused.cooldown, 4.2) and
		fused.effect == SKILL_DATA.by_id(&"sk_magnesium_ribbon").description,
		"Legacy fused card shows authored base time and corresponding effect; fusion remains a separate note")
	var fallback: Dictionary = panel._candidate_presentation(&"sk_blast_flask", {
		"desc": "与另一项技能融合为「测试组合」\n旧组合的效果\n两项素材停止单独施放",
	})
	_check(not fallback.effect.is_empty() and fallback.effect != "旧组合的效果",
		"Legacy fusion with no authored description still shows the catalog's base behavior text")

func _ids(field: Node2D) -> Array:
	return field.skill_draft.map(func(card: Dictionary) -> StringName: return StringName(card.skill_id))

func _check(ok: bool, title: String) -> void:
	_checks += 1
	if not ok:
		_errors += 1
		push_error(title)

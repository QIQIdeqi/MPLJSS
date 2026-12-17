extends Control

const SKILLS := preload("res://scripts/skills/quality_skill_catalog.gd")
const RUNES := preload("res://scripts/skills/quality_rune_catalog.gd")
const REACTIONS := preload("res://scripts/run/quality_reactions.gd")
const QUALITY := preload("res://scripts/upgrade/skill_quality_visual.gd")
const COMBAT_HUD := preload("res://scripts/combat_hud.gd")
const SKIN := preload("res://scripts/hd2d/skill_folio.gd")
const F := SKIN.F
const INK := Color("#f3eddc")
const MUTED := Color("#b5c3b9")
const GOLD := Color("#f1cc88")
const TIER := ["Ⅰ","Ⅱ","Ⅲ"]
const CATALYST_PANEL := preload("res://scripts/resonance_catalyst_panel.gd")
const RUNE_PRACTICE := preload("res://scripts/rune_practice.gd")
const BASE_RUNE_PAGE := 3
const BASE_RUNE_EXAMPLES := {
	"damage_up":"sk_thunder_salt", "quick":"sk_soul_needle", "area_up":"sk_tuning_fork",
	"heal_up":"sk_renewal_flask", "control_time":"sk_frost_powder", "cast_range":"sk_thunder_salt",
	"zone_time":"sk_renewal_flask", "push_distance":"sk_wind_flask", "shot_speed":"sk_dual_chamber_needle",
}
const FAMILY_EXAMPLE := {"star":"sk_thunder_salt","tide":"sk_mithril_drop","crystal":"sk_crystal_growth","aether":"sk_spirit_gel"}
const FAMILY_TIPS := {
	"star":"命中后观察木桩头顶印记。印记目标倒下时，近旁木桩受爆炸伤害。",
	"tide":"观察追兵被命中后的减速，以及潮汐效果消退时的移动速度。",
	"crystal":"观察施放后角色身上的晶壳。等普通敌人靠近，晶壳消耗并推开附近敌人。",
	"aether":"角色缺血时观察伤敌后回流的药露与实际生命变化。"
}

var stage
var panel := PanelContainer.new()
var scroll := ScrollContainer.new()
var body := VBoxContainer.new()
var fold: Button
var tabs := TabBar.new()
var pages: Array[VBoxContainer] = []
var filter_menu := OptionButton.new()
var picks: Array[OptionButton] = []
var slot_states: Array[Button] = []
var preset_family := OptionButton.new()
var preset_reaction := OptionButton.new()
var charge_mode := OptionButton.new()
var blend_accent := OptionButton.new()
var _blend_family := ""
var catalyst_kind := OptionButton.new()
var grant_bottle: Button
var inspect_bottle: Button
var charge: Button
var recipe_details := Label.new()
var roster: Array = ["sk_soul_needle"]
var focused := "sk_soul_needle"
var hint_host := ""
var solo := ""
var family_demo := ""
var focus_slot := 0
var host_menu := OptionButton.new()
var slot_menu := OptionButton.new()
var rune_menu := OptionButton.new()
var rank_menu := OptionButton.new()
var stock_label := Label.new()
var pending_label := Label.new()
var status := Label.new()
var skills_label := Label.new()
var detail := Label.new()
var detail_name := Label.new()
var rune_detail := Label.new()
var practice := RUNE_PRACTICE.new()
var manual := VBoxContainer.new()
var switch_editor: Button
var base_rune := OptionButton.new()
var base_tier := OptionButton.new()
var base_details := Label.new()
var build_dummy_count := 3
var solo_button: Button
var example_button: Button
var remove_rune: Button
var target_count := OptionButton.new()
var bolt := CheckButton.new()
var critical_stats := Label.new()
var formation_label := Label.new()
var return_group: Button
var group_bolt := false
var ten_bolt_preset := false
var bolt_before_ten := false
var ten_bolt_draft: Array = []
var pending: Array = []
var elapsed_ui := 0.0
var rebuilding := false
var _illustrated := SKIN.ART.enabled()
var _pictures: Array[TextureRect] = []
var _detail_art: TextureRect

func setup(source) -> void:
	stage = source
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.name = "BuildConsole"
	add_child(panel)
	if _illustrated:
		SKIN.install(panel)
		SKIN.panel(panel, 11)
	else:
		panel.add_theme_stylebox_override("panel",_box(Color("#24150ff5"),Color("#956436")))
	var outer := VBoxContainer.new()
	outer.add_theme_constant_override("separation",5)
	panel.add_child(outer)
	var header := _row(outer)
	var title := _label(header,"炼金演练",20,GOLD)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_button(header,"旧版演示",stage.close_quality_test,"LegacyMode")
	_button(header,"菜单",stage.return_to_menu,"ReturnMenu")
	fold = _button(header,"收起",toggle_panel,"Fold")
	fold.tooltip_text = "Tab 收起或展开，战斗继续。"
	if _illustrated:
		SKIN.heading(title, 21, "laurel", 29)
		SKIN.rule(outer)
	_attach_label(outer,skills_label,14,INK,"ActiveSkills")
	_attach_label(outer,status,13,MUTED,"CombatStatus")
	status.mouse_filter = Control.MOUSE_FILTER_PASS
	tabs.name = "TestTabs"
	for tab in ["技能编组","符文试装","场地演示","基础符文"]:
		tabs.add_tab(tab)
	tabs.focus_mode = Control.FOCUS_NONE
	if _illustrated:
		SKIN.tab_bar(tabs)
	outer.add_child(tabs)
	outer.add_child(scroll)
	scroll.name = "PageScroll"
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(body)
	for i in tabs.tab_count:
		var page := VBoxContainer.new()
		page.add_theme_constant_override("separation",5)
		page.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		body.add_child(page)
		pages.append(page)
	_build_skills()
	_build_runes()
	_build_arena()
	_build_base_rune_trials()
	_attach_label(outer,pending_label,13,GOLD,"ActionResult")
	if _illustrated:
		skills_label.add_theme_color_override("font_color", F.MINT)
		pending_label.add_theme_color_override("font_color", F.GOLD)
		for page in pages:
			for line in page.get_children():
				if line is HSeparator:
					SKIN.ART.brass_rule(line)
	tabs.tab_changed.connect(_show_page)
	resized.connect(_size_panel)
	body.minimum_size_changed.connect(_size_panel)
	panel.minimum_size_changed.connect(_size_panel)
	_size_panel()
	_show_page(0)
	_refresh_all()

func _box(bg: Color, edge: Color) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = bg
	box.border_color = edge
	box.set_border_width_all(1)
	box.set_corner_radius_all(4)
	box.content_margin_left = 9
	box.content_margin_right = 9
	box.content_margin_top = 5
	box.content_margin_bottom = 5
	return box

func _row(parent: Control) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation",5)
	parent.add_child(row)
	return row

func _button(parent: Control, title: String, action: Callable, key: String) -> Button:
	var button := Button.new()
	button.name = key
	button.text = title
	button.focus_mode = Control.FOCUS_NONE
	button.custom_minimum_size.y = 27
	button.add_theme_font_size_override("font_size",14)
	if _illustrated:
		button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	button.pressed.connect(action)
	parent.add_child(button)
	return button

func _attach_label(parent: Control, label: Label, font_size: int, tint: Color, key: String) -> void:
	label.name = key
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.add_theme_font_size_override("font_size",font_size)
	label.add_theme_color_override("font_color",tint)
	parent.add_child(label)

func _label(parent: Control, title: String, font_size := 14, tint := INK) -> Label:
	var label := Label.new()
	label.text = title
	label.add_theme_font_size_override("font_size",font_size)
	label.add_theme_color_override("font_color",tint)
	if _illustrated and font_size == 17:
		SKIN.heading(label, 17)
	parent.add_child(label)
	return label

func _menu(parent: Control, menu: OptionButton, key: String) -> void:
	menu.name = key
	menu.fit_to_longest_item = false
	menu.clip_text = true
	menu.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	menu.custom_minimum_size.y = 28
	menu.add_theme_font_size_override("font_size",14)
	menu.get_popup().max_size = Vector2i(0,410)
	menu.get_popup().add_theme_font_size_override("font_size",15)
	if _illustrated:
		SKIN.menu(menu, 22)
	parent.add_child(menu)

func _item(menu: OptionButton, text: String, value: String) -> void:
	menu.add_item(text)
	menu.set_item_metadata(menu.item_count-1,value)
	if _illustrated and not value.is_empty():
		var image: Texture2D
		if menu == rune_menu or menu == base_rune:
			image = SKIN.RUNES.texture(value)
		elif menu == host_menu:
			image = SKIN.RUNES.host_texture(value)
		elif menu == preset_family or menu == catalyst_kind or menu == filter_menu:
			image = SKIN.ART.instrument("pot" if value == "wild" else value)
		if image:
			menu.set_item_icon(menu.item_count - 1, image)

func _value(menu: OptionButton) -> String:
	return str(menu.get_item_metadata(menu.selected)) if menu.selected>=0 and menu.item_count else ""

func _select(menu: OptionButton, value: String) -> void:
	for i in menu.item_count:
		if menu.get_item_metadata(i)==value:
			menu.select(i)
			return
	if menu.item_count:
		menu.select(0)

func _build_skills() -> void:
	var page := pages[0]
	var line := _row(page)
	_label(line,"全部入场启用，满五招共鸣",14,MUTED)
	_menu(line,filter_menu,"SkillFamilyFilter")
	_item(filter_menu,"全部技能","")
	_item(filter_menu,"新增技能（8）","new")
	for family in SKILLS.FAMILY_NAMES:
		_item(filter_menu,SKILLS.FAMILY_NAMES[family],family)
	filter_menu.item_selected.connect(func(_i): _refresh_picks())
	for i in 5:
		var row := _row(page)
		_label(row,"%02d"%(i+1),14,MUTED)
		if _illustrated:
			# The selector's own icon remains the tested quality mark.
			var image := SKIN.badge(null, 30)
			image.name = "SkillPortrait%d" % (i + 1)
			row.add_child(image)
			_pictures.append(image)
		var pick := OptionButton.new()
		_menu(row,pick,"SkillSlot%d"%(i+1))
		pick.item_selected.connect(_pick_changed.bind(i))
		picks.append(pick)
		var inspect := _button(row,"试符文",_open_rune_slot.bind(i),"InspectSlot%d"%(i+1))
		inspect.custom_minimum_size.x = 65
		inspect.tooltip_text = "单独试放此技能，点击符文立即生效。返回后恢复编组。"
		slot_states.append(inspect)
	page.add_child(HSeparator.new())
	var summary: Control = page
	if _illustrated:
		summary = _row(page)
		_detail_art = SKIN.badge(null, 38)
		summary.add_child(_detail_art)
		detail_name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		detail_name.add_theme_font_override("font", F.display_font())
	_attach_label(summary,detail_name,18,GOLD,"SelectedSkill")
	_attach_label(page,detail,14,INK,"SkillDescription")
	var controls := _row(page)
	solo_button = _button(controls,"单独试放",_toggle_solo,"SoloPreview")
	if _illustrated:
		F.action(solo_button, true, 14)
	example_button = _button(controls,"布置条件",_example.bind(false),"PrepareExample")
	_button(controls,"重试 F5",apply_draft,"RetryBuild")
	var hint := _label(page,"更改技能会重新开局；试放不消耗库存。",12,MUTED)
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART

func _build_runes() -> void:
	var top := _row(pages[1])
	var title := _label(top,"单招试装",14,GOLD)
	title.name = "RuneMode"
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	switch_editor = _button(top,"编组镶嵌 ›",_switch_rune_editor,"SwitchRuneEditor")
	pages[1].add_child(practice)
	practice.setup(self)
	pages[1].add_child(manual)
	manual.hide()
	var page := manual
	var line := _row(page)
	_label(line,"宿主",14,MUTED)
	_menu(line,host_menu,"RuneHost")
	_menu(line,slot_menu,"RuneSocket")
	host_menu.item_selected.connect(func(_i): _refresh_runes())
	slot_menu.item_selected.connect(func(_i): _refresh_runes())
	line = _row(page)
	_menu(line,rune_menu,"RuneChoice")
	_menu(line,rank_menu,"RuneTier")
	rank_menu.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	rank_menu.custom_minimum_size.x = 78
	for tier in TIER:
		rank_menu.add_item(tier+"级")
	rune_menu.item_selected.connect(func(_i): _bind())
	rank_menu.item_selected.connect(func(_i): _bind())
	_attach_label(page,rune_detail,14,INK,"RuneDescription")
	line = _row(page)
	remove_rune = _button(line,"卸下",_unbind,"RemoveRune")
	_button(line,"布置符文条件",_example.bind(true),"PrepareRuneExample")
	_button(page,"载入十纹魔弹空编预设",_preset_ten_bolt,"PresetTenBolt")
	_attach_label(page,stock_label,14,GOLD,"EquippedRunes")

func _open_rune_slot(index: int) -> void:
	if index >= roster.size():
		return
	_inspect_slot(index)
	_set_manual(false)
	tabs.current_tab = 1

func _set_manual(enabled: bool) -> void:
	manual.visible = enabled
	practice.visible = not enabled
	switch_editor.text = "‹ 单招试装" if enabled else "编组镶嵌 ›"
	switch_editor.get_parent().get_node("RuneMode").text = "编组镶嵌" if enabled else "单招试装 · 切换保留配置"
	scroll.scroll_vertical = 0

func _switch_rune_editor() -> void:
	if manual.visible:
		_set_manual(false)
		practice.open(_value(host_menu))
	else:
		var host: String = practice.host
		if not _apply_build():
			return
		_select(host_menu,host if host in roster or host=="magic_bolt" else focused)
		_refresh_runes()
		pending_label.text = "已恢复原编组，可逐孔指定符文。"

func _build_base_rune_trials() -> void:
	var page := pages[BASE_RUNE_PAGE]
	var row := _row(page)
	_menu(row,base_rune,"BaseRuneChoice")
	for rune in BASE_RUNE_EXAMPLES:
		_item(base_rune,RUNES.NAMES[rune],rune)
	_menu(row,base_tier,"BaseRuneTier")
	base_tier.add_item("无符文对照")
	for tier in TIER:
		base_tier.add_item(tier+"级")
	base_tier.select(1)
	base_rune.item_selected.connect(func(_i): _run_base_trial())
	base_tier.item_selected.connect(func(_i): _run_base_trial())
	_attach_label(page,base_details,14,INK,"BaseRuneDetails")
	_button(page,"重新试放 F5",_run_base_trial,"RetryBaseRune")

func _run_base_trial() -> void:
	var rune := _value(base_rune)
	var host: String = BASE_RUNE_EXAMPLES[rune]
	var tier := base_tier.selected
	var slots := RUNES.supported_slots(host,rune,false)
	var bindings := []
	if tier > 0 and not slots.is_empty():
		bindings.append({"host":host,"rune":rune,"slot":slots[0],"level":tier})
	if slots.is_empty() or not stage.configure_quality_test([host],bindings,1):
		pending_label.text = "无法载入此符文示例。"
		return
	stage.test_basic_attack = false
	# Both sides of a comparison start with the same targets and resources.
	stage.prepare_quality_example(host,rune)
	base_details.text = "%s · %s\n%s\n%s" % [SKILLS.title(host),
		RUNES.NAMES[rune],RUNES.DESCRIPTIONS[rune],stage.build_hint.strip_edges()]
	pending_label.text = "正在试放%s · %s" % [RUNES.NAMES[rune],base_tier.get_item_text(tier)]
	_update_status()

func _build_arena() -> void:
	var page := pages[2]
	_label(page,"木桩与角色",17,GOLD)
	_attach_label(page,critical_stats,14,INK,"CriticalStats")
	var row := _row(page)
	_menu(row,target_count,"DummyCount")
	for n in [1,3,5,6]:
		target_count.add_item("%d 根木桩"%n,n)
	target_count.select(1)
	target_count.item_selected.connect(func(i): stage.set_test_dummy_count(target_count.get_item_id(i)))
	bolt.text = "魔法弹"
	bolt.name = "BasicAttack"
	bolt.toggled.connect(func(enabled):
		stage.test_basic_attack = enabled
		if solo=="":
			group_bolt = enabled)
	row.add_child(bolt)
	_button(row,"受伤",stage.practice_hurt,"PracticeHurt")
	row = _row(page)
	_button(row,"追兵",stage.practice_chase,"PracticePursuit")
	_button(row,"移动木桩",stage.shift_practice_dummies,"MovePracticeDummies")
	_button(row,"经验球",func(): stage.add_pickup(stage.player.position+Vector2(75,0),1),"PracticePickup")
	_button(row,"半血",stage.set_test_half_health.bind(true),"HalfHealth")
	_button(row,"满血",stage.set_test_half_health.bind(false),"FullHealth")
	page.add_child(HSeparator.new())
	_label(page,"四系触发演示",17,GOLD)
	row = _row(page)
	for key in SKILLS.FAMILY_NAMES:
		var b := _button(row,SKILLS.FAMILY_NAMES[key],_family.bind(key),"Demo_"+str(key))
		if _illustrated:
			SKIN.picture(b, SKIN.ART.instrument(key), 21)
		b.add_theme_color_override("font_color",SKILLS.COLORS[key])
		b.tooltip_text = FAMILY_TIPS[key]
	_attach_label(page,formation_label,14,INK,"FormationHint")
	return_group = _button(page,"返回当前编组",_leave_solo,"ReturnBuild")
	return_group.hide()
	page.add_child(HSeparator.new())
	row = _row(page)
	var resonance_heading := _label(row,"炼金共鸣",17,GOLD)
	resonance_heading.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_button(row,"载入预设",func(): _preset(_value(preset_reaction)),"LoadResonancePreset")
	row = _row(page)
	_menu(row,preset_family,"ResonanceFamily")
	for family in SKILLS.FAMILY_NAMES:
		_item(preset_family,SKILLS.FAMILY_NAMES[family],family)
	_menu(row,preset_reaction,"ResonanceRecipe")
	_fill_presets()
	preset_family.item_selected.connect(func(_i): _fill_presets())
	preset_reaction.item_selected.connect(func(_i): _show_preset_info())
	_attach_label(page,recipe_details,13,MUTED,"ResonanceExample")
	row = _row(page)
	_menu(row,charge_mode,"ResonanceMode")
	for mode in ["自动","普通","强效"]:
		charge_mode.add_item(mode)
	charge_mode.tooltip_text = "仅用于充满共鸣。自动依照实战节奏，普通或强效用于对比。"
	_menu(row,blend_accent,"ResonanceAccent")
	blend_accent.hide()
	blend_accent.tooltip_text = "当前阵容为四系融合，可指定本次副剂。"
	charge = _button(row,"充满共鸣",_charge,"ChargeResonance")
	charge.tooltip_text = "作用于当前已启用的五招。更换示例后先点载入预设。"
	row = _row(page)
	_menu(row,catalyst_kind,"PracticeCatalystType")
	for kind in CATALYST_PANEL.BOTTLE_NAMES:
		_item(catalyst_kind,CATALYST_PANEL.BOTTLE_NAMES[kind],kind)
	grant_bottle = _button(row,"领取药瓶",_grant_catalyst,"RequestCatalyst")
	inspect_bottle = _button(row,"预览换技",func(): CATALYST_PANEL.present(self,stage),"PreviewCatalyst")
	_show_preset_info()

func _fill_presets() -> void:
	preset_reaction.clear()
	for key: String in stage.BUILD_PRESETS:
		if key.begins_with(_value(preset_family)+"_"):
			var recipe := REACTIONS.preview(stage.BUILD_PRESETS[key])
			_item(preset_reaction,REACTIONS.ratio(recipe)+"　"+recipe.label,key)
	_show_preset_info()

func _show_preset_info() -> void:
	var recipe := REACTIONS.preview(stage.BUILD_PRESETS[_value(preset_reaction)])
	recipe_details.text = "预设 · "+REACTIONS.summary(recipe)
	recipe_details.tooltip_text = REACTIONS.full_text(recipe)

func _sync_blend_menu(recipe: Dictionary) -> void:
	var family := str(recipe.family) if recipe.get("shape") == "2111" else ""
	if family == _blend_family:
		return
	_blend_family = family
	blend_accent.clear()
	blend_accent.visible = not family.is_empty()
	if family.is_empty():
		return
	_item(blend_accent,"副剂轮换","")
	for other in REACTIONS.BLENDS[family]:
		_item(blend_accent,SKILLS.FAMILY_NAMES[other]+"·"+REACTIONS.blend_title(family,other),other)
	blend_accent.select(0)

func _charge() -> void:
	var battle = stage.quality_battle
	if battle == null or battle.recipe.is_empty():
		return
	_sync_blend_menu(battle.recipe)
	if battle.preview_charge(charge_mode.selected-1,_value(blend_accent)):
		var preparing: bool = not battle.windup_visual.is_empty()
		var current: Dictionary = battle.recipe if preparing else battle.last
		var strength := "强效" if current.get("strong",false) else "普通"
		pending_label.text = "%s · %s%s" % [strength,current.get("label","共鸣"),"蓄势中" if preparing else "已发动"]
		if current.get("shape") == "2111":
			pending_label.text += "　"+REACTIONS.role(current).replace("\n","　")
	else:
		pending_label.text = "等待可受击的敌人，或等本轮强化结束。"
	_update_status()

func _grant_catalyst() -> void:
	if stage.quality_battle and stage.quality_battle.grant_catalyst(_value(catalyst_kind)):
		pending_label.text = "已领取，可预览第五槽的换技结果。"
	_update_status()

func _size_panel() -> void:
	panel.anchor_bottom = 0
	panel.offset_left = 10
	panel.offset_right = 10+clampf(size.x*.34,320,440)
	panel.offset_top = 10
	var needed := panel.get_combined_minimum_size().y
	if scroll.visible:
		needed += body.get_combined_minimum_size().y+8
	panel.offset_bottom = 10+minf(maxf(0,size.y-20),needed)
	var rack: Control = stage.practice_rack
	var centred_left := (size.x-rack.size.x)*0.5
	var clear_left := panel.offset_right+8 if scroll.visible else centred_left
	var rack_left := clampf(maxf(centred_left, clear_left), 0, maxf(0,size.x-rack.size.x-8))
	rack.position.x = rack_left

func toggle_panel() -> void:
	scroll.visible = not scroll.visible
	tabs.visible = scroll.visible
	pending_label.visible = scroll.visible
	fold.text = "收起" if scroll.visible else "展开"
	_size_panel()
	_update_status()

func _show_page(index: int) -> void:
	var was_trial_page: bool = pages[BASE_RUNE_PAGE].visible and stage.startup_complete
	if practice.active and index != 1:
		practice.leave()
		if index != BASE_RUNE_PAGE:
			if _apply_build():
				pending_label.text = "已恢复原编组，队内技能保留试装的符文。"
	for i in pages.size():
		pages[i].visible = i==index
	scroll.scroll_vertical = 0
	if index == BASE_RUNE_PAGE:
		if not was_trial_page:
			build_dummy_count = stage.test_dummy_count
		_run_base_trial()
		return
	if was_trial_page:
		if stage.test_dummy_count != build_dummy_count:
			stage.set_test_dummy_count(build_dummy_count)
		apply_draft()
	if index==1:
		_refresh_hosts()
		if practice.visible and not practice.active:
			practice.open(focused)

func _ids() -> Array:
	return roster.duplicate()

func _refresh_picks() -> void:
	var family := _value(filter_menu)
	for i in picks.size():
		var pick := picks[i]
		var id := str(roster[i]) if i<roster.size() else ""
		pick.clear()
		_item(pick,"空位","")
		for candidate in SKILLS.ids():
			if candidate!=id and ((family=="new" and candidate not in SKILLS.NEW_IDS) or (family not in ["","new"] and SKILLS.family(candidate)!=family)):
				continue
			var mark: Dictionary = QUALITY.MARKS[SKILLS.quality(candidate)]
			var caption := "%s　%s · %s"%[SKILLS.title(candidate),SKILLS.FAMILY_NAMES[SKILLS.family(candidate)],mark.label]
			pick.add_icon_item(mark.icon,caption+(" · 新" if candidate in SKILLS.NEW_IDS else ""))
			pick.set_item_metadata(pick.item_count-1,candidate)
			pick.get_popup().set_item_tooltip(pick.item_count-1,SKILLS.TUNING[candidate].description)
		_select(pick,id)
		var edge := Color("#536255") if id=="" else Color(QUALITY.MARKS[SKILLS.quality(id)].edge)
		if _illustrated:
			_pictures[i].texture = SKIN.SPELLS.texture(id)
			pick.add_theme_stylebox_override("normal", F.plate(F.INK, F.EDGE if id.is_empty() else edge))
		else:
			pick.add_theme_stylebox_override("normal",_box(Color("#311e14"),edge))
		pick.tooltip_text = SKILLS.TUNING[id].description if id!="" else "选择技能后立刻加入编组。"
		slot_states[i].disabled = id==""

func _pick_changed(option: int, index: int) -> void:
	if rebuilding:
		return
	var id := str(picks[index].get_item_metadata(option))
	var old := str(roster[index]) if index<roster.size() else ""
	if old==id:
		return
	var previous := roster.duplicate()
	var switching_from_ten := ten_bolt_preset
	if id=="":
		roster.remove_at(index)
	elif roster.has(id):
		var original := roster.find(id)
		if index<roster.size():
			roster[original]=old
			roster[index]=id
		else:
			roster.remove_at(original)
			roster.append(id)
	elif index>=roster.size():
		roster.append(id)
	else:
		roster[index]=id
	focus_slot = maxi(0,mini(index,roster.size()-1))
	focused = str(roster[focus_slot]) if not roster.is_empty() else ""
	solo = ""
	family_demo = ""
	if not _apply_build():
		roster = previous
		focused = str(roster.front()) if not roster.is_empty() else ""
		_refresh_all()
		return
	pending = pending.filter(func(b): return b.host=="magic_bolt" or b.host in roster)
	_select(host_menu,focused)
	_refresh_runes()
	pending_label.text = "已按新编组重新开局。"
	if switching_from_ten and not ten_bolt_preset:
		pending_label.text = "魔法弹恢复前 %d 孔。完整配置已暂存到十纹预设。" % RUNES.SOCKET_COUNT

func _inspect_slot(index: int) -> void:
	if index>=roster.size():
		return
	focus_slot = index
	focused = roster[index]
	_refresh_detail()
	_select(host_menu,focused)
	_refresh_runes()

func _refresh_hosts() -> void:
	var old := _value(host_menu)
	host_menu.clear()
	var hosts := roster.duplicate()
	if solo!="" and solo not in hosts:
		hosts.append(solo)
	hosts.append("magic_bolt")
	for host in hosts:
		var prefix := ""
		if stage.quality_battle!=null and host!="magic_bolt" and host not in stage.quality_battle.active:
			prefix = " · 暂停"
		_item(host_menu,RUNES.host_name(host)+prefix,host)
	_select(host_menu,old if old in hosts else focused)
	_refresh_runes()

func _get_binding(host: String, index: int) -> Dictionary:
	for item in pending:
		if item.host==host and int(item.slot)==index:
			return item
	return {}

func _refresh_runes() -> void:
	var host := _value(host_menu)
	if host=="":
		return
	var index := slot_menu.selected
	var ten: bool = host=="magic_bolt" and stage.quality_battle != null and stage.quality_battle.runes.ten_bolt_slots
	slot_menu.clear()
	var capacity := RUNES.socket_count(host,ten)
	for socket in capacity:
		var equipped := _get_binding(host,socket)
		var title: String = "空孔" if equipped.is_empty() else str(RUNES.NAMES[equipped.rune])+TIER[int(equipped.level)-1]
		slot_menu.add_item("%d/%d · %s" % [socket+1,capacity,title])
	index = clampi(index,0,slot_menu.item_count-1)
	slot_menu.select(index)
	var binding := _get_binding(host,index)
	rune_menu.clear()
	_item(rune_menu,"空孔","")
	for rune in RUNES.GENERAL+RUNES.SPECIAL:
		if index in RUNES.supported_slots(host,rune,ten) and not pending.any(func(b): return b.host==host and int(b.slot)!=index and b.rune==rune):
			_item(rune_menu,RUNES.NAMES[rune],rune)
			rune_menu.get_popup().set_item_tooltip(rune_menu.item_count-1,RUNES.DESCRIPTIONS[rune])
	_select(rune_menu,str(binding.get("rune","")))
	rank_menu.select(int(binding.get("level",1))-1)
	rank_menu.disabled = binding.is_empty()
	remove_rune.disabled = binding.is_empty()
	rune_detail.text = "选择符文即可装备。等级可随时切换。" if binding.is_empty() else RUNES.DESCRIPTIONS[binding.rune]
	if host==hint_host and not str(stage.build_hint).is_empty():
		rune_detail.text += "\n演示条件　"+String(stage.build_hint)
	if ten:
		var cells := PackedStringArray()
		for i in capacity:
			var item := _get_binding(host,i)
			cells.append("%02d %s" % [i+1,"空" if item.is_empty() else str(RUNES.NAMES[item.rune])+TIER[int(item.level)-1]])
		var row_size := ceili(capacity * 0.5)
		stock_label.text = "十纹魔弹\n%s\n%s" % ["　".join(cells.slice(0,row_size)),"　".join(cells.slice(row_size))]
	else:
		var rows := PackedStringArray()
		for i in host_menu.item_count:
			var id := str(host_menu.get_item_metadata(i))
			if id != host and not pending.any(func(b): return b.host == id):
				continue
			var cells := PackedStringArray()
			for socket in RUNES.socket_count(id,false):
				var item := _get_binding(id,socket)
				cells.append("空孔" if item.is_empty() else str(RUNES.NAMES[item.rune])+TIER[int(item.level)-1])
			rows.append("%s　%s" % [RUNES.host_name(id)," · ".join(cells)])
		stock_label.text = "\n".join(rows)

func _bind() -> void:
	if rebuilding:
		return
	var rune := _value(rune_menu)
	if rune=="":
		_unbind()
		return
	var host := _value(host_menu)
	var previous := pending.duplicate(true)
	pending = pending.filter(func(b): return b.host!=host or int(b.slot)!=slot_menu.selected)
	pending.append({"host":host,"slot":slot_menu.selected,"rune":rune,"level":rank_menu.selected+1})
	if not _apply_build():
		pending = previous
		_refresh_all()
		return
	pending_label.text = "%s已装备%s%s。"%[RUNES.host_name(host),RUNES.NAMES[rune],TIER[rank_menu.selected]]
	if host!="magic_bolt" and host not in stage.quality_battle.active:
		pending_label.text += " 随宿主启用。"

func _unbind() -> void:
	var host := _value(host_menu)
	var previous := pending.duplicate(true)
	pending = pending.filter(func(b): return b.host!=host or int(b.slot)!=slot_menu.selected)
	if not _apply_build():
		pending = previous
		_refresh_all()
		return
	pending_label.text = "已卸下符文。"

func _refresh_detail() -> void:
	var selected := focused
	if _illustrated:
		_detail_art.texture = SKIN.SPELLS.texture(selected)
		_detail_art.visible = not selected.is_empty()
		detail_name.add_theme_color_override("font_color", F.MUTED)
	if selected=="":
		detail_name.text = "未选择技能"
		detail.text = "在空位选择一项技能即可试放。"
	else:
		var grade: Dictionary = QUALITY.MARKS[SKILLS.quality(selected)]
		detail_name.text = "%s　%s · %s"%[SKILLS.title(selected),SKILLS.FAMILY_NAMES[SKILLS.family(selected)],grade.label]
		detail_name.add_theme_color_override("font_color",SKILLS.COLORS[SKILLS.family(selected)])
		detail.text = SKILLS.TUNING[selected].description
		if selected==hint_host and not str(stage.build_hint).is_empty():
			detail.text += "\n演示条件　"+String(stage.build_hint)
	solo_button.disabled = selected=="" and solo==""
	solo_button.text = "返回编组" if solo!="" and solo==selected else "单独试放"
	return_group.visible = solo!=""
	example_button.disabled = selected==""
	for i in slot_states.size():
		var inspected: bool = i<roster.size() and roster[i]==selected
		slot_states[i].add_theme_color_override("font_color",GOLD if inspected else MUTED)

func _refresh_all() -> void:
	rebuilding = true
	_refresh_picks()
	_refresh_hosts()
	_refresh_detail()
	_update_status()
	rebuilding = false

func _apply_build() -> bool:
	if practice.active:
		practice.leave()
		if tabs.current_tab == 1:
			_set_manual(true)
	var actual: Array = roster.duplicate() if solo=="" else [solo]
	var binds := pending.filter(func(b): return b.host in actual or b.host=="magic_bolt")
	var ten := ten_bolt_preset and actual.is_empty()
	if ten_bolt_preset and not ten:
		# Only the ten-bolt preset may temporarily park otherwise valid extra sockets.
		if not stage._valid_test_bindings(actual,binds,true):
			pending_label.text = "十纹配置未通过检查，请确认符文和孔位。"
			return false
		binds = binds.filter(func(b): return b.host != "magic_bolt" or b.slot < RUNES.SOCKET_COUNT)
	if not stage.configure_quality_test(actual,binds,1,ten):
		pending_label.text = "这组配置未通过测试场校验。"
		return false
	if ten_bolt_preset and not roster.is_empty():
		_remember_ten_bolt()
		pending = binds.duplicate(true)
		ten_bolt_preset = false
		group_bolt = bolt_before_ten
	stage.test_basic_attack = group_bolt if solo=="" else false
	bolt.set_pressed_no_signal(stage.test_basic_attack)
	hint_host = str(stage.quality_battle.active[0]) if not stage.quality_battle.active.is_empty() else ""
	if family_demo!="":
		stage.prepare_quality_family(family_demo)
	_refresh_all()
	return true

func apply_draft() -> void:
	if tabs.current_tab == 1 and practice.visible:
		if practice.active:
			practice.replay()
		else:
			practice.open(focused)
		return
	if tabs.current_tab == BASE_RUNE_PAGE:
		_run_base_trial()
		return
	var entering: bool = stage.quality_battle==null
	if _apply_build():
		pending_label.text = "选择技能即可试放。" if entering else "已重试当前配置。"

func _preset(key: String) -> void:
	if not stage.BUILD_PRESETS.has(key):
		return
	_select(preset_family,key.get_slice("_",0))
	_fill_presets()
	_select(preset_reaction,key)
	_show_preset_info()
	if ten_bolt_preset:
		_remember_ten_bolt()
		group_bolt = bolt_before_ten
	ten_bolt_preset = false
	roster = stage.BUILD_PRESETS[key].duplicate()
	focused = str(roster[0])
	focus_slot = 0
	solo = ""
	family_demo = ""
	pending.clear()
	if _apply_build():
		pending_label.text = "已载入%s预设。"%REACTIONS.preview(roster).label
		if key.begins_with("aether_") and key != "aether_32":
			stage.set_test_half_health(true)
		elif key == "aether_32":
			stage.set_test_half_health(false)

func _remember_ten_bolt() -> void:
	ten_bolt_draft = pending.filter(func(b): return b.host == "magic_bolt").duplicate(true)

func _preset_ten_bolt() -> void:
	if ten_bolt_preset:
		_remember_ten_bolt()
	else:
		bolt_before_ten = group_bolt
	ten_bolt_preset = true
	roster.clear()
	pending = ten_bolt_draft.duplicate(true)
	solo = ""
	focused = ""
	family_demo = ""
	focus_slot = 0
	group_bolt = true
	if _apply_build():
		pending_label.text = "十纹魔弹 · 空编十孔，编入技能后仅启用前 %d 孔。" % RUNES.SOCKET_COUNT

func _toggle_solo() -> void:
	if solo!="" and solo==focused:
		_leave_solo()
		return
	family_demo = ""
	solo = focused
	if _apply_build():
		pending_label.text = "只试放%s，原编组已保留。"%SKILLS.title(solo)

func _leave_solo() -> void:
	family_demo = ""
	solo = ""
	focused = str(roster[focus_slot]) if focus_slot<roster.size() else ""
	if _apply_build():
		formation_label.text = ""
		pending_label.text = "已恢复编组。"

func _example(use_rune: bool) -> void:
	var host := _value(host_menu) if use_rune else focused
	if host=="":
		return
	if host!="magic_bolt" and (stage.quality_battle==null or host not in stage.quality_battle.active):
		solo = host
		focused = host
		family_demo = ""
		if not _apply_build():
			return
	var rune := _value(rune_menu) if use_rune else ""
	if host=="magic_bolt":
		stage.test_basic_attack = true
		if solo=="":
			group_bolt = true
		bolt.set_pressed_no_signal(true)
	stage.prepare_quality_example(host,rune)
	hint_host = host
	_refresh_detail()
	_refresh_runes()
	pending_label.text = "已为"+RUNES.host_name(host)+"布置测试条件。"

func _family(key: String) -> void:
	family_demo = key
	solo = FAMILY_EXAMPLE[key]
	focused = solo
	if _apply_build():
		formation_label.text = FAMILY_TIPS[key]
		pending_label.text = "正在演示"+SKILLS.FAMILY_NAMES[key]+"，技能页可返回编组。"

func _process(delta: float) -> void:
	if not is_visible_in_tree() or not is_instance_valid(stage):
		return
	elapsed_ui += delta
	if elapsed_ui>=.15:
		elapsed_ui = 0
		_update_status()

func _update_status() -> void:
	var battle = stage.quality_battle
	if battle==null:
		return
	var active_names := PackedStringArray()
	for id in battle.active:
		active_names.append(SKILLS.title(id))
	var active_text := "、".join(active_names) if not active_names.is_empty() else "无"
	var preview := solo!="" or tabs.current_tab == BASE_RUNE_PAGE or practice.active
	if practice.active and practice.host=="magic_bolt":
		active_text = "魔法弹"
	skills_label.text = ("单独试放　" if preview else "已启用　")+active_text
	for i in slot_states.size():
		var name_button := slot_states[i]
		if i>=roster.size():
			name_button.text = "空位"
		elif roster[i] in battle.active:
			name_button.text = "试符文"
		else:
			name_button.text = "暂停 ›"
	var cast: String = stage.build_last_cast
	var latest := SKILLS.title(cast) if cast!="" else "等待施放"
	if cast=="magic_bolt":
		latest = "魔法弹"
	if cast!="":
		latest += " ×%d"%int(stage.build_casts.get(cast,0))
	var full: bool = battle.active.size() == 5
	var reaction := "已启用 %d/5" % battle.active.size()
	_sync_blend_menu(battle.recipe)
	charge.disabled = not full or battle.window_left > 0 or not battle.windup_visual.is_empty()
	grant_bottle.disabled = not full or not battle.catalyst.is_empty()
	inspect_bottle.disabled = battle.catalyst.is_empty()
	status.tooltip_text = ""
	if full:
		var expected: Dictionary = battle.last if battle.window_left > 0 else battle.recipe
		if battle.window_left > 0:
			reaction = "%s　强化剩余 %.1f 秒" % [battle.last.get("label",""),battle.window_left]
		else:
			reaction = "%s　距共鸣 %.1f 秒" % [expected.get("label",""),maxf(0,battle.PERIOD-battle.elapsed)]
		if expected.get("strong",false):
			reaction = "强效 · "+reaction
		status.tooltip_text = REACTIONS.full_text(expected)
		if not battle.temporary_skill.is_empty():
			reaction += "　催化：" + SKILLS.title(battle.temporary_skill)
	status.text = "%s\n%s　命中 %d　实伤 %.1f　生命 %.0f"%[reaction,latest,stage.build_hits,stage.build_damage,stage.hp]
	if practice.active:
		skills_label.text = "%s　%s　%s" % [active_text,"裸招" if practice.bare else "带符文",practice.fixture.get_item_text(practice.fixture.selected)]
		status.text = "%s　命中 %d　实伤 %.1f　生命 %.0f\n%s" % [latest,stage.build_hits,stage.build_damage,stage.hp,stage.trial_summary()]
		status.tooltip_text = stage.trial_breakdown()
	critical_stats.text = COMBAT_HUD.critical_stats_text(stage)
	target_count.select(target_count.get_item_index(stage.test_dummy_count))
	bolt.set_pressed_no_signal(stage.test_basic_attack)

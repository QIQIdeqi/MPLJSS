extends Control

const SKILLS := preload("res://scripts/skills/quality_skill_catalog.gd")
const RUNES := preload("res://scripts/skills/quality_rune_catalog.gd")
const RUNE_TEXT := preload("res://ui/combat/rune_text.gd")
const REACTIONS := preload("res://scripts/run/quality_reactions.gd")
const COMBAT_HUD := preload("res://scripts/combat_hud.gd")
const SKIN := preload("res://scripts/hd2d/skill_folio.gd")
const CAPTION := preload("res://scripts/hd2d/skill_caption.gd")
const F := SKIN.F
const INK := Color("#f3eddc")
const MUTED := Color("#cdbfb4")
const GOLD := Color("#f1cc88")
const TIER := ["Ⅰ","Ⅱ","Ⅲ"]
const CATALYST_PANEL := preload("res://scripts/resonance_catalyst_panel.gd")
const RUNE_PRACTICE := preload("res://scripts/rune_practice.gd")
const BASE_RUNE_PAGE := 3
const BASE_RUNE_EXAMPLES := {
	"damage_up":"sk_fireball", "quick":"sk_soul_needle", "area_up":"sk_blast_flask",
	"heal_up":"sk_renewal_flask", "control_time":"sk_mist_flask", "cast_range":"sk_fireball",
	"zone_time":"sk_firewall", "push_distance":"sk_mica_armor_v6", "shot_speed":"sk_soul_needle",
	"enlarge":"sk_fireball", "shrink":"sk_fireball",
}
const FAMILY_EXAMPLE := {"star":"sk_fireball","tide":"sk_condensing_tube","crystal":"sk_ground_spike","aether":"sk_soul_orb"}
const POTIONS := SKIN.SPELLS.ORIGINS
const FAMILY_TIPS := {
	"star":"观察敌人燃烧时每秒损失的生命，重复点燃只刷新时间。",
	"tide":"观察目标被命中后的减速，以及潮汐效果消退时的移动速度。",
	"crystal":"观察碎甲期间目标防御下降后的伤害变化。",
	"aether":"角色缺血时观察伤敌后回流的药露与实际生命变化。"
}

var stage
var panel := PanelContainer.new()
var results := VBoxContainer.new()
var mode_tabs := TabBar.new()
var shortcuts := HBoxContainer.new()
var socket_views: Array[Control] = []
var scroll := ScrollContainer.new()
var body := VBoxContainer.new()
var fold: Button
var tabs := TabBar.new()
var pages: Array[VBoxContainer] = []
var filter_menu := OptionButton.new()
var potion_menu := OptionButton.new()
var recipe_menu := OptionButton.new()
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
var roster: Array = ["sk_fireball"]
var focused := "sk_fireball"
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
var detail := RichTextLabel.new()
var detail_name := Label.new()
var _origin := Label.new()
var _quantities := RegEx.create_from_string(r"\d+(?:\.\d+)?(?: ?(?:枚\p{Han}{0,2}|%|秒|点|个|次))?")
var rune_detail := Label.new()
var practice := RUNE_PRACTICE.new()
var manual := VBoxContainer.new()
var switch_editor: Button
var base_rune := OptionButton.new()
var base_tier := OptionButton.new()
var base_details := Label.new()
var base_tokens: Array[Button] = []
var compare_base: Button
var saved_tier := 1
var build_dummy_count := 3
var solo_button: Button
var example_button: Button
var remove_rune: Button
var target_count := OptionButton.new()
var arena_mode := OptionButton.new()
var roam_count := Label.new()
var dummy_tools: Array[Control] = []
var bolt := CheckButton.new()
var critical_stats := Label.new()
var formation_label := Label.new()
var return_group: Button
var group_bolt := false
var empty_bolt := true
var ten_bolt_draft: Array = []
var pending: Array = []
var elapsed_ui := 0.0
var rebuilding := false
var _pictures: Array[TextureRect] = []
var _detail_art: TextureRect

func setup(source) -> void:
	stage = source
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	# These controls draw only the tinted backgrounds. Buttons and labels
	# use their own materials and the firing area stays unobstructed.
	material = F.IMPRINT
	results.material = F.IMPRINT
	shortcuts.material = F.IMPRINT
	panel.name = "BuildConsole"
	add_child(panel)
	SKIN.install(panel)
	var margin := StyleBoxEmpty.new()
	margin.set_content_margin_all(9)
	panel.add_theme_stylebox_override("panel",margin)
	var outer := VBoxContainer.new()
	outer.add_theme_constant_override("separation",9)
	panel.add_child(outer)
	var header := _row(outer)
	var title := _label(header,"炼金演练",23,F.PAPER)
	title.add_theme_font_override("font",F.display_font())
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	# Both room types are visible without opening the old popup. Keep its
	# selection as the single command path for automation and replays.
	_menu(header,arena_mode,"ArenaMode")
	arena_mode.hide()
	for mode in ["木桩测伤","游走群怪"]:
		arena_mode.add_item(mode)
		mode_tabs.add_tab(mode)
	mode_tabs.tooltip_text = "木桩方便对比伤害。群怪在场内自由移动，不追击、不攻击，击杀后自动补充。切换时重试当前配置。"
	arena_mode.item_selected.connect(_change_arena_mode)
	mode_tabs.tab_changed.connect(func(index: int):
		arena_mode.select(index)
		arena_mode.item_selected.emit(index))
	_tabs(header,mode_tabs)
	mode_tabs.custom_minimum_size.x = 225
	add_child(results)
	results.mouse_filter = Control.MOUSE_FILTER_IGNORE
	results.add_theme_constant_override("separation",2)
	_attach_label(results,skills_label,15,INK,"ActiveSkills")
	_attach_label(results,status,14,MUTED,"CombatStatus")
	for label in [status,skills_label]:
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		label.mouse_filter = Control.MOUSE_FILTER_PASS
		label.add_theme_color_override("font_shadow_color",Color("#100d14dd"))
		label.add_theme_constant_override("shadow_offset_y",1)
	results.draw.connect(func():
		var bounds := Rect2(Vector2.ZERO,results.size)
		_wash(results,bounds.grow(9),38.0,true))
	add_child(shortcuts)
	shortcuts.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	shortcuts.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	shortcuts.grow_vertical = Control.GROW_DIRECTION_BEGIN
	shortcuts.offset_bottom = -8
	shortcuts.add_theme_constant_override("separation",0)
	fold = _key_button("Tab","收起面板",toggle_panel,"Fold")
	fold.tooltip_text = "Tab 收起或展开，战斗继续。"
	_key_button("F5","重试",apply_draft,"RetryBuild")
	_key_button("Esc","返回主菜单",stage.return_to_menu,"ReturnMenu")
	shortcuts.draw.connect(func(): _wash(shortcuts,Rect2(Vector2.ZERO,shortcuts.size),44.0,true))
	tabs.name = "TestTabs"
	for tab in ["技能编组","符文试装","场地演示","基础符文"]:
		tabs.add_tab(tab)
	_tabs(outer,tabs)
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
	skills_label.add_theme_color_override("font_color", F.PAPER)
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

func _tabs(parent: Control, bar: TabBar) -> void:
	bar.focus_mode = Control.FOCUS_NONE
	bar.tab_alignment = TabBar.ALIGNMENT_CENTER
	bar.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	SKIN.tab_bar(bar)
	bar.add_theme_font_size_override("font_size",16)
	for state in ["tab_selected","tab_hovered","tab_unselected"]:
		var box: StyleBoxFlat = F.box(Color.TRANSPARENT,Color.TRANSPARENT,0,0)
		box.content_margin_left = 13
		box.content_margin_right = 13
		box.content_margin_bottom = 11
		box.content_margin_top = 8
		if state == "tab_selected":
			box.border_width_bottom = 2
			box.border_color = F.GOLD
		elif state == "tab_hovered":
			box.bg_color = Color("#ffc85e10")
		bar.add_theme_stylebox_override(state,box)
	parent.add_child(bar)


func _key_button(key: String, title: String, action: Callable, id: String) -> Button:
	var button := _button(shortcuts,title,action,id)
	var cap := StyleBoxEmpty.new()
	cap.content_margin_left = 48
	cap.content_margin_right = 13
	for state in ["normal","hover","pressed"]:
		button.add_theme_stylebox_override(state,cap)
	button.custom_minimum_size.y = 36
	button.add_theme_color_override("font_color",F.PAPER)
	button.add_theme_color_override("font_hover_color",F.GOLD)
	button.draw.connect(func():
		button.draw_style_box(F.box(Color("#f2d194"),Color.TRANSPARENT,3,0),Rect2(5,8,35,20))
		button.draw_string(button.get_theme_default_font(),Vector2(5,23),key,HORIZONTAL_ALIGNMENT_CENTER,35,13,F.DEEP))
	return button


# Soft edges leave the firing area readable while the controls stay legible.
func _wash(node: Control, bounds: Rect2, width: float, right: bool) -> void:
	var tint := Color("#16121cf0")
	var edge := bounds.position if right else Vector2(bounds.end.x,bounds.position.y)
	var offset := Vector2(-width if right else width,0)
	var down := Vector2(0,bounds.size.y)
	node.draw_rect(bounds,tint)
	node.draw_polygon(PackedVector2Array([edge,edge+down,edge+down+offset,edge+offset]),
			PackedColorArray([tint,tint,Color(tint,0),Color(tint,0)]))


func _draw() -> void:
	if panel.visible:
		_wash(self,Rect2(0,0,panel.offset_right,size.y),size.x*0.072,false)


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
	if font_size == 17:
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
	SKIN.menu(menu, 22)
	parent.add_child(menu)

func _item(menu: OptionButton, text: String, value: String) -> void:
	menu.add_item(text)
	menu.set_item_metadata(menu.item_count-1,value)
	if not value.is_empty():
		var image: Texture2D
		if menu == rune_menu or menu == base_rune:
			image = SKIN.RUNES.texture(value)
		elif menu == host_menu:
			image = SKIN.RUNES.host_texture(value)
		elif menu == preset_family or menu == catalyst_kind or menu == filter_menu:
			image = SKIN.ART.instrument("pot" if value == "wild" else value)
		elif menu == recipe_menu:
			image = SKIN.SPELLS.glyph(value)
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

func _filter_recipes() -> void:
	var family := _value(filter_menu)
	var previous := _value(recipe_menu)
	recipe_menu.clear()
	_item(recipe_menu,"基础技能","")
	for id in SKILLS.base_ids():
		if family.is_empty() or SKILLS.family(id) == family:
			_item(recipe_menu,SKILLS.title(id),id)
	_select(recipe_menu,previous)
	_refresh_picks()

func _build_skills() -> void:
	var page := pages[0]
	var line := _row(page)
	_menu(line,filter_menu,"SkillFamilyFilter")
	_item(filter_menu,"全部属性","")
	for family in SKILLS.FAMILY_NAMES:
		_item(filter_menu,SKILLS.FAMILY_NAMES[family],family)
	_menu(line,recipe_menu,"SkillRecipeFilter")
	_menu(line,potion_menu,"SkillPotionFilter")
	_item(potion_menu,"全部药剂","*")
	for key in POTIONS:
		_item(potion_menu,POTIONS[key],key)
		potion_menu.set_item_icon(potion_menu.item_count-1, SKIN.SPELLS.badge(key))
	_filter_recipes()
	filter_menu.item_selected.connect(func(_i): _filter_recipes())
	recipe_menu.item_selected.connect(func(_i): _refresh_picks())
	potion_menu.item_selected.connect(func(_i): _refresh_picks())
	for i in 5:
		var row := _row(page)
		row.custom_minimum_size.y = 57
		row.draw.connect(_rule.bind(row))
		# Show the recipe on the left and its category in the dropdown.
		var image := SKIN.badge(null, 42)
		image.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
		image.size_flags_vertical = SIZE_SHRINK_CENTER
		image.draw.connect(_skill_frame.bind(image,i))
		image.name = "SkillPortrait%d" % (i + 1)
		row.add_child(image)
		_pictures.append(image)
		var pick := OptionButton.new()
		_menu(row,pick,"SkillSlot%d"%(i+1))
		pick.item_selected.connect(_pick_changed.bind(i))
		pick.add_theme_font_size_override("font_size",16)
		pick.draw.connect(_draw_origin.bind(pick, i))
		picks.append(pick)
		image.mouse_filter = Control.MOUSE_FILTER_STOP
		image.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		image.gui_input.connect(_open_picker.bind(pick))
		var sockets := Control.new()
		sockets.custom_minimum_size.x = 99
		sockets.mouse_filter = Control.MOUSE_FILTER_IGNORE
		sockets.draw.connect(_draw_sockets.bind(sockets,i))
		row.add_child(sockets)
		socket_views.append(sockets)
		var inspect := _button(row,"试符文",_open_rune_slot.bind(i),"InspectSlot%d"%(i+1))
		inspect.custom_minimum_size.x = 72
		inspect.add_theme_stylebox_override("normal",StyleBoxEmpty.new())
		inspect.add_theme_stylebox_override("disabled",StyleBoxEmpty.new())
		inspect.tooltip_text = "单独试放此技能，点击符文立即生效。返回后恢复编组。"
		slot_states.append(inspect)
	var summary := _row(page)
	summary.add_theme_constant_override("separation", 10)
	summary.custom_minimum_size.y = 90
	_detail_art = SKIN.badge(null, 44)
	_detail_art.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	_detail_art.custom_minimum_size.y = 54
	_detail_art.size_flags_vertical = SIZE_SHRINK_BEGIN
	_detail_art.draw.connect(func(): SKIN.SPELLS.draw_seal(_detail_art, focused, _detail_art.size * 0.5, 44))
	summary.add_child(_detail_art)
	var copy := VBoxContainer.new()
	copy.size_flags_horizontal = SIZE_EXPAND_FILL
	summary.add_child(copy)
	var heading := _row(copy)
	heading.custom_minimum_size.y = 40
	detail_name.size_flags_horizontal = SIZE_EXPAND_FILL
	detail_name.size_flags_stretch_ratio = 0.42
	detail_name.custom_minimum_size.x = 92
	detail_name.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	detail_name.add_theme_font_override("font", F.display_font())
	_attach_label(heading, detail_name, 22, GOLD, "SelectedSkill")
	_origin.size_flags_horizontal = SIZE_EXPAND_FILL
	_origin.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_origin.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_attach_label(heading, _origin, 16, Color("#d9bc98"), "SkillOrigin")
	detail.name = "SkillDescription"
	detail.mouse_filter = MOUSE_FILTER_IGNORE
	detail.fit_content = true
	detail.scroll_active = false
	detail.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	detail.add_theme_font_size_override("normal_font_size", 17)
	detail.add_theme_color_override("default_color", Color("#fff0d2"))
	copy.add_child(detail)
	var controls := _row(page)
	example_button = _button(controls,"布置条件",_example.bind(false),"PrepareExample")
	solo_button = _button(controls,"单独试放",_toggle_solo,"SoloPreview")
	F.action(solo_button, true, 17)
	F.action(example_button, false, 17)
	for button in [example_button,solo_button]:
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.custom_minimum_size.y = 46
		button.tooltip_text = "更改技能会重新开局，试放不消耗库存。"


func _open_picker(event: InputEvent,pick: OptionButton) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		pick.show_popup()


# Keep the native selector's text, popup metadata, hit area and keyboard behaviour.
# On narrow panels, let the name take priority over the repeated origin.
func _draw_origin(pick: OptionButton, index: int) -> void:
	if index >= roster.size():
		return
	var id: String = roster[index]
	var family: String = SKILLS.FAMILY_NAMES[SKILLS.family(id)]
	var tag := "%s · %s" % [family, POTIONS[SKILLS.potion(id)]]
	var font := pick.get_theme_font("font")
	var right := pick.size.x - 26.0
	var name_width := font.get_string_size(pick.text, HORIZONTAL_ALIGNMENT_LEFT, -1, pick.get_theme_font_size("font_size")).x
	var room := right - name_width - 14.0
	if font.get_string_size(tag, HORIZONTAL_ALIGNMENT_LEFT, -1, 14).x > room:
		tag = family
	if font.get_string_size(tag, HORIZONTAL_ALIGNMENT_LEFT, -1, 14).x <= room:
		var baseline := (pick.size.y + font.get_ascent(14) - font.get_descent(14)) * 0.5
		pick.draw_string(font, Vector2(right - room, baseline), tag, HORIZONTAL_ALIGNMENT_RIGHT, room, 14, SKIN.SPELLS.family_ink(id))


func _skill_frame(mark: TextureRect, index: int) -> void:
	var center := mark.size * 0.5
	if index >= roster.size():
		mark.draw_circle(center, 21, Color("#baa28255"), false, 1, true)
		mark.draw_line(center - Vector2(6, 0), center + Vector2(6, 0), F.MUTED)
		mark.draw_line(center - Vector2(0, 6), center + Vector2(0, 6), F.MUTED)
		return
	SKIN.SPELLS.draw_seal(mark, roster[index], center, 40)
	if focused == roster[index]:
		mark.draw_arc(center, 23, 0.4, 2.8, 20, F.GOLD, 1, true)
		F.diamond(mark, center - Vector2(0, 21), 3, F.GOLD)


func _rule(row: Control) -> void:
	row.draw_line(Vector2(2,row.size.y+2),Vector2(row.size.x-2,row.size.y+2),Color("#be95544f"))


func _draw_sockets(row: Control,index: int) -> void:
	if index >= roster.size():
		return
	var host: String = roster[index]
	for j in RUNES.socket_count(host,false):
		var at := Vector2(16 + j*33,row.size.y*0.5)
		var item := _get_binding(host,j)
		row.draw_circle(at,13,Color("#100e17de"))
		row.draw_circle(at,13,Color("#967c5a85") if item.is_empty() else F.GOLD,false,1,true)
		if not item.is_empty():
			var token := SKIN.RUNES.texture(item.rune)
			if token:
				row.draw_texture_rect(token,Rect2(at-Vector2(9,9),Vector2(18,18)),false,F.PAPER)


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
		_select(host_menu,host if host in roster else focused)
		_refresh_runes()
		pending_label.text = "已恢复原编组，可逐孔指定符文。"

func rune_token(button: Button, large := false) -> void:
	var icon_width := 32 if large else 21
	button.vertical_icon_alignment = VERTICAL_ALIGNMENT_TOP
	button.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	button.custom_minimum_size.y = 87 if large else 50
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.add_theme_constant_override("icon_max_width",icon_width)
	button.add_theme_constant_override("h_separation",7 if large else 4)
	var pad := StyleBoxEmpty.new()
	pad.content_margin_top = 12 if large else 3
	for state in ["normal","hover","pressed"]:
		button.add_theme_stylebox_override(state,pad)
	button.add_theme_color_override("font_hover_color",F.GOLD)
	button.draw.connect(func():
		var bright: bool = button.is_hovered() or button.get_meta("selected",false)
		var at := Vector2(button.size.x*0.5,28 if large else 13.5)
		var radius := 24 if large else 13
		button.draw_circle(at,radius,F.GOLD if bright else Color("#c49e694a"),false,1,true)
		if bright:
			button.draw_arc(at,radius+2,-1.3,1.3,18,Color(F.HONEY,0.7),1,true)
			F.diamond(button,at-Vector2(radius,0),3,F.GOLD))


func select_token(button: Button, selected: bool) -> void:
	button.set_meta("selected",selected)
	button.add_theme_color_override("font_color",GOLD if selected else INK)
	button.add_theme_color_override("icon_normal_color",GOLD if selected else INK)
	button.queue_redraw()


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
	var grid := GridContainer.new()
	grid.columns = 4
	page.add_child(grid)
	for i in base_rune.item_count:
		var entry := _button(grid,RUNE_PRACTICE.SHORT.get(base_rune.get_item_metadata(i),base_rune.get_item_text(i)),_select_base_token.bind(i),"BaseToken%d" % i)
		entry.icon = base_rune.get_item_icon(i)
		entry.tooltip_text = base_rune.get_item_text(i)
		rune_token(entry,true)
		base_tokens.append(entry)
	_attach_label(page,base_details,15,INK,"BaseRuneDetails")
	row = _row(page)
	compare_base = _button(row,"切裸招",_compare_base,"CompareBase")
	var retry := _button(row,"重新试放",_run_base_trial,"RetryBaseRune")
	var back := _button(row,"返回编组",func(): tabs.current_tab = 0,"BackToGroup")
	for button in [compare_base,retry,back]:
		F.action(button,button == back,16)
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.custom_minimum_size.y = 45


func _select_base_token(index: int) -> void:
	base_rune.select(index)
	_run_base_trial()


func _compare_base() -> void:
	base_tier.select(saved_tier if base_tier.selected == 0 else 0)
	_run_base_trial()


func _run_base_trial() -> void:
	var rune := _value(base_rune)
	var host: String = BASE_RUNE_EXAMPLES[rune]
	var tier := base_tier.selected
	for i in base_tokens.size():
		select_token(base_tokens[i],i == base_rune.selected)
	if tier > 0:
		saved_tier = tier
	compare_base.text = "恢复符文" if tier == 0 else "切裸招"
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
	var effect := RUNE_TEXT.effect(rune,tier,host) if tier > 0 else "未装备符文，观察技能原本的效果。"
	base_details.text = "%s · %s\n%s\n%s" % [SKILLS.title(host),
		RUNES.NAMES[rune],effect,stage.build_hint.strip_edges()]
	pending_label.text = "正在试放%s · %s" % [RUNES.NAMES[rune],base_tier.get_item_text(tier)]
	_update_status()

func _change_arena_mode(index: int) -> void:
	if mode_tabs.current_tab != index:
		mode_tabs.current_tab = index
		return
	if stage.roaming == (index == 1):
		return
	var previous = stage.quality_battle
	stage.roaming = index == 1
	apply_draft()
	if stage.quality_battle == previous:
		# 无效草稿由对应页给出错误提示，实际目标仍在原场地。
		stage.roaming = not stage.roaming
		arena_mode.select(int(stage.roaming))
		mode_tabs.current_tab = int(stage.roaming)
		return
	for tool in dummy_tools:
		tool.visible = not stage.roaming
	roam_count.visible = stage.roaming
	_update_status()
	pending_label.text = "群怪自由移动，不攻击，击杀后自动补充。" if stage.roaming else "已切回木桩，重新统计伤害。"

func _build_arena() -> void:
	var page := pages[2]
	page.add_theme_constant_override("separation",12)
	_label(page,"目标与角色",17,GOLD)
	_attach_label(page,critical_stats,14,INK,"CriticalStats")
	var row := _row(page)
	_menu(row,target_count,"DummyCount")
	dummy_tools.append(target_count)
	dummy_tools.append(practice.fixture)
	_attach_label(row,roam_count,14,F.MINT,"RoamingCount")
	roam_count.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	roam_count.text = "%d 只自由移动" % stage._herd.COUNT
	roam_count.hide()
	for n in [1,3,5,6]:
		target_count.add_item("%d 根木桩"%n,n)
	target_count.select(1)
	target_count.item_selected.connect(func(i): stage.set_test_dummy_count(target_count.get_item_id(i)))
	bolt.text = "魔法弹"
	bolt.name = "BasicAttack"
	bolt.toggled.connect(func(enabled):
		stage.test_basic_attack = enabled
		if roster.is_empty() and solo=="":
			empty_bolt = enabled
		elif solo=="":
			group_bolt = enabled)
	row.add_child(bolt)
	_button(row,"受伤",stage.practice_hurt,"PracticeHurt")
	row = _row(page)
	dummy_tools.append(_button(row,"追兵",stage.practice_chase,"PracticePursuit"))
	dummy_tools.append(_button(row,"移动木桩",stage.shift_practice_dummies,"MovePracticeDummies"))
	_button(row,"经验球",func(): stage.add_pickup(stage.player.position+Vector2(75,0),1),"PracticePickup")
	_button(row,"半血",stage.set_test_half_health.bind(true),"HalfHealth")
	_button(row,"满血",stage.set_test_half_health.bind(false),"FullHealth")
	page.add_child(HSeparator.new())
	_label(page,"四系触发演示",17,GOLD)
	row = _row(page)
	for key in SKILLS.FAMILY_NAMES:
		var b := _button(row,SKILLS.FAMILY_NAMES[key],_family.bind(key),"Demo_"+str(key))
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
	var preset := _button(row,"载入预设",func(): _preset(_value(preset_reaction)),"LoadResonancePreset")
	F.action(preset,true,15)
	preset.custom_minimum_size = Vector2(112,33)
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
	F.action(charge,false,15)
	charge.custom_minimum_size.y = 33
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
	var width := clampf(size.x*0.35,355,500)
	var stats_width := clampf(size.x*0.36,360,520)
	results.position = Vector2(size.x-stats_width-14,13)
	results.size = Vector2(stats_width,0)
	queue_redraw()
	panel.anchor_bottom = 0
	panel.offset_left = 16
	panel.offset_right = width
	panel.offset_top = 10
	var needed := panel.get_combined_minimum_size().y
	if scroll.visible:
		needed += body.get_combined_minimum_size().y+8
	panel.offset_bottom = 10+minf(maxf(0,size.y-20),needed)
	var rack: Control = stage.practice_rack
	var centred_left := (size.x-rack.size.x)*0.5
	var clear_left := panel.offset_right+8 if scroll.visible else centred_left
	var rack_left := clampf(maxf(centred_left, clear_left), 0, maxf(0,size.x-rack.size.x-8))
	rack.position = Vector2(rack_left,size.y-rack.size.y-27)

func toggle_panel() -> void:
	scroll.visible = not scroll.visible
	tabs.visible = scroll.visible
	pending_label.visible = scroll.visible
	panel.visible = scroll.visible
	fold.text = "收起面板" if scroll.visible else "展开面板"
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
	var recipe := _value(recipe_menu)
	var potion := _value(potion_menu)
	var matches := []
	for candidate in stage.practice_ids():
		if family != "" and SKILLS.family(candidate) != family:
			continue
		if recipe != "" and SKILLS.base_id(candidate) != recipe:
			continue
		if potion != "*" and SKILLS.potion(candidate) != potion:
			continue
		matches.append(candidate)
	for i in picks.size():
		var pick := picks[i]
		var id := str(roster[i]) if i<roster.size() else ""
		pick.clear()
		_item(pick,"空位","")
		var options := [id] + matches if id != "" and id not in matches else matches
		for candidate in options:
			pick.add_icon_item(SKIN.SPELLS.badge(SKILLS.potion(candidate)),SKILLS.title(candidate))
			pick.set_item_metadata(pick.item_count-1,candidate)
			pick.get_popup().set_item_tooltip(pick.item_count-1,SKIN.SPELLS.origin(candidate)+"\n"+SKILLS.tuning(candidate).description)
		_select(pick,id)
		_pictures[i].queue_redraw()
		pick.queue_redraw()
		pick.icon = null
		pick.add_theme_stylebox_override("normal", StyleBoxEmpty.new())
		socket_views[i].queue_redraw()
		pick.tooltip_text = SKIN.SPELLS.origin(id)+"\n"+SKILLS.tuning(id).description if id!="" else "选择技能后立刻加入编组。"
		slot_states[i].disabled = id==""

func _pick_changed(option: int, index: int) -> void:
	if rebuilding:
		return
	var id := str(picks[index].get_item_metadata(option))
	var old := str(roster[index]) if index<roster.size() else ""
	if old==id:
		return
	var previous := roster.duplicate()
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
	pending = pending.filter(func(b): return b.host in roster)
	_select(host_menu,focused)
	_refresh_runes()
	pending_label.text = ""
	if roster.is_empty():
		pending_label.text = "空编启用十纹魔弹，可在符文页试装十孔。"
	elif previous.is_empty():
		pending_label.text = "魔法弹仅作普攻，切回空编后恢复十孔配置。"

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
	if hosts.is_empty():
		hosts.append("magic_bolt")
	for host in hosts:
		var prefix := ""
		if stage.quality_battle!=null and host!="magic_bolt" and host not in stage.quality_battle.active:
			prefix = "暂停　"
		_item(host_menu,prefix+RUNES.host_name(host),host)
	_select(host_menu,old if old in hosts else focused)
	_refresh_runes()

# The empty loadout is a separate draft, including when previewed over a group.
func _bindings_for(host: String) -> Array:
	if host == "magic_bolt":
		return ten_bolt_draft.duplicate()
	return pending.filter(func(b): return b.host == host)

func _set_bindings(host: String, bindings: Array) -> void:
	if host == "magic_bolt":
		ten_bolt_draft = bindings
	else:
		pending = pending.filter(func(b): return b.host != host) + bindings

func _get_binding(host: String, index: int) -> Dictionary:
	for item in _bindings_for(host):
		if int(item.slot)==index:
			return item
	return {}

func _refresh_runes() -> void:
	var host := _value(host_menu)
	if host=="":
		return
	var index := slot_menu.selected
	var ten := host=="magic_bolt"
	var bindings := _bindings_for(host)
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
		if index in RUNES.supported_slots(host,rune,ten) and not bindings.any(func(b): return int(b.slot)!=index and b.rune==rune):
			_item(rune_menu,RUNES.NAMES[rune],rune)
			rune_menu.get_popup().set_item_tooltip(rune_menu.item_count-1,RUNES.description_for(rune,host))
	_select(rune_menu,str(binding.get("rune","")))
	rank_menu.select(int(binding.get("level",1))-1)
	rank_menu.disabled = binding.is_empty()
	remove_rune.disabled = binding.is_empty()
	rune_detail.text = "选择符文即可装备。等级可随时切换。" if binding.is_empty() else RUNE_TEXT.effect(binding.rune,binding.level,host)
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
	_edit_binding(_value(rune_menu))

func _unbind() -> void:
	_edit_binding("")

func _edit_binding(rune: String) -> void:
	var host := _value(host_menu)
	var previous := _bindings_for(host)
	var bindings := previous.filter(func(b): return int(b.slot)!=slot_menu.selected)
	if rune!="":
		bindings.append({"host":host,"slot":slot_menu.selected,"rune":rune,"level":rank_menu.selected+1})
	_set_bindings(host,bindings)
	if not _apply_build():
		_set_bindings(host,previous)
		_refresh_all()
		return
	if rune.is_empty():
		pending_label.text = "已卸下符文。"
	else:
		pending_label.text = "%s已装备%s%s。"%[RUNES.host_name(host),RUNES.NAMES[rune],TIER[rank_menu.selected]]
		if host!="magic_bolt" and host not in stage.quality_battle.active:
			pending_label.text += " 随宿主启用。"

# Add literal text so descriptions and live hints cannot inject formatting.
func _describe(text: String) -> void:
	detail.clear()
	var cursor := 0
	for quantity in _quantities.search_all(text):
		detail.add_text(text.substr(cursor, quantity.get_start() - cursor))
		detail.push_color(Color("#92dfcb"))
		detail.push_font(F.display_font(), 18)
		detail.add_text(quantity.get_string())
		detail.pop()
		detail.pop()
		cursor = quantity.get_end()
	detail.add_text(text.substr(cursor))


func _refresh_detail() -> void:
	var selected := focused
	_detail_art.visible = not selected.is_empty()
	_detail_art.queue_redraw()
	_origin.visible = _detail_art.visible
	if selected.is_empty():
		detail_name.text = "空编 · 十纹魔弹"
		detail_name.add_theme_color_override("font_color", F.MUTED)
		_origin.text = ""
		var bolt_text := SKILLS.MAGIC_BOLT_DESCRIPTION % RUNES.TEN_BOLT_SOCKET_COUNT
		_describe(bolt_text.replace("。", "。\n").strip_edges())
	else:
		detail_name.text = SKILLS.title(selected)
		detail_name.add_theme_color_override("font_color", SKIN.SPELLS.family_ink(selected))
		var kind := SKILLS.potion(selected)
		if selected.begins_with("pr1_"):
			_origin.text = "祈祷 · 源自%s" % SKILLS.title(SKILLS.action_id(selected))
		elif kind.is_empty():
			_origin.text = "%s · 基础技能" % SKILLS.FAMILY_NAMES[SKILLS.family(selected)]
		else:
			_origin.text = "%s药剂 · 源自%s" % [POTIONS[kind], SKILLS.title(SKILLS.base_id(selected))]
		_describe(CAPTION.description(selected))
		if selected == hint_host and not str(stage.build_hint).is_empty():
			detail.add_text("\n演示条件　" + String(stage.build_hint))
	solo_button.disabled = selected=="" and solo==""
	solo_button.text = "返回编组" if solo!="" and solo==selected else "单独试放"
	return_group.visible = solo!=""
	example_button.disabled = selected==""
	for i in slot_states.size():
		var inspected: bool = i<roster.size() and roster[i]==selected
		slot_states[i].add_theme_color_override("font_color",GOLD if inspected else MUTED)
		_pictures[i].queue_redraw()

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
	var binds := ten_bolt_draft if actual.is_empty() else pending.filter(func(b): return b.host in actual)
	if not stage.configure_quality_test(actual,binds):
		pending_label.text = "这组配置未通过测试场校验。"
		return false
	stage.test_basic_attack = empty_bolt if actual.is_empty() else group_bolt and solo==""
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
		pending_label.text = "" if entering else "已重试当前配置。"

func _preset(key: String) -> void:
	if not stage.BUILD_PRESETS.has(key):
		return
	_select(preset_family,key.get_slice("_",0))
	_fill_presets()
	_select(preset_reaction,key)
	_show_preset_info()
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

func _preset_ten_bolt() -> void:
	roster.clear()
	pending.clear()
	solo = ""
	focused = ""
	family_demo = ""
	focus_slot = 0
	empty_bolt = true
	if _apply_build():
		pending_label.text = "十纹魔弹 · 空编十孔，编入技能后魔法弹仅作普攻。"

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
		empty_bolt = true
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
	if battle.active.is_empty() and stage.test_basic_attack:
		active_text = "十纹魔弹"
	skills_label.text = ("单独试放　" if preview else "已启用　")+active_text
	for i in slot_states.size():
		var name_button := slot_states[i]
		if i>=roster.size():
			name_button.text = ""
		elif roster[i] in battle.active:
			name_button.text = "试符文  ›"
		else:
			name_button.text = "暂停 ›"
	var cast: String = stage.build_last_cast
	var latest := SKILLS.title(cast) if cast!="" else "等待施放"
	if cast=="magic_bolt":
		latest = "魔法弹"
	if cast!="":
		latest += " ×%d"%int(stage.build_casts.get(cast,0))
	var full: bool = battle.active.size() == 5
	var reaction := "技能编组　%d / 5" % battle.active.size()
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
		var layout := "自由移动" if stage.roaming else practice.fixture.get_item_text(practice.fixture.selected)
		skills_label.text = "%s　%s　%s" % [active_text,"裸招" if practice.bare else "带符文",layout]
		status.text = "%s　命中 %d　实伤 %.1f　生命 %.0f\n%s" % [latest,stage.build_hits,stage.build_damage,stage.hp,stage.trial_summary()]
		status.tooltip_text = stage.trial_breakdown()
	skills_label.tooltip_text = ""
	if stage.roaming:
		skills_label.tooltip_text = skills_label.text
		skills_label.text = "游走群怪　·　%d 只　·　不攻击" % stage._herd.COUNT
	critical_stats.text = COMBAT_HUD.critical_stats_text(stage)
	target_count.select(target_count.get_item_index(stage.test_dummy_count))
	bolt.set_pressed_no_signal(stage.test_basic_attack)

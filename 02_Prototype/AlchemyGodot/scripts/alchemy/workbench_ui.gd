extends CanvasLayer
## Material selection is a preview. The skill recipe transaction is the only inventory writer.
const MATERIALS := preload("res://data/materials/material_data.gd")
const FORGE := preload("res://scripts/alchemy/quality_workshop.gd")
const QUALITY_PANEL := preload("res://scripts/alchemy/quality_workshop_panel.gd")
const INGREDIENT_BUTTON := preload("res://scripts/alchemy/workbench_ingredient_button.gd")
const ART := preload("res://scripts/hd2d/alchemy_art.gd")
const FOLIO := ART.FOLIO
const SPELL_ICONS := preload("res://scripts/hd2d/spell_icons.gd")
const BREW_START := preload("res://audio/S_BrewStart.wav")
const BREW_DONE := preload("res://audio/S_BrewDone.wav")
const PAPER := Color("#f6f2e7")
const INK := Color("#1e4135")
const QUIET := Color("#b9c5b7")
const RUST := Color("#a94b22")

const STAR := preload("res://scripts/alchemy/workshop_talents.gd")
const STAR_PANEL := preload("res://scripts/alchemy/workshop_talent_panel.gd")
var talent_button := Button.new()
var talent_panel := STAR_PANEL.new()

var field
var profile: ProfileStore
var selected_materials: Array[String] = ["", ""]
var selected_tray := -1
var selected_skill := ""
var forecast: Dictionary = {}
var receipt: Dictionary = {}
var material_rows := {}
var settling := false
var animation_time := 0.0
static var low_flash := false
var audio := AudioStreamPlayer.new()
var skill_page
var _illustrated := ART.enabled()
var _product: TextureRect
var _preview: TextureRect
var _preview_pad: StyleBoxEmpty
@onready var panel: Panel = $Panel
@onready var panel_origin := Vector2(panel.offset_left, panel.offset_top)
@onready var panel_size := Vector2(panel.offset_right, panel.offset_bottom) - panel_origin
@onready var feedback: Label = %Feedback
@onready var slot_buttons: Array[Button] = [%Tray0, %Tray1]
@onready var remove_buttons: Array[Button] = [%Remove0, %Remove1]

func setup(p_field, p_profile) -> void:
	field = p_field
	profile = p_profile

func _ready() -> void:
	hide()
	_style_page()
	_build_inventory()
	for i in slot_buttons.size():
		var tray = slot_buttons[i]
		tray.tray = i
		tray.drop_material = _drop_on_tray
		tray.tooltip_text = "选择托盘后可替换材料。右键或 Delete 可取回。"
		tray.pressed.connect(_pick_tray.bind(i))
		tray.gui_input.connect(_tray_input.bind(i))
		remove_buttons[i].pressed.connect(_remove_material.bind(i))
	skill_page = QUALITY_PANEL.new()
	panel.add_child(skill_page)
	skill_page.hide()
	skill_page.back_requested.connect(_show_furnace)
	skill_page.leave_requested.connect(close)
	skill_page.recipe_requested.connect(_fill_known_recipe)
	panel.add_child(talent_panel)
	talent_panel.dismissed.connect(_show_furnace)
	talent_panel.select_recipe.connect(_fill_known_recipe)
	%Codex.get_parent().add_child(talent_button)
	%Codex.get_parent().move_child(talent_button,%Codex.get_index())
	talent_button.text = "村炉天赋"
	talent_button.pressed.connect(func(): $Panel/Page.hide(); talent_panel.open(profile))
	%Codex.pressed.connect(_show_codex)
	%Exit.pressed.connect(close)
	%Brew.pressed.connect(_brew)
	%LowFlash.toggled.connect(_set_low_flash)
	%LowFlash.set_pressed_no_signal(low_flash)
	%Pot.reduced = low_flash
	audio.bus = &"SFX"
	audio.volume_db = -11
	add_child(audio)
	get_viewport().size_changed.connect(_fit_panel)
	set_process(false)

func _fit_panel() -> void:
	if not is_inside_tree():
		return
	var available := get_viewport().get_visible_rect().size
	var factor := clampf(minf((available.x - 24.0) / panel_size.x, (available.y - 24.0) / panel_size.y), 0.1, 1.0)
	panel.size = panel_size
	panel.scale = Vector2.ONE * factor
	panel.position = available * 0.5 + panel_origin * factor

func _box(fill_color: Color, edge: Color) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = fill_color
	box.border_color = edge
	box.set_border_width_all(1)
	box.set_corner_radius_all(3)
	box.content_margin_left = 8
	box.content_margin_right = 8
	box.content_margin_top = 4
	box.content_margin_bottom = 4
	return box

func _style_page() -> void:
	if _illustrated:
		_style_folio()
		return
	var skin := Theme.new()
	skin.default_font_size = 17
	skin.set_color("font_color", "Label", PAPER)
	for control in ["Button", "CheckButton"]:
		for key in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color", "font_hover_pressed_color"]:
			skin.set_color(key, control, INK)
		skin.set_color("font_disabled_color", control, Color("#738073"))
		for item in [["normal", Color("#ebece0")], ["hover", Color("#dbe4ce")], ["pressed", Color("#c2d5b4")], ["disabled", Color("#efede3")]]:
			skin.set_stylebox(item[0], control, _box(item[1], Color("#ccd0ba")))
		var focus := _box(Color.TRANSPARENT, Color("#b56e2d"))
		focus.draw_center = false
		focus.set_border_width_all(2)
		skin.set_stylebox("focus", control, focus)
	panel.theme = skin
	for label in [%BagHint, %Risk, %Counters]:
		label.add_theme_color_override("font_color", QUIET)
	for key in ["normal", "hover", "pressed"]:
		%Brew.add_theme_stylebox_override(key, _box(RUST.lightened(0.08) if key == "hover" else RUST, RUST))
	for key in ["font_color", "font_pressed_color", "font_hover_color", "font_focus_color"]:
		%Brew.add_theme_color_override(key, Color.WHITE)

func _style_folio() -> void:
	# Keep local overrides on the furnace page. The codex and talents reuse
	# their existing views and the application's shared theme.
	$Shade.color = Color("#05121bd0")
	$Panel/Background.hide()
	var outer := FOLIO.box(FOLIO.DEEP, FOLIO.LINE, 9, 2)
	outer.shadow_color = Color("#030810a6")
	outer.shadow_size = 12
	panel.add_theme_stylebox_override("panel", outer)
	panel.draw.connect(ART.decorate_panel.bind(panel))
	var content := FOLIO.theme()
	content.default_font_size = 17
	content.set_color("font_color", "Label", FOLIO.PAPER)
	$Panel/Page.theme = content
	var header := FOLIO.plate(Color("#142e3b"), FOLIO.LINE, 21)
	header.set_border_width_all(0)
	header.border_width_bottom = 1
	header.content_margin_top = 8
	header.content_margin_bottom = 8
	%Header.add_theme_stylebox_override("panel", header)
	%Header.get_node("Bar").add_theme_constant_override("separation", 9)
	ART.heading(%Header.get_node("Bar/Title"), "laurel", 35)
	var columns := %Bag.get_parent().get_parent() as HBoxContainer
	ART.heading(columns.get_node("Left/BagTitle"), "bag", 29)
	ART.heading(columns.get_node("Right/FurnaceHeading/FurnaceTitle"), "pot", 30)
	ART.brass_rule(columns.get_node("Divider"), true)
	ART.brass_rule(columns.get_parent().get_node("Rule"))
	%Codex.icon = ART.instrument("book")
	%Codex.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	%Codex.add_theme_constant_override("icon_max_width", 23)
	for label in [%BagHint, %Risk]:
		label.add_theme_color_override("font_color", FOLIO.MUTED)
	%Counters.add_theme_color_override("font_color", FOLIO.MINT)
	%BagHint.text = "单击或拖入材料。选中托盘可替换，右键取回。"
	for tray in slot_buttons:
		tray.custom_minimum_size.y = 54
		tray.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		for kind in ["normal", "hover", "pressed"]:
			tray.add_theme_stylebox_override(kind, FOLIO.plate(
				FOLIO.INK if kind == "normal" else Color("#21414b"),
				FOLIO.LINE if kind == "normal" else FOLIO.GOLD, 17))
	for remove in remove_buttons:
		remove.custom_minimum_size.x = 32
		remove.add_theme_color_override("font_hover_color", Color("#ff997a"))
	%Brew.icon = ART.instrument("fire")
	%Brew.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	%Brew.add_theme_constant_override("icon_max_width", 27)
	%Brew.add_theme_constant_override("h_separation", 10)
	for key in ["normal", "hover", "pressed", "hover_pressed"]:
		%Brew.add_theme_stylebox_override(key, FOLIO.plate(
			Color("#ffda8c") if key == "hover" else Color("#dba85c"), FOLIO.GOLD, 14))
	for key in ["font_color", "font_pressed_color", "font_hover_color", "font_focus_color", "font_hover_pressed_color"]:
		%Brew.add_theme_color_override(key, FOLIO.DEEP)
	_preview_pad = StyleBoxEmpty.new()
	%Forecast.add_theme_stylebox_override("normal", _preview_pad)
	_preview = ART.icon(null, 32)
	%Forecast.add_child(_preview)
	ART.align_icon(_preview, 32)
	_product = ART.icon(null, 42)
	feedback.get_parent().add_child(_product)
	feedback.get_parent().move_child(_product, 0)
	_product.hide()
	feedback.add_theme_color_override("font_color", FOLIO.GOLD)

func _label(parent: Control, caption: String, width := 0.0) -> Label:
	var label := Label.new()
	label.text = caption
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.custom_minimum_size.x = width
	if width == 0.0:
		label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	parent.add_child(label)
	return label

func _build_inventory() -> void:
	var head := HBoxContainer.new()
	%Bag.add_child(head)
	_label(head, "材料")
	_label(head, "品质", 82)
	_label(head, "持有", 51)
	if _illustrated:
		for caption in head.get_children():
			caption.add_theme_color_override("font_color", FOLIO.MUTED)
			caption.add_theme_font_size_override("font_size", 15)
		var inset := StyleBoxEmpty.new()
		inset.content_margin_left = 54
		head.get_child(0).add_theme_stylebox_override("normal", inset)
	var scroll := ScrollContainer.new()
	scroll.name = "MaterialScroll"
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.follow_focus = true
	%Bag.add_child(scroll)
	var rows := VBoxContainer.new()
	rows.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(rows)
	var ids := MATERIALS.ids()
	for grade in MATERIALS.QUALITY_NAMES:
		for id in ids:
			if MATERIALS.quality_of(id) != grade:
				continue
			var button := INGREDIENT_BUTTON.new()
			button.name = "Material_" + id
			button.material_id = id
			button.custom_minimum_size.y = 33
			var grade_name: String = MATERIALS.QUALITY_NAMES[grade]
			button.tooltip_text = MATERIALS.name_of(id) + " · " + grade_name
			if id == "slag":
				button.tooltip_text += "。可通过出战寻材获得。"
			button.pressed.connect(_select_material.bind(id))
			rows.add_child(button)
			var line := HBoxContainer.new()
			button.add_child(line)
			line.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
			line.offset_left = 9
			line.offset_right = -6
			line.mouse_filter = Control.MOUSE_FILTER_IGNORE
			if _illustrated:
				button.custom_minimum_size.y = 41
				button.add_theme_stylebox_override("normal", FOLIO.plate(Color("#122936"), Color("#243d46")))
				line.offset_left = 16
				line.add_theme_constant_override("separation", 7)
				line.add_child(ART.icon(ART.ingredient(id), 32))
				_label(line, MATERIALS.name_of(id))
				_label(line, grade_name, 76).add_theme_color_override("font_color", MATERIALS.QUALITY_COLORS[grade])
				var quantity := _label(line, "0", 41)
				material_rows[id] = {"button": button, "have": quantity}
				continue
			var chip := ColorRect.new()
			chip.color = MATERIALS.QUALITY_COLORS[grade]
			chip.mouse_filter = Control.MOUSE_FILTER_IGNORE
			chip.custom_minimum_size = Vector2(6,18)
			chip.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			line.add_child(chip)
			_label(line, MATERIALS.name_of(id)).add_theme_color_override("font_color", INK)
			_label(line, grade_name, 77).add_theme_color_override("font_color", INK)
			var count := _label(line, "0", 40)
			count.add_theme_color_override("font_color", INK)
			material_rows[id] = {"button": button, "have": count}

func open() -> void:
	if not profile:
		return
	STAR.ensure_offers(profile)
	var talents := STAR.ranks(profile)
	talent_button.visible = ["w2","w3","w5","w6","w9","w10"].any(func(id): return int(talents.get(id,0)) > 0)
	selected_materials.assign(["", ""])
	selected_tray = -1
	receipt.clear()
	feedback.text = ""
	visible = true
	_fit_panel()
	_show_furnace()
	for id in material_rows:
		if profile.material_count(id) > 0:
			material_rows[id].button.grab_focus()
			break

func _show_furnace() -> void:
	talent_panel.hide()
	skill_page.hide()
	$Panel/Page.show()
	build_ui()
	%Codex.grab_focus()

func _show_codex() -> void:
	if not settling:
		$Panel/Page.hide()
		skill_page.open(profile, true)

func _fill_known_recipe(id: String) -> void:
	if not profile.has_crafted_skill(id):
		return
	var recipe := FORGE.recipe(id)
	if recipe.is_empty():
		return
	selected_materials.assign([recipe.main, recipe.aux])
	selected_tray = -1
	if _illustrated:
		_stop_animation()
	_show_furnace()
	feedback.text = "已按图鉴放入材料。"
	if not %Brew.disabled:
		%Brew.grab_focus()

func close() -> void:
	if settling:
		return
	var was_open := visible
	hide()
	skill_page.hide()
	talent_panel.hide()
	$Panel/Page.show()
	_stop_animation()
	audio.stop()
	if was_open and field != null:
		field.town_escape_guard = 0.2

func _pick_tray(index: int) -> void:
	selected_tray = -1 if selected_tray == index else index
	build_ui()

func _tray_input(event: InputEvent, index: int) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_RIGHT:
		_remove_material(index)
		get_viewport().set_input_as_handled()

func _drop_on_tray(index: int, id: String) -> void:
	if index < 0 or index >= selected_materials.size() or not material_rows.has(id):
		return
	selected_tray = index
	_select_material(id)

func _select_material(id: String) -> void:
	if not material_rows.has(id) or settling:
		return
	var index := selected_tray if selected_tray >= 0 else selected_materials.find("")
	if index < 0:
		feedback.text = "先点选要替换的托盘，再选材料。"
		return
	selected_materials[index] = id
	_selection_changed()

func _remove_material(index: int) -> void:
	if not settling and index >= 0 and index < selected_materials.size():
		selected_materials[index] = ""
		_selection_changed()

func _selection_changed() -> void:
	selected_tray = -1
	feedback.text = ""
	_stop_animation()
	build_ui()

func _units(id: String) -> int:
	if forecast.is_empty():
		return 0
	return int(forecast.main_units) if id == forecast.main else int(forecast.aux_units)

func build_ui() -> void:
	selected_skill = FORGE.match_materials(selected_materials[0], selected_materials[1])
	forecast = FORGE.preview(profile, selected_skill) if selected_skill != "" else {}
	if _illustrated:
		_update_illustrations()
	for id in material_rows:
		var amount := profile.material_count(id)
		material_rows[id].have.text = str(amount)
		if _illustrated:
			material_rows[id].button.marked = id in selected_materials
			material_rows[id].have.add_theme_color_override("font_color", FOLIO.MINT if amount > 0 else FOLIO.MUTED)
	for i in slot_buttons.size():
		var id := selected_materials[i]
		var text := "空托盘" if id == "" else MATERIALS.name_of(id)
		if _units(id) > 0:
			text += " ×%d" % _units(id)
		slot_buttons[i].text = "%s　%s%s" % [["A","B"][i], text, " ◀" if selected_tray == i and not _illustrated else ""]
		if _illustrated:
			var tray = slot_buttons[i]
			tray.marked = selected_tray == i
			tray.icon = ART.instrument("tray") if id.is_empty() else ART.ingredient(id, true)
			tray.add_theme_color_override("font_color", FOLIO.MUTED if id.is_empty() else FOLIO.PAPER)
		remove_buttons[i].disabled = id == ""
	%Pot.filled = 2 - selected_materials.count("")
	%Pot.active_color = _liquid_color(selected_materials[0])
	%Pot.second_color = _liquid_color(selected_materials[1])
	%Pot.queue_redraw()
	%Brew.disabled = settling or not forecast.get("ready", false)
	%Risk.text = ""
	%Counters.text = ""
	if forecast.is_empty():
		if %Pot.filled == 2:
			%Forecast.text = "这组材料无法炼成技能"
			%Risk.text = "可替换任意一项，已选材料仍在村仓中。"
		elif %Pot.filled == 1:
			%Forecast.text = "再放入一种材料"
		else:
			%Forecast.text = "选两种材料投入炼金炉"
			%Risk.text = "可在技能图鉴查看已发现的配方。" if profile.has_crafted_skill(FORGE.TEACH_SKILL) else "初次开炉可试试火粉和露水各一份。"
		return
	var known := profile.has_crafted_skill(selected_skill)
	var title := FORGE.SKILLS.title(selected_skill) if known else "？？？"
	%Forecast.text = "预计炼成　%s ×1" % title
	if known:
		%Forecast.text += "　·　现有 %d 份" % forecast.stock
	var costs := PackedStringArray()
	for id in [forecast.main, forecast.aux]:
		costs.append("%s　%d / %d" % [MATERIALS.name_of(id), profile.material_count(id), _units(id)])
	%Risk.text = "持有 / 需要　　 " + "　　 ".join(costs)
	var reason := ""
	if not forecast.ready:
		reason = "　　 材料不足"
	elif forecast.teaching or forecast.failures >= 3:
		reason = "　　 本炉必成"
	%Counters.text = "成功率　%d%%%s" % [forecast.rate, reason]
	if forecast.get("steady_bonus",0) or forecast.get("fire_bonus",0):
		%Counters.text += "（基础 %d%%　稳火 +%d　炉况 +%d）" % [forecast.base_rate,forecast.steady_bonus,forecast.fire_bonus]

func _update_illustrations() -> void:
	if feedback.text.is_empty():
		var owned := 0
		for id in material_rows:
			owned += int(profile.material_count(id) > 0)
		var discovered := 0
		var skills := FORGE.SKILLS.ids()
		for skill in skills:
			discovered += int(profile.has_crafted_skill(skill))
		feedback.text = "持有材料　%d / %d 种　　　·　　　已发现配方　%d / %d" % [
			owned, material_rows.size(), discovered, skills.size()]
		feedback.add_theme_color_override("font_color", FOLIO.MUTED)
	else:
		feedback.add_theme_color_override("font_color", FOLIO.GOLD)
	_preview.visible = not forecast.is_empty()
	_preview_pad.content_margin_left = 42 if _preview.visible else 0
	if _preview.visible:
		# A sealed flask must not give away a skill family before discovery.
		_preview.texture = SPELL_ICONS.texture(selected_skill, ART.instrument(FORGE.SKILLS.family(selected_skill))) \
			if profile.has_crafted_skill(selected_skill) else ART.instrument("sealed")
	%Forecast.add_theme_color_override("font_color", FOLIO.GOLD if forecast.get("ready", false) else FOLIO.PAPER)
	_product.visible = selected_materials.count("") == 2 and receipt.get("ok", false) \
		and feedback.text == str(receipt.get("message", ""))

func _liquid_color(id: String) -> Color:
	if _illustrated:
		return ART.tint(id)
	if id == "":
		return Color("#dce4ca")
	return MATERIALS.QUALITY_COLORS[MATERIALS.quality_of(id)]

func _brew() -> void:
	if settling or not visible or skill_page.visible or not forecast.get("ready", false):
		return
	settling = true
	var transaction := FORGE.brew(profile, selected_skill, forecast.stock, forecast.sequence)
	settling = false
	receipt = transaction
	feedback.text = str(transaction.message)
	if not transaction.ok:
		build_ui()
		return
	selected_materials.assign(["", ""])
	selected_tray = -1
	build_ui()
	_start_animation(transaction.learned)

func _set_low_flash(enabled: bool) -> void:
	low_flash = enabled
	%Pot.reduced = enabled
	%Pot.queue_redraw()

func _start_animation(learned: bool) -> void:
	animation_time = 0
	%Pot.state = "show"
	%Pot.outcome = "success" if learned else "failure"
	if _illustrated:
		_product.texture = ART.instrument(FORGE.SKILLS.family(receipt.skill) if learned else "failure")
		_product.show()
		%Pot.result = _product.texture
	audio.stream = BREW_DONE if learned else BREW_START
	audio.play()
	set_process(true)
	%Pot.queue_redraw()

func _stop_animation() -> void:
	set_process(false)
	%Pot.state = "idle"
	%Pot.phase = 0
	%Pot.queue_redraw()

func _process(delta: float) -> void:
	animation_time += delta
	%Pot.phase = animation_time
	%Pot.queue_redraw()
	if animation_time >= 0.85:
		_stop_animation()

func _input(event: InputEvent) -> void:
	if not visible or not event is InputEventKey or not event.pressed or event.echo:
		return
	if event.keycode == KEY_ESCAPE:
		if field == null or field.town_escape_guard <= 0.0:
			if skill_page.visible or talent_panel.visible:
				_show_furnace()
			else:
				close()
		get_viewport().set_input_as_handled()
	elif not skill_page.visible and not talent_panel.visible:
		match event.keycode:
			KEY_ENTER, KEY_KP_ENTER:
				var focused := get_viewport().gui_get_focus_owner()
				if focused not in [%Codex, %Exit, %LowFlash, talent_button]:
					_brew()
					get_viewport().set_input_as_handled()
			KEY_DELETE, KEY_BACKSPACE:
				var index := slot_buttons.find(get_viewport().gui_get_focus_owner())
				_remove_material(selected_tray if index < 0 else index)
				get_viewport().set_input_as_handled()

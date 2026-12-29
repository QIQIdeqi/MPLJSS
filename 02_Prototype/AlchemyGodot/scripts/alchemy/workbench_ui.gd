extends CanvasLayer
## Each batch has one gesture and one durable transaction. All later stages only
## read its receipt, including when the player skips or returns to the recipe.
const MATERIALS := preload("res://data/materials/material_data.gd")
const FORGE := preload("res://scripts/alchemy/quality_workshop.gd")
const SPELLS := preload("res://scripts/hd2d/spell_icons.gd")
const QUALITY_PANEL := preload("res://scripts/alchemy/quality_workshop_panel.gd")
const INGREDIENT_BUTTON := preload("res://scripts/alchemy/workbench_ingredient_button.gd")
const ANOMALY := preload("res://scripts/alchemy/workshop_anomaly.gd")
const GRAPHICS := preload("res://scripts/settings/graphics.gd")
const STAR := preload("res://scripts/alchemy/workshop_talents.gd")
const STAR_PANEL := preload("res://scripts/alchemy/workshop_talent_panel.gd")
const BREW_START := preload("res://audio/S_BrewStart.wav")
const BREW_DONE := preload("res://audio/S_BrewDone.wav")
const FURNACE_FOLEY := "res://audio/pharmacy_foley/pharmacy_furnace_open.wav"
const BOTTLE_FOLEY := "res://audio/pharmacy_foley/pharmacy_bottle_shelved.wav"
const CANVAS := Vector2(1440, 810)
const CHANT_TIME := 2.35
const PAPER := Color("#fff0d2")
const GOLD := Color("#edbf78")
const SOFT := Color("#d8b993")
const MINT := Color("#9fe5be")
const WARN := Color("#ffab82")

var field
var profile: ProfileStore
var selected_materials: Array[String] = ["", ""]
var selected_tray := -1
var selected_skill := ""
var brew_potion := ""
var potion_buttons := {}
var forecast: Dictionary = {}
var receipt: Dictionary = {}
var material_rows := {}
var batch_count := 1
var stage := "idle"
var kind := 0
var anomaly := ANOMALY.new()
var elapsed := 0.0
var clock := 0.0
var batch_start := 0.0
var _gate := 0.0
var _writing := false
var audio := AudioStreamPlayer.new()
@onready var _furnace_sound := _recorded_or(FURNACE_FOLEY, BREW_START)
@onready var _shelving_sound := _recorded_or(BOTTLE_FOLEY, BREW_DONE)
var skill_page := QUALITY_PANEL.new()
var talent_panel := STAR_PANEL.new()
var _choices := PanelContainer.new()
var _text_layout := {}
@onready var panel: Control = $Panel
@onready var settings := get_node_or_null("/root/GameSettings")
@onready var pot = %Pot
@onready var talent_button: Button = %Talent
@onready var feedback: Label = %Feedback
@onready var bag_hint: Label = %BagHint
@onready var slot_buttons: Array[Button] = [%Tray0, %Tray1]

func setup(p_field, p_profile) -> void:
	field = p_field
	profile = p_profile

func _ready() -> void:
	hide()
	pot.ui = self
	# Fade the selection art and its controls together, keeping the live scene behind the kettle.
	%Selection.ui = self
	%Selection.draw.connect(%Selection.selection)
	_style_page()
	_build_potions()
	guide_toggle=Marker.make_toggle(%Selection,Vector2(1068,40),build_ui)
	panel.oversampling_with_scale = CanvasItem.OVERSAMPLING_WITH_SCALE_ENABLED
	for control in %Selection.get_children() + [%Return]:
		if control is Label or (control is Button and not control.text.is_empty()):
			control.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
			_text_layout[control] = {"rect":control.get_rect(), "font_size":control.get_theme_font_size("font_size")}
	_build_inventory()
	%Basin.set_drag_forwarding(Callable(),_can_drop_in_pot,_drop_in_pot)
	_build_choices()
	for i in slot_buttons.size():
		var tray = slot_buttons[i]
		tray.tray = i
		tray.drop_material = _drop_on_tray
		tray.pressed.connect(_pick_tray.bind(i))
		tray.gui_input.connect(_tray_input.bind(i))
	panel.add_child(skill_page)
	skill_page.hide()
	skill_page.back_requested.connect(_show_furnace)
	skill_page.leave_requested.connect(close)
	skill_page.recipe_requested.connect(_fill_known_recipe)
	panel.add_child(talent_panel)
	talent_panel.dismissed.connect(_show_furnace)
	talent_panel.select_recipe.connect(_fill_known_recipe)
	talent_button.pressed.connect(_show_talents)
	%Codex.pressed.connect(_show_codex)
	%Clear.pressed.connect(_clear_selection)
	%Exit.pressed.connect(close)
	%Brew.pressed.connect(_brew)
	%Minus.pressed.connect(func(): _set_batch(batch_count - 1))
	%Plus.pressed.connect(func(): _set_batch(batch_count + 1))
	%Maximum.pressed.connect(func(): _set_batch(forecast.get("max_batch", 1)))
	%Count.pressed.connect(func(): _choices.visible = not _choices.visible)
	%Skip.pressed.connect(_skip)
	%Return.pressed.connect(_receipt_action)
	followup.name="BrewOil"
	followup.text="试试火墙"
	followup.add_theme_font_size_override("font_size",20)
	followup.add_theme_color_override("font_color",Color("ffe0a8"))
	followup.add_theme_stylebox_override("normal",preload("res://scripts/hd2d/folio.gd").box(Color("552914"),Color("dcaa5d"),5,2))
	followup.position=Vector2(898,696)
	followup.size=Vector2(252,62)
	followup.hide()
	followup.pressed.connect(_brew_oil_next)
	%Return.get_parent().add_child(followup)
	keep_brewing.name = "KeepBrewing"
	keep_brewing.text = "继续炼制　Esc"
	keep_brewing.add_theme_font_size_override("font_size",19)
	keep_brewing.add_theme_color_override("font_color",PAPER)
	keep_brewing.position = Vector2(290,696)
	keep_brewing.size = Vector2(252,62)
	keep_brewing.hide()
	keep_brewing.pressed.connect(_return_to_recipe)
	%Return.get_parent().add_child(keep_brewing)
	if settings:
		settings.changed.connect(_on_setting_changed)
	audio.bus = &"SFX"
	audio.volume_db = -11
	add_child(audio)
	get_viewport().size_changed.connect(_fit_panel)
	set_process(false)

func _fit_panel() -> void:
	var available := get_viewport().get_visible_rect().size
	var ratio := minf(available.x / CANVAS.x, available.y / CANVAS.y)
	if ratio <= 0.0:
		return
	panel.scale = Vector2.ONE * ratio
	panel.position = ((available - CANVAS * panel.scale) * 0.5).round()
	%Skip.place_top_right(ratio)
	# Size the native text controls in viewport units. Leave only the window's
	# built-in font oversampling, without resampling each glyph at panel scale.
	for control: Control in _text_layout:
		var rect: Rect2 = _text_layout[control].rect
		control.add_theme_font_size_override("font_size", roundi(_text_layout[control].font_size * ratio))
		control.scale = Vector2.ONE / ratio
		control.position = (rect.position * ratio).round() / ratio
		control.size = (rect.size * ratio).round()
	_fit_batch_count()
	%Selection.queue_redraw()
	pot.queue_redraw()

func _fit_batch_count() -> void:
	var points: int = 16 if batch_count >= 1000 else _text_layout[%Count].font_size
	%Count.add_theme_font_size_override("font_size", roundi(points * panel.scale.x))

func _box(fill: Color, edge: Color) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = fill
	box.border_color = edge
	box.set_border_width_all(1)
	box.set_corner_radius_all(5)
	box.content_margin_left = 7
	box.content_margin_right = 7
	box.content_margin_top = 4
	box.content_margin_bottom = 4
	return box

func _style_page() -> void:
	# This theme is local, so the shared loadout and talent panels keep their other callers' styling.
	var skin := Theme.new()
	skin.default_font_size = 17
	skin.set_color("font_color", "Label", PAPER)
	for cls in ["Button","OptionButton","CheckButton"]:
		for key in ["font_color","font_hover_color","font_pressed_color","font_focus_color","font_hover_pressed_color"]:
			skin.set_color(key, cls, PAPER)
		skin.set_color("font_disabled_color", cls, Color("#91785e"))
		skin.set_stylebox("normal", cls, _box(Color("#311e14e0"), Color("#956436")))
		skin.set_stylebox("hover", cls, _box(Color("#593723"), GOLD))
		skin.set_stylebox("pressed", cls, _box(Color("#784f2b"), GOLD))
		skin.set_stylebox("disabled", cls, _box(Color("#23150e"), Color("#503824")))
		var focus := _box(Color.TRANSPARENT, GOLD)
		focus.draw_center = false
		skin.set_stylebox("focus", cls, focus)
	panel.theme = skin
	var emphasis := FontVariation.new()
	emphasis.base_font = ThemeDB.fallback_font
	emphasis.variation_embolden = 0.22
	for title in [%Header,%Bag,%Recipe,%Forecast,%Counters,%Brew,%Return]:
		title.add_theme_font_override("font",emphasis)
	for control in [%Forecast,%Rate,%Counters]:
		control.mouse_filter = Control.MOUSE_FILTER_PASS
	%Rate.tooltip_text = "显示下一炉的实际成功率。连炼时每炉分别判定，保底与炉况会随之变化。"
	for b in [%Brew,%Return,%Codex,%Clear,%Minus,%Plus,%Maximum,%Count,%Tray0,%Tray1]:
		_flat_button(b)
	for b in [%Brew,%Return]:
		for key in ["font_color","font_hover_color","font_pressed_color","font_focus_color"]:
			b.add_theme_color_override(key,Color("#321b0e"))
		b.add_theme_color_override("font_disabled_color",Color("#dac29b"))
	for b in [%Clear,%Codex,%Maximum]:
		b.add_theme_color_override("font_color",GOLD)
	for l in [%Risk,%Costs,%Rate,%Amount,%Feedback]:
		l.add_theme_color_override("font_color",SOFT)

func _flat_button(button: Button) -> void:
	for style in ["normal","hover","pressed","disabled"]:
		button.add_theme_stylebox_override(style, StyleBoxEmpty.new())
	button.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	button.add_theme_color_override("font_hover_color", Color("#fffccc"))

func _build_potions() -> void:
	for kind: String in [""] + FORGE.POTIONS.keys():
		var button := Button.new()
		%Selection.add_child(button)
		button.name = "Modifier_" + kind
		button.text = "无药剂" if kind == "" else FORGE.POTIONS[kind]
		button.icon = SPELLS.badge(kind)
		button.toggle_mode = true
		button.position = Vector2(491 + 116 * potion_buttons.size(),576)
		button.size = Vector2(110,42)
		button.z_index = 2
		button.clip_text = true
		button.add_theme_font_size_override("font_size",17)
		button.add_theme_stylebox_override("hover_pressed",_box(Color("#784f2b"),GOLD))
		button.pressed.connect(_choose_potion.bind(kind))
		potion_buttons[kind] = button

func _choose_potion(kind: String) -> void:
	if stage != "idle":
		return
	brew_potion = kind
	_selection_changed()

func _refresh_potions() -> void:
	var stock := FORGE.potion_stock(profile)
	for kind: String in potion_buttons:
		var button: Button = potion_buttons[kind]
		button.set_pressed_no_signal(kind == brew_potion)
		if kind == "":
			button.tooltip_text = "炼制基础技能，每成功一炉随机获得一瓶药剂。"
			continue
		button.disabled = stock[kind] < 1
		button.text = "%s ×%d" % [FORGE.POTIONS[kind].left(2), stock[kind]]
		button.tooltip_text = "%s · %s。每成功一炉消耗一瓶，失手保留。\n炼制基础技能可随机获得药剂。" % [FORGE.POTIONS[kind], FORGE.POTION_HINT[kind]]

func _build_inventory() -> void:
	var ids := MATERIALS.ids()
	for grade in MATERIALS.QUALITY_NAMES:
		for id in ids:
			if MATERIALS.quality_of(id) != grade:
				continue
			var i := material_rows.size()
			var button := INGREDIENT_BUTTON.new()
			button.name = "Material_" + id
			button.material_id = id
			var icon := AtlasTexture.new()
			var sprite_index: int = pot.MATERIAL_ORDER.find(id)
			icon.atlas = pot.ART.materials
			icon.region = Rect2((sprite_index%4)*144,floori(sprite_index/4.0)*144,144,144)
			button.drag_icon = icon
			button.position = Vector2(93 + 86 * (i % 4), 209 + 93 * floori(i / 4.0))
			button.size = Vector2(74,80)
			_flat_button(button)
			%Selection.add_child(button)
			button.tooltip_text = MATERIALS.name_of(id) + " · " + MATERIALS.QUALITY_NAMES[grade]
			button.pressed.connect(_select_material.bind(id))
			button.focus_entered.connect(_hover_material.bind(id))
			button.focus_exited.connect(_hover_material.bind(""))
			button.mouse_entered.connect(_hover_material.bind(id))
			button.mouse_exited.connect(_hover_material.bind(""))
			button.gui_input.connect(_material_input.bind(id))
			material_rows[id] = {"button":button, "tier":MATERIALS.QUALITY_NAMES.keys().find(grade)}

func _hover_material(id: String) -> void:
	if is_instance_valid(bag_hint):
		bag_hint.text = MATERIALS.name_of(id) if not id.is_empty() else ""

func _build_choices() -> void:
	%Selection.add_child(_choices)
	_choices.hide()
	_choices.position = Vector2(1058, 469)
	_choices.add_theme_stylebox_override("panel", _box(Color("#24150ffb"),GOLD))
	var list := HBoxContainer.new()
	_choices.add_child(list)
	for n in [1,5,10,0]:
		var b := Button.new()
		b.text = "%d 炉" % n if n else "最大"
		b.custom_minimum_size = Vector2(63,40)
		b.pressed.connect(_preset.bind(n))
		list.add_child(b)

func _preset(n: int) -> void:
	_set_batch(n if n else forecast.get("max_batch",1))

var lesson # Legacy probes check for the retired modal.
var suggested:=""
var marker:Control
var guide_toggle:Button
const Marker=preload("res://scripts/guide_marker.gd")
var followup:=Button.new()
var keep_brewing := Button.new()
var rack_note := ""
var packing := false

# A potion can change the result. Pack the first bottle shown on the receipt.
func _receipt_skill() -> String:
	return str(receipt.get("skill", selected_skill))

# The result has already been saved. A second, voluntary action changes the
# normal preset only. Consumption stays inside the existing entry transaction.
func _offer_rack() -> void:
	%Return.text = "返回配方"
	if not receipt.learned or not field or not field.has_method("_town_task_definition"):
		return
	if not profile.save.has_section_key("trial","starter"):
		return
	var plan := profile.quality_loadout()
	var product := _receipt_skill()
	if product in plan:
		rack_note = "已在出战药架上 · 确认出发才消耗"
	elif plan.size() >= ProfileStore.QUALITY_SKILL_LIMIT:
		rack_note = "药架已满 · 成药已入库，可到雾门换下其他药"
	else:
		keep_brewing.show()
		%Return.text = "加入下次出战"
		rack_note = "成药可带出村 · 雾门可换，确认出发才消耗"
		if receipt.get("outputs",{}).size() > 1:
			rack_note = "可预选%s · 雾门可换，确认出发才消耗" % FORGE.SKILLS.title(product)
		elif product == "sk_mist_flask" and profile.quality_skill_stock().has("sk_soul_needle") and plan.size()<3:
			rack_note = "雾门可换，出发才消耗 · 配魂针触发凝露回血"

func _receipt_action() -> void:
	if stage != "receipt" or packing or _writing: return
	if not keep_brewing.visible:
		_return_to_recipe()
		return
	var plan := profile.quality_loadout()
	var product := _receipt_skill()
	if product not in plan:
		plan.append(product)
	if not profile.can_pack_skills(plan):
		rack_note = "库存或药架已变化，成药仍可到雾门查看。"
		return
	var saved := profile.set_quality_loadout(plan)
	if not saved:
		rack_note = "预选保存失败，成药还在库存。可重试或按 Esc 返回。"
		return
	profile.just_packed = product
	packing = true
	elapsed = 0.0
	keep_brewing.hide()
	followup.hide()
	%Return.text = "已加入药架"
	rack_note = "已预选 · 未消耗药瓶"

func _finish_packing() -> void:
	var name_of_skill := FORGE.SKILLS.title(_receipt_skill())
	_change_stage("idle")
	close(false)
	if field.has_method("show_town_notice"):
		var tip:="去高台雾门，可更换或卸下"
		if field.has_method("_water_due") and field._water_due():
			tip="也可去广场告诉村民水情"
		field.show_town_notice("%s 已上架 · %s"%[name_of_skill,tip],3.0)

func _brew_oil_next():
	if stage!="receipt" or not followup.visible: return
	_change_stage("idle")
	_clear_selection()
	suggested="sk_firewall"
	guide_toggle.set_pressed_no_signal(false)
	build_ui()

func open() -> void:
	if not profile or visible:
		return
	suggested=""
	guide_toggle.set_pressed_no_signal(not profile.has_crafted_skill("sk_mist_flask"))
	panel.show()
	STAR.ensure_offers(profile)
	var talents := STAR.ranks(profile)
	talent_button.visible = ["w2","w3","w5","w6","w9","w10"].any(func(id): return int(talents.get(id,0)) > 0)
	brew_potion = ""
	selected_materials.assign(["", ""])
	selected_tray = -1
	batch_count = 1
	receipt = {}
	_gate = 0.0
	pot.clear_flights()
	pot.reduced = GRAPHICS.workshop_low_flash(settings)
	visible = true
	set_process(true)
	_fit_panel()
	_show_furnace()
	for id in material_rows:
		if profile.material_count(id) > 0:
			material_rows[id].button.grab_focus()
			break

	if field and field.has_method("town_done") and profile.save.has_section_key("trial","starter"):
		var id := ""
		if field.town_done(&"V04") and not profile.has_crafted_skill("sk_fireball"):
			id="sk_fireball"
		elif not field.town_done(&"c01_cleared") and profile.save.get_value("trial","foraged",false) and not profile.quality_skill_stock().has("sk_mist_flask"):
			id="sk_mist_flask"
		if not field.town_done(&"c01_cleared") and profile.has_crafted_skill("sk_mist_flask") and not profile.quality_skill_stock().has("sk_firewall") and (id=="" or not FORGE.preview(profile,id).get("ready",false)):
			id="sk_firewall"
		if id!="" and FORGE.preview(profile,id).get("ready",false):
			if not profile.has_crafted_skill(id):
				suggested=id
				build_ui()

func _suggest_material() -> void:
	marker=Marker.display(guide_toggle,marker,_recipe_target())

func _recipe_target() -> Control:
	if brew_potion != "" or suggested=="" or stage!="idle" or profile.has_crafted_skill(suggested): return null
	var plan:=FORGE.preview(profile,suggested)
	if not plan.get("ready",false): return null
	var ingredients:Array=[plan.main,plan.aux]
	for id in selected_materials:
		if id=="": continue
		if not ingredients.has(id): return null
		ingredients.erase(id)
	if selected_tray>=0: return null
	var name_of_skill:=FORGE.SKILLS.title(suggested)
	if ingredients.is_empty():
		%Forecast.text=name_of_skill
		%Details.text="成药可带出村，确认出发才消耗。"
		return null if %Brew.disabled else %Brew
	var next:String=ingredients[0]
	var names:="%s + %s"%[MATERIALS.name_of(plan.main),MATERIALS.name_of(plan.aux)]
	if ingredients.size()==2:
		feedback.text="可试%s  ·  %s。也可以自由搭配。"%[name_of_skill,names]
		if suggested==FORGE.TEACH_SKILL: feedback.text="旧书嘀咕着：「火粉配露水，炼火球。别烧着我的书页！」"
	else:
		feedback.text="再加%s可炼%s。也可以换一种材料。"%[MATERIALS.name_of(next),name_of_skill]
	return material_rows[next].button

func _show_furnace() -> void:
	talent_panel.hide()
	skill_page.hide()
	$Panel/Page.show()
	_change_stage("idle")
	build_ui()

func _show_codex() -> void:
	if stage == "idle":
		_choices.hide()
		$Panel/Page.hide()
		skill_page.open(profile, true)

func _show_talents() -> void:
	if stage == "idle":
		_choices.hide()
		$Panel/Page.hide()
		talent_panel.open(profile)

func _fill_known_recipe(id: String) -> void:
	if not profile.has_crafted_skill(id):
		return
	var recipe := FORGE.recipe(id)
	if recipe.is_empty():
		return
	brew_potion = recipe.potion
	selected_materials.assign([recipe.main, recipe.aux])
	selected_tray = -1
	batch_count = 1
	_show_furnace()
	for i in selected_materials.size():
		pot.fly_in(i)
	if not %Brew.disabled:
		%Brew.grab_focus()

func close(show_notice:=true) -> void:
	if _writing or stage != "idle":
		return
	var was_open := visible
	marker=Marker.point(marker,null)
	panel.show()
	hide()
	skill_page.hide()
	talent_panel.hide()
	_choices.hide()
	set_process(false)
	audio.stop()
	if was_open and field != null:
		field.town_escape_guard = 0.2
		if show_notice and field.has_method("_water_due") and field._water_due() and field.town_done(&"V04"):
			field.show_town_notice("顺路去广场时，可告诉村民水情。",3.0)

func _pick_tray(i: int) -> void:
	selected_tray = -1 if selected_tray == i else i
	build_ui()

func _material_input(event: InputEvent, id: String) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_RIGHT:
		_remove_material(selected_materials.find(id))
		get_viewport().set_input_as_handled()

func _tray_input(event: InputEvent, index: int) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_RIGHT:
		_remove_material(index)
		get_viewport().set_input_as_handled()

func _can_drop_in_pot(_at: Vector2, data: Variant) -> bool:
	return stage == "idle" and data is Dictionary and material_rows.has(data.get("workbench_material",""))

func _drop_in_pot(at: Vector2, data: Variant) -> void:
	if _can_drop_in_pot(at,data):
		var origin: Vector2 = data.get("release_at", %Basin.position + at)
		_select_material(data.workbench_material, origin if %Basin.get_rect().has_point(origin) else pot.CENTER)

func _drop_on_tray(index: int, id: String, origin := Vector2.INF) -> void:
	if stage != "idle" or index < 0 or index > 1 or not material_rows.has(id):
		return
	selected_tray = index
	var tray := slot_buttons[index].get_rect()
	_select_material(id, origin if tray.has_point(origin) else tray.get_center())

func _select_material(id: String, origin := Vector2.INF) -> void:
	if not material_rows.has(id) or stage != "idle":
		return
	var index := selected_tray if selected_tray >= 0 else selected_materials.find("")
	if index < 0:
		if selected_materials.has(id):
			_remove_material(selected_materials.find(id))
			return
		# Keep the matching half of a recipe whenever a new ingredient can use it.
		index = 0 if FORGE.match_materials(id, selected_materials[1]) != "" else 1
	selected_materials[index] = id
	_selection_changed()
	pot.fly_in(index, origin)

func _clear_selection() -> void:
	if stage == "idle":
		brew_potion = ""
		selected_materials.assign(["",""])
		pot.clear_flights()
		_selection_changed()

func _remove_material(index: int) -> void:
	if stage == "idle" and index in [0,1]:
		selected_materials[index] = ""
		pot.clear_flights(index)
		_selection_changed()

func _selection_changed() -> void:
	selected_tray = -1
	batch_count = 1
	build_ui()

func _set_batch(count: int) -> void:
	if stage != "idle":
		return
	batch_count = count
	build_ui()

func build_ui() -> void:
	_choices.hide()
	_refresh_potions()
	var filled := 2 - selected_materials.count("")
	%Costs.text = "投料  %d / 2" % filled
	selected_skill = FORGE.match_materials(selected_materials[0], selected_materials[1])
	forecast = FORGE.preview(profile, selected_skill, brew_potion) if selected_skill != "" else {}
	var capacity := int(forecast.get("max_batch", 0))
	batch_count = clampi(batch_count,1,maxi(1,capacity))
	%Minus.disabled = batch_count <= 1
	%Plus.disabled = batch_count >= capacity
	%Count.disabled = capacity <= 1
	%Maximum.disabled = batch_count >= capacity
	%Count.text = "%d  ▾" % batch_count if capacity > 1 else str(batch_count)
	_fit_batch_count()
	%Count.tooltip_text = "当前最多可炼 %d 炉" % capacity
	for b in _choices.get_child(0).get_children():
		b.disabled = b.text.to_int() > capacity
	%Brew.disabled = stage != "idle" or capacity == 0
	%Brew.text = "连炼 %d 炉" % batch_count if batch_count > 1 else "开炉"
	%Clear.visible = brew_potion != "" or not selected_materials.all(func(id): return id.is_empty())
	feedback.text = ""
	%Details.add_theme_color_override("font_color", SOFT)
	%Counters.add_theme_color_override("font_color", MINT)
	%Counters.tooltip_text = ""
	%Forecast.tooltip_text = ""
	for i in 2:
		var id := selected_materials[i]
		var cost := _units(id)
		slot_buttons[i].tooltip_text = ("每炉 %s × %d。点击后可换料，右键取回。" % [MATERIALS.name_of(id),cost]) if cost else "点击后选择素材，右键取回。"
	if forecast.is_empty():
		%Forecast.text = ["待投料","待投料","无法调和"][filled]
		%Details.text = ["选择两种不同的材料","再加入一种材料","请替换一种材料"][filled]
		%Counters.text = "—"
		feedback.text = "主料和辅料决定基础技能。药剂可选，炼成基础技能可随机获得一瓶。"
		if filled == 2:
			feedback.text = "这组材料没有配方，已选素材仍在仓库中。"
	else:
		var known := profile.has_crafted_skill(selected_skill)
		%Forecast.text = FORGE.SKILLS.title(selected_skill) if known else "？？？"
		%Details.text = SPELLS.origin(selected_skill) if known else "首次炼成后揭晓"
		if known:
			%Forecast.tooltip_text = FORGE.SKILLS.definition(selected_skill).get("description","")
			%Details.add_theme_color_override("font_color", PAPER)
		%Counters.text = "%d%%" % forecast.rate
		%Counters.tooltip_text = "基础 %d%%　稳火 +%d　炉况 +%d" % [forecast.base_rate,forecast.steady_bonus,forecast.fire_bonus]
		var notes := PackedStringArray()
		if capacity == 0:
			notes.append("缺少" + FORGE.POTIONS[brew_potion] if brew_potion != "" and FORGE.potion_stock(profile)[brew_potion] == 0 else "材料不足")
			%Counters.add_theme_color_override("font_color",WARN)
		if forecast.teaching:
			notes.append("首炉必成 · 成药入库，在雾门选择携带")
		elif forecast.failures >= 3:
			notes.append("下一炉保底必成")
		elif forecast.failures:
			notes.append("已连续失手 %d / 3 次" % forecast.failures)
		if brew_potion == "":
			if known:
				notes.append("成品库存 %d 份" % forecast.stock)
			if not forecast.teaching or batch_count > 1:
				notes.append("成功赠随机药剂，失手只扣 1 份%s" % MATERIALS.name_of(forecast.main))
		else:
			var names := PackedStringArray()
			var descriptions := PackedStringArray()
			for id: String in forecast.options:
				names.append(FORGE.SKILLS.title(id))
				descriptions.append("%s　%s" % [FORGE.SKILLS.title(id),FORGE.SKILLS.definition(id).get("description","")])
			%Forecast.text = FORGE.SKILLS.title(selected_skill)
			%Forecast.tooltip_text = "\n".join(descriptions)
			%Details.text = "成功后等概率炼成一种"
			notes.append("、".join(names))
			notes.append("成功每炉消耗 1 瓶，失手保留")
		feedback.text = "　·　".join(notes)
	if selected_tray >= 0:
		feedback.text = "选择素材放入标记的位置，按 Delete 可取回。"
	_suggest_material()
	%Selection.queue_redraw()
	pot.queue_redraw()

func _units(id: String) -> int:
	if forecast.is_empty():
		return 0
	return int(forecast.main_units) if id == forecast.main else int(forecast.aux_units)

func _on_setting_changed(section: String, key: String, _value: Variant) -> void:
	if section == GRAPHICS.SECTION and key in ["", GRAPHICS.WORKSHOP_LOW_FLASH]:
		pot.reduced = GRAPHICS.workshop_low_flash(settings)
		pot.queue_redraw()

func _brew() -> void:
	if not visible or stage != "idle" or not $Panel/Page.visible or _gate > 0 or _writing:
		return
	if not forecast.get("ready",false):
		return
	var current := FORGE.preview(profile, selected_skill, brew_potion)
	if current != forecast or batch_count > current.max_batch:
		build_ui()
		feedback.text = "库存或炉况已经变化，请重新确认。"
		return
	var rng := RandomNumberGenerator.new()
	rng.seed = ("%s:phenomenon:%s" % [profile.workshop.seed,forecast.sequence]).hash()
	var roll := rng.randi_range(1,100)
	kind = 1 if roll <= 45 else (2 if roll <= 60 else 3)
	receipt = {}
	batch_start = clock
	selected_tray = -1
	_choices.hide()
	%Brew.disabled = true
	_change_stage("pour")
	_play(_furnace_sound)

func _settle(buff: int) -> void:
	if stage != "play" or _writing:
		return
	_writing = true
	# A replayed receipt is successful but did not add stock during this call.
	var previous_sequence := int(profile.save.get_value("quality_skills","next_sequence",1))
	receipt = FORGE.brew_batch(profile, selected_skill,forecast.stock,forecast.sequence,batch_count,buff,brew_potion)
	_writing = false
	if not receipt.ok:
		_show_furnace()
		feedback.text = receipt.message
		return
	if receipt.produced > 0 and previous_sequence == forecast.sequence:
		_play(_shelving_sound)
	_change_stage("brew")

func _change_stage(next: String) -> void:
	stage = next
	elapsed = 0.0
	packing = false
	rack_note = ""
	keep_brewing.hide()
	%Selection.visible = stage in ["idle","pour"]
	%Header.visible = stage == "idle"
	%Exit.visible = stage == "idle"
	if stage != "idle": marker=Marker.display(guide_toggle,marker,null)
	%Selection.modulate.a = 1.0
	if stage != "idle":
		get_viewport().gui_release_focus()
	%Skip.visible = stage in ["pour","play","brew","result"]
	%Skip.tooltip_text = "跳过加成（空格 / Esc）" if stage == "play" else "跳过演出（空格 / Esc）"
	%Return.visible = stage == "receipt"
	followup.visible = stage=="receipt" and receipt.learned and brew_potion == "" and suggested=="sk_mist_flask" and selected_skill==suggested and FORGE.preview(profile,"sk_firewall").get("ready",false)
	if followup.visible:
		followup.text="[%s] 试试火墙"%preload("res://scripts/settings/controls.gd").label("interact")
		followup.create_tween().tween_property(followup,"modulate:a",1.0,0.22).from(0.0)
	if stage == "receipt":
		_offer_rack()
	if stage == "play":
		pot.clear_flights()
		anomaly.start(kind)
	pot.queue_redraw()

func _skip() -> void:
	if _gate > 0.0 or _writing:
		return
	match stage:
		"pour":
			_change_stage("play")
		"play":
			_settle(0)
		"brew","result":
			_change_stage("receipt")
		_:
			return
	_gate = 0.32

func _return_to_recipe() -> void:
	if stage != "receipt" or packing:
		return
	_gate = 0.36
	_show_furnace()
	feedback.text = str(receipt.message) + ("　材料不足，无法继续开炉。" if not forecast.ready else "")

func _recorded_or(path: String, fallback: AudioStream) -> AudioStream:
	if ResourceLoader.exists(path, "AudioStream"):
		var recorded := load(path) as AudioStream
		if recorded:
			return recorded
	return fallback

func _play(stream: AudioStream) -> void:
	audio.stream = stream
	audio.play()

func _process(delta: float) -> void:
	if not visible:
		return
	clock += delta
	_gate = maxf(0.0,_gate - delta)
	elapsed += delta
	if not $Panel/Page.visible:
		return
	match stage:
		"idle":
			%Selection.queue_redraw()
		"pour":
			%Selection.modulate.a = 1.0 - smoothstep(0.0,0.7,elapsed)
			if elapsed >= 0.92:
				_change_stage("play")
		"brew":
			if elapsed >= CHANT_TIME:
				_change_stage("result")
		"receipt":
			if packing and elapsed >= (0.24 if pot.reduced else 0.62):
				_finish_packing()
				return
		"result":
			if elapsed >= (1.72 if receipt.learned else 1.55):
				_change_stage("receipt")
	pot.queue_redraw()

func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		anomaly.cancel_drag()

func _input(event: InputEvent) -> void:
	if not visible:
		return
	if event is InputEventMouse and $Panel/Page.visible:
		var pos: Vector2 = pot.get_global_transform_with_canvas().affine_inverse() * event.position
		if stage == "play":
			if anomaly.pointer(event,pos,clock - batch_start):
				_settle(kind)
				get_viewport().set_input_as_handled()
		elif stage == "idle" and event is InputEventMouseButton and not event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
			# Keep the release event in panel coordinates. A forwarded drop can
			# sample the desktop cursor after it has already left the target.
			var drag: Variant = get_viewport().gui_get_drag_data()
			if drag is Dictionary and drag.has("workbench_material"):
				drag.release_at = pos
		elif stage == "idle" and event is InputEventMouseButton and event.pressed:
			if _choices.visible and not _choices.get_rect().has_point(pos):
				_choices.hide()
				get_viewport().set_input_as_handled()
			elif event.button_index == MOUSE_BUTTON_RIGHT and Rect2(510,225,420,340).has_point(pos):
				_clear_selection()
				get_viewport().set_input_as_handled()
		# Fading buttons remain visible for a moment but can no longer receive clicks.
		elif stage == "pour" and not %Skip.get_global_rect().has_point(event.position):
			get_viewport().set_input_as_handled()
		return
	if not event is InputEventKey or not event.pressed or event.echo:
		return
	var key: Key = event.keycode
	if stage != "idle":
		if stage=="receipt" and followup.visible and event.is_action_pressed("interact") and key not in [KEY_ENTER,KEY_KP_ENTER,KEY_ESCAPE]:
			_brew_oil_next()
		elif stage == "receipt" and key == KEY_ESCAPE:
			_return_to_recipe()
		elif stage == "receipt" and key in [KEY_ENTER,KEY_KP_ENTER]:
			if get_viewport().gui_get_focus_owner()==keep_brewing:
				_return_to_recipe()
			elif get_viewport().gui_get_focus_owner()==followup:
				_brew_oil_next()
			else:
				_receipt_action()
		elif key in [KEY_SPACE,KEY_ESCAPE]:
			_skip()
		get_viewport().set_input_as_handled()
		return
	if key == KEY_ESCAPE:
		if field == null or field.town_escape_guard <= 0.0:
			if _choices.visible:
				_choices.hide()
			elif skill_page.visible or talent_panel.visible:
				_show_furnace()
			else:
				close()
		get_viewport().set_input_as_handled()
	elif $Panel/Page.visible and not _choices.visible:
		if Marker.toggle_key(guide_toggle,event): return
		match key:
			KEY_ENTER, KEY_KP_ENTER:
				var focused := get_viewport().gui_get_focus_owner()
				if focused and focused.name.begins_with("Material_") and %Brew.disabled and selected_materials.has(""):
					return
				if focused in potion_buttons.values() and not focused.button_pressed:
					return
				if focused not in [%Codex,%Exit,talent_button]:
					_brew()
					get_viewport().set_input_as_handled()
			KEY_DELETE, KEY_BACKSPACE:
				var index := slot_buttons.find(get_viewport().gui_get_focus_owner())
				_remove_material(selected_tray if index < 0 else index)
				get_viewport().set_input_as_handled()
			KEY_MINUS, KEY_KP_SUBTRACT, KEY_PLUS, KEY_EQUAL, KEY_KP_ADD:
				_set_batch(batch_count + (-1 if key in [KEY_MINUS,KEY_KP_SUBTRACT] else 1))
				get_viewport().set_input_as_handled()

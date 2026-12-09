extends CanvasLayer
## Village crafting view. Preselection and pressure are transient; only the service writes the ledger.
const MATERIALS := preload("res://data/materials/material_data.gd")
const CATALOG := preload("res://scripts/alchemy/workshop_catalog.gd")
const INGREDIENT_BUTTON := preload("res://scripts/alchemy/workbench_ingredient_button.gd")
const BREW_START := preload("res://audio/S_BrewStart.wav")
const BREW_DONE := preload("res://audio/S_BrewDone.wav")
const PAPER := Color("#f6f2e7")
const INK := Color("#1e4135")
const QUIET := Color("#b9c5b7")
const MOSS := Color("#dce4ca")
const RUST := Color("#a94b22")
const TIER_NAMES := ["低阶","中阶","高阶"]
const TAG_COLORS := {"fire":"cc753e","water":"4193a8","spirit":"8b6ea2","wind":"448e80","earth":"937650","poison":"819049","slag":"767873"}
const STAMPS := {"rush":"急引章","tempo":"快慢章"}
const STAMP_HELP := {"rush":"前 8 秒伤害 +15%，随后 8 秒 −15%。","tempo":"前 8 秒冷却 ×0.80，随后 8 秒 ×1.33。"}
const PRESSURE_BOUNDARIES := [600,900,1150,1350,1450]

var field
var service: AlchemyService
var profile: ProfileStore
var selected_materials: Array = ["",""]
var selected_tray := -1
var purpose := "battle"
var stamp := ""
var selected_recipe := ""
var forecast: Dictionary = {}
var receipt: Dictionary = {}
var cycle := "idle"
var started_at := 0
var lock_sequence := 0
var hold_preview_bucket := -1
static var low_flash := false
var key_hold := false
var wall_open := false
var material_rows := {}
var slot_buttons: Array[Button] = []
var remove_buttons: Array[Button] = []
var stamp_buttons := {}
var wall_items := {}
var journal_select: VBoxContainer
var journal_detail: Label
var pin: Button
var track: Button
var fill: Button
var slag_exchange: Button
var audio := AudioStreamPlayer.new()
@onready var panel: Panel = $Panel
@onready var panel_origin := Vector2(panel.offset_left, panel.offset_top)
@onready var panel_size := Vector2(panel.offset_right, panel.offset_bottom) - panel_origin
@onready var feedback: Label = %Feedback

func setup(p_field, p_service, p_profile) -> void:
	field = p_field
	service = p_service
	profile = p_profile

func _ready() -> void:
	hide()
	_style_page()
	_build_inventory()
	_build_trays()
	_build_wall()
	slag_exchange = Button.new()
	slag_exchange.name = "SlagExchange"
	slag_exchange.text = "兑换炉渣"
	slag_exchange.tooltip_text = "消耗火粉 ×%d，兑换炉渣 ×1。炉渣用于稳火。" % AlchemyService.SLAG_EXCHANGE_COST
	slag_exchange.pressed.connect(_exchange_slag)
	%BagTab.get_parent().add_child(slag_exchange)
	for id in STAMPS:
		var button := Button.new()
		button.text = STAMPS[id]
		button.tooltip_text = STAMP_HELP[id]
		button.pressed.connect(_toggle_stamp.bind(id))
		%ProcessOptions.add_child(button)
		stamp_buttons[id] = button
	%Exit.pressed.connect(close)
	%Flip.pressed.connect(_flip)
	%BagTab.pressed.connect(_switch_wall.bind(false))
	%WallTab.pressed.connect(_switch_wall.bind(true))
	%Bellows.button_down.connect(_start_hold.bind(false))
	%Bellows.button_up.connect(_release_hold)
	%LowFlash.toggled.connect(_set_low_flash)
	%LowFlash.set_pressed_no_signal(low_flash)
	%Pot.reduced = low_flash
	get_window().focus_exited.connect(_cancel_unlocked_hold)
	get_viewport().size_changed.connect(_fit_panel)
	audio.volume_db = -11
	add_child(audio)
	set_process(false)

func _fit_panel() -> void:
	# A story overlay can resize the root window while an old UI is detaching.
	if not is_inside_tree():
		return
	var available := get_viewport().get_visible_rect().size
	var factor := clampf(minf((available.x-24.0)/panel_size.x,(available.y-24.0)/panel_size.y),0.1,1.0)
	panel.size = panel_size
	panel.scale = Vector2.ONE * factor
	panel.position = available * 0.5 + panel_origin * factor

func _box(fill_color: Color, border: Color, horizontal: int = 8, vertical: int = 4) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = fill_color
	box.border_color = border
	box.set_border_width_all(1)
	box.set_corner_radius_all(3)
	box.content_margin_left = horizontal
	box.content_margin_right = horizontal
	box.content_margin_top = vertical
	box.content_margin_bottom = vertical
	return box

func _style_page() -> void:
	var skin := Theme.new()
	skin.default_font_size = 17
	skin.set_color("font_color","Label",PAPER)
	for control in ["Button","CheckButton"]:
		for key in ["font_color","font_hover_color","font_pressed_color","font_focus_color","font_hover_pressed_color"]:
			skin.set_color(key,control,INK)
		skin.set_color("font_disabled_color",control,Color("#738073"))
		for item in [["normal",Color("#ebece0")],["hover",Color("#dbe4ce")],["pressed",Color("#c2d5b4")],["disabled",Color("#efede3")]]:
			skin.set_stylebox(item[0],control,_box(item[1],Color("#ccd0ba")))
		var focus := _box(Color.TRANSPARENT,Color("#b56e2d"))
		focus.draw_center = false
		focus.set_border_width_all(2)
		skin.set_stylebox("focus",control,focus)
	$Panel.theme = skin
	for item in [%BagHint,%Risk,%Gestures,%Residue]:
		item.add_theme_color_override("font_color",QUIET)
	for key in ["normal","hover","pressed"]:
		%Bellows.add_theme_stylebox_override(key,_box(RUST.lightened(0.08) if key == "hover" else RUST,RUST,14,7))
	for key in ["font_color","font_pressed_color","font_hover_color","font_focus_color"]:
		%Bellows.add_theme_color_override(key,Color.WHITE)

func _label(parent: Control, caption: String, font_size: int = 16) -> Label:
	var item := Label.new()
	item.text = caption
	item.add_theme_font_size_override("font_size",font_size)
	item.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(item)
	return item

func _inventory_columns(container: HBoxContainer, name_text: String, tag_text: String, have_text: String, chosen_text: String) -> Array:
	var name_label := _label(container,name_text)
	name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var tag_label := _label(container,tag_text,14)
	tag_label.custom_minimum_size.x = 75
	tag_label.add_theme_color_override("font_color",QUIET)
	var have := _label(container,have_text)
	have.custom_minimum_size.x = 43
	have.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	var selected := _label(container,chosen_text)
	selected.custom_minimum_size.x = 47
	selected.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	return [have,selected]

func _build_inventory() -> void:
	var head := HBoxContainer.new()
	%Bag.add_child(head)
	_inventory_columns(head,"素材","标签 / 品阶","持有","待投")
	for mat in MATERIALS.MATERIALS:
		var button := INGREDIENT_BUTTON.new()
		button.material_id = mat.id
		button.custom_minimum_size.y = 34
		%Bag.add_child(button)
		var line := HBoxContainer.new()
		button.add_child(line)
		line.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		line.offset_left = 9
		line.offset_right = -6
		line.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var chip := ColorRect.new()
		chip.color = _tag_color(mat.tag)
		chip.mouse_filter = Control.MOUSE_FILTER_IGNORE
		chip.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		chip.custom_minimum_size = Vector2(5,16)
		line.add_child(chip)
		var traits: String = MATERIALS.tag_name(mat.tag) + " / " + TIER_NAMES[int(mat.tier)]
		var amounts := _inventory_columns(line,mat.name,traits,"0","—")
		for label: Label in line.find_children("*", "Label", false, false):
			label.add_theme_color_override("font_color", INK)
		button.tooltip_text = mat.name + " · " + traits
		button.pressed.connect(_select_material.bind(mat.id))
		material_rows[mat.id] = {"button":button,"have":amounts[0],"chosen":amounts[1]}

func _build_trays() -> void:
	for i in range(2):
		var row := HBoxContainer.new()
		row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_theme_constant_override("separation",1)
		%Trays.add_child(row)
		var button := INGREDIENT_BUTTON.new()
		button.tray = i
		button.drop_material = _drop_on_tray
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.custom_minimum_size.y = 37
		button.tooltip_text = "单击选中以替换材料，右键或 Delete 移除"
		button.pressed.connect(_pick_tray.bind(i))
		button.gui_input.connect(_tray_input.bind(i))
		row.add_child(button)
		slot_buttons.append(button)
		var remove := Button.new()
		remove.text = "×"
		remove.tooltip_text = "移除这份材料"
		remove.pressed.connect(_remove_material.bind(i))
		row.add_child(remove)
		remove_buttons.append(remove)

func _build_wall() -> void:
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.follow_focus = true
	%Wall.add_child(scroll)
	journal_select = VBoxContainer.new()
	journal_select.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(journal_select)
	journal_detail = _label(%Wall,"",15)
	journal_detail.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var actions := HBoxContainer.new()
	%Wall.add_child(actions)
	pin = Button.new()
	pin.text = "钉为常用"
	pin.pressed.connect(_set_choice.bind(false))
	actions.add_child(pin)
	track = Button.new()
	track.text = "寻材标记"
	track.pressed.connect(_set_choice.bind(true))
	actions.add_child(track)
	fill = Button.new()
	fill.text = "按常用投料  F"
	fill.pressed.connect(_fill_favorite)
	actions.add_child(fill)

func open() -> void:
	if not profile or not service:
		return
	selected_materials = ["",""]
	selected_tray = -1
	purpose = "battle"
	stamp = ""
	receipt = {}
	cycle = "idle"
	feedback.text = "单击材料投入托盘。两份可以相同。"
	var stock := 0
	for id in MATERIALS.ids():
		stock += profile.material_count(id)
	if stock < 2:
		feedback.text = "村仓还不够一炉。去村口出战，拾取两份材料后返村即可开炉。"
	visible = true
	_fit_panel()
	_switch_wall(false)
	_refresh_wall()
	build_ui()
	set_process(true)
	%BagTab.grab_focus()
	for row in material_rows.values():
		if not row.button.disabled:
			row.button.grab_focus()
			break

func close() -> void:
	if cycle == "hold":
		_cancel_unlocked_hold()
		return
	if cycle in ["lock","show"]:
		_finish_cycle()
		return
	var was_open := visible
	visible = false
	set_process(false)
	if was_open and field != null:
		field.town_escape_guard = 0.2

func _tag_color(tag: String) -> Color:
	return Color("#" + String(TAG_COLORS.get(tag,"899282")))

func _switch_wall(show_wall: bool) -> void:
	if cycle != "idle":
		return
	var previous_focus := get_viewport().gui_get_focus_owner()
	var hidden_side: Control = %Bag if show_wall else %Wall
	var restore_focus := previous_focus != null and hidden_side.is_ancestor_of(previous_focus)
	wall_open = show_wall
	%Bag.visible = not wall_open
	%Wall.visible = wall_open
	slag_exchange.visible = not wall_open
	%BagTab.text = "● 素材背包" if not wall_open else "素材背包"
	%WallTab.text = "● 配方涂鸦墙" if wall_open else "配方涂鸦墙"
	%BagHint.text = "选中托盘再点材料以替换。右键或 Delete 取回。" if not wall_open else "结算专方后留下记录。可用蓝图在炉口翻看。"
	if wall_open:
		_refresh_wall()
	if restore_focus:
		var tab: Button = %WallTab if show_wall else %BagTab
		tab.grab_focus()

func _refresh_wall() -> void:
	for child in journal_select.get_children():
		journal_select.remove_child(child)
		child.queue_free()
	wall_items.clear()
	var hidden := 0
	var clues := PackedStringArray()
	for record in service.journal():
		if not record.known:
			hidden += 1
			if not String(record.get("hint","")).is_empty():
				clues.append(record.hint)
			continue
		var button := Button.new()
		button.alignment = HORIZONTAL_ALIGNMENT_LEFT
		var tags := PackedStringArray()
		for tag in record.tags:
			tags.append(MATERIALS.tag_name(tag))
		button.text = "%s   ·   %s" % [record.title," + ".join(tags)]
		button.pressed.connect(_choose_recipe.bind(String(record.recipe_id)))
		journal_select.add_child(button)
		wall_items[record.recipe_id] = record
	if hidden:
		_label(journal_select,"◇  尚有 %d 张专方待发现" % hidden,15)
	for clue in clues:
		_label(journal_select,"线索 · " + clue,15)
	for project in CATALOG.BLUEPRINTS.values():
		if profile.workshop.blueprints.has(project.id):
			_label(journal_select,"已建成 · " + String(project.name),15)
	if not wall_items.has(selected_recipe):
		selected_recipe = "" if wall_items.is_empty() else String(wall_items.keys()[0])
	_choose_recipe(selected_recipe)

func _choose_recipe(id: String) -> void:
	selected_recipe = id
	var projects: Dictionary = profile.workshop.blueprints
	var record: Dictionary = wall_items.get(id,{})
	pin.visible = bool(projects.get("clip",false))
	fill.visible = pin.visible
	track.visible = bool(projects.get("compass",false))
	pin.disabled = record.is_empty() or id.begins_with("general:")
	track.disabled = pin.disabled
	fill.disabled = String(profile.workshop.favorite).is_empty()
	pin.text = "已钉为常用" if id != "" and profile.workshop.favorite == id else "钉为常用"
	track.text = "已标记寻材" if id != "" and profile.workshop.tracked == id else "寻材标记"
	journal_detail.text = "试配两份材料即可记下一笔。" if record.is_empty() else "%s   ·   %d%%\n最近一炉　%s" % [record.title,roundi(float(record.rate)*100),record.last]
	if not record.is_empty():
		var base := "spark" if id.begins_with("general:") else id.trim_prefix("recipe_")
		journal_detail.text += "\n" + String(CATALOG.item(base).get("desc",""))

func _set_choice(tracking: bool) -> void:
	if cycle != "idle" or selected_recipe.is_empty():
		return
	if service.set_journal_choice(selected_recipe,tracking):
		feedback.text = "已在出战寻材盘标记这张配方。" if tracking else "已钉入配方夹。按 F 取用村仓中符合的材料。"
	else:
		feedback.text = "未能保存配方选择。"
	_choose_recipe(selected_recipe)

func _fill_favorite() -> void:
	if cycle != "idle":
		return
	var items := service.favorite_materials()
	if items.size() != 2:
		feedback.text = "常用配方缺料，或尚未钉入配方夹。"
		return
	selected_materials = items.duplicate()
	_new_selection()
	_switch_wall(false)

func _pick_tray(index: int) -> void:
	if cycle == "idle":
		selected_tray = index if selected_tray != index else -1
		build_ui()

func _tray_input(event: InputEvent, index: int) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_RIGHT:
		_remove_material(index)
		get_viewport().set_input_as_handled()

func _drop_on_tray(index: int, material_id: String) -> void:
	if cycle == "idle":
		selected_tray = index
		_select_material(material_id)

func _select_material(material_id: String) -> void:
	if cycle != "idle" or not material_rows.has(material_id):
		return
	var index := selected_tray if selected_tray >= 0 else selected_materials.find("")
	if index < 0:
		feedback.text = "托盘已满。选中一个托盘后，再点要替换的材料。"
		return
	var already := selected_materials.count(material_id)
	if selected_materials[index] == material_id:
		already -= 1
	if profile.material_count(material_id) <= already:
		feedback.text = "村仓里的%s不足。" % MATERIALS.name_of(material_id)
		return
	selected_materials[index] = material_id
	_new_selection()

func _remove_material(index: int) -> void:
	if cycle == "idle" and index >= 0 and index < 2:
		selected_materials[index] = ""
		_new_selection()

func _new_selection() -> void:
	selected_tray = -1
	stamp = ""
	purpose = "battle"
	receipt = {}
	feedback.text = "短按开炉；长按风箱可在锅沿亮弧处松手。" if not selected_materials.has("") else "再放入一份材料，即可预览这一炉。"
	build_ui()

func _flip() -> void:
	if cycle != "idle" or String(forecast.get("blueprint_id","")).is_empty():
		return
	purpose = "battle" if purpose == "blueprint" else "blueprint"
	stamp = ""
	build_ui()
	feedback.text = "此炉将建成工房项目，消耗两份材料。" if purpose == "blueprint" else "此炉将制作下局可带出的道具。"

func _toggle_stamp(id: String) -> void:
	if cycle != "idle" or stamp_buttons[id].disabled:
		return
	stamp = "" if stamp == id else id
	build_ui()

func _set_low_flash(on: bool) -> void:
	low_flash = on
	%Pot.reduced = on
	%Pot.queue_redraw()

func build_ui() -> void:
	forecast = service.preview(selected_materials,purpose,0,stamp)
	var spare_fire: int = profile.material_count(MATERIALS.MATERIAL_FIRE_POWDER) - selected_materials.count(MATERIALS.MATERIAL_FIRE_POWDER)
	slag_exchange.disabled = cycle != "idle" or spare_fire < AlchemyService.SLAG_EXCHANGE_COST
	for id in material_rows:
		var row: Dictionary = material_rows[id]
		var count := profile.material_count(id)
		var booked := selected_materials.count(id)
		row.have.text = str(count)
		row.chosen.text = "—" if booked == 0 else str(booked)
		var can_replace: bool = selected_tray >= 0 and selected_materials[selected_tray] == id
		row.button.disabled = cycle != "idle" or (count <= booked and not can_replace)
	for i in range(2):
		var id := String(selected_materials[i])
		var title := "空托盘" if id.is_empty() else MATERIALS.name_of(id)
		slot_buttons[i].text = "%s　%s  %s" % [["A","B"][i], title,"◀" if selected_tray == i else ""]
		slot_buttons[i].disabled = cycle != "idle"
		remove_buttons[i].disabled = cycle != "idle" or id.is_empty()
	%Flip.visible = not String(forecast.blueprint_id).is_empty()
	%Flip.disabled = cycle != "idle"
	%Flip.text = "返回战斗用途  B" if purpose == "blueprint" else "翻看蓝图  B"
	%Bellows.disabled = not forecast.valid or cycle in ["lock","show"]
	%Bellows.text = "封瓶开炉   Enter" if not stamp.is_empty() else "拉风箱开炉   Enter"
	%ProcessOptions.visible = int(forecast.tier_unlocked) >= 3
	for id in stamp_buttons:
		var b: Button = stamp_buttons[id]
		b.disabled = not _can_process()
		b.text = ("● " if stamp == id else "") + String(STAMPS[id])
	_refresh_workspace()
	_render_forecast(forecast)
	%Pot.filled = 2 - selected_materials.count("")
	var colors := []
	for id in selected_materials:
		if not String(id).is_empty():
			colors.append(_tag_color(MATERIALS.by_id(id).tag))
	%Pot.active_color = colors[0] if not colors.is_empty() else MOSS
	%Pot.second_color = colors[1] if colors.size() > 1 else %Pot.active_color
	if purpose == "blueprint":
		%Pot.active_color = Color("#71989e")
		%Pot.second_color = Color("#b2975c")
	%Pot.volatile_mix = forecast.risk == "躁动"
	%Pot.risky = forecast.kind == "risky"
	%Pot.pressure_enabled = _can_process() and stamp.is_empty()
	%Pot.tier = int(forecast.tier) if forecast.kind == "risky" else -1
	%Pot.count = forecast.pity
	%Pot.unlock = forecast.tier_unlocked
	%Pot.queue_redraw()

func _can_process() -> bool:
	return cycle == "idle" and forecast.valid and forecast.kind == "risky" and forecast.pity < 3

func _refresh_workspace() -> void:
	var ws := profile.workshop
	var marks: Array = ws.pity
	%Counters.text = "炉纹保底    低阶 %d/3      中阶 %d/3      高阶 %d/3" % marks
	var residue: Dictionary = ws.residue
	var state := String(residue.get("state",""))
	var tag := String(residue.get("tag",""))
	var tag_name := MATERIALS.tag_name(tag) if not tag.is_empty() else ""
	%Pot.residue_color = _tag_color(tag) if not tag.is_empty() else Color.TRANSPARENT
	match state:
		"wall","bound":
			%Residue.text = "%s锅气 · 下局实际带回%s材 ×1" % [tag_name,tag_name]
		"ready":
			%Residue.text = "%s锅气可用 · 配入%s材，未加工开炉成功附余震" % [tag_name,tag_name]
		_:
			%Residue.text = "锅壁洁净 · 暂无锅气"

func _render_forecast(p: Dictionary) -> void:
	%Forecast.tooltip_text = ""
	if not p.valid:
		%Forecast.text = "等待两份材料"
		%Risk.text = "两只托盘地位相同，换序仍是同一配方。" if selected_materials.has("") else p.error
	elif p.kind == "blueprint":
		%Forecast.text = "工房蓝图 · %s　必成" % p.title
		%Risk.text = "%s · 永久解锁，消耗两份" % p.blueprint_desc
	elif p.kind == "general":
		%Forecast.text = "%s　·　通用炉，必成" % p.title
		%Risk.text = "消耗两份；下局首次接敌时迸出一枚火花。"
	else:
		var result_title := String(p.title) if p.known else "？ 未知战斗专方"
		%Forecast.text = "%s　·　%s" % [result_title,"白火保底，必成" if p.mode == "guaranteed" else p.risk]
		var rates := ""
		if p.known:
			%Forecast.tooltip_text = CATALOG.item(String(p.recipe_id).trim_prefix("recipe_")).get("desc","")
			%Forecast.mouse_filter = Control.MOUSE_FILTER_PASS
			rates = "基础 %d%% → 本炉 %d%%　" % [roundi(p.base_rate*100.0),roundi(p.rate*100.0)]
		%Risk.text = rates + ("保底将消耗双料，交付普通正品。" if p.mode == "guaranteed" else ("主动封瓶将消耗双料。" if p.mode == "seal" else String(p.loss_hint)))
	if cycle == "hold":
		%Gestures.text = _gesture_text(p)
	elif not p.valid:
		%Gestures.text = "投料后可拉动风箱。"
	elif p.mode == "guaranteed":
		%Gestures.text = "本档炉纹已满，本炉无需加工。"
	elif p.kind != "risky":
		%Gestures.text = "确定产出 · 轻拉即可开炉。"
	elif not stamp.is_empty():
		%Gestures.text = "%s · %s 再点印章可撤回。" % [STAMPS[stamp],STAMP_HELP[stamp]]
	elif p.tier_unlocked >= 2:
		%Gestures.text = "长按看锅沿 · 青弧稳火，金弧淬炼，越过红线必出歪货。"
	elif p.tier_unlocked == 1:
		%Gestures.text = "稳火已学 · 按住风箱至青弧松手。首试免渣，其后耗炉渣 ×1。"
	else:
		%Gestures.text = "轻拉即可开炉。工房天赋可解锁稳火、过压和封瓶。"

func _gesture_text(p: Dictionary) -> String:
	match p.mode:
		"steady":
			return "稳火亮弧 · 现在松手，成功率 +15 个百分点；" + ("首试免渣。" if p.fee == 0 else "消耗炉渣 ×1。")
		"quench1":
			return "淬火Ⅰ · 现在松手降低成功率，成功则获得淬火正品。"
		"quench2":
			return "即将越压 · 现在松手可出淬火Ⅱ，再按将固定炼歪。"
		"over":
			return "已越红线 · 此炉炼歪，保贵耗廉。"
		"seal":
			return "印章就位 · 松手封瓶，耗双料。"
		"guaranteed":
			return "白火已满 · 此炉必出基础正品。"
	return "普通炉 · 松手开炉。" if p.kind != "risky" or p.tier_unlocked == 0 else "普通炉 · 可立即松手，或继续加压。"

func _start_hold(from_key: bool) -> void:
	if not visible or cycle != "idle" or not forecast.valid:
		return
	started_at = Time.get_ticks_msec()
	lock_sequence = int(forecast.sequence)
	cycle = "hold"
	key_hold = from_key
	hold_preview_bucket = -1
	%Pot.state = "hold"
	%Pot.held = 0
	%Pot.phase = 0
	audio.pitch_scale = 1.0
	_play(BREW_START)
	feedback.text = "正在拉动风箱 · 松手锁定，Esc 撤回。"
	%Bellows.text = "松手开炉"
	%Pot.queue_redraw()

func _release_hold() -> void:
	if cycle == "hold":
		_lock_hold(mini(Time.get_ticks_msec()-started_at,1500))

func _submit_experiment() -> void:
	if cycle == "idle" and forecast.valid:
		_start_hold(true)
		_lock_hold(0)

func _lock_hold(held_ms: int) -> void:
	if cycle != "hold":
		return
	cycle = "lock"
	key_hold = false
	%Pot.state = "lock"
	%Pot.held = float(held_ms)/1500.0
	%Bellows.disabled = true
	%Bellows.text = "正在开炉…"
	feedback.text = "正在记账…"
	receipt = service.commit_brew(selected_materials,purpose,held_ms,stamp,lock_sequence)
	if not receipt.get("ok",false):
		cycle = "idle"
		%Pot.state = "idle"
		feedback.text = String(receipt.get("error","保存失败，可重新开炉。"))
		audio.stop()
		build_ui()
		return
	feedback.text = "炉盖已锁 · Esc 跳过演出。"

func _play(stream: AudioStream) -> void:
	audio.stream = stream
	audio.play()

func _reveal() -> void:
	cycle = "show"
	%Pot.state = "show"
	%Pot.outcome = receipt.outcome
	if receipt.outcome == "failure":
		%Pot.outcome = "slag"
	elif receipt.ability_id != "" and receipt.mode in ["quench1","quench2"]:
		%Pot.outcome = "quench"
	feedback.text = String(receipt.message).replace("触媒", "符文")
	var label: String = {"general":"小成功","small_success":"小成功","success":"成功","great_success":"大成功"}.get(receipt.outcome,"")
	if label != "":
		feedback.text = label + "　｜　" + feedback.text
	if receipt.outcome == "blueprint":
		feedback.text += "　·　已在工房生效"
	elif receipt.outcome == "slag":
		feedback.text += "　·　炉渣已入素材背包"
	elif receipt.ability_id != "":
		feedback.text += "　·　可在村口装备"
	_refresh_workspace()
	audio.pitch_scale = 0.78 if receipt.outcome in ["flawed","slag","failure"] else 1.0
	_play(BREW_DONE)
	%Pot.queue_redraw()

func _finish_cycle() -> void:
	if cycle == "lock":
		_reveal()
	cycle = "idle"
	%Pot.state = "idle"
	selected_materials = ["",""]
	selected_tray = -1
	purpose = "battle"
	stamp = ""
	_refresh_wall()
	build_ui()
	if visible:
		for row in material_rows.values():
			if not row.button.disabled:
				row.button.grab_focus()
				break

func _exchange_slag() -> void:
	if not visible or wall_open or cycle != "idle" or slag_exchange.disabled:
		return
	var result: Dictionary = service.exchange_slag()
	build_ui()
	feedback.text = String(result.message)

func _cancel_unlocked_hold() -> void:
	if cycle == "hold":
		cycle = "idle"
		key_hold = false
		audio.stop()
		%Pot.state = "idle"
		feedback.text = "已松开风箱，材料保留在托盘。"
		build_ui()

func _process(_delta: float) -> void:
	if not visible or cycle == "idle":
		return
	var elapsed := Time.get_ticks_msec()-started_at
	if cycle == "hold":
		var held := mini(elapsed,1500)
		%Pot.held = float(held)/1500.0
		var bucket := PRESSURE_BOUNDARIES.bsearch(held,false)
		if bucket != hold_preview_bucket:
			hold_preview_bucket = bucket
			var p := service.preview(selected_materials,purpose,held,stamp)
			_render_forecast(p)
			if p.mode == "normal" and p.kind == "risky" and p.tier_unlocked >= 1 and bucket == 1:
				%Gestures.text = "炉渣不足 · 松手按普通炉结算。"
		if held >= 1500:
			_lock_hold(held)
	if cycle == "lock" and elapsed >= 1650:
		_reveal()
	if cycle == "show" and elapsed >= 2300:
		_finish_cycle()
	if cycle == "lock" and elapsed >= 1500 and elapsed < 1650:
		audio.stop()
		return
	%Pot.phase = elapsed/1000.0
	%Pot.queue_redraw()

func _input(event: InputEvent) -> void:
	if not visible:
		return
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and not event.pressed and cycle == "hold" and not key_hold:
		_release_hold()
		get_viewport().set_input_as_handled()
		return
	if not event is InputEventKey:
		return
	var key := event as InputEventKey
	var handled := true
	match key.keycode:
		KEY_ESCAPE:
			if key.pressed and not key.echo and (field == null or field.town_escape_guard <= 0.0):
				close()
		KEY_ENTER,KEY_KP_ENTER:
			if key.pressed and not key.echo:
				_submit_experiment()
		KEY_B:
			if key.pressed and not key.echo:
				_flip()
		KEY_F:
			if key.pressed and not key.echo and bool(profile.workshop.blueprints.get("clip",false)):
				_fill_favorite()
		KEY_DELETE,KEY_BACKSPACE:
			if key.pressed and not key.echo:
				var index := slot_buttons.find(get_viewport().gui_get_focus_owner())
				if index < 0:
					index = selected_tray
				_remove_material(index)
		KEY_SPACE:
			if %Bellows.has_focus() or key_hold:
				if key.pressed and not key.echo:
					_start_hold(true)
				elif not key.pressed and key_hold:
					_release_hold()
			else:
				handled = cycle != "idle"
		KEY_Q,KEY_G:
			pass
		_:
			handled = cycle != "idle"
	if handled:
		get_viewport().set_input_as_handled()

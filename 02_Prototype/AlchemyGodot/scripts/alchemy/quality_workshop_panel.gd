extends MarginContainer

signal back_requested
signal leave_requested
signal recipe_requested(skill_id: String)

const FORGE := preload("res://scripts/alchemy/quality_workshop.gd")
const SKILLS := preload("res://scripts/skills/quality_skill_catalog.gd")
const REACTIONS := preload("res://scripts/run/quality_reactions.gd")
const MATERIALS := preload("res://data/materials/material_data.gd")
const SKIN := preload("res://scripts/hd2d/skill_folio.gd")
const F := SKIN.F
var _illustrated := SKIN.ART.enabled()
var _portrait: TextureRect
var _formation: Control
var _accents: Array[Color] = []

var profile
var is_codex := true
var draft: Array = []
var selected_id := ""
var slot_index := 0
var current: Dictionary = {}
var list := ItemList.new()
var filter := OptionButton.new()
var quality_filter := OptionButton.new()
var match_count := Label.new()
var track := OptionButton.new()
var title := Label.new()
var detail := Label.new()
var costs := Label.new()
var result := Label.new()
var slots := HBoxContainer.new()
var reactions := ItemList.new()
var reaction_title := Label.new()
var resonance_preview := Label.new()
var current_view := Button.new()
var goal_button := Button.new()
var previewing := false
var goal_for: Array = []
var goal: Dictionary = {}
var recipe_button := Button.new()
var hint_button := Button.new()
var equip_button := Button.new()
var clear_button := Button.new()
var earlier := Button.new()
var later := Button.new()
var save_button := Button.new()
var back_button := Button.new()
var exit_button := Button.new()
var caption := Label.new()

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for side in ["left","right","top","bottom"]:
		add_theme_constant_override("margin_"+side,26)
	if _illustrated:
		SKIN.install(self)
		draw.connect(F.draw_frame.bind(self))
		add_theme_constant_override("margin_top", 20)
		add_theme_constant_override("margin_bottom", 18)
	var page := VBoxContainer.new()
	page.add_theme_constant_override("separation",8)
	add_child(page)
	var bar := HBoxContainer.new()
	page.add_child(bar)
	caption.add_theme_font_size_override("font_size",24)
	caption.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bar.add_child(caption)
	bar.add_child(back_button)
	back_button.pressed.connect(func(): back_requested.emit())
	bar.add_child(exit_button)
	exit_button.text = "关闭工房"
	exit_button.pressed.connect(func(): leave_requested.emit())
	if _illustrated:
		SKIN.heading(caption, 27, "book", 38)
		SKIN.rule(page)
	var body := HBoxContainer.new()
	body.add_theme_constant_override("separation",18)
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	page.add_child(body)
	var left := VBoxContainer.new()
	left.custom_minimum_size.x = 258
	body.add_child(left)
	if _illustrated:
		left.custom_minimum_size.x = 282
		left.add_theme_constant_override("separation", 7)
		SKIN.rule(body, true)
	var filters := HBoxContainer.new()
	left.add_child(filters)
	filters.add_child(filter)
	filters.add_child(quality_filter)
	filter.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	quality_filter.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	filter.add_item("全部属性")
	for family in FORGE.FAMILY_NAMES:
		filter.add_item(FORGE.FAMILY_NAMES[family])
		filter.set_item_metadata(filter.item_count-1,family)
	quality_filter.add_item("全部品质")
	for grade in FORGE.QUALITY_NAMES:
		quality_filter.add_item(FORGE.QUALITY_NAMES[grade])
		quality_filter.set_item_metadata(quality_filter.item_count-1,grade)
	filter.item_selected.connect(_filter_changed)
	quality_filter.item_selected.connect(_filter_changed)
	left.add_child(match_count)
	list.size_flags_vertical = Control.SIZE_EXPAND_FILL
	left.add_child(list)
	list.item_selected.connect(func(i): selected_id = list.get_item_metadata(i); previewing = true; _show_skill())
	list.item_clicked.connect(func(i,_at,button):
		if button == MOUSE_BUTTON_LEFT and not previewing:
			selected_id = list.get_item_metadata(i)
			previewing = true
			_show_skill())
	var right := VBoxContainer.new()
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_child(right)
	var summary := right
	if _illustrated:
		right.add_theme_constant_override("separation", 7)
		var line := HBoxContainer.new()
		line.add_theme_constant_override("separation", 14)
		right.add_child(line)
		_portrait = SKIN.badge(null, 64)
		line.add_child(_portrait)
		summary = VBoxContainer.new()
		summary.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		summary.alignment = BoxContainer.ALIGNMENT_CENTER
		line.add_child(summary)
	for label in [title,detail,costs]:
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		if label == costs:
			right.add_child(label)
		else:
			summary.add_child(label)
	title.add_theme_font_size_override("font_size",22)
	var craft_row := HBoxContainer.new()
	right.add_child(craft_row)
	craft_row.add_child(recipe_button)
	recipe_button.text = "带配方回炉"
	recipe_button.pressed.connect(_request_recipe)
	craft_row.add_child(hint_button)
	hint_button.text = "查看材料线索"
	hint_button.pressed.connect(_reveal_hint)
	craft_row.add_child(track)
	track.tooltip_text = "追踪一种材料。出战第 12、30 次击杀各掉落 1 份。"
	track.add_item("寻材 · 不追踪")
	track.set_item_metadata(0,"")
	for id in MATERIALS.ids():
		if id != "ember_core":
			track.add_item("寻材 · "+_material_label(id))
			track.set_item_metadata(track.item_count-1,id)
	track.item_selected.connect(_set_tracking)
	if _illustrated:
		SKIN.rule(right)
	else:
		right.add_child(HSeparator.new())
	var slot_help := Label.new()
	slot_help.text = "入场全部启用，第五格可催化。满五招时数量最多的属性主导共鸣，同数取靠前者。"
	slot_help.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	right.add_child(slot_help)
	right.add_child(slots)
	for i in 5:
		var slot := Button.new()
		slot.custom_minimum_size.y = 49
		slot.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		slot.clip_text = true
		slot.toggle_mode = true
		slot.pressed.connect(_select_slot.bind(i))
		slots.add_child(slot)
		if _illustrated:
			SKIN.slot(slot)
	var controls := HBoxContainer.new()
	right.add_child(controls)
	for b: Button in [equip_button,clear_button,earlier,later,save_button]:
		controls.add_child(b)
	equip_button.text = "装入所选技能"
	equip_button.pressed.connect(_assign)
	clear_button.text = "卸下"
	clear_button.pressed.connect(_clear_slot)
	earlier.text = "前移"
	earlier.pressed.connect(_move.bind(-1))
	later.text = "后移"
	later.pressed.connect(_move.bind(1))
	save_button.text = "保存编成"
	save_button.pressed.connect(_save)
	goal_button.alignment = HORIZONTAL_ALIGNMENT_LEFT
	goal_button.pressed.connect(_filter_goal)
	right.add_child(goal_button)
	var preview_row := HBoxContainer.new()
	right.add_child(preview_row)
	reaction_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	reaction_title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	preview_row.add_child(reaction_title)
	current_view.text = "查看当前反应"
	preview_row.add_child(current_view)
	current_view.pressed.connect(func(): previewing = false; _refresh_slots())
	resonance_preview.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	right.add_child(resonance_preview)
	reactions.size_flags_vertical = Control.SIZE_EXPAND_FILL
	reactions.focus_mode = Control.FOCUS_NONE
	right.add_child(reactions)
	if _illustrated:
		_formation = Control.new()
		_formation.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_formation.size_flags_vertical = Control.SIZE_EXPAND_FILL
		_formation.draw.connect(SKIN.formation.bind(_formation, _accents))
		right.add_child(_formation)
	result.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	if _illustrated:
		SKIN.rule(page)
		_dress_folio(slot_help)
	page.add_child(result)

func _dress_folio(slot_help: Label) -> void:
	SKIN.reader(list, true)
	SKIN.reader(reactions, false)
	SKIN.heading(reaction_title, 19)
	title.add_theme_font_override("font", F.display_font())
	slots.add_theme_constant_override("separation", 7)
	for button: Button in [back_button, exit_button, recipe_button, hint_button, equip_button,
			clear_button, earlier, later, save_button, current_view, goal_button]:
		F.action(button, button == save_button or button == recipe_button)
	SKIN.picture(recipe_button, SKIN.ART.instrument("pot"), 24)
	SKIN.picture(hint_button, SKIN.ART.instrument("bag"), 23)
	for menu: OptionButton in [filter, quality_filter, track]:
		SKIN.menu(menu)
		menu.add_theme_font_size_override("font_size", 16)
	for i in range(1, track.item_count):
		track.set_item_icon(i, SKIN.ART.ingredient(track.get_item_metadata(i)))
	for label: Label in [detail, costs, slot_help, result, resonance_preview, match_count]:
		label.add_theme_font_size_override("font_size", 16 if label == detail else 15)
		if label == costs or label == match_count:
			label.add_theme_color_override("font_color", F.MINT)
		elif label == slot_help:
			label.add_theme_color_override("font_color", F.MUTED)
		elif label == result:
			label.add_theme_color_override("font_color", F.GOLD)

func _portrait_for(id: String) -> Texture2D:
	if id.is_empty():
		return null
	if is_codex and not profile.has_crafted_skill(id):
		return SKIN.ART.instrument("sealed")
	return SKIN.SPELLS.texture(id)

func open(p_profile, workshop: bool) -> void:
	profile = p_profile
	is_codex = workshop
	draft = profile.quality_loadout()
	slot_index = 0
	selected_id = "" if workshop or draft.is_empty() else String(draft[0])
	caption.text = "技能图鉴" if workshop else "村口 · 出战编成"
	back_button.text = "返回炼金炉" if workshop else "返回出战"
	exit_button.visible = workshop
	filter.select(0)
	quality_filter.select(0)
	previewing = false
	goal_for.clear()
	goal.clear()
	result.text = "每炉成功获得 1 份技能，双生金露可增至 2 份。首次炼成会记录配方。" if workshop else "选好技能和目标格后装入。出发时每格消耗 1 份，本局可反复施放。"
	var migration: Dictionary = profile.save.get_value("quality_skills","migration",{})
	var notes: PackedStringArray = migration.get("notes",PackedStringArray())
	if not workshop and not notes.is_empty():
		result.text = "旧编成已整理　" + "、".join(notes)
	_refresh_tracking()
	show()
	_list_skills()
	list.grab_focus()

func _refresh_tracking() -> void:
	for i in track.item_count:
		if track.get_item_metadata(i) == profile.tracked_quality_material():
			track.select(i)
			break

func _set_tracking(i: int) -> void:
	result.text = "寻材目标已保存。" if profile.set_tracked_quality_material(track.get_item_metadata(i)) else "保存失败，请重试。"
	_refresh_tracking()

func _material_label(id: String) -> String:
	return "%s（%s）" % [MATERIALS.name_of(id), MATERIALS.QUALITY_NAMES[MATERIALS.quality_of(id)]]

func _list_skills() -> void:
	var stock: Dictionary = profile.quality_skill_stock()
	var family: Variant = filter.get_item_metadata(filter.selected) if filter.selected > 0 else ""
	var grade: Variant = quality_filter.get_item_metadata(quality_filter.selected) if quality_filter.selected > 0 else ""
	list.clear()
	var discovered := 0
	for id in SKILLS.ids():
		var crafted: bool = profile.has_crafted_skill(id)
		if crafted:
			discovered += 1
		if not is_codex and not stock.has(id):
			continue
		if is_codex and not crafted and (family != "" or grade != ""):
			continue
		if (family != "" and SKILLS.family(id) != family) or (grade != "" and SKILLS.quality(id) != grade):
			continue
		var line := "？？？" if is_codex and not crafted else "%s　×%d" % [SKILLS.title(id), stock.get(id, 0)]
		var i := list.add_item(line)
		list.set_item_metadata(i,id)
		if _illustrated:
			list.set_item_icon(i, _portrait_for(id))
		if not is_codex or crafted:
			list.set_item_custom_fg_color(i,FORGE.QUALITY_COLORS[SKILLS.quality(id)])
	if is_codex:
		match_count.text = "已记录 %d / %d" % [discovered, SKILLS.ids().size()]
		if family != "" or grade != "":
			match_count.text += "　·　筛出 %d" % list.item_count
	else:
		match_count.text = "符合条件　%d 项" % list.item_count
	var pick := -1
	for i in list.item_count:
		if list.get_item_metadata(i) == selected_id:
			pick = i
			break
	if pick < 0 and list.item_count > 0:
		pick = 0
	if pick >= 0:
		list.select(pick)
		list.ensure_current_is_visible()
		selected_id = list.get_item_metadata(pick)
	else:
		selected_id = ""
	_show_skill()

func _filter_changed(_index: int) -> void:
	previewing = true
	_list_skills()

func _show_skill() -> void:
	var unknown: bool = is_codex and not selected_id.is_empty() and not profile.has_crafted_skill(selected_id)
	current = {} if unknown else FORGE.preview(profile,selected_id)
	recipe_button.visible = is_codex and not current.is_empty()
	hint_button.visible = unknown
	title.remove_theme_color_override("font_color")
	if _illustrated:
		_portrait.texture = _portrait_for(selected_id)
		_portrait.visible = _portrait.texture != null
	if unknown:
		title.text = "？？？"
		detail.text = "首次成功炼成后，将记录技能名称与效果。"
		costs.text = ""
	elif current.is_empty():
		title.text = "此条件下暂无已记录的技能" if is_codex else "此条件下暂无技能库存"
		detail.text = "" if is_codex else "可回工房炼制技能，或空编成出战使用魔法弹。"
		costs.text = ""
	else:
		var quality: String = SKILLS.quality(selected_id)
		title.text = "%s　·　%s　·　%s" % [SKILLS.title(selected_id),FORGE.FAMILY_NAMES[SKILLS.family(selected_id)],FORGE.QUALITY_NAMES[quality]]
		title.add_theme_color_override("font_color",FORGE.QUALITY_COLORS[quality])
		detail.text = SKILLS.definition(selected_id).get("description","")
		var stock_text := "库存 %d 份" % current.stock
		if is_codex:
			costs.text = "%s　　%s %d/%d　·　%s %d/%d　（持有/所需）\n成功率 %d%%　%s" % [stock_text,_material_label(current.main),profile.material_count(current.main),current.main_units,_material_label(current.aux),profile.material_count(current.aux),current.aux_units,current.rate,"教学首炉必成" if current.teaching else "连续失手 %d/3，失手只扣 1 份主料" % current.failures]
		else:
			costs.text = stock_text
	_refresh_slots()

func _reveal_hint() -> void:
	if not is_codex or selected_id.is_empty() or profile.has_crafted_skill(selected_id):
		return
	var pair := FORGE.recipe(selected_id)
	costs.text = "材料线索　%s ×%d　＋　%s ×%d" % [_material_label(pair.main), pair.main_units,
		_material_label(pair.aux), pair.aux_units]
	hint_button.hide()

func _request_recipe() -> void:
	if is_codex and profile.has_crafted_skill(selected_id) and not recipe_button.disabled:
		recipe_requested.emit(selected_id)

func _display_name(id: String) -> String:
	if is_codex and not profile.has_crafted_skill(id):
		return "？？？"
	return SKILLS.title(id)

func _refresh_slots() -> void:
	for i in slots.get_child_count():
		var b := slots.get_child(i) as Button
		var slot_label := "可催化" if i == 4 else "槽 %d" % (i+1)
		b.text = "%s\n%s" % [slot_label,_display_name(draft[i]) if i < draft.size() else "空位"]
		b.tooltip_text = b.text
		if _illustrated:
			SKIN.picture(b, _portrait_for(draft[i]) if i < draft.size() else null, 34)
		if i < draft.size() and (not is_codex or profile.has_crafted_skill(draft[i])):
			b.tooltip_text += "　" + SKILLS.FAMILY_NAMES[SKILLS.family(draft[i])]
		b.set_pressed_no_signal(i == slot_index)
		b.disabled = i > draft.size()
	equip_button.disabled = current.is_empty() or int(current.get("stock",0)) == 0 or draft.has(selected_id)
	clear_button.disabled = slot_index >= draft.size()
	earlier.disabled = slot_index == 0 or slot_index >= draft.size()
	later.disabled = slot_index >= draft.size()-1
	save_button.disabled = draft == profile.quality_loadout()
	_show_reactions()

func _select_slot(i: int) -> void:
	slot_index = i
	previewing = true
	_refresh_slots()

func _show_reactions() -> void:
	var shown := draft.duplicate()
	var changing := previewing and not current.is_empty() and not selected_id in shown
	current_view.visible = changing
	reaction_title.text = "当前编成"
	if changing:
		reaction_title.text = "预览第 %d 格 · %s" % [slot_index+1, _display_name(selected_id)]
		if slot_index < shown.size():
			shown[slot_index] = selected_id
		else:
			shown.append(selected_id)
	var known := not is_codex or shown.all(func(id): return profile.has_crafted_skill(id))
	var next := REACTIONS.preview(shown) if known else {}
	reactions.clear()
	reactions.visible = not next.is_empty()
	if _illustrated:
		_formation.visible = next.is_empty()
		_accents.clear()
		for id in shown:
			var unlocked: bool = not is_codex or profile.has_crafted_skill(id)
			_accents.append(SKILLS.COLORS[SKILLS.family(id)] if unlocked else F.MUTED)
		_formation.queue_redraw()
	if not known:
		resonance_preview.text = "？？？　记录技能后可查看对应共鸣。"
	elif next.is_empty():
		resonance_preview.text = "已编入 %d/5　·　带满五招可产生共鸣。" % shown.size()
	else:
		var shape := PackedStringArray()
		for digit in String(next.shape):
			shape.append(digit)
		resonance_preview.text = "%s　%s　%s\n%s" % [SKILLS.FAMILY_NAMES[next.family], "＋".join(shape), next.label, next.description]
		for line in String(next.details).split("；",false):
			var index := reactions.add_item(line)
			reactions.set_item_tooltip(index,line)
		if changing:
			var previous := REACTIONS.preview(draft)
			if not previous.is_empty():
				reaction_title.text += "　当前　%s" % previous.label
	if goal_for != draft:
		goal_for = draft.duplicate()
		goal = _completion_goal()
	goal_button.visible = not goal.is_empty()
	if goal_button.visible:
		goal_button.text = goal.text
		if _illustrated:
			SKIN.picture(goal_button, _portrait_for(goal.id), 23)
		goal_button.tooltip_text = "在图鉴中查看可形成另一种共鸣的配方"
		goal_button.disabled = not is_codex

func _completion_goal() -> Dictionary:
	if draft.size() < 4 or (is_codex and not draft.all(func(id): return profile.has_crafted_skill(id))):
		return {}
	var formed: String = String(REACTIONS.preview(draft).get("kind",""))
	var stock: Dictionary = profile.quality_skill_stock()
	for id in SKILLS.ids():
		if draft.has(id) or (is_codex and not profile.has_crafted_skill(id)) or (not is_codex and not stock.has(id)):
			continue
		for slot in range(4 if draft.size() == 4 else 0,5):
			var next := draft.duplicate()
			if slot == next.size():
				next.append(id)
			else:
				next[slot] = id
			var recipe := REACTIONS.preview(next)
			if not recipe.is_empty() and recipe.kind != formed:
				return {"family":SKILLS.family(id),"grade":SKILLS.quality(id),"slot":slot,"id":id,
					"text":"第 %d 槽装入%s，可形成%s" % [slot+1,_display_name(id),recipe.label]}
	return {}

func _filter_goal() -> void:
	if goal.is_empty() or not is_codex:
		return
	filter.select(FORGE.FAMILY_NAMES.keys().find(goal.family)+1)
	quality_filter.select(FORGE.QUALITY_NAMES.keys().find(goal.grade)+1)
	selected_id = goal.id
	slot_index = goal.slot
	_filter_changed(0)

func _assign() -> void:
	if equip_button.disabled:
		return
	if slot_index < draft.size():
		draft[slot_index] = selected_id
	else:
		draft.append(selected_id)
	_changed()

func _clear_slot() -> void:
	if clear_button.disabled:
		return
	draft.remove_at(slot_index)
	slot_index = clampi(slot_index, 0, maxi(0, draft.size() - 1))
	_changed()

func _move(offset: int) -> void:
	var dest := slot_index + offset
	if dest < 0 or dest >= draft.size() or slot_index >= draft.size():
		return
	var value: String = draft.pop_at(slot_index)
	draft.insert(dest,value)
	slot_index = dest
	_changed()

func _changed() -> void:
	previewing = false
	result.text = "编成已调整，点击「保存编成」后生效。"
	_refresh_slots()

func _save() -> void:
	result.text = "出战编成已保存。" if profile.set_quality_loadout(draft) else "编成保存失败，请重试。"
	_refresh_slots()

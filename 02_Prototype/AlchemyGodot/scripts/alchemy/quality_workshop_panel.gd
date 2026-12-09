extends MarginContainer

signal back_requested
signal leave_requested
signal recipe_requested(skill_id: String)

const FORGE := preload("res://scripts/alchemy/quality_workshop.gd")
const SKILLS := preload("res://scripts/skills/quality_skill_catalog.gd")
const REACTIONS := preload("res://scripts/run/quality_reactions.gd")
const MATERIALS := preload("res://data/materials/material_data.gd")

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
	var body := HBoxContainer.new()
	body.add_theme_constant_override("separation",18)
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	page.add_child(body)
	var left := VBoxContainer.new()
	left.custom_minimum_size.x = 258
	body.add_child(left)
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
	for label in [title,detail,costs]:
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		right.add_child(label)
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
	right.add_child(HSeparator.new())
	var slot_help := Label.new()
	slot_help.text = "出战编成　前两格入场启用，后三格随角色达到 2、3、4 级依次启用。"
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
	reactions.size_flags_vertical = Control.SIZE_EXPAND_FILL
	reactions.focus_mode = Control.FOCUS_NONE
	right.add_child(reactions)
	result.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	page.add_child(result)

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
	result.text = "每炉成功产出 1 份技能，首次成功会记录配方。" if workshop else "选好技能和目标格后装入。出发时每格携带 1 份，候补也计入本局消耗。"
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
		b.text = "%d · %s" % [i+1,_display_name(draft[i]) if i < draft.size() else "空位"]
		b.tooltip_text = b.text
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

func _group_key(group: Dictionary) -> String:
	var members := PackedStringArray(group.members)
	members.sort()
	return String(group.kind) + "|" + "|".join(members)

func _add_group(group: Dictionary, prefix: String = "") -> void:
	var names := PackedStringArray()
	for id in group.members:
		names.append(_display_name(id))
	var index := reactions.add_item(prefix + "%s　·　%s" % [group.label,"、".join(names)])
	reactions.set_item_tooltip(index,reactions.get_item_text(index))

func _show_reactions() -> void:
	var existing := REACTIONS.candidates(draft)
	if goal_for != draft:
		goal_for = draft.duplicate()
		goal = _completion_goal(existing)
	goal_button.visible = not goal.is_empty()
	if goal_button.visible:
		goal_button.text = goal.text + ("　查看配方 ›" if is_codex else "")
		goal_button.tooltip_text = goal.text
		goal_button.disabled = not is_codex
	reactions.clear()
	current_view.visible = previewing and not current.is_empty()
	var already := draft.find(selected_id)
	if not previewing or current.is_empty() or already >= 0:
		reaction_title.text = "当前编成的炼金反应"
		if previewing and already >= 0:
			reaction_title.text = "%s已装在第 %d 格　·　当前反应" % [_display_name(selected_id),already+1]
		for group in existing:
			_add_group(group)
		return
	var next := draft.duplicate()
	var operation := "放入空位"
	if slot_index < next.size():
		operation = "替换" + _display_name(next[slot_index])
		next[slot_index] = selected_id
	else:
		next.append(selected_id)
	reaction_title.text = "预览第 %d 格　%s%s" % [slot_index+1,_display_name(selected_id),operation]
	var next_groups := REACTIONS.candidates(next)
	var old_keys := {}
	var new_keys := {}
	for group in existing:
		old_keys[_group_key(group)] = true
	for group in next_groups:
		var key := _group_key(group)
		new_keys[key] = true
		if not old_keys.has(key):
			_add_group(group,"新增　")
	for group in existing:
		if not new_keys.has(_group_key(group)):
			_add_group(group,"失去　")
	if reactions.item_count == 0:
		reactions.add_item("反应组合没有变化")

# Try one representative per distinct family/quality through the battle resolver.
# This also checks that a proposed replacement fits an actual slot in a full build.
func _completion_goal(existing: Array) -> Dictionary:
	var formed := {}
	for group in existing:
		formed[group.kind] = true
	var examined := {}
	var best := {}
	var size_needed := 1
	var stock: Dictionary = profile.quality_skill_stock()
	for id in SKILLS.ids():
		if draft.has(id) or (is_codex and not profile.has_crafted_skill(id)) or (not is_codex and not stock.has(id)):
			continue
		var family: String = SKILLS.family(id)
		var grade: String = SKILLS.quality(id)
		var signature := family + "|" + grade
		if examined.has(signature):
			continue
		examined[signature] = true
		var first := 0 if draft.size() == 5 else draft.size()
		for slot in range(first,mini(draft.size()+1,5)):
			var next := draft.duplicate()
			if slot == next.size():
				next.append(id)
			else:
				next[slot] = id
			for group in REACTIONS.candidates(next):
				if formed.has(group.kind) or not group.members.has(id) or group.members.size() <= size_needed:
					continue
				size_needed = group.members.size()
				var target_grade := "" if group.kind == "family" else grade
				var condition := String(FORGE.FAMILY_NAMES[family]) + String(FORGE.QUALITY_NAMES.get(target_grade,""))
				var where := "第 %d 格换入" % (slot+1) if draft.size() == 5 else "补入"
				best = {"family":family,"grade":target_grade,"slot":slot,"id":id,
					"text":"构筑目标　%s 1 项%s可形成%s" % [where,condition,group.label]}
	return best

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

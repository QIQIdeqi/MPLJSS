extends VBoxContainer
## Editor-only inspector. Never register a cheat item in profile, reward or handoff data.
const Skills := preload("res://scripts/skills/quality_skill_catalog.gd")
const Runes := preload("res://scripts/skills/quality_rune_catalog.gd")
const Rack := preload("res://ui/combat/apothecary_rack.gd")
var field
var before := {}
var bottles: Array[OptionButton] = []
var removals: Array[Button] = []
var icons: Array[TextureRect] = []
var sockets: Array = []
var status := Label.new()

func setup(stage: Node) -> void:
	field = stage
	name = "Loadout"
	add_theme_constant_override("separation", 8)
	var guide := Label.new()
	guide.text = "点击技能更换，× 卸下。点击右侧孔位装入或移除符文。"
	guide.add_theme_color_override("font_color",Color("#ffdd88"))
	add_child(guide)
	for i in 6:
		if i == 5:
			add_child(HSeparator.new())
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation",6)
		add_child(row)
		var icon := TextureRect.new()
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		icon.custom_minimum_size = Vector2(32,32)
		row.add_child(icon)
		icons.append(icon)
		if i < 5:
			var option := _menu("Slot%d" % (i+1),182)
			row.add_child(option)
			bottles.append(option)
			option.item_selected.connect(func(idx: int) -> void:
				change_skill(i, str(option.get_item_metadata(idx))))
			var clear := Button.new()
			clear.text = "×"
			clear.tooltip_text = "卸下技能，后续技能顺次前移"
			clear.custom_minimum_size.x = 34
			clear.pressed.connect(change_skill.bind(i,""))
			row.add_child(clear)
			removals.append(clear)
		else:
			var basic := Label.new()
			basic.text = "魔法弹   ·   普攻"
			basic.custom_minimum_size.x = 222
			row.add_child(basic)
		var grid := GridContainer.new()
		grid.columns = 5
		row.add_child(grid)
		sockets.append([])
		for j in (10 if i == 5 else 5):
			var chip := _menu("Socket%d_%d" % [i,j],110)
			grid.add_child(chip)
			sockets[i].append(chip)
			chip.item_selected.connect(_on_socket.bind(chip,j))
	status.add_theme_font_size_override("font_size",15)
	add_child(status)

func _menu(id: String, width: int) -> OptionButton:
	var option := OptionButton.new()
	option.name = id
	option.action_mode = BaseButton.ACTION_MODE_BUTTON_RELEASE
	option.fit_to_longest_item = false
	option.custom_minimum_size = Vector2(width,40)
	option.add_theme_font_size_override("font_size",15)
	return option

func _on_socket(choice: int, chip: OptionButton, index: int) -> void:
	change_rune(chip.get_meta("host"),index,chip.get_item_metadata(choice))

func _lock_reason() -> String:
	var battle = field.quality_battle
	if not field._tool_active() or not battle or field.ended or not field.stage_active:
		return "仅战斗中可编辑。"
	if field.skill_alchemy_open() or field.boss_death:
		return "请先返回战斗。"
	if battle.window_left > 0 or not battle.temporary_skill.is_empty():
		return "共鸣或临时换技结束后可编辑。"
	return ""

func refresh(message := "") -> void:
	var battle = field.quality_battle
	visible = battle != null
	if not visible:
		return
	var reason := _lock_reason()
	status.text = reason if reason else (message if message else "仅本场景生效。切换场景或读档时恢复编辑前配装。")
	var ids: Array = battle.planned
	var kit = battle.runes
	for i in 6:
		var id: String = "magic_bolt" if i == 5 else (ids[i] if i < ids.size() else "")
		if i < 5:
			var menu := bottles[i]
			menu.clear()
			menu.disabled = not reason.is_empty() or i > ids.size()
			removals[i].disabled = not reason.is_empty() or id.is_empty()
			if id.is_empty():
				menu.add_item("%d    %s" % [i+1,"＋ 添加技能" if i == ids.size() else "空槽"])
				menu.set_item_disabled(0,true)
				menu.set_item_metadata(0,"")
			for skill in Skills.SKILLS:
				menu.add_item("%d    %s" % [i+1,Skills.title(skill)])
				var at := menu.item_count-1
				menu.set_item_metadata(at,skill)
				if skill == id:
					menu.select(at)
				elif skill in ids:
					menu.set_item_disabled(at,true)
			if id.is_empty():
				menu.select(0)
			icons[i].texture = null
			if not id.is_empty():
				var glyph := AtlasTexture.new()
				glyph.atlas = Rack.GLYPHS
				var size := Rack.GLYPHS.get_width()/12.0
				glyph.region = Rect2((Skills.recipe_index(id)-1)*size,Rack.FLASK.ROWS.find(Skills.family(id))*size,size,size)
				glyph.filter_clip = true
				icons[i].texture = glyph
		var slots: Array = kit.slots.get(id,[])
		for j in sockets[i].size():
			var chip: OptionButton = sockets[i][j]
			chip.visible = j < 5 or j < slots.size()
			chip.clear()
			chip.set_meta("host",id)
			var item: Dictionary = kit.instances.get(slots[j],{}) if j < slots.size() else {}
			var caption := "＋" if item.is_empty() else str(Runes.NAMES[item.rune])
			chip.add_item(caption if not id.is_empty() else "—")
			chip.set_item_disabled(0,true)
			chip.set_item_metadata(0,"")
			chip.add_theme_color_override("font_color",Color("#ffdd88") if not item.is_empty() else Color("#abbfd5"))
			chip.tooltip_text = "符文孔 %d" % (j+1) if item.is_empty() else "%s  Lv.%d" % [caption,item.level]
			if not item.is_empty():
				chip.add_item("× 移除符文")
				chip.set_item_metadata(1,"")
			if j < slots.size():
				for key in Runes.GENERAL + Runes.SPECIAL:
					if j in kit._legal_slots(id,key) and kit._uid(id,key).is_empty():
						chip.add_item(Runes.NAMES[key])
						chip.set_item_metadata(chip.item_count-1,key)
			chip.select(0)
			chip.disabled = not reason.is_empty() or chip.item_count <= 1

func _snapshot() -> void:
	if before.is_empty():
		var state: Dictionary = field.capture_run()
		before = {"quality_battle":state.quality_battle, "skills":state.skills}

func sanitize(state: Dictionary) -> void:
	if not before.is_empty():
		state.quality_battle = before.quality_battle.duplicate(true)
		state.skills = before.skills.duplicate(true)

func change_skill(index: int, id: String) -> bool:
	if not _lock_reason().is_empty():
		return false
	var battle = field.quality_battle
	var ids: Array = battle.planned
	if index < 0 or index >= 5 or index > ids.size() or id in ids:
		return false
	if (id.is_empty() and index == ids.size()) or (not id.is_empty() and not Skills.SKILLS.has(id)):
		return false
	_snapshot()
	battle.cancel_windup()
	if index < ids.size():
		field.skill_mobility.cancel_preparation(ids[index])
	if id.is_empty():
		ids.remove_at(index)
	elif index == ids.size():
		ids.append(id)
	else:
		ids[index] = id
	battle._activate_roster()
	field.alchemy_system.skills.set_quality_skills(battle.active)
	_updated("技能已更新。卸下的符文会放回本局背包。")
	return true

func change_rune(id: String, index: int, key: String) -> bool:
	if not _lock_reason().is_empty():
		return false
	var kit = field.quality_battle.runes
	if id not in kit.hosts or index < 0 or index >= kit.slots[id].size():
		return false
	var old: String = kit.slots[id][index]
	if key.is_empty() and old.is_empty():
		return false
	if not key.is_empty() and (key not in Runes.GENERAL + Runes.SPECIAL or index not in kit._legal_slots(id,key) or not kit._uid(id,key).is_empty()):
		return false
	_snapshot()
	# Normal inventory edits emit changed -> deferred checkpoint. Here refresh only the live HUD.
	var blocked: bool = kit.is_blocking_signals()
	kit.set_block_signals(true)
	var ok := false
	if key.is_empty():
		ok = kit.relocate(old,"",-1)
	else:
		var receipt := "editor:%d" % kit.next_item
		if kit.grant_bag(receipt,key):
			var uid: String = kit.receipts[receipt].uid
			kit.receipts.erase(receipt)
			ok = kit.relocate(uid,id,index)
			if not ok:
				kit.instances.erase(uid)
	if ok and not old.is_empty():
		kit.instances.erase(old)
	kit.set_block_signals(blocked)
	_updated("符文已更新，仅本场景生效。" if ok else "此孔位不可修改。")
	return ok

func _updated(message: String) -> void:
	var hud = field.get_node("Interface/CombatHUD")
	hud.update_slots()
	if hud.quality_meter:
		# The meter hides itself while paused. Refresh its rack directly.
		hud.quality_meter.rack.refresh(field,field.quality_battle,0.0)
	refresh(message)

extends MarginContainer

signal dismissed
signal select_recipe(id: String)
signal prepared(options: Dictionary)

const TALENTS := preload("res://scripts/alchemy/workshop_talents.gd")
const FORGE := preload("res://scripts/alchemy/quality_workshop.gd")
const MAT := preload("res://data/materials/material_data.gd")
const RUNES := preload("res://scripts/skills/quality_rune_catalog.gd")
const SKILLS := preload("res://scripts/skills/quality_skill_catalog.gd")

var profile
var level := ""
var draft := {}
var body := VBoxContainer.new()
var notice := Label.new()
var title := Label.new()
var back := Button.new()
var accept := Button.new()

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for side in ["top","bottom","left","right"]:
		add_theme_constant_override("margin_"+side,24)
	var page := VBoxContainer.new()
	page.add_theme_constant_override("separation",10)
	add_child(page)
	var header := HBoxContainer.new()
	page.add_child(header)
	title.add_theme_font_size_override("font_size",24)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(title)
	header.add_child(back)
	back.text = "返回"
	back.pressed.connect(func(): dismissed.emit())
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	page.add_child(scroll)
	body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation",9)
	scroll.add_child(body)
	notice.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	page.add_child(notice)
	page.add_child(accept)
	accept.text = "应用本局准备"
	accept.pressed.connect(func(): prepared.emit(draft.duplicate(true)))
	hide()

func open(p, stage: String = "", options: Dictionary = {}) -> void:
	profile = p
	level = stage
	draft = options.duplicate(true)
	notice.text = ""
	title.text = "村炉天赋" if level == "" else "出战准备"
	if level == "":
		TALENTS.ensure_offers(profile)
	_render()
	show()
	back.grab_focus()

func _row() -> HBoxContainer:
	var row := HBoxContainer.new()
	body.add_child(row)
	return row

func _label(parent: Control, value: String) -> Label:
	var line := Label.new()
	line.text = value
	line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	line.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	parent.add_child(line)
	return line

func _section(value: String) -> void:
	body.add_child(HSeparator.new())
	var label := _label(body,value)
	label.add_theme_font_size_override("font_size",19)
	label.add_theme_color_override("font_color",Color("e7cc9c"))

func _button(parent: Control, value: String, callback: Callable) -> Button:
	var button := Button.new()
	button.text = value
	parent.add_child(button)
	button.pressed.connect(callback)
	return button

func _choices(parent: Control, names: Dictionary, selected: String) -> OptionButton:
	var option := OptionButton.new()
	parent.add_child(option)
	for id in names:
		option.add_item(names[id])
		var n := option.item_count-1
		option.set_item_metadata(n,id)
		if str(id) == selected:
			option.select(n)
	return option

func _chosen(option: OptionButton) -> String:
	return str(option.get_item_metadata(option.selected)) if option.selected >= 0 else ""

func _act(action: String, id: String, second: String, revision: int) -> void:
	notice.text = TALENTS.village_action(profile,action,id,second,revision)
	TALENTS.ensure_offers(profile)
	_render()

func _render() -> void:
	for child in body.get_children():
		body.remove_child(child)
		child.queue_free()
	accept.visible = level != ""
	var ranks := TALENTS.ranks(profile)
	var data := TALENTS.state(profile)
	if level != "":
		_render_prep(ranks)
		return
	var revision := int(data.get("revision",0))
	var last: Array = data.get("return_notes",[])
	if not last.is_empty():
		_label(body,"上次返村　" + "　".join(last))
	if ranks.get("w2",0) or ranks.get("w6",0):
		_section("本次推荐")
		var offers: Array = data.get("offers",[])
		if offers.is_empty():
			_label(body,"完成世界事件或击败首领后安全返村，炉台会推荐备得起的熟方。")
		for id: String in offers:
			var row := _row()
			var info := SKILLS.title(id)
			var p := FORGE.preview(profile,id)
			if p.fire_bonus > 0:
				info += "　成功率 +15 个百分点"
			if ranks.get("w6",0):
				info += "　试方赏金 6 金"
			_label(row,info)
			_button(row,"带方回炉",func(): select_recipe.emit(id))
	if ranks.get("w5",0):
		_section("炉火凝纹")
		_label(body, "炉纹已亮，下一局第二份升级奖励可出现Ⅱ级新符文。" if data.get("charged",false) else "连续合格炼成未亮纹 %d / 3　·　每次 30%%，第四次必亮" % int(data.get("misses",0)))
	if ranks.get("w3",0):
		_section("材料置换")
		var row := _row()
		var sources := {}
		var destinations := {}
		for id in MAT.ids():
			if MAT.quality_of(id) == "common" and profile.material_count(id) >= 3:
				sources[id] = "%s（%d）" % [MAT.name_of(id),profile.material_count(id)]
		for id in TALENTS.PRIMARY:
			destinations[id] = MAT.name_of(id)
		if sources.is_empty():
			_label(row,"需要 3 份同种普通材料。")
		else:
			var from := _choices(row,sources,"")
			var to := _choices(row,destinations,"")
			if _chosen(from) == _chosen(to):
				to.select(1)
			_button(row,"用 3 份换 1 份",func(): _act("exchange",_chosen(from),_chosen(to),revision))
	if ranks.get("w9",0):
		_section("拆剂回收")
		var can_salvage := false
		var stock: Dictionary = profile.quality_skill_stock()
		for id: String in data.get("personal",{}):
			if int(data.personal[id]) <= 0 or int(stock.get(id,0)) <= (1 if id in profile.quality_loadout() else 0):
				continue
			can_salvage = true
			var p := FORGE.recipe(id)
			var row := _row()
			_label(row,"%s　消耗 1 份亲炼库存，返还%s ×%d" % [SKILLS.title(id),MAT.name_of(p.main),clampi(floori(p.main_units/2.0),1,3)])
			_button(row,"确认拆剂",func(): _act("salvage",id,"",revision))
		if not can_salvage:
			_label(body,"暂无空闲亲炼成品。已编成的最后一份可先从编成中卸下。")
	if ranks.get("w10",0):
		_section("驻炉温养")
		var jar: Dictionary = data.get("incubator",{})
		if not jar.is_empty():
			var row := _row()
			var modifier: String = FORGE.POTIONS.get(jar.get("potion",""),"")
			_label(row,"%s　有效击杀 %d / 30" % [SKILLS.title(jar.skill),int(jar.kills)] + ("　已寄存%s ×1" % modifier if modifier != "" else ""))
			if int(jar.kills) >= 30:
				_button(row,"领取 1 份成品",func(): _act("collect",str(jar.skill),"",revision))
			else:
				_button(row,"取消并退还原料",func(): _act("cancel",str(jar.skill),"",revision))
		else:
			var choices := {}
			for id: String in SKILLS.ids():
				if profile.has_crafted_skill(id) and FORGE.max_batch(profile,id) > 0:
					var p := FORGE.recipe(id)
					choices[id] = "%s　%s ×%d、%s ×%d" % [SKILLS.title(id),MAT.name_of(p.main),p.main_units,MAT.name_of(p.aux),p.aux_units]
					if p.potion != "":
						choices[id] += "、%s ×1" % FORGE.POTIONS[p.potion]
			if choices.is_empty():
				_label(body,"需要一张已亲炼过且原料齐全的配方。")
			else:
				var row := _row()
				var which := _choices(row,choices,"")
				_button(row,"寄存全额原料",func(): _act("incubate",_chosen(which),"",revision))

func _render_prep(ranks: Dictionary) -> void:
	if ranks.get("w4",0):
		_section("精英取材")
		var choices := {"":"本局不标记"}
		for id in TALENTS.PRIMARY:
			choices[id] = "额外掉落　"+MAT.name_of(id)
		var material := _choices(_row(),choices,draft.get("elite_material",""))
		material.item_selected.connect(func(_n): draft.elite_material = _chosen(material); _update_cost())
	if ranks.get("w7",0):
		_section("首炉定纹　·　4 份普通主料")
		var row := _row()
		var hosts := {}
		for id in profile.quality_loadout():
			hosts[id] = SKILLS.title(id)
		if hosts.is_empty():
			hosts["magic_bolt"] = "魔法弹"
		var host := _choices(row,hosts,draft.get("fixed_host","magic_bolt"))
		draft.fixed_host = _chosen(host)
		var choices := {"":"本局不定纹"}
		for rune in RUNES.GENERAL + RUNES.SPECIAL:
			if RUNES.supports(draft.fixed_host,rune):
				choices[rune] = RUNES.NAMES[rune]
		var which := _choices(row,choices,draft.get("fixed_rune",""))
		draft.fixed_rune = _chosen(which)
		host.item_selected.connect(func(_n): draft.fixed_host = _chosen(host); draft.fixed_rune = ""; _render())
		which.item_selected.connect(func(_n): draft.fixed_rune = _chosen(which); _update_cost())
	if ranks.get("w8",0) and TALENTS.can_compass(level):
		_section("寻迹罗盘　·　4 份普通主料")
		var check := CheckButton.new()
		check.text = "校准罗盘，预告可选事件的符文"
		check.button_pressed = draft.get("compass",false)
		check.toggled.connect(func(on): draft.compass = on; _update_cost())
		body.add_child(check)
	_update_cost()

func _update_cost() -> void:
	var prep := TALENTS.prepare_entry(profile,level,profile.quality_loadout(),draft)
	var cost := PackedStringArray()
	for id in prep.costs:
		cost.append("%s ×%d" % [MAT.name_of(id),prep.costs[id]])
	notice.text = "成功入场时支付　" + ("无需材料" if cost.is_empty() else "、".join(cost))
	if prep.bounty_skill != "":
		notice.text += "　试方：" + SKILLS.title(prep.bounty_skill)
	if prep.charged:
		notice.text += "　携带一道炉纹"
	if not prep.ok:
		notice.text += "\n" + str(prep.reason)
	accept.disabled = not prep.ok

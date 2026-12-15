extends CanvasLayer

const BINDINGS := preload("res://scripts/settings/controls.gd")

signal closed

const RUNES := preload("res://scripts/skills/quality_runes.gd")
const FORGE := preload("res://scripts/alchemy/quality_workshop.gd")
const SKIN := preload("res://scripts/hd2d/skill_folio.gd")
const F := SKIN.F
var _illustrated := SKIN.ART.enabled()
const INK := Color("#e8e1c8")
const MOSS := Color("#253b35")
const GOLD := Color("#cba969")
var runes: RUNES
var root_control: ColorRect
var column: VBoxContainer
var selected := ""
var select_host := {}
var bag_uid := ""
var mode := "reward"
var talent_action := ""
var refine_uid := ""
var reforge_pair: Array = []
var verify_decline := false
var offer_id := ""

func _ready() -> void:
	layer = 101
	process_mode = Node.PROCESS_MODE_ALWAYS
	root_control = ColorRect.new()
	root_control.color = Color("#131d19ed")
	root_control.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(root_control)
	var frame := MarginContainer.new()
	root_control.add_child(frame)
	frame.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	if _illustrated:
		SKIN.install(root_control)
		root_control.color = Color("#061522bc")
		frame.offset_left = 20
		frame.offset_right = -20
		frame.offset_top = 20
		frame.offset_bottom = -20
		frame.draw.connect(F.draw_frame.bind(frame))
	for side in ["left","right","top","bottom"]:
		frame.add_theme_constant_override("margin_"+side,24)
	var scroll := ScrollContainer.new()
	frame.add_child(scroll)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	column = VBoxContainer.new()
	column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	column.add_theme_constant_override("separation",10)
	if _illustrated:
		column.add_theme_constant_override("separation", 7)
		scroll.follow_focus = true
	scroll.add_child(column)
	hide()

func open_for(value: RUNES) -> bool:
	if value == null:
		return false
	runes = value
	selected = ""
	select_host = {}
	bag_uid = ""
	verify_decline = false
	talent_action = ""
	refine_uid = ""
	reforge_pair = runes.reforge_inputs.duplicate()
	mode = "reward" if runes.has_pending() else "build"
	show()
	_render()
	return true

func close() -> void:
	if visible:
		hide()
		closed.emit()

func _style(color: Color, focused := false) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = color
	box.set_corner_radius_all(4)
	box.set_border_width_all(2 if focused else 1)
	box.border_color = GOLD if focused else Color("#607166")
	box.content_margin_left = 12
	box.content_margin_right = 12
	box.content_margin_top = 9
	box.content_margin_bottom = 9
	return box

func _label(parent: Control, value: String, size := 17, tint := INK) -> Label:
	var label := Label.new()
	if _illustrated:
		tint = F.PAPER if tint == INK else (F.GOLD if tint == GOLD else tint)
	label.text = value
	label.add_theme_font_size_override("font_size",size)
	label.add_theme_color_override("font_color",tint)
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	parent.add_child(label)
	return label

func _row(parent: Control) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation",8)
	parent.add_child(row)
	return row

func _button(parent: Control, title: String, action: Callable, active := false) -> Button:
	var b := Button.new()
	b.text = title
	if _illustrated:
		F.action(b)
		b.custom_minimum_size.y = 36
		if active:
			b.add_theme_stylebox_override("normal", F.plate(F.TEAL, F.GOLD, 14))
			b.add_theme_color_override("font_color", F.MINT)
			b.draw.connect(func(): F.diamond(b, Vector2(b.size.x - 9, 9), 4, F.GOLD))
	else:
		b.add_theme_stylebox_override("normal",_style(MOSS,active))
		b.add_theme_stylebox_override("hover",_style(Color("#38534a"),true))
		b.add_theme_color_override("font_color",INK)
	b.pressed.connect(action)
	parent.add_child(b)
	return b

func _render() -> void:
	for child in column.get_children():
		column.remove_child(child)
		child.queue_free()
	var top := _row(column)
	var heading := _label(top,"战斗炼金",28,GOLD)
	_button(top,"符文候选（%d）"%runes.pending_count(),_switch.bind("reward"), mode=="reward")
	var bag := _button(top,"已装符文与符文袋",_switch.bind("build"),mode=="build")
	_button(top,"返回战斗",close)
	if _illustrated:
		SKIN.heading(heading, 27, "pot", 40)
		SKIN.picture(bag, SKIN.ART.instrument("bag"), 24)
		SKIN.rule(column)
	if mode=="build":
		_render_build()
	else:
		_render_rewards()

func _switch(tab: String) -> void:
	mode = tab
	talent_action = ""
	refine_uid = ""
	verify_decline = false
	select_host.clear()
	bag_uid = ""
	_render()

func _render_rewards() -> void:
	if not runes.has_pending():
		_label(column,"当前没有待领符文。")
		return
	var offers := runes.current_offers()
	offer_id = runes.queue[0].id
	var q: Dictionary = runes.queue[0]
	if not runes.sealed_type.is_empty():
		_label(column,"本局已封除　"+str(runes.NAMES.get(runes.sealed_type,"")),15)
	var cards := _row(column)
	var full_card := _illustrated and selected.is_empty() and talent_action.is_empty() and not verify_decline
	for index in offers.size():
		var rune: String = offers[index]
		var wrap := PanelContainer.new()
		if _illustrated:
			var card := F.box(F.TEAL if rune == selected else F.INK, F.GOLD if rune == selected else F.EDGE)
			card.set_content_margin_all(13)
			wrap.add_theme_stylebox_override("panel", card)
			if rune == selected:
				wrap.draw.connect(F.corners.bind(wrap, 4, 17))
		else:
			wrap.add_theme_stylebox_override("panel",_style(MOSS,rune==selected))
		wrap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		wrap.custom_minimum_size.y = 215 if _illustrated else 180
		if full_card:
			wrap.custom_minimum_size.y = 430
		cards.add_child(wrap)
		var contents := VBoxContainer.new()
		contents.add_theme_constant_override("separation",6)
		wrap.add_child(contents)
		var pick := _button(contents,"%s　%s"%[BINDINGS.label("rune_%d" % (index+1)),runes.NAMES[rune]],_select.bind(rune),rune==selected)
		if _illustrated:
			pick.name = "RuneChoice_" + rune
			pick.custom_minimum_size.y = 68
			if full_card:
				SKIN.rune_card(pick, SKIN.RUNES.texture(rune))
			else:
				SKIN.picture(pick, SKIN.RUNES.texture(rune), 48)
				pick.alignment = HORIZONTAL_ALIGNMENT_LEFT
			pick.add_theme_font_override("font", F.display_font())
			pick.add_theme_font_size_override("font_size", 22)
		var tag := ""
		if q.get("fixed","") == rune:
			tag = "首炉定纹"
		if q.get("furnace","") == rune:
			tag = (tag + "　炉纹 · 新装Ⅱ").strip_edges()
		if full_card:
			var kind := "通用符文" if rune in runes.GENERAL else "专用符文"
			tag = kind if tag.is_empty() else kind + "　·　" + tag
		if not tag.is_empty():
			_label(contents,tag,15,GOLD)
		if runes.can_seal(offer_id,rune):
			_button(contents,"封除本局此类",_ask_seal.bind(rune))
		var effect := _label(contents,runes.DESCRIPTIONS[rune],16)
		if _illustrated:
			effect.size_flags_vertical = Control.SIZE_EXPAND_FILL
			effect.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
			SKIN.rule(contents)
		var hosts_used := PackedStringArray()
		for a in runes.targets(rune):
			var title := runes.host_name(a.host)
			if title not in hosts_used:
				hosts_used.append(title)
		var compatible := _label(contents,"可装备　"+"、".join(hosts_used),15)
		if _illustrated:
			compatible.add_theme_color_override("font_color", F.MINT)
	if selected in offers and talent_action != "seal":
		var prompt := _label(column,"将%s装给哪项技能？"%runes.NAMES[selected],20)
		if _illustrated:
			SKIN.heading(prompt, 19)
		var viewport_list := ScrollContainer.new()
		viewport_list.custom_minimum_size.y = minf(170,48*runes.reward_actions(selected).size())
		viewport_list.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		column.add_child(viewport_list)
		var target_list := VBoxContainer.new()
		target_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		viewport_list.add_child(target_list)
		for a in runes.reward_actions(selected):
			var tier := ["","Ⅰ","Ⅱ","Ⅲ"][int(a.level)] as String
			var suffix := "新装"+tier
			if a.kind=="upgrade":
				suffix = "符文"+["","Ⅰ","Ⅱ","Ⅲ"][int(a.level)-1]+" → "+["","Ⅰ","Ⅱ","Ⅲ"][int(a.level)]
			elif a.kind=="swap":
				suffix = "装入"+tier+"，替换"+_name(a.old)+"，旧符文收入符文袋"
			suffix += _catalyst_note(a.host,selected)
			var choice := _button(target_list,"%s　槽 %d　%s" % [runes.host_name(a.host),int(a.slot)+1,suffix],_target.bind(a), a==select_host)
			if _illustrated:
				SKIN.picture(choice, SKIN.RUNES.host_texture(a.host), 27)
				choice.alignment = HORIZONTAL_ALIGNMENT_LEFT
			if a==select_host:
				viewport_list.ensure_control_visible.call_deferred(choice)
		if not select_host.is_empty():
			var accept := _button(column,"确认领取",_confirm,true)
			if _illustrated:
				F.action(accept, true, 18)
				SKIN.picture(accept, SKIN.RUNES.texture(selected), 26)
	if _illustrated:
		SKIN.rule(column)
	var options := _row(column)
	var refresh_button := _button(options,"刷新（%d）"%runes.refresh_left,_refresh.bind(offer_id,runes.offer_revision()))
	refresh_button.disabled = not runes.can_refresh() or talent_action=="refresh"
	if refresh_button.disabled and runes.refresh_left>0:
		refresh_button.tooltip_text = "只能刷新存在其他可选符文的等级奖励。"
	_button(options,"确认放弃这次奖励" if verify_decline else "放弃本次",_decline,verify_decline)
	_button(options,"稍后领取",close)
	if full_card:
		var note := _label(options, "选择符文后，再选择装备的技能。", 15, F.MUTED)
		note.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	var candidates := runes.refine_targets()
	if not candidates.is_empty():
		_button(options,"临场精炼",_ask_refine)
	if talent_action == "refine":
		_label(column,"放弃这组候选，将一枚已装备的Ⅰ级符文升至Ⅱ级。",17,GOLD)
		for item in candidates:
			_button(column,"%s　%s → Ⅱ" % [runes.host_name(item.host),_name(item.uid)],_pick_refine.bind(item.uid),item.uid==refine_uid)
		if not refine_uid.is_empty():
			_button(column,"确认用本次奖励精炼",_confirm_refine,true)
	elif talent_action == "seal" and selected in offers:
		_label(column,"本局后续等级候选将排除「%s」及其升级。其余两张保留。" % runes.NAMES[selected],17,GOLD)
		_button(column,"确认封除",_confirm_seal.bind(offer_id,selected,runes.offer_revision()),true)
	elif talent_action == "refresh":
		_button(column,"确认放弃特殊候选并刷新",_commit_refresh.bind(offer_id,runes.offer_revision()),true)
	if talent_action in ["seal","refresh","refine"]:
		_button(column,"保留候选",_select.bind(""))
	if (verify_decline or talent_action in ["refine","refresh"] or (talent_action=="seal" and selected in [q.get("fixed",""),q.get("furnace","")])) and _has_bonus_card():
		var pinned: String = q.get("fixed","")
		var heated: String = q.get("furnace","")
		if not pinned.is_empty():
			_label(column,"将放弃首炉定纹「%s」。已付主料不会返还。" % runes.NAMES[pinned],15,GOLD)
		if not heated.is_empty():
			_label(column,"将放弃炉纹「%s」的新装Ⅱ级机会。" % runes.NAMES[heated],15,GOLD)

func _has_bonus_card() -> bool:
	return runes.has_pending() and (not str(runes.queue[0].get("fixed","")).is_empty() or not str(runes.queue[0].get("furnace","")).is_empty())

func _ask_seal(rune: String) -> void:
	selected = rune
	select_host.clear()
	talent_action = "seal"
	verify_decline = false
	_render()

func _confirm_seal(key: String, rune: String, revision: int) -> void:
	if runes.seal(key,rune,revision):
		_select("")

func _ask_refine() -> void:
	selected = ""
	select_host.clear()
	verify_decline = false
	talent_action = "refine"
	refine_uid = ""
	_render()

func _pick_refine(uid: String) -> void:
	refine_uid = uid
	_render()

func _confirm_refine() -> void:
	if runes.refine(offer_id,refine_uid):
		if runes.has_pending():
			open_for(runes)
		else:
			close()

func _name(uid: String) -> String:
	var item: Dictionary = runes.instances[uid]
	return str(runes.NAMES[item.rune])+["","Ⅰ","Ⅱ","Ⅲ"][int(item.level)]

func _select(rune: String) -> void:
	selected = rune
	talent_action = ""
	select_host.clear()
	verify_decline = false
	_render()

func _target(action: Dictionary) -> void:
	select_host = action.duplicate()
	_render()

func _confirm() -> void:
	if select_host.is_empty() or not runes.claim(offer_id,selected,select_host.host,select_host.slot,select_host.old):
		_render()
		return
	if runes.has_pending():
		open_for(runes)
	else:
		close()

func _refresh(key: String, revision: int) -> void:
	if _has_bonus_card():
		talent_action = "refresh"
		verify_decline = false
		select_host.clear()
		_render()
		return
	_commit_refresh(key,revision)

func _commit_refresh(key: String, revision: int) -> void:
	if runes.refresh(key,revision):
		_select("")

func _decline() -> void:
	if verify_decline and runes.decline(offer_id):
		if runes.has_pending():
			open_for(runes)
		else:
			close()
	else:
		verify_decline = true
		talent_action = ""
		_render()

func _catalyst_note(host: String, rune: String) -> String:
	if runes.borrowed_skill.is_empty() or runes.borrowed_owner != host:
		return ""
	return "　%s借用" % runes.host_name(runes.borrowed_skill) if runes.supports(runes.borrowed_skill,rune) else "　催化期间休眠"

func _render_build() -> void:
	var moving: Dictionary = runes.instances.get(bag_uid,{})
	if not moving.is_empty():
		var selection := _row(column)
		_label(selection,"将「%s」移入亮起的符文位" % _name(bag_uid),17,GOLD)
		if runes.slots.values().any(func(e): return bag_uid in e):
			_button(selection,"收回符文袋",_remove.bind(bag_uid))
		_button(selection,"取消选择",_bag_select.bind(bag_uid))
	var equipped := []
	for host in runes.hosts:
		var row := _row(column)
		var quality := runes.CHART.quality(host)
		var title := runes.host_name(host)
		if quality!="":
			title += "　·　"+str(FORGE.QUALITY_NAMES[quality])+str(FORGE.FAMILY_NAMES[runes.CHART.family(host)])
		if _illustrated:
			row.add_child(SKIN.badge(SKIN.RUNES.host_texture(host), 28))
		var host_name := _label(row,title,19,FORGE.QUALITY_COLORS.get(quality,GOLD))
		if _illustrated:
			host_name.add_theme_font_override("font", F.display_font())
		var socket_row: HBoxContainer
		for slot in runes.slots[host].size():
			if slot % runes.SOCKET_COUNT == 0:
				socket_row = _row(column)
			var uid := str(runes.slots[host][slot])
			var caption := "槽 %d　%s" % [slot+1, "空" if uid.is_empty() else _name(uid)]
			var cell: Button
			if moving.is_empty() or bag_uid == uid:
				cell = _button(socket_row,caption,_bag_select.bind(uid),not uid.is_empty() and bag_uid==uid)
				cell.disabled = uid.is_empty()
			else:
				var bound: String = runes._uid(host,moving.rune)
				cell = _button(socket_row,caption,_equip.bind(bag_uid,host,slot))
				cell.disabled = not runes.supports(host,moving.rune) or (not bound.is_empty() and bound != bag_uid)
				if not cell.disabled:
					cell.text = "槽 %d　%s" % [slot+1, "装入" if uid.is_empty() else "替换"+_name(uid)]
			cell.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			cell.clip_text = true
			if not uid.is_empty():
				if _illustrated:
					SKIN.picture(cell, SKIN.RUNES.texture(runes.instances[uid].rune), 26)
				equipped.append(uid)
				var status: String = _catalyst_note(host,runes.instances[uid].rune)
				if runes.marks.has(uid):
					status += "　已触发"
				cell.tooltip_text = _name(uid)+status+"\n"+str(runes.DESCRIPTIONS[runes.instances[uid].rune])
				if not status.is_empty():
					cell.text += status
			cell.name = "RuneSlot_%s_%d" % [host,slot+1]
			cell.accessibility_name = "%s　%s" % [runes.host_name(host),cell.text]
	var bag_title := _label(column,"符文袋",21,GOLD)
	if _illustrated:
		SKIN.heading(bag_title, 20, "bag", 27)
	var found := false
	for uid in runes.instances:
		if uid in equipped:
			continue
		found = true
		var rune: String = runes.instances[uid].rune
		if runes.reforge_material(uid) and runes.reforge_inputs.is_empty():
			_button(column,("%s　已选重铸" if uid in reforge_pair else "%s　选作重铸材料") % _name(uid),_choose_material.bind(uid),uid in reforge_pair)
		var bag_button := _button(column,_name(uid)+"　"+runes.DESCRIPTIONS[rune],_bag_select.bind(uid),uid==bag_uid)
		if _illustrated:
			SKIN.picture(bag_button, SKIN.RUNES.texture(rune), 26)
			bag_button.alignment = HORIZONTAL_ALIGNMENT_LEFT
		bag_button.clip_text = true
		bag_button.tooltip_text = runes.DESCRIPTIONS[rune]
		bag_button.disabled = uid in runes.reforge_inputs
	if not found:
		_label(column,"符文袋为空。点选已装符文可移动或收回。",16)
	if runes.has_talent("c10") and not runes.reforged:
		_label(column,"符文重铸　选两枚闲置Ⅰ级符文，换取一枚适配的新符文。",16,GOLD)
		if not runes.reforge_inputs.is_empty():
			_label(column,"将消耗　%s、%s" % [_name(runes.reforge_inputs[0]),_name(runes.reforge_inputs[1])],16)
			for rune in runes.reforge_cache.get("/".join(runes.reforge_inputs),[]):
				var result := _button(column,"收下「%sⅠ」并消耗两枚材料" % runes.NAMES[rune],_forge.bind(rune))
				if _illustrated:
					SKIN.picture(result, SKIN.RUNES.texture(rune), 26)
			_button(column,"取消重铸并收回材料",_cancel_forge)
		elif reforge_pair.size()==2:
			_button(column,"预览重铸结果",_preview_forge)

func _choose_material(uid: String) -> void:
	if uid in reforge_pair:
		reforge_pair.erase(uid)
	elif reforge_pair.size()<2:
		reforge_pair.append(uid)
	_render()

func _preview_forge() -> void:
	if reforge_pair.size()==2:
		runes.preview_reforge(reforge_pair[0],reforge_pair[1])
		if bag_uid in runes.reforge_inputs:
			bag_uid = ""
	_render()

func _cancel_forge() -> void:
	runes.cancel_reforge()
	reforge_pair.clear()
	_render()

func _forge(rune: String) -> void:
	if runes.confirm_reforge(rune):
		reforge_pair.clear()
	_render()

func _remove(uid: String) -> void:
	runes.relocate(uid,"",-1)
	bag_uid = ""
	_render()

func _bag_select(uid: String) -> void:
	bag_uid = uid if bag_uid!=uid else ""
	_render()
	if not bag_uid.is_empty():
		var scroll := column.get_parent() as ScrollContainer
		scroll.set_deferred("scroll_vertical",0)

func _equip(uid: String, host: String, index: int) -> void:
	if runes.relocate(uid,host,index):
		reforge_pair.erase(uid)
	bag_uid = ""
	_render()

func _offer_index(event: InputEvent) -> int:
	for index in 3:
		if BINDINGS.pressed(event, "rune_%d" % (index+1)):
			return index
	return -1

func _input(event: InputEvent) -> void:
	if not visible or not event is InputEventKey or not event.pressed or event.echo:
		return
	match event.keycode:
		_ when event.keycode == KEY_ESCAPE or BINDINGS.pressed(event, "alchemy"):
			if not bag_uid.is_empty() or not talent_action.is_empty() or verify_decline or not select_host.is_empty() or not selected.is_empty():
				bag_uid = ""
				talent_action = ""
				verify_decline = false
				selected = ""
				select_host.clear()
				_render()
			else:
				close()
		_ when _offer_index(event) >= 0:
			if mode=="reward" and runes.has_pending():
				var offers := runes.current_offers()
				var index: int = _offer_index(event)
				if index<offers.size():
					_select(offers[index])
		KEY_LEFT,KEY_RIGHT,KEY_DOWN,KEY_UP:
			if selected.is_empty() or mode!="reward" or not talent_action.is_empty():
				return
			var actions := runes.reward_actions(selected)
			if not actions.is_empty():
				var step := -1 if event.keycode in [KEY_LEFT,KEY_UP] else 1
				var at := actions.find(select_host)
				_target(actions[posmod(at+step,actions.size())])
		KEY_ENTER,KEY_KP_ENTER:
			if mode!="reward" or select_host.is_empty() or not talent_action.is_empty():
				return
			_confirm()
		_:
			return
	get_viewport().set_input_as_handled()

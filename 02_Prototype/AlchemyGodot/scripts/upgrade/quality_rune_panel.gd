extends CanvasLayer

signal closed

const RUNES := preload("res://scripts/skills/quality_runes.gd")
const FORGE := preload("res://scripts/alchemy/quality_workshop.gd")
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
	for side in ["left","right","top","bottom"]:
		frame.add_theme_constant_override("margin_"+side,24)
	var scroll := ScrollContainer.new()
	frame.add_child(scroll)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	column = VBoxContainer.new()
	column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	column.add_theme_constant_override("separation",10)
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
	_label(top,"战斗炼金",28,GOLD)
	_button(top,"符文候选（%d）"%runes.pending_count(),_switch.bind("reward"), mode=="reward")
	_button(top,"已装符文与符文袋",_switch.bind("build"),mode=="build")
	_button(top,"返回战斗",close)
	if mode=="build":
		_render_build()
	else:
		_render_rewards()

func _switch(tab: String) -> void:
	mode = tab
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
	var cards := _row(column)
	for index in offers.size():
		var rune: String = offers[index]
		var wrap := PanelContainer.new()
		wrap.add_theme_stylebox_override("panel",_style(MOSS,rune==selected))
		wrap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		wrap.custom_minimum_size.y = 180
		cards.add_child(wrap)
		var contents := VBoxContainer.new()
		contents.add_theme_constant_override("separation",6)
		wrap.add_child(contents)
		_button(contents,"%d　%s"%[index+1,runes.NAMES[rune]],_select.bind(rune),rune==selected)
		_label(contents,("通用符文" if rune in runes.GENERAL else "专用符文"),15,GOLD)
		_label(contents,runes.DESCRIPTIONS[rune],16)
		var hosts_used := PackedStringArray()
		for a in runes.targets(rune):
			var title := runes.host_name(a.host)
			if title not in hosts_used:
				hosts_used.append(title)
		_label(contents,"可装备　"+"、".join(hosts_used),15)
	if selected in offers:
		_label(column,"将%s装给哪项技能？"%runes.NAMES[selected],20)
		var viewport_list := ScrollContainer.new()
		viewport_list.custom_minimum_size.y = minf(170,48*runes.targets(selected).size())
		viewport_list.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		column.add_child(viewport_list)
		var target_list := VBoxContainer.new()
		target_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		viewport_list.add_child(target_list)
		for a in runes.targets(selected):
			var suffix := "新装Ⅰ"
			if a.kind=="upgrade":
				suffix = "符文"+["","Ⅰ","Ⅱ","Ⅲ"][int(a.level)-1]+" → "+["","Ⅰ","Ⅱ","Ⅲ"][int(a.level)]
			elif a.kind=="swap":
				suffix = "替换"+_name(a.old)+"，旧符文收入符文袋"
			var choice := _button(target_list,runes.host_name(a.host)+"　"+suffix,_target.bind(a), a==select_host)
			if a==select_host:
				viewport_list.ensure_control_visible.call_deferred(choice)
		if not select_host.is_empty():
			_button(column,"确认领取",_confirm,true)
	var options := _row(column)
	var refresh_button := _button(options,"刷新（%d）"%runes.refresh_left,_refresh)
	refresh_button.disabled = runes.refresh_left<=0
	_button(options,"确认放弃这次奖励" if verify_decline else "放弃本次",_decline,verify_decline)
	_button(options,"稍后领取",close)

func _name(uid: String) -> String:
	var item: Dictionary = runes.instances[uid]
	return str(runes.NAMES[item.rune])+["","Ⅰ","Ⅱ","Ⅲ"][int(item.level)]

func _select(rune: String) -> void:
	selected = rune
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

func _refresh() -> void:
	if runes.refresh():
		_select("")

func _decline() -> void:
	if verify_decline and runes.decline(offer_id):
		if runes.has_pending():
			open_for(runes)
		else:
			close()
	else:
		verify_decline = true
		_render()

func _render_build() -> void:
	var equipped := []
	for host in runes.hosts:
		var row := _row(column)
		var quality := runes.CHART.quality(host)
		var title := runes.host_name(host)
		if quality!="":
			title += "　·　"+str(FORGE.QUALITY_NAMES[quality])+str(FORGE.FAMILY_NAMES[runes.CHART.family(host)])
		_label(row,title,19,FORGE.QUALITY_COLORS.get(quality,GOLD))
		for slot in 2:
			var uid := str(runes.slots[host][slot])
			if uid.is_empty():
				_label(row,"空通用槽" if slot==0 or host in runes.TWO_GENERAL else "空专用槽",15)
			else:
				equipped.append(uid)
				var status := "　已触发" if runes.marks.has(uid) else ""
				var action := _button(row,_name(uid)+status+"　收回",_remove.bind(uid))
				action.tooltip_text = runes.DESCRIPTIONS[runes.instances[uid].rune]
	_label(column,"符文袋",21,GOLD)
	var found := false
	for uid in runes.instances:
		if uid in equipped:
			continue
		found = true
		var rune: String = runes.instances[uid].rune
		var bag_button := _button(column,_name(uid)+"　"+runes.DESCRIPTIONS[rune],_bag_select.bind(uid),uid==bag_uid)
		bag_button.clip_text = true
		bag_button.tooltip_text = runes.DESCRIPTIONS[rune]
		if uid != bag_uid:
			continue
		for host in runes.hosts:
			if not runes._uid(host,rune).is_empty():
				continue
			for index in runes._legal_slots(host,rune):
				var old := str(runes.slots[host][index])
				var action := "装入" if old.is_empty() else "替换"+_name(old)
				_button(column,runes.host_name(host)+"　"+action,_equip.bind(uid,host,index))
	if not found:
		_label(column,"符文袋为空。可点击已装符文将其收回。",16)

func _remove(uid: String) -> void:
	runes.relocate(uid,"",-1)
	_render()

func _bag_select(uid: String) -> void:
	bag_uid = uid if bag_uid!=uid else ""
	_render()

func _equip(uid: String, host: String, index: int) -> void:
	runes.relocate(uid,host,index)
	bag_uid = ""
	_render()

func _input(event: InputEvent) -> void:
	if not visible or not event is InputEventKey or not event.pressed or event.echo:
		return
	match event.keycode:
		KEY_ESCAPE,KEY_Q:
			if not select_host.is_empty() or not selected.is_empty():
				selected = ""
				select_host.clear()
				_render()
			else:
				close()
		KEY_1,KEY_2,KEY_3:
			if mode=="reward" and runes.has_pending():
				var offers := runes.current_offers()
				var index: int = event.keycode-KEY_1
				if index<offers.size():
					_select(offers[index])
		KEY_LEFT,KEY_RIGHT,KEY_DOWN,KEY_UP:
			if selected.is_empty() or mode!="reward":
				return
			var actions := runes.targets(selected)
			if not actions.is_empty():
				var step := -1 if event.keycode in [KEY_LEFT,KEY_UP] else 1
				var at := actions.find(select_host)
				_target(actions[posmod(at+step,actions.size())])
		KEY_ENTER,KEY_KP_ENTER:
			if mode!="reward" or select_host.is_empty():
				return
			_confirm()
		_:
			return
	get_viewport().set_input_as_handled()

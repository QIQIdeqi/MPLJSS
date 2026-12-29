extends VBoxContainer

const RUNES := preload("res://scripts/skills/quality_rune_catalog.gd")
const SKILLS := preload("res://scripts/skills/quality_skill_catalog.gd")
const ICONS := preload("res://scripts/hd2d/rune_icons.gd")
const RUNE_TEXT := preload("res://ui/combat/rune_text.gd")
const FIXTURES := {"auto":"自动布场","group":"固定敌群","boss":"单首领","weak":"残血木桩"}
const TIER := ["Ⅰ","Ⅱ","Ⅲ"]
const SHORT := {"cast_range":"射程","shot_speed":"弹速","zone_time":"持续","push_distance":"推拉"}

var console
var active := false
var bare := false
var host := ""
var host_menu := OptionButton.new()
var fixture := OptionButton.new()
var original_count := 3
var socket_grid: GridContainer
var socket_status: Label
var sockets: Array[Button] = []
var suggestions: Array[Button] = []
var batch_buttons: Array[Button] = []
var choices := {}
var routes: Array = []
var compare: Button
var clear_all: Button
var assist: Button
var force_crit: Button
var detail := Label.new()

func setup(panel) -> void:
	console = panel
	name = "RunePractice"
	add_theme_constant_override("separation",4)
	var row: HBoxContainer = console._row(self)
	console._menu(row,host_menu,"TrialSkill")
	for id in SKILLS.ids():
		console._item(host_menu,SKILLS.title(id),id)
		host_menu.set_item_icon(host_menu.item_count-1,console.SKIN.SPELLS.glyph(id))
		host_menu.get_popup().set_item_tooltip(host_menu.item_count-1,console.SKIN.SPELLS.origin(id)+"\n"+SKILLS.TUNING[id].description)
	console._item(host_menu,"空编 · 十纹魔弹","magic_bolt")
	host_menu.get_popup().set_item_tooltip(host_menu.item_count-1,SKILLS.MAGIC_BOLT_DESCRIPTION % RUNES.TEN_BOLT_SOCKET_COUNT)
	host_menu.item_selected.connect(func(_i): open(console._value(host_menu)))
	host_menu.size_flags_stretch_ratio = 1.45
	console._menu(row,fixture,"TrialFixture")
	for mode in FIXTURES:
		console._item(fixture,FIXTURES[mode],mode)
	fixture.item_selected.connect(func(_i): replay())
	row = console._row(self)
	compare = _cell(row,"切裸招",_compare,"TrialCompare")
	_cell(row,"重放 F5",replay,"TrialReplay")
	assist = _cell(row,"加普攻",replay,"TrialAssist")
	assist.toggle_mode = true
	assist.tooltip_text = "额外启用无符文魔法弹，用于触发裂痕等效果。实伤统计包含普攻。"
	force_crit = _cell(row,"试暴击",replay,"TrialCritical")
	force_crit.toggle_mode = true
	force_crit.tooltip_text = "仅演练生效。开启后本体必暴击，便于比较爆伤。关闭时装暴击或爆伤用实战概率，其余关闭暴击。"
	clear_all = _cell(row,"清空",_clear,"TrialClear")
	row = console._row(self)
	console._label(row,"推荐",13,console.GOLD)
	for i in 2:
		suggestions.append(_cell(row,"",_load_route.bind(i),"TrialRoute%d" % (i+1)))
	row = console._row(self)
	socket_status = console._label(row,"",13,console.MUTED)
	socket_status.name = "TrialCapacity"
	socket_status.tooltip_text = "点击下方符文装卸。左键点击已装符文升一级，右键降一级。"
	for i in TIER.size():
		var button := _cell(row,"全"+TIER[i],_all_levels.bind(i+1),"TrialAll%d" % (i+1))
		button.tooltip_text = "将这招已装的符文全部设为%s级并重放" % TIER[i]
		batch_buttons.append(button)
	socket_grid = _grid()
	for i in RUNES.TEN_BOLT_SOCKET_COUNT:
		var socket := _cell(socket_grid,"",_level.bind(i,1),"TrialSocket%d" % (i+1))
		socket.add_theme_constant_override("icon_max_width",20)
		socket.add_theme_constant_override("h_separation",3)
		socket.custom_minimum_size.y = 32
		socket.gui_input.connect(_socket_input.bind(i))
		sockets.append(socket)
	var grid := _grid()
	for rune in RUNES.GENERAL + RUNES.SPECIAL:
		var button := _cell(grid,RUNES.NAMES[rune],_toggle.bind(rune),"TrialRune_"+rune)
		button.icon = ICONS.texture(rune)
		button.add_theme_constant_override("icon_max_width",17)
		button.add_theme_constant_override("h_separation",3)
		button.texture_filter = Control.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		button.mouse_entered.connect(_inspect.bind(rune))
		button.mouse_exited.connect(_show_pair)
		choices[rune] = button
	console._attach_label(self,detail,13,console.GOLD,"TrialDescription")
	detail.max_lines_visible = 2
	detail.mouse_filter = Control.MOUSE_FILTER_PASS
	detail.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	detail.custom_minimum_size.y = 40

func _cell(parent: Control, title: String, action: Callable, key: String) -> Button:
	var button: Button = console._button(parent,title,action,key)
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.clip_text = true
	button.add_theme_font_size_override("font_size",13)
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	return button

func _grid() -> GridContainer:
	var grid := GridContainer.new()
	grid.columns = 5
	grid.add_theme_constant_override("h_separation",4)
	grid.add_theme_constant_override("v_separation",3)
	add_child(grid)
	return grid

func open(id: String) -> void:
	if not active:
		original_count = console.stage.test_dummy_count
		active = true
	host = "magic_bolt" if id.is_empty() else id
	console._select(host_menu,host)
	routes = RUNES.recommendations(host)
	bare = false
	# Let the reactive variants show their second action even in a solo trial.
	assist.set_pressed_no_signal(SKILLS.number(host)==80)
	force_crit.set_pressed_no_signal(false)
	force_crit.disabled = not RUNES.supports(host,"crit_chance")
	assist.disabled = host == "magic_bolt"
	if host in console.roster:
		console._select(console.host_menu,host)
		console._refresh_runes()
	replay()

func leave() -> void:
	active = false
	console.stage.test_dummy_count = original_count

func _ten() -> bool:
	return host == "magic_bolt"

func _bindings() -> Array:
	return console._bindings_for(host)

func _compare() -> void:
	bare = not bare
	replay()

func replay() -> void:
	_commit(_bindings(),bare)

func _commit(bindings: Array, without := false) -> void:
	if not active:
		return
	if not console.stage.configure_rune_trial(host,bindings,without,console._value(fixture),_ten(),assist.button_pressed,force_crit.button_pressed):
		console.pending_label.text = "试装未通过符文适配检查，已保留原配置。"
		return
	bare = without
	console._set_bindings(host,bindings)
	console._refresh_runes()
	console._update_status()
	_refresh(bindings)
	console.pending_label.text = "裸招对比中 · 点击「恢复」还原试装。" if bare else "仅测试场生效 · 返回编组会保留队内技能的符文。"

func _valid_route(index: int) -> bool:
	if index < 0 or index >= routes.size() or not routes[index] is Array:
		return false
	var route: Array = routes[index]
	if route.size() < 2 or route.size() > RUNES.SOCKET_COUNT:
		return false
	for rune in route:
		if not RUNES.supports(host, rune) or route.count(rune) != 1:
			return false
	return true

func _load_route(index: int) -> void:
	if not _valid_route(index):
		console.pending_label.text = "推荐组合不适用，已保留当前符文。"
		return
	var bindings := []
	for rune in routes[index]:
		bindings.append({"host":host,"slot":bindings.size(),"rune":rune,"level":1})
	_commit(bindings)

func _clear() -> void:
	_commit([])

func _toggle(rune: String) -> void:
	var bindings := _bindings()
	for item in bindings:
		if item.rune == rune:
			bindings.erase(item)
			_commit(bindings)
			return
	for i in RUNES.supported_slots(host,rune,_ten()):
		if console._get_binding(host,i).is_empty():
			bindings.append({"host":host,"slot":i,"rune":rune,"level":1})
			_commit(bindings)
			return
	console.pending_label.text = "%d 孔已满。先点下方带勾的符文卸下，再装新符文。" % RUNES.socket_count(host,_ten())

func _socket_input(event: InputEvent, index: int) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_RIGHT:
		_level(index,-1)
		accept_event()

func _all_levels(tier: int) -> void:
	var bindings := _bindings().duplicate(true)
	for item in bindings:
		item.level = tier
	_commit(bindings)

func _level(index: int, step: int) -> void:
	var bindings := _bindings().duplicate(true)
	for item in bindings:
		if item.slot == index:
			item.level = clampi(item.level+step,1,3)
			_commit(bindings)
			console.pending_label.text = "%s%s　%s" % [RUNES.NAMES[item.rune],TIER[item.level-1],RUNES.tier_hint(item.rune,item.level,host)]
			return

func _hint(rune: String, level: int) -> String:
	return "%s%s　%s\n%s" % [RUNES.NAMES[rune],TIER[level-1],RUNES.tier_hint(rune,level,host),RUNES.description_for(rune,host)]

func _inspect(rune: String) -> void:
	if not active:
		return
	var full: String = choices[rune].tooltip_text
	detail.text = _brief(full.replace("\n","　"),48)
	detail.tooltip_text = full

func _brief(full: String, limit: int) -> String:
	if full.length()<=limit:
		return full
	for index in range(limit-1,0,-1):
		if full[index] in ["。","；","，"]:
			return full.left(index)+"。"
	return full.get_slice("　",0)

func _show_pair() -> void:
	if not active:
		return
	var items := _bindings()
	var lines := PackedStringArray()
	var first := ""
	for i in items.size():
		for j in range(i+1,items.size()):
			var a: String = items[i].rune
			var b: String = items[j].rune
			var hint := RUNES.pair_hint(a,b,host)
			if not hint.is_empty():
				lines.append("%s＋%s　%s" % [RUNES.NAMES[a],RUNES.NAMES[b],hint])
				if first.is_empty():
					first = "%s＋%s · %s\n%s" % [RUNES.NAMES[a],RUNES.NAMES[b],hint.get_slice(" · ",0),RUNE_TEXT.short_link(hint)]
	detail.tooltip_text = "\n".join(lines) if not lines.is_empty() else console.stage.build_hint.strip_edges()
	if lines.is_empty() and (SKILLS.number(host)==80 or (SKILLS.number(host)==90 and assist.button_pressed)):
		detail.tooltip_text = "普攻已开，伤害统计含魔法弹。点「关普攻」可单测技能。" if assist.button_pressed else "点「加普攻」可演示再次命中的效果。"
	if not first.is_empty():
		detail.text = first
		if lines.size()>1:
			detail.text = first.replace("\n","　共 %d 组 · 悬停查看\n" % lines.size())
	else:
		detail.text = _brief(detail.tooltip_text,50)
	if detail.text.is_empty():
		detail.text = "悬停看效果，点击装卸并立即试放。推荐组合会替换本招的符文。"

func _refresh(bindings: Array) -> void:
	compare.text = "恢复" if bare else "切裸招"
	compare.disabled = bindings.is_empty()
	clear_all.disabled = bindings.is_empty()
	for i in batch_buttons.size():
		var same := not bindings.is_empty() and bindings.all(func(b): return b.level==i+1)
		batch_buttons[i].disabled = bindings.is_empty()
		batch_buttons[i].add_theme_color_override("font_color",console.GOLD if same and not bare else console.INK)
	force_crit.text = "必暴中" if force_crit.button_pressed else "试暴击"
	assist.text = "关普攻" if assist.button_pressed else "加普攻"
	var capacity := RUNES.socket_count(host,_ten())
	socket_grid.columns = ceili(capacity * 0.5) if _ten() else capacity
	socket_status.text = "%s %d/%d 孔 · 左升右降" % ["未启用" if bare else "已装", bindings.size(), capacity]
	for i in suggestions.size():
		suggestions[i].disabled = not _valid_route(i)
		if suggestions[i].disabled:
			suggestions[i].text = "暂无推荐"
			suggestions[i].tooltip_text = "无法使用这组符文。"
			continue
		var route: Array = routes[i]
		var names := PackedStringArray()
		var tips := PackedStringArray(["替换为 %d 枚一级符文，剩余 %d 孔可自由搭配。" % [route.size(),capacity-route.size()]])
		for rune in route:
			names.append(SHORT.get(rune,RUNES.NAMES[rune]))
			tips.append(_hint(rune,1))
		var link := RUNES.pair_hint(route[0],route[1],host)
		if not link.is_empty():
			tips.insert(1,link)
		suggestions[i].text = "＋".join(names)
		suggestions[i].tooltip_text = "\n".join(tips)
	var equipped := {}
	for i in sockets.size():
		var button := sockets[i]
		button.visible = i < capacity
		var item: Dictionary = console._get_binding(host,i)
		button.disabled = item.is_empty()
		button.text = "%d · 空孔" % (i+1) if item.is_empty() else SHORT.get(item.rune,RUNES.NAMES[item.rune])+TIER[item.level-1]
		button.tooltip_text = "从下方选择符文。" if item.is_empty() else _hint(item.rune,item.level)
		button.icon = null if item.is_empty() else ICONS.texture(item.rune)
		button.add_theme_color_override("font_color",console.MUTED if bare else console.INK)
		if not item.is_empty():
			equipped[item.rune] = item.level
			var edge: Color = console.MUTED if bare else console.GOLD
			var box: StyleBoxFlat = console.F.plate(Color("#352b23") if bare else Color("#734418"),edge)
			box.set_content_margin_all(3)
			box.border_width_bottom = 3
			button.add_theme_stylebox_override("normal",box)
		else:
			button.remove_theme_stylebox_override("normal")
	for rune in choices:
		var button: Button = choices[rune]
		button.visible = RUNES.supports(host,rune)
		if not button.visible:
			continue
		button.tooltip_text = _hint(rune,equipped.get(rune,1))
		for mate in equipped:
			var hint := RUNES.pair_hint(rune,mate,host)
			if not hint.is_empty():
				button.tooltip_text += "\n与%s联动　%s" % [RUNES.NAMES[mate],hint]
		var chosen := equipped.has(rune)
		button.text = ("✓ " if chosen else "") + SHORT.get(rune,RUNES.NAMES[rune])
		button.add_theme_color_override("font_color",console.GOLD if chosen else console.INK)
		if chosen:
			var box: StyleBoxFlat = console.F.plate(Color("#583618"),console.GOLD)
			box.set_content_margin_all(2)
			button.add_theme_stylebox_override("normal",box)
		else:
			button.remove_theme_stylebox_override("normal")
	_show_pair()

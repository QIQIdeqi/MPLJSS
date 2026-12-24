extends CanvasLayer

const ICONS = preload("res://scripts/hd2d/spell_icons.gd")
const DATA = [
	["sk_fire_oil", "火焰足迹", "引敌走过油迹", "边跑边铺出火路，转弯让追兵踏进来。", "ffad65"],
	["sk_mist_flask", "迷雾瓶", "绕着雾边跑", "药瓶落地留下雾区，把后排的敌人也引进去。", "75dfd6"],
	["sk_soul_needle", "魂针", "拉开距离", "魂针自动连射，沿空地移动，避开包围。", "c4afff"]
]
var town
var cards: Array[Button] = []
var selected := -1
var footer: Label
var confirm: Button
var busy := false

func _ready():
	name = "StarterChoice"
	town = get_parent()
	layer = 89
	process_mode = Node.PROCESS_MODE_ALWAYS
	get_tree().paused = true
	var dim := ColorRect.new()
	dim.color = Color("061418cf")
	add_child(dim)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var book := Panel.new()
	dim.add_child(book)
	book.set_anchors_preset(Control.PRESET_CENTER)
	book.size = Vector2(922,486)
	book.position = (dim.size - book.size) / 2
	book.add_theme_stylebox_override("panel", frame("10262b", "b69b60", 2))
	label(book, "◆   妈 妈 留 下 的 药   ◆", 18, "d9bc78", Rect2(0,18,922,30))
	label(book, "出门采药，带哪一瓶防身？", 30, "fff0ce", Rect2(0,51,922,46))
	for i in DATA.size():
		var d: Array = DATA[i]
		var b := Button.new()
		book.add_child(b)
		cards.append(b)
		b.position = Vector2(33 + i * 289, 119)
		b.size = Vector2(278,232)
		b.focus_mode = Control.FOCUS_NONE
		b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		for state in ["hover","pressed"]:
			b.add_theme_stylebox_override(state, frame("234044", d[4], 2))
		b.mouse_entered.connect(select.bind(i))
		b.pressed.connect(select.bind(i))
		var icon := TextureRect.new()
		icon.texture = ICONS.glyph(d[0])
		icon.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
		b.add_child(icon)
		icon.position = Vector2(100,13)
		icon.size = Vector2(78,78)
		label(b, str(i+1), 17, d[4], Rect2(8,6,26,26))
		label(b, d[1], 26, "fff1d1", Rect2(0,91,278,36))
		label(b, d[2], 19, d[4], Rect2(0,130,278,28))
		label(b, d[3], 16, "c1d2c9", Rect2(23,162,232,59))
		icon.modulate.a = 0
		var tween := create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		tween.tween_interval(i * 0.08)
		tween.tween_property(icon, "modulate:a", 1.0, 0.26)
		tween.parallel().tween_property(icon, "position:y", 13.0, 0.3).from(29.0)
	footer = label(book, "", 16, "e2d6af", Rect2(0,356,922,35))
	confirm = Button.new()
	book.add_child(confirm)
	confirm.position = Vector2(321,397)
	confirm.size = Vector2(280,53)
	confirm.focus_mode = Control.FOCUS_NONE
	confirm.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	for state in ["normal","hover","pressed"]:
		confirm.add_theme_stylebox_override(state, frame("295d57" if state == "normal" else "377c6e","e7cc8b",2))
		confirm.add_theme_color_override("font_color" if state=="normal" else "font_"+state+"_color", Color("fff2c8"))
	confirm.add_theme_font_size_override("font_size",20)
	confirm.pressed.connect(accept)
	label(book, "1 / 2 / 3  选药      ·      回车  确认", 14, "9aafa8", Rect2(0,453,922,26))
	select(0)
	dim.modulate.a = 0
	create_tween().tween_property(dim, "modulate:a", 1.0, 0.24)

func frame(bg: String, border: String, width: int) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = Color(bg)
	s.border_color = Color(border)
	s.set_border_width_all(width)
	s.set_corner_radius_all(5)
	s.shadow_color = Color("00000044")
	s.shadow_size = 6
	return s

func label(parent: Control, copy: String, px: int, tint: String, rect: Rect2) -> Label:
	var l := Label.new()
	parent.add_child(l)
	l.position = rect.position
	l.size = rect.size
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.add_theme_font_size_override("font_size",px)
	l.add_theme_color_override("font_color",Color(tint))
	l.text = copy
	return l

func select(index: int):
	if busy or selected == index:
		return
	selected = index
	for i in cards.size():
		var active := i == index
		cards[i].add_theme_stylebox_override("normal", frame("203d40", DATA[i][4], 2) if active else frame("112e33","45615e",1))
		create_tween().set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT).tween_property(cards[i],"position:y",111.0 if active else 119.0,0.13)
	footer.text = ("保留已有的魂针" if index == 2 else "领取一瓶%s，魂针留在库存" % DATA[index][1]) + "。入场消耗一份，本局自动反复施放。"
	confirm.text = "带上%s    →" % DATA[index][1]

func _input(event):
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT and town.town_dialogue_click_guarded():
		get_viewport().set_input_as_handled()
		return
	if event is InputEventKey and event.pressed and not event.echo:
		get_viewport().set_input_as_handled()
		match event.keycode:
			KEY_1, KEY_2, KEY_3: select(event.keycode - KEY_1)
			KEY_LEFT, KEY_A: select((selected+2)%3)
			KEY_RIGHT, KEY_D: select((selected+1)%3)
			KEY_ENTER, KEY_KP_ENTER: accept()

func accept():
	if busy:
		return
	busy = true
	var profile = town.profile_store
	var id: String = DATA[selected][0]
	if not grant(profile, id):
		footer.text = "保存失败，药品尚未领取，请再试一次。"
		busy = false
		return
	confirm.text = "已备好  ·  %s" % DATA[selected][1]
	await get_tree().create_timer(0.28).timeout
	get_tree().paused = false
	town.show_town_notice("已装备%s" % DATA[selected][1],2.0)
	queue_free()

static func grant(profile, id: String) -> bool:
	if profile.save.has_section_key("trial","starter"):
		return true
	var before: Dictionary = profile.snapshot()
	var stock: Dictionary = profile.quality_skill_stock()
	if id != "sk_soul_needle" or not stock.has(id):
		stock[id] = int(stock.get(id,0)) + 1
	profile.save.set_value("quality_skills","stock",stock)
	profile.save.set_value("quality_skills","loadout",[id])
	profile.save.set_value("trial","starter",id)
	if profile.save_profile():
		return true
	profile.restore(before)
	return false

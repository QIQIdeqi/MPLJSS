extends CanvasLayer

const ICONS = preload("res://scripts/hd2d/spell_icons.gd")
const SKILLS := preload("res://scripts/skills/quality_skill_catalog.gd")
const WORKSHOP := preload("res://scripts/alchemy/workshop_talents.gd")
const UI := preload("res://scripts/hd2d/regions/entry_folio.gd")
const F := UI.F
const STYLE := preload("res://scripts/hd2d/town_style.gd")
const SIZE := STYLE.SPACE
const CARD := Vector2(238, 314)
const ROW_Y := 233.0
var options := SKILLS.STARTERS.keys()
var town
var cards: Array[Button] = []
var selected := -1
var footer: Label
var confirm: Button
var busy := false
var _reveal: Tween
var _panel := Control.new()
var _lifts: Array[Tween] = []


func _ready():
	name = "StarterChoice"
	town = get_parent()
	layer = 89
	process_mode = Node.PROCESS_MODE_ALWAYS
	get_tree().paused = true
	var dim := ColorRect.new()
	F.veil(dim)
	add_child(dim)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	UI.put(dim, _panel, Rect2(Vector2.ZERO, SIZE))
	_panel.theme = F.theme()
	_panel.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_panel.draw.connect(_draw_panel)
	dim.resized.connect(_fit.bind(dim))
	_fit(dim)
	UI.label(_panel, Rect2(0, 68, SIZE.x, 34), "妈妈留下的药", 16, STYLE.GOLD, true)
	for i in options.size():
		_add_card(i, options[i])
	footer = UI.label(_panel, Rect2(0, 176, SIZE.x, 38), "", 16, STYLE.SOFT, true)
	confirm = UI.button(_panel, Rect2(533, 584, 214, 52))
	F.action(confirm, true, 20)
	confirm.name = "Confirm"
	confirm.focus_mode = Control.FOCUS_NONE
	confirm.pressed.connect(accept)
	select(0)
	dim.modulate.a = 0
	_reveal = create_tween()
	_reveal.tween_property(dim, "modulate:a", 1.0, 0.22)


func _fit(dim: Control) -> void:
	STYLE.fit(_panel, dim.size)


func _draw_panel() -> void:
	STYLE.title(_panel, "出门采药，带哪一瓶防身？", 640, 144)
	for x: int in [389, 640, 891]:
		STYLE.rail(_panel, x, 250.0, 516.0)
	F.keys(_panel, ["1–4|选择药剂", "← →|切换", "Enter|确认携带"])


func _add_card(i: int, id: String) -> void:
	var family := SKILLS.family(id)
	var accent: Color = UI.FAMILY_COLORS[UI.FAMILIES.find(family)]
	var info: Dictionary = SKILLS.STARTERS[id]
	var b := UI.button(_panel, Rect2(Vector2(144 + i * 251, ROW_Y), CARD))
	b.name = id
	b.focus_mode = Control.FOCUS_NONE
	b.draw.connect(_draw_card.bind(b, i))
	b.mouse_entered.connect(select.bind(i))
	b.pressed.connect(select.bind(i))
	cards.append(b)
	_lifts.append(null)
	var bottle := TextureRect.new()
	bottle.texture = ICONS.flask(id)
	bottle.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	bottle.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	bottle.mouse_filter = Control.MOUSE_FILTER_IGNORE
	UI.put(b, bottle, Rect2(61, 62, 116, 116))
	UI.label(b, Rect2(0, 0, CARD.x, 31), SKILLS.FAMILY_NAMES[family], 16, accent, true)
	UI.label(b, Rect2(0, 215, CARD.x, 39), SKILLS.title(id), 23, STYLE.IVORY, true)
	UI.label(b, Rect2(0, 258, CARD.x, 28), info.style, 16, STYLE.SOFT, true)
	b.tooltip_text = info.tip
	bottle.modulate.a = 0.0
	var appear := bottle.create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	appear.tween_interval(i * 0.045)
	appear.tween_property(bottle, "modulate:a", 1.0, 0.18)
	appear.parallel().tween_property(bottle, "position:y", 62.0, 0.23).from(72.0)


func _draw_card(b: Button, index: int) -> void:
	var active := selected == index
	var family := SKILLS.family(options[index])
	var color: Color = UI.FAMILY_COLORS[UI.FAMILIES.find(family)]
	var center := Vector2(CARD.x * 0.5, 120)
	if active:
		b.draw_rect(Rect2(Vector2.ZERO, b.size), Color("#e8a0260b"))
		b.draw_line(Vector2(27, 305), Vector2(211, 305), STYLE.LINE)
		F.diamond(b, Vector2(119, 305), 3, STYLE.GOLD)
	for n in 12:
		b.draw_circle(center, 20 + 5 * n, Color(color, 0.027 if active else 0.014))
	STYLE.ring(b, center, 83, STYLE.GOLD if active else F.MUTED, active)


func select(index: int):
	if busy or selected == index:
		return
	var previous := selected
	selected = index
	for i in [previous, selected]:
		if i < 0:
			continue
		if _lifts[i]:
			_lifts[i].kill()
		cards[i].queue_redraw()
		_lifts[i] = cards[i].create_tween().set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		_lifts[i].tween_property(cards[i], "position:y", ROW_Y - 8 if i == selected else ROW_Y, 0.13)
	footer.text = "四选一，确认后自动装备。出发时消耗一瓶。"
	confirm.text = "带上%s" % SKILLS.title(options[index])


func _input(event):
	# A cold frame may use up the dialogue guard before this panel has
	# appeared. Ignore a carried-over click until the existing reveal ends.
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT \
			and (_reveal.is_running() or town.town_dialogue_click_guarded()):
		get_viewport().set_input_as_handled()
		return
	if event is InputEventKey and event.pressed and not event.echo:
		get_viewport().set_input_as_handled()
		match event.keycode:
			KEY_1, KEY_2, KEY_3, KEY_4: select(event.keycode - KEY_1)
			KEY_LEFT, KEY_A: select(posmod(selected-1, options.size()))
			KEY_RIGHT, KEY_D: select((selected+1)%options.size())
			KEY_ENTER, KEY_KP_ENTER: accept()

func accept():
	if busy:
		return
	busy = true
	var profile = town.profile_store
	var id: String = options[selected]
	if not grant(profile, id):
		footer.text = "保存失败，药品尚未领取，请再试一次。"
		busy = false
		return
	confirm.text = "已备好  ·  %s" % SKILLS.title(id)
	await get_tree().create_timer(0.28).timeout
	get_tree().paused = false
	town.show_town_notice("已装备%s" % SKILLS.title(id),2.0)
	queue_free()

static func grant(profile, id: String) -> bool:
	if not SKILLS.STARTERS.has(id):
		return false
	if profile.save.has_section_key("trial","starter"):
		return profile.save.get_value("trial", "starter") == id
	var before: Dictionary = profile.snapshot()
	var stock: Dictionary = profile.quality_skill_stock()
	var ledger := WORKSHOP.state(profile)
	var gifted: Dictionary = ledger.get("gifted", {})
	# 未选药的旧档可能已经获赠魂针。复用旧赠品，保留自己炼制的库存。
	if id != "sk_soul_needle" or not stock.has(id) or int(gifted.get(id, 0)) == 0:
		stock[id] = int(stock.get(id,0)) + 1
		gifted[id] = int(gifted.get(id, 0)) + 1
		ledger.gifted = gifted
		WORKSHOP.put(profile, ledger)
	profile.save.set_value("quality_skills","stock",stock)
	profile.save.set_value("quality_skills","loadout",[id])
	profile.save.set_value("trial","starter",id)
	if profile.save_profile():
		return true
	profile.restore(before)
	return false

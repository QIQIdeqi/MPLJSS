extends CanvasLayer

const ICONS = preload("res://scripts/hd2d/spell_icons.gd")
const SKILLS := preload("res://scripts/skills/quality_skill_catalog.gd")
const WORKSHOP := preload("res://scripts/alchemy/workshop_talents.gd")
const UI := preload("res://scripts/hd2d/regions/entry_folio.gd")
const F := UI.F
const ART := preload("res://scripts/hd2d/skill_folio.gd")
const SIZE := Vector2(1024, 528)
const CARD := Vector2(228, 278)
const ROW_Y := 128.0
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
	_panel.pivot_offset = SIZE * 0.5
	_panel.draw.connect(_draw_panel)
	dim.resized.connect(_fit.bind(dim))
	_fit(dim)
	UI.label(_panel, Rect2(0, 17, SIZE.x, 34), "妈妈留下的药", 18, F.GOLD, true)
	var title := UI.label(_panel, Rect2(0, 47, SIZE.x, 53), "出门采药，带哪一瓶防身？", 32, F.PAPER, true)
	title.add_theme_font_override("font", F.display_font())
	for i in options.size():
		_add_card(i, options[i])
	footer = UI.label(_panel, Rect2(38, 439, 661, 32), "", 18, F.PAPER)
	UI.label(_panel, Rect2(38, 473, 661, 28), "1 / 2 / 3 / 4  选药      ·      ← →  切换      ·      回车  确认", 15, F.MUTED)
	confirm = UI.action(_panel, Rect2(715, 443, 272, 56), "", true, 21)
	confirm.name = "Confirm"
	confirm.focus_mode = Control.FOCUS_NONE
	confirm.pressed.connect(accept)
	select(0)
	dim.modulate.a = 0
	_reveal = create_tween()
	_reveal.tween_property(dim, "modulate:a", 1.0, 0.22)


func _fit(dim: Control) -> void:
	var usable := dim.size - Vector2(32, 32)
	_panel.scale = Vector2.ONE * clampf(minf(usable.x / SIZE.x, usable.y / SIZE.y), 0.1, 1.0)
	_panel.position = ((dim.size - SIZE) * 0.5).round()


func _draw_panel() -> void:
	UI.frame(_panel, Rect2(Vector2.ZERO, SIZE))
	var center := Vector2(SIZE.x * 0.5, 34)
	for direction in [Vector2.LEFT, Vector2.RIGHT]:
		F.diamond(_panel, center + direction * 80, 4, F.GOLD)
		_panel.draw_line(center + direction * 89, center + direction * 176, F.LINE, 1)
	_panel.draw_line(Vector2(32, 426), Vector2(SIZE.x - 32, 426), F.EDGE)
	F.diamond(_panel, Vector2(center.x, 426), 4, F.BRASS)


func _add_card(i: int, id: String) -> void:
	var family := SKILLS.family(id)
	var accent: Color = UI.FAMILY_COLORS[UI.FAMILIES.find(family)]
	var info: Dictionary = SKILLS.STARTERS[id]
	var b := UI.button(_panel, Rect2(Vector2(32 + i * (CARD.x + 16), ROW_Y), CARD))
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
	UI.put(b, bottle, Rect2(57, 15, 114, 114))
	UI.label(b, Rect2(0, 131, CARD.x, 39), SKILLS.title(id), 25, F.PAPER, true)
	UI.label(b, Rect2(0, 171, CARD.x, 28), SKILLS.FAMILY_NAMES[family] + " · " + info.style, 17, accent, true)
	UI.label(b, Rect2(4, 208, CARD.x - 8, 56), info.tip, 16, F.MUTED, true)
	bottle.modulate.a = 0.0
	var appear := bottle.create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	appear.tween_interval(i * 0.045)
	appear.tween_property(bottle, "modulate:a", 1.0, 0.18)
	appear.parallel().tween_property(bottle, "position:y", 15.0, 0.23).from(25.0)


func _draw_card(b: Button, index: int) -> void:
	var active := selected == index
	var rect := Rect2(Vector2.ZERO, b.size)
	if active:
		UI.plate(b, rect.grow(3), F.DEEP, F.DEEP, F.BRASS, 12)
	UI.plate(b, rect, Color("75441f") if active else F.COPPER, F.INK, F.HONEY if active else F.LINE, 10, 1.6)
	ART.draw_dial(b, Vector2(CARD.x * 0.5, 72), 51)
	UI.plate(b, Rect2(12, 12, 28, 28), F.INK, F.DEEP, F.GOLD if active else F.LINE, 5)
	UI.text(b, Vector2(26, 26), str(index + 1), 16, F.HONEY if active else F.MUTED)
	if active:
		var at := Vector2(CARD.x - 27, 26)
		F.diamond(b, at, 14, F.HONEY)
		b.draw_polyline(PackedVector2Array([at + Vector2(-6,0), at + Vector2(-2,4), at + Vector2(6,-5)]), F.DEEP, 2.5, true)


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
	footer.text = "四选一，确认后自动装备。出发时消耗一瓶，整局自动施放。"
	confirm.text = "带上%s    ›" % SKILLS.title(options[index])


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

extends RefCounted
## One marker per quick point, drawn on the existing HUD canvas. No input or timers.
const EVENT_ICON := preload("res://art/ui/wilds_atlas/event_interact.png")
const LIGHT := preload("res://ui/combat/apothecary_light.gd")
const DARK := Color("#281810")
const BRASS := Color("#d9ad63")
const MINT := Color("#8bffdc")
const IVORY := Color("#fff1ba")

var state := "hidden"
var icon_rect := Rect2()
var card_rect := Rect2()
var _reserved: Array[Rect2] = []
var _screen := Rect2()
var _top := Vector2.ZERO

func clear() -> void:
	state = "hidden"
	icon_rect = Rect2()
	card_rect = Rect2()
	_reserved.clear()

func _fits(rect: Rect2) -> bool:
	if not _screen.encloses(rect):
		return false
	for other in _reserved:
		if other.intersects(rect):
			return false
	return true

func place(hud: Control, at: Vector2, top: Vector2, hero: Vector2, nearby: bool) -> bool:
	_screen = hud.get_viewport_rect().grow(-8.0)
	if not _screen.has_point(at):
		return false
	_top = top
	_reserved.append(hud.traveler_rect().grow(5))
	for path in ["Right/MapFrame", "Right/ControlsLegend/ControlsFrame", "Boss"]:
		var panel: Control = hud.get_node(path)
		if panel.is_visible_in_tree():
			_reserved.append(panel.get_global_rect().grow(5))
	var guide := hud.get_node_or_null("/root/TrialGuide")
	if guide and guide.card.is_visible_in_tree():
		_reserved.append(guide.card.get_global_rect().grow(6))
	var notice: Label = hud.get_node("Notice/Text")
	if notice.is_visible_in_tree() and not notice.text.is_empty():
		_reserved.append(notice.get_global_rect().grow(4))
	var footer := hud.get_node_or_null("ApothecaryHUD/Footer") as Control
	if footer and footer.is_visible_in_tree():
		_reserved.append(footer.get_global_rect().grow_side(SIDE_TOP, 22))
		var hint := footer.get_node("StarterHint") as Label
		if hint.is_visible_in_tree():
			_reserved.append(hint.get_global_rect().grow(4))
	if not nearby:
		for rect in _reserved:
			if rect.has_point(at):
				return false
	_reserved.append(Rect2(hero - Vector2(32, 92), Vector2(64, 120)))
	var anchor := top + Vector2.UP * 37.0
	for offset in [Vector2.ZERO, Vector2(0,-43), Vector2(68,10), Vector2(-68,10), Vector2(88,60), Vector2(-88,60)]:
		var center: Vector2 = (anchor + offset).round()
		if _fits(Rect2(center - Vector2(27,27), Vector2(54,54))):
			icon_rect = Rect2(center - Vector2(20,20), Vector2(40,40))
			_reserved.append(icon_rect.grow(8))
			break
	return true

## Prefer the original lower card, then try the sides or above the point.
func place_card(size: Vector2, at: Vector2, hero: Vector2, ground: Rect2) -> Rect2:
	var pot := Rect2(at - Vector2(61,0), Vector2(122,36)).expand(_top)
	if state == "charging":
		pot = pot.merge(ground.grow(4))
	_reserved.append(pot)
	var x := at.x - size.x * 0.5
	var below := maxf(ground.end.y + 14, hero.y + 112)
	var above := minf(_top.y - 74, hero.y - 102) - size.y
	var positions := [Vector2(x, below), Vector2(x, ground.end.y + 6), Vector2(x, above)]
	for side in [maxf(pot.end.x, hero.x + 32) + 8, minf(pot.position.x, hero.x - 32) - size.x - 8]:
		positions.append(Vector2(side, at.y - size.y * 0.5))
	for area in _reserved:
		positions.append(Vector2(x, area.position.y - size.y - 4))
		positions.append(Vector2(x, area.end.y + 4))
	for pos: Vector2 in positions:
		var candidate := Rect2(pos.clamp(_screen.position, _screen.end - size), size)
		if _fits(candidate):
			card_rect = candidate
			return card_rect
	# Preserve the transaction text even if other HUD elements fill the window.
	card_rect = Rect2(Vector2(x, below).clamp(_screen.position, _screen.end - size), size)
	return card_rect

func draw(view: CanvasItem, mode: String, progress: float, result: Texture2D = null) -> void:
	if not icon_rect.has_area():
		return
	state = mode
	var center := icon_rect.get_center()
	var edge := BRASS
	var tint := Color.WHITE
	match state:
		"result", "reveal":
			edge = IVORY
		"wait":
			edge = Color("#e8b467")
			tint = Color("#b1a38c")
		"charging":
			edge = MINT
		"short":
			edge = Color("#d49162")
			tint = Color("#a9b5a8")
	var pulse := 0.86 + 0.14 * sin(Time.get_ticks_msec() * 0.004)
	LIGHT.halo(view, center, 31, Color(edge, 0.32 * pulse))
	var tip := center + center.direction_to(_top) * 20
	LIGHT.diamond(view, tip, 6, DARK)
	LIGHT.diamond(view, tip, 4, edge)
	view.draw_circle(center, 19, DARK, true, -1, true)
	view.draw_circle(center, 17, edge, false, 1.6, true)
	view.draw_circle(center, 14.5, Color("#563a24"), false, 1, true)
	view.draw_texture_rect(result if result else EVENT_ICON, Rect2(center - Vector2(14,14), Vector2(28,28)), false, tint)
	if state == "charging" or state == "reveal":
		var end := -PI / 2 + TAU * clampf(progress, 0, 1)
		view.draw_arc(center, 17, -PI / 2, end, 64, IVORY if state == "charging" else MINT, 3.5, true)
	elif state == "short" or state == "wait":
		var inset := center + Vector2(12,11)
		view.draw_circle(inset, 7, DARK, true, -1, true)
		view.draw_circle(inset, 6, edge, false, 1.3, true)
		if state == "short":
			view.draw_rect(Rect2(inset - Vector2(3,1), Vector2(6,2)), IVORY)
		else:
			for x in [-3,1]:
				view.draw_rect(Rect2(inset + Vector2(x,-3), Vector2(2,6)), IVORY)
	else:
		LIGHT.star(view, center + Vector2(12,-12), 5 * pulse, IVORY)

@tool
extends RefCounted
## Common brass accents for the combat instruments, skill rack and flask.
static var _glow: GradientTexture2D
const STONE_KEYS := preload("res://scripts/hd2d/rune_icons.gd").ORDER
const STONE_MINI := preload("res://art/ui/combat/rune_draft/mini.png")

## Reward order can change independently of the six-column engraving sheet.
static func rune_mark(view: CanvasItem, key: String, p: Vector2, width: float, tint: Color) -> void:
	if key == "kill_chain":
		chain_cut(view,p,width,Color("#ffe8b9") * tint)
		return
	var at := STONE_KEYS.find(key)
	if at < 0 or at >= 30:
		return
	var cell := Rect2((at%6)*90,floori(at/6.0)*90,90,90)
	var bounds := Rect2(p-Vector2.ONE*width*.5,Vector2.ONE*width)
	view.draw_texture_rect_region(STONE_MINI,bounds,cell,tint)

static func chain_cut(view: CanvasItem, p: Vector2, width: float, tint: Color, edge := 0.0) -> void:
	var r := width*.344
	var weight := maxf(1.5,width*.093+edge)
	for side: int in [-1,1]:
		var angle := PI if side == -1 else 0.0
		view.draw_arc(p,r,angle+PI+.22,angle+TAU-.45,22,tint,weight,true)
		var tip := p + Vector2(.9,-.435)*r*side
		view.draw_polyline(PackedVector2Array([tip+Vector2(-.66,.08)*r*side,tip,tip+Vector2(-.08,-.66)*r*side]),tint,weight,true)
	star(view,p,r*.58+edge*.5,tint)

## The rack uses a PanelContainer. The draft paints the same popover without
## adding a Control that could intercept a drag or change its destination.
static func tip_box() -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = Color("#24150ffb")
	box.border_color = Color("#c29e60")
	box.set_border_width_all(1)
	box.set_corner_radius_all(8)
	box.corner_detail = 1
	box.shadow_color = Color("#190b059a")
	box.shadow_size = 9
	box.content_margin_left = 17
	box.content_margin_right = 17
	box.content_margin_top = 13
	box.content_margin_bottom = 14
	return box

static func tip_trim(view: CanvasItem, rect: Rect2, accent: Color) -> void:
	var s := rect.size
	var p := rect.position
	view.draw_rect(rect.grow(-4),Color("#99815a55"),false,1.0)
	view.draw_line(p+Vector2(s.x*.28,1),p+Vector2(s.x*.72,1),accent,1.3,true)
	diamond(view,p+Vector2(s.x*.5,1),3.6,accent)
	for x in [7.0,s.x-7]:
		for y in [7.0,s.y-7]:
			diamond(view,p+Vector2(x,y),1.7,Color("#ffdfa0"))

static func diamond(view: CanvasItem, p: Vector2, r: float, tint: Color) -> void:
	if r <= 0.05 or tint.a <= 0.0:
		return
	var x := Vector2(r,0)
	var y := Vector2(0,r * 1.22)
	view.draw_colored_polygon(PackedVector2Array([p-y, p+x, p+y, p-x]), tint)

static func star(view: CanvasItem, p: Vector2, radius: float, tint: Color, angle := 0.0) -> void:
	if radius <= 0.05 or tint.a <= 0.0:
		return
	var points := PackedVector2Array()
	for j in 8:
		var offset := Vector2.from_angle(j * TAU / 8.0) * Vector2(0.78,1.0)
		points.append(p + offset.rotated(angle) * (radius if j % 2 == 0 else radius * 0.24))
	view.draw_colored_polygon(points, tint)

static func halo(view: CanvasItem, p: Vector2, radius: float, tint: Color) -> void:
	if radius <= 0.05 or tint.a <= 0.0:
		return
	if _glow == null:
		var gradient := Gradient.new()
		gradient.colors = PackedColorArray([Color.WHITE, Color(1,1,1,0)])
		_glow = GradientTexture2D.new()
		_glow.width = 128
		_glow.height = 128
		_glow.fill = GradientTexture2D.FILL_RADIAL
		_glow.fill_from = Vector2(0.5,0.5)
		_glow.fill_to = Vector2(1.0,0.5)
		_glow.gradient = gradient
	var corner := Vector2.ONE * radius
	view.draw_texture_rect(_glow, Rect2(p - corner, corner * 2.0), false, tint)

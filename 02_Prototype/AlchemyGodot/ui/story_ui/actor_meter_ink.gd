extends RefCounted
## Geometry in HUD pixels, relative to the player's projected feet.
const WIDTH := 72.0
const HEIGHT := 6.0
const HEALTH_Y := 10.0
const TRIM := 2.0
const DASH_Y := HEALTH_Y + 12.0
const DASH_HEIGHT := 2.0
const DASH_INK := Color("#172c27")
const TEAL := Color("#94e1c9")
# The village uses a separate temporary brass arc.
const INK := Color("#282119")
const EDGE := Color("#baa169")

static func dash_slot(at: Vector2, slot: int, capacity: int) -> Rect2:
	var width := minf(WIDTH, 40.0 + 6.0 * (capacity - 1))
	var x := at.x - width * 0.5
	var step := (width + 2.0) / capacity
	var start := roundf(x + step * slot)
	return Rect2(start, at.y, roundf(x + step * (slot + 1)) - 2.0 - start, DASH_HEIGHT)

static func _line(view: CanvasItem, a: Vector2, b: Vector2, ink: Color, width: float) -> void:
	view.draw_line(a, b, ink, width)
	for cap in [a, b]:
		# Leave room for the AA fringe without losing the tiny progress cap.
		view.draw_circle(cap, maxf(0.8, (width - 1.0) * 0.5), ink, true, -1.0, true)

static func draw_dash(view: CanvasItem, at: Vector2, cells: PackedFloat32Array, flash: PackedFloat32Array) -> void:
	var first := dash_slot(at, 0, cells.size())
	var last := dash_slot(at, cells.size() - 1, cells.size())
	var mid := at.y + DASH_HEIGHT * 0.5
	_line(view, Vector2(first.position.x, mid), Vector2(last.end.x, mid), DASH_INK, 4.0)
	for i in cells.size():
		var bar := dash_slot(at, i, cells.size())
		if i > 0:
			view.draw_rect(Rect2(bar.position.x - 2.0, mid - 2.0, 2, 4), Color("#111613"))
		if cells[i] <= 0.0:
			continue
		var a := Vector2(bar.position.x, mid)
		var b := a + Vector2.RIGHT * (bar.size.x * cells[i])
		var tint := TEAL.lerp(Color("#e2fff0"), flash[i] * 0.65)
		if cells.size() == 1:
			_line(view, a, b, tint, DASH_HEIGHT)
		else:
			view.draw_line(a, b, tint, DASH_HEIGHT)

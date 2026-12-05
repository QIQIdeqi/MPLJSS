extends RefCounted
## Shared flat, brass-edged player meters. Only the fill colors distinguish
## health from stamina; the tray and stamped two-tone fill are identical.

const HEIGHT := 7.0
const HEALTH_Y := 9.0
const STAMINA_CENTER_Y := 28.0
const TRIM := 2.0
const INK := Color("#282119")
const EDGE := Color("#baa169")

static func draw_cell(target: CanvasItem, slot: Rect2, fraction: float, opacity: float,
		shade: Color, highlight: Color, edge: Color = EDGE,
		trail_fraction: float = 0.0, trail_color: Color = Color.TRANSPARENT) -> void:
	target.draw_rect(slot.grow(TRIM), Color(INK, opacity * 0.84))
	target.draw_rect(slot.grow(1.0), Color(edge, opacity * 0.83), false, 1.0)
	target.draw_rect(slot, Color(INK, opacity * 0.92))
	var trail_width := slot.size.x * clampf(trail_fraction, 0.0, 1.0)
	if trail_width > 0.0 and trail_color.a > 0.0:
		target.draw_rect(Rect2(slot.position, Vector2(trail_width, slot.size.y)), Color(trail_color, trail_color.a * opacity))
	var fill_width := slot.size.x * clampf(fraction, 0.0, 1.0)
	if fill_width > 0.0:
		var fill := Rect2(slot.position, Vector2(fill_width, slot.size.y))
		target.draw_rect(fill, Color(shade, opacity))
		target.draw_rect(Rect2(fill.position, Vector2(fill_width, 2.0)), Color(highlight, opacity))

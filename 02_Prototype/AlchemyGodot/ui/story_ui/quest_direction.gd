extends Control
## Screen-space pointer in a circle around the player's visual center. The presenter owns
## targeting, hide/show and opacity policy; this node only draws the arrow.

const MARK := preload("res://ui/story_ui/quest_direction.svg")
const MARK_SIZE := Vector2(27.5, 17.57)
const DEFAULT_RADIUS := 47.0
const LANE_SPACING := 31.0
enum Lane { QUEST, BOSS_GATE, WORLD_EVENT }
var marker_texture: Texture2D = MARK

static func lane_radius(lane: int, base := DEFAULT_RADIUS) -> float:
	return base + float(maxi(0, lane)) * LANE_SPACING

var _arrow_point := Vector2.ZERO
var _arrow_angle := 0.0
var _alpha := 0.0

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	focus_mode = Control.FOCUS_NONE
	visible = _alpha > 0.0

## center and target share logical viewport/UI coordinates. The caller may
## construct target as center + the projected ground direction. Radius is
## supplied in screen pixels to keep this ring outside the actual sprite.
func present(center: Vector2, target: Vector2, opacity: float, radius: float = DEFAULT_RADIUS) -> void:
	if not center.is_finite() or not target.is_finite() or not is_finite(opacity) or not is_finite(radius):
		_hide_arrow()
		return
	var displacement := target - center
	var opacity_value := clampf(opacity, 0.0, 1.0)
	if opacity_value <= 0.0 or radius <= 0.0 or not displacement.is_finite() or displacement.length_squared() <= 0.01:
		_hide_arrow()
		return
	var radial := displacement.normalized()
	var point := center + radial * radius
	var angle := radial.angle()
	if visible and _arrow_point.is_equal_approx(point) and is_equal_approx(_arrow_angle, angle) and is_equal_approx(_alpha, opacity_value):
		return
	_arrow_point = point
	_arrow_angle = angle
	_alpha = opacity_value
	visible = true
	queue_redraw()

func _hide_arrow() -> void:
	_alpha = 0.0
	hide()

func _draw() -> void:
	if _alpha <= 0.0:
		return
	# Draw the flat mark at native HUD scale. Its tip and radial position
	# share the same angle; camera, distance and lighting cannot change size.
	draw_set_transform(_arrow_point, _arrow_angle)
	draw_texture_rect(marker_texture, Rect2(-MARK_SIZE * 0.5, MARK_SIZE), false, Color(1.0, 1.0, 1.0, _alpha))
	draw_set_transform(Vector2.ZERO)

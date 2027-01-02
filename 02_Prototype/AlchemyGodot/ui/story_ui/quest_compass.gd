extends Control
## Fixed bearing in a task row. The presenter supplies projected ground direction
## and world distance separately so zoom and perspective never scale the number.
const POINTER := preload("res://ui/story_ui/quest_direction.gd")
const FOLIO := preload("res://scripts/hd2d/folio.gd")
const TURN_RATE := 20.0
const HEIGHT := 24.0
const NUMBER_X := 28.0
var arrow := TextureRect.new()
var distance := Label.new()
var _goal := 0.0

func _init() -> void:
	name = "TaskCompass"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	arrow.name = "Arrow"
	arrow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	arrow.texture = POINTER.MARK
	arrow.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	arrow.size = Vector2(25,16)
	arrow.pivot_offset = arrow.size * 0.5
	arrow.position = Vector2(0,4)
	add_child(arrow)
	distance.name = "Distance"
	distance.mouse_filter = Control.MOUSE_FILTER_IGNORE
	distance.add_theme_font_size_override("font_size",18)
	distance.add_theme_color_override("font_color",FOLIO.HONEY)
	distance.add_theme_constant_override("outline_size",3)
	distance.add_theme_color_override("font_outline_color",Color("#251a12be"))
	add_child(distance)
	dismiss()

static func format_distance(meters: float) -> String:
	if not is_finite(meters) or meters <= 0.0:
		return ""
	var tenths := maxi(1, roundi(meters * 10.0))
	return "%d m" % (tenths / 10) if tenths % 10 == 0 else "%.1f m" % (tenths * 0.1)

func present(bearing: Vector2, meters: float) -> void:
	var caption := format_distance(meters)
	if caption.is_empty() or not bearing.is_finite() or bearing.is_zero_approx():
		dismiss()
		return
	_goal = bearing.angle()
	if not visible:
		arrow.rotation = _goal
	if distance.text != caption:
		distance.text = caption
		distance.reset_size()
		distance.position = Vector2(NUMBER_X, roundf((HEIGHT - distance.size.y) * 0.5))
		size = Vector2(NUMBER_X + distance.size.x, HEIGHT)
	show()
	set_process(not is_equal_approx(arrow.rotation, _goal))

func dismiss() -> void:
	hide()
	set_process(false)

func _process(delta: float) -> void:
	var turn := angle_difference(arrow.rotation, _goal)
	if absf(turn) < 0.001:
		arrow.rotation = _goal
		set_process(false)
	else:
		arrow.rotation += turn * (1.0 - exp(-TURN_RATE * delta))

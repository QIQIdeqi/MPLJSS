extends ProgressBar
## Range.value always tracks the real combat HP; the fill and brief lost-HP
## trace are presentation only and never alter damage, healing, or hit tests.

const METER := preload("res://ui/story_ui/actor_meter_ink.gd")
const SHADE := Color("#ad3e38")
const LIGHT := Color("#fa937f")
const TRAIL := Color("#f1a07f")
const LOW_EDGE := Color("#e09a72")
const DAMAGE_SECONDS := 0.12
const HEAL_SECONDS := 0.17
const TRAIL_HOLD_SECONDS := 0.10
const TRAIL_FADE_SECONDS := 0.29

var shown_ratio := 0.0
var damage_trail_ratio := 0.0
var damage_trail_alpha := 0.0
var _target := 0.0
var _from := 0.0
var _age := 0.0
var _duration := 0.0
var _hit_age := INF
var _initialized := false

func present(at: Vector2, hp: float, can_show: bool, delta: float) -> void:
	value = clampf(hp, min_value, max_value)
	var ratio := clampf((value - min_value) / maxf(0.01, max_value - min_value), 0.0, 1.0)
	visible = can_show and at.is_finite()
	if visible:
		position = (at + Vector2(-size.x * 0.5, METER.HEALTH_Y)).round()
	if not _initialized or not visible:
		_initialized = visible
		_target = ratio
		_from = ratio
		_age = 0.0
		_duration = 0.0
		shown_ratio = ratio
		damage_trail_ratio = ratio
		damage_trail_alpha = 0.0
		_hit_age = INF
		if visible:
			queue_redraw()
		return
	if not is_equal_approx(ratio, _target):
		if ratio < _target:
			damage_trail_ratio = maxf(_target, damage_trail_ratio if damage_trail_alpha > 0.0 else 0.0)
			_hit_age = 0.0
			_duration = DAMAGE_SECONDS
		else:
			damage_trail_ratio = ratio
			_hit_age = INF
			_duration = HEAL_SECONDS
		_from = shown_ratio
		_target = ratio
		_age = 0.0
	var seconds := maxf(0.0, delta)
	_age += seconds
	_hit_age += seconds
	var t := 1.0 if _duration <= 0.0 else clampf(_age / _duration, 0.0, 1.0)
	shown_ratio = lerpf(_from, _target, 1.0 - pow(1.0 - t, 2.0))
	damage_trail_alpha = 0.66 * (1.0 - smoothstep(TRAIL_HOLD_SECONDS, TRAIL_HOLD_SECONDS + TRAIL_FADE_SECONDS, _hit_age))
	queue_redraw()

func _draw() -> void:
	var low := 1.0 - smoothstep(0.12, 0.32, _target)
	METER.draw_cell(self, Rect2(Vector2.ZERO, size), shown_ratio, 1.0, SHADE, LIGHT,
		METER.EDGE.lerp(LOW_EDGE, low), damage_trail_ratio, Color(TRAIL, damage_trail_alpha))

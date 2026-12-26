extends Control
## Projected object anchor on the Interface canvas, below HUD and modals.
const WORLD_UI_Z := -1
const INK := Color("#26271f")
const EDGE := Color("#af9464")
const GOLD := Color("#eacc86")
const PAPER := Color("#fff2d5")
const TRACK := Color("#171a17")
const PANEL_SIZE := Vector2(128.0, 23.0)
const TARGET_GAP := 17.0
var runtime: RefCounted
var _last_fraction := -1.0
var _time_left := -1.0
var _skin: StyleBoxFlat
var channel_rect := Rect2()
var target_marker := Vector2.INF

func _ready() -> void:
	name = "WorldEventChannel"
	z_index = WORLD_UI_Z
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	process_priority = 21
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_skin = StyleBoxFlat.new()
	_skin.bg_color = Color(INK, 0.94)
	_skin.border_color = Color(EDGE, 0.82)
	_skin.set_border_width_all(1)
	_skin.set_corner_radius_all(4)
	_skin.shadow_color = Color(0.06, 0.07, 0.05, 0.48)
	_skin.shadow_size = 2
	_skin.shadow_offset = Vector2(0, 1)
	hide()

func _process(_delta: float) -> void:
	var field: Node2D = runtime.field
	channel_rect = Rect2()
	target_marker = Vector2.INF
	var point: Vector2 = runtime.interaction_point()
	if not point.is_finite() or not field.stage_active or field.ended or field.player.dead:
		hide()
		return
	target_marker = runtime.view.channel_marker(point)
	channel_rect = fixed_above(target_marker)
	var completed: float = runtime.interaction.elapsed
	var seconds: float = runtime.channel_seconds()
	_last_fraction = clampf(completed / seconds, 0.0, 1.0)
	_time_left = maxf(0.0, seconds - completed)
	# The bar remains active during knockback, camera motion and pause. If
	# the world anchor leaves frame it clips normally, with no screen pin.
	show()
	queue_redraw()

static func fixed_above(anchor: Vector2) -> Rect2:
	if not anchor.is_finite():
		return Rect2()
	return Rect2((anchor - Vector2(PANEL_SIZE.x * 0.5, TARGET_GAP + PANEL_SIZE.y)).round(), PANEL_SIZE)

func _draw() -> void:
	if not channel_rect.has_area() or _last_fraction < 0.0:
		return
	var at := channel_rect.position
	draw_style_box(_skin, channel_rect)
	var bar := Rect2(at + Vector2(8.0, 9.0), Vector2(71.0, 5.0))
	draw_rect(bar.grow(1.0), Color(EDGE, 0.55))
	draw_rect(bar, TRACK)
	if _last_fraction > 0.0:
		var tint:=Color("ffba62") if runtime.hot_recovery() else GOLD
		if runtime.assay.get("site")=="seep":
			tint=Color("ff9e45") if runtime.assay.action=="haste" else Color("66ece0")
		draw_rect(Rect2(bar.position, Vector2(bar.size.x * _last_fraction, 5.0)), tint)
	var time_copy := "%.1f 秒" % (ceilf(_time_left * 10.0 - 0.0001) * 0.1)
	draw_string(ThemeDB.fallback_font, at + Vector2(83.0, 16.0), time_copy, HORIZONTAL_ALIGNMENT_RIGHT, 39.0, 12, PAPER)

@tool
extends Button

const PLATE := preload("res://ui/story_ui/interaction_plate.gd")
## The only prompt is the currently actionable object. Pointer and F share the
## author's original action; this UI does not resolve story targets itself.
const EDGE := Color("#aa9168")
const PAPER := Color("#f5e8c9")
var action_view := PLATE.new()
var icon_view: TextureRect:
	get: return action_view.icon_view
var key_view: Control:
	get: return action_view.key_view
var target_id := StringName()
var object_anchor := Vector2.INF
var action_text: String:
	get: return action_view.text
var preview_only := false
var at_village := false

static func load_icon(path: String) -> Texture2D:
	return load(path) as Texture2D if path.begins_with("res://") and ResourceLoader.exists(path, "Texture2D") else null

static func registered_caption(button: Dictionary) -> String:
	var label := str(button.get("label", ""))
	return "互动" if label.is_empty() else label

func _ready() -> void:
	name = "InteractionButtonPreview" if preview_only else "VillageInteractionPrompt"
	focus_mode = Control.FOCUS_NONE
	mouse_default_cursor_shape = Control.CURSOR_ARROW if preview_only else Control.CURSOR_POINTING_HAND
	if preview_only:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
	if at_village:
		for state in ["normal", "hover", "pressed", "focus", "disabled"]:
			add_theme_stylebox_override(state, StyleBoxEmpty.new())
		add_theme_stylebox_override("hover", _skin(Color("#3d281e8f"), Color("#ffdf9ebb")))
		add_theme_stylebox_override("pressed", _skin(Color("#4d352af2"), EDGE))
	else:
		add_theme_stylebox_override("normal", _skin(Color("#10212ef4"), EDGE))
		add_theme_stylebox_override("hover", _skin(Color("#4d3d29fa"), Color("#e3ca93")))
		add_theme_stylebox_override("pressed", _skin(Color("#56462ffb"), Color("#eed59f")))
	action_view.add_theme_color_override("font_color",PAPER)
	if at_village:
		action_view.key_view.pixels = 16
	add_child(action_view)
	if at_village:
		# The village shows only the rebound key. Keep its click target larger than the cap.
		action_view.hide()
		icon_view.hide()
		key_view.reparent(self, false)
		key_view.resized.connect(_fit)
		_fit()
	else:
		action_view.resized.connect(_fit)
	hide()


func _fit() -> void:
	if at_village:
		size = (key_view.size + Vector2(8, 8)).max(Vector2(36, 36))
		key_view.position = ((size - key_view.size) * 0.5).round()
		return
	var measured := action_view.size
	if preview_only:
		custom_minimum_size = measured
	size = measured

func present(id: StringName, anchor: Vector2, caption: String, art: Texture2D, clearance: float) -> void:
	var viewport := get_viewport_rect()
	if id.is_empty() or not anchor.is_finite() or not viewport.has_point(anchor):
		dismiss()
		return
	target_id = id
	if not at_village:
		_apply_content(caption, art)
	object_anchor = anchor
	var right := anchor.x + clearance
	var left := anchor.x - clearance - size.x
	var x := right if right + size.x + 12.0 <= viewport.end.x or left < viewport.position.x + 12.0 else left
	position = Vector2(
		clampf(x, viewport.position.x + 12.0, maxf(viewport.position.x + 12.0, viewport.end.x - size.x - 12.0)),
		clampf(anchor.y - size.y * 0.5, viewport.position.y + 16.0, maxf(viewport.position.y + 16.0, viewport.end.y - size.y - 16.0))
	).round()
	show()

func show_preview(caption: String, art: Texture2D) -> void:
	if not preview_only:
		return
	_apply_content(caption, art)
	show()

func _apply_content(caption: String, art: Texture2D) -> void:
	action_view.set_content(caption,art)
	_fit()

func dismiss() -> void:
	# Retain only presentation values; invalidate the click's target.
	target_id = StringName()
	object_anchor = Vector2.INF
	hide()

func _skin(fill: Color, edge: Color) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = fill
	style.border_color = edge
	style.set_border_width_all(1)
	style.set_corner_radius_all(5)
	style.shadow_color = Color("#17120d68")
	style.shadow_size = 2
	style.shadow_offset = Vector2(0, 2)
	return style

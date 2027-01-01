@tool
extends Button

const BINDINGS := preload("res://scripts/settings/controls.gd")
## The only prompt is the currently actionable object. Pointer and F share the
## author's original action; this UI does not resolve story targets itself.
const EDGE := Color("#aa9168")
const PAPER := Color("#f5e8c9")
const INK := Color("#393126")
var action_view: Label
var icon_view: TextureRect
var key_view: Label
var box: HBoxContainer
var target_id := StringName()
var object_anchor := Vector2.INF
var action_text := ""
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
		add_theme_stylebox_override("normal", _skin(Color("#383124ec"), EDGE))
		add_theme_stylebox_override("hover", _skin(Color("#4d3d29fa"), Color("#e3ca93")))
		add_theme_stylebox_override("pressed", _skin(Color("#56462ffb"), Color("#eed59f")))
	box = HBoxContainer.new()
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_theme_constant_override("separation", 7)
	add_child(box)
	var chip := PanelContainer.new()
	chip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var key_skin := _skin(Color("#eedcaa"), Color("#c3a76f"))
	key_skin.shadow_size = 3 if at_village else 0
	key_skin.set_corner_radius_all(3)
	key_skin.content_margin_left = 5
	key_skin.content_margin_right = 5
	chip.add_theme_stylebox_override("panel", key_skin)
	box.add_child(chip)
	key_view = _line(16 if at_village else 13, INK)
	if Engine.is_editor_hint():
		key_view.text = "F"
	else:
		BINDINGS.watch(self)
	key_view.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	key_view.custom_minimum_size.x = 10
	chip.add_child(key_view)
	icon_view = TextureRect.new()
	icon_view.name = "InteractionButtonIcon"
	icon_view.mouse_filter = Control.MOUSE_FILTER_IGNORE
	icon_view.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon_view.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon_view.custom_minimum_size = Vector2(16, 16)
	icon_view.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	box.add_child(icon_view)
	action_view = _line(16 if at_village else 14, PAPER)
	action_view.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	action_view.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.add_child(action_view)
	if at_village:
		icon_view.hide()
		action_view.hide()
		chip.size_flags_horizontal = SIZE_EXPAND_FILL
		_fit_keycap()
	hide()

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
	if action_text == caption and icon_view.texture == art and box.size.x > 0.0:
		return
	action_text = caption
	action_view.text = caption
	icon_view.texture = art
	icon_view.visible = art != null
	var caption_width := action_view.get_theme_font("font").get_string_size(caption, HORIZONTAL_ALIGNMENT_LEFT, -1, 14).x
	var key_width := maxf(22.0, ceilf(key_view.get_theme_font("font").get_string_size(key_view.text, HORIZONTAL_ALIGNMENT_LEFT, -1, 13).x) + 12.0)
	var measured := Vector2(18 + key_width + 7 + clampf(ceilf(caption_width) + 2, 25, 146) + (23 if art != null else 0), 32)
	if preview_only:
		custom_minimum_size = measured
	size = measured
	box.position = Vector2(8, 5)
	box.size = Vector2(measured.x - 16, 22)

func dismiss() -> void:
	# Retain only presentation values; invalidate the click's target.
	target_id = StringName()
	object_anchor = Vector2.INF
	hide()

# Keep a generous click target, without drawing the old label behind the key.
func _fit_keycap() -> void:
	var font := key_view.get_theme_font("font")
	var width := ceilf(font.get_string_size(key_view.text, HORIZONTAL_ALIGNMENT_LEFT, -1, 16).x)
	size = Vector2(maxf(36.0, width + 20.0), 36.0)
	box.position = Vector2(4.0, 4.0)
	box.size = size - Vector2(8.0, 8.0)

func _refresh_bindings() -> void:
	key_view.text = BINDINGS.label("interact")
	if is_instance_valid(action_view):
		if at_village:
			_fit_keycap()
		else:
			box.size.x = 0.0
			action_text = ""

func _line(font_size: int, color: Color) -> Label:
	var label := Label.new()
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_color_override("font_color", color)
	label.add_theme_font_size_override("font_size", font_size)
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	return label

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

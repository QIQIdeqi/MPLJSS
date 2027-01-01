@tool
extends Label
## Identical content geometry for a clickable interaction and a passive site label.
## The parent owns hit testing, the world anchor and any hover treatment.
const HINT := preload("res://scripts/hd2d/input_hint.gd")
const CAP_PX := 14
const ICON := 22

class Cap extends Control:
	var text := ""
	var pixels := CAP_PX

	func bind(value: String) -> void:
		text = value
		size = Vector2(HINT.width(get_theme_default_font(), text, pixels), 33 if HINT.POINTER.has(text) else 29)
		queue_redraw()

	func _draw() -> void:
		HINT.draw(self, Vector2(0, floorf(size.y * 0.5)), text, pixels)

var key_view := Cap.new()
var icon_view := TextureRect.new()
var _padding: StyleBox
var _active := false


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	icon_view.name = "InteractionButtonIcon"
	icon_view.mouse_filter = Control.MOUSE_FILTER_IGNORE
	icon_view.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon_view.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	add_child(icon_view)
	key_view.name = "InteractionKey"
	key_view.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(key_view)
	_padding = StyleBoxEmpty.new()
	add_theme_stylebox_override("normal",_padding)
	resized.connect(_place)
	if Engine.is_editor_hint():
		key_view.bind("F")
	else:
		HINT.KEYS.watch(self)


func as_site(skin: StyleBox, art: Texture2D) -> void:
	_padding = skin
	add_theme_stylebox_override("normal",skin)
	set_content("",art,false)


func set_content(caption: String, art: Texture2D, active := true) -> void:
	if _active == active and text == caption and icon_view.texture == art:
		return
	_active = active
	icon_view.texture = art
	icon_view.visible = art != null
	key_view.visible = active
	text = caption
	_measure()


func _refresh_bindings() -> void:
	key_view.bind(HINT.KEYS.label("interact"))
	if _active:
		_measure()


func _measure() -> void:
	var x := 11 if _active else 4
	var side := ICON if _active else 20
	if icon_view.visible:
		icon_view.size = Vector2(side,side)
		icon_view.position.x = x
		icon_view.pivot_offset = icon_view.size * .5
		x += side + (8 if _active else 3)
	if _active:
		key_view.position.x = x
		x += roundi(key_view.size.x) + 9
	_padding.content_margin_left = x
	_padding.content_margin_right = 11 if _active else 6
	_padding.content_margin_top = 5 if _active else 2
	_padding.content_margin_bottom = _padding.content_margin_top
	add_theme_font_size_override("font_size",16 if _active else 14)
	custom_minimum_size.y = 40 if _active else 24
	# Measure after rebind and reserve the full icon/key inset before wrapping.
	autowrap_mode = TextServer.AUTOWRAP_OFF
	update_minimum_size()
	reset_size()
	var room := maxf(160,get_viewport_rect().size.x-48)
	if size.x > room:
		autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		size.x = room
		size.y = get_combined_minimum_size().y
	_place()


func _place() -> void:
	icon_view.position.y = roundf((size.y-icon_view.size.y) * .5)
	if _active:
		key_view.position.y = roundf((size.y-key_view.size.y) * .5)

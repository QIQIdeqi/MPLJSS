extends Label
## Bindings use {key:action}, fixed keys use {cap:Enter}. Spaces reserve
## the real cap width so Godot keeps control of shaping and word wrapping.
const HINT := preload("res://scripts/hd2d/input_hint.gd")
static var _tags := RegEx.create_from_string(r"\{(key|cap):([^}]+)\}")
var source := ""
var _marks := {}
var _rendered := ""


static func _token(tag: RegExMatch) -> String:
	return ("@" if tag.get_string(1) == "key" else "") + tag.get_string(2)


## Accessible text for journals and log consumers which need an ordinary string.
static func plain(value: String) -> String:
	if "{" not in value:
		return value
	for tag in _tags.search_all(value):
		value = value.replace(tag.get_string(),HINT.resolve(_token(tag)))
	return value


func _ready() -> void:
	HINT.KEYS.watch(self)


func set_copy(value: String) -> void:
	if source != value or text != _rendered:
		_rendered = text
		source = value
		_refresh_bindings()


func _refresh_bindings() -> void:
	# Respect a screen that took ownership of the label with plain text.
	if text != _rendered:
		return
	_marks.clear()
	if "{" not in source:
		_rendered = source
		text = source
		return
	var f := get_theme_font("font")
	var fs := get_theme_font_size("font_size")
	var space := maxf(1, f.get_string_size("\u00a0",HORIZONTAL_ALIGNMENT_LEFT,-1,fs).x)
	var result := ""
	var index := 0
	for tag in _tags.search_all(source):
		result += source.substr(index,tag.get_start()-index)
		var token := _token(tag)
		_marks[result.length()] = token
		result += "\u00a0".repeat(ceili((HINT.width(get_theme_default_font(),token,14)+6)/space))
		index = tag.get_end()
	result += source.substr(index)
	_rendered = result
	text = result
	queue_redraw()


func _draw() -> void:
	if text != _rendered:
		return
	for index in _marks:
		var at := get_character_bounds(index)
		if at.size.y > 0:
			HINT.draw(self,Vector2(at.position.x+3,at.get_center().y),_marks[index],14)

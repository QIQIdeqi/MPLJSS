extends Control
const FOLIO := preload("res://scripts/hd2d/folio.gd")
const STAGE := preload("res://scripts/hd2d/title_scene.gd")
const FRAME := preload("res://scripts/hd2d/world_frame.gd")
var _actions: Control
var _stage: FRAME
var _vp: SubViewport
var _track: Control
var _workshop: Button
var _note: Label
var _time := 0.0


func install(menu: Control, actions: Control) -> void:
	name = "ArtDirection"
	mouse_filter = MOUSE_FILTER_IGNORE
	menu.add_child(self)
	menu.move_child(self, actions.get_index())
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	_actions = actions
	_workshop = actions.get_node("Workshop")
	_workshop.accessibility_description = _workshop.tooltip_text
	for button: Button in actions.get_children():
		button.mouse_entered.connect(_enter.bind(button))
	_stage = FRAME.new()
	_stage.name = "Apothecary"
	_stage.mouse_filter = MOUSE_FILTER_IGNORE
	_stage.stretch = true
	add_child(_stage)
	_stage.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	_vp = SubViewport.new()
	_vp.own_world_3d = true
	_vp.gui_disable_input = true
	_stage.install(_vp)
	_vp.add_child(STAGE.new())
	var scrim := ColorRect.new()
	scrim.mouse_filter = MOUSE_FILTER_IGNORE
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://shaders/hd2d/menu_light.gdshader")
	mat.set_shader_parameter("seals", FOLIO.VEIL.get_shader_parameter("seals"))
	scrim.material = mat
	add_child(scrim)
	scrim.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	var logo := TextureRect.new()
	logo.name = "Wordmark"
	logo.texture = preload("res://art/hd2d/ui/title.png")
	logo.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	logo.mouse_filter = MOUSE_FILTER_IGNORE
	logo.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	logo.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	add_child(logo)
	logo.set_anchors_and_offsets_preset(PRESET_CENTER_LEFT)
	logo.offset_left = 53
	logo.offset_right = 532
	logo.offset_top = -326
	logo.offset_bottom = -80
	_track = Control.new()
	_track.name = "Bookmark"
	_track.mouse_filter = MOUSE_FILTER_IGNORE
	_track.draw.connect(_draw_track)
	add_child(_track)
	_track.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	# Long system tooltips can span the whole illustration. Reserve the
	# bookmark below the actions for this help, including keyboard focus.
	_workshop.tooltip_text = ""
	_note = Label.new()
	_note.name = "WorkshopNote"
	_note.mouse_filter = MOUSE_FILTER_IGNORE
	_note.text = _workshop.accessibility_description.replace("；","。\n")
	_note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_note.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_note.add_theme_font_size_override("font_size", 15)
	_note.add_theme_color_override("font_color", FOLIO.PAPER)
	_note.add_theme_stylebox_override("normal", FOLIO.plate(Color("#24150fe8"),FOLIO.LINE,14))
	_track.add_child(_note)
	_note.set_anchors_and_offsets_preset(PRESET_CENTER_LEFT)
	_note.offset_left = 71
	_note.offset_right = 515
	_note.offset_top = 269
	_note.offset_bottom = 321
	_note.visible = _workshop.has_focus()
	_actions.theme = _title_theme()
	_actions.visibility_changed.connect(_sync)
	_sync()


func _enter(button: Button) -> void:
	if not button.disabled and not GameSettings.panel_open():
		button.grab_focus()


func _sync() -> void:
	visible = _actions.visible
	set_process(visible)
	_stage.process_mode = PROCESS_MODE_INHERIT if visible else PROCESS_MODE_DISABLED
	_vp.render_target_update_mode = SubViewport.UPDATE_WHEN_VISIBLE if visible else SubViewport.UPDATE_DISABLED


func _title_theme() -> Theme:
	var theme := Theme.new()
	for state: String in ["normal", "hover", "pressed", "focus", "disabled"]:
		theme.set_stylebox(state, "Button", StyleBoxEmpty.new())
	theme.set_font("font", "Button", get_theme_default_font())
	theme.set_font_size("font_size", "Button", 21)
	theme.set_constant("outline_size", "Button", 4)
	theme.set_color("font_outline_color", "Button", Color("#24150fbe"))
	theme.set_color("font_color", "Button", Color("#f5ead9"))
	theme.set_color("font_hover_color", "Button", FOLIO.PAPER)
	theme.set_color("font_focus_color", "Button", Color("#ffda8b"))
	theme.set_color("font_pressed_color", "Button", FOLIO.HONEY)
	theme.set_color("font_disabled_color", "Button", Color("#c5ab8a9e"))
	return theme


func _process(delta: float) -> void:
	_time += delta
	_note.visible = _workshop.has_focus()
	_track.queue_redraw()


func _draw_track() -> void:
	if not is_instance_valid(_track):
		return
	FOLIO.keys(_track, ["↑↓←→|选择", "Enter|确定"])
	var pos := _actions.position
	var x := pos.x + _actions.size.x * .5
	var lower: Rect2 = _actions.get_node("Settings").get_rect()
	var start: Rect2 = _actions.get_node("Start").get_rect()
	var practice: Rect2 = _actions.get_node("SkillTest").get_rect()
	_rule(Vector2(x, pos.y + (start.end.y + practice.position.y) * .5), 134, .56)
	_rule(Vector2(x, pos.y + (_workshop.get_rect().end.y + lower.position.y) * .5), 134, .56)
	var mid := Vector2(x, pos.y + lower.get_center().y)
	_track.draw_line(mid - Vector2(0,9), mid + Vector2(0,9), FOLIO.BRASS)
	var y := pos.y + _actions.size.y + 16
	if not _note.visible:
		_rule(Vector2(x, y), 119.0, .52)
	var selected := get_viewport().gui_get_focus_owner() as Button
	if not selected or selected.get_parent() != _actions or selected.disabled:
		return
	var centre := pos + selected.get_rect().get_center()
	var light := .85 + .15 * sin(_time * 2.72)
	var h := 24.0
	var fill := Color("#b9853c")
	var compact := selected.size.x < _actions.size.x
	var ornament_offset := selected.size.x * .5 - 18.0 if compact else 126.0
	var line_end := 42.0 if compact else 84.0
	for dir: int in [-1, 1]:
		var side := Vector2(dir * 1.0, 0)
		var anchor := centre + side * (ornament_offset + light * 4.0)
		var edge := centre + side * (selected.size.x * .5 if compact else 185.0)
		_track.draw_polygon(PackedVector2Array([centre - Vector2(0,h), anchor - Vector2(0,h), edge,
				anchor + Vector2(0,h), centre + Vector2(0,h)]),
				PackedColorArray([Color(fill,.31),Color(fill,.10),Color(fill,0),Color(fill,.10),Color(fill,.31)]))
		for iy: int in [-1, 1]:
			var v := Vector2(0, h * iy)
			_track.draw_line(centre + v, centre + v + side * line_end, Color(FOLIO.GOLD, light * .84), 1, true)
			_track.draw_line(centre + v + side * line_end, anchor + v, Color(FOLIO.GOLD, .32), 1, true)
		_track.draw_line(anchor + side * 10.0, edge, Color(FOLIO.GOLD, .51), 1.0, true)
		_diamond(anchor, 6.15, 9.25, Color(FOLIO.GOLD, light))
		_diamond(anchor, 3.68, 5.85, FOLIO.INK)
		_diamond(anchor, 2.0, 3.5, FOLIO.PAPER)
		_diamond(anchor + side * (10.0 if compact else 19.0), 2.2, 3.1, FOLIO.GOLD)


func _rule(centre: Vector2, width: float, alpha: float) -> void:
	for dir: int in [-1, 1]:
		var side := Vector2(dir, 0.0)
		_track.draw_line(centre + side * 15, centre + side * width, Color(FOLIO.GOLD, alpha), 1.0, true)
		_diamond(centre + side * 12, 2.3, 2.3, Color(FOLIO.GOLD, alpha))
	_diamond(centre, 4.5, 7.3, Color(FOLIO.GOLD, alpha + .22))


func _diamond(at: Vector2, w: float, h: float, tint: Color) -> void:
	_track.draw_colored_polygon(PackedVector2Array([at + Vector2(0,-h), at + Vector2(w,0),
			at + Vector2(0,h), at + Vector2(-w,0)]), tint)

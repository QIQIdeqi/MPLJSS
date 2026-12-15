extends Control
## The original six buttons remain the only menu actions. An in-place switch
## keeps a cancelled story, save path, audio, focus and controls alive.
const ART := preload("res://scripts/hd2d/art_direction.gd")
const FOLIO := preload("res://scripts/hd2d/folio.gd")
const STAGE := preload("res://scripts/hd2d/title_scene.gd")
const FRAME := preload("res://scripts/hd2d/world_frame.gd")
var _actions: VBoxContainer
var _cover: TextureRect
var _mode: Button
var _stage: FRAME
var _vp: SubViewport
var _logo: TextureRect
var _scrim: ColorRect
var _track: Control
var _workshop: Button
var _note: Label
var _workshop_tip: String
var _time := 0.0
var _saved: Dictionary = {}


func install(menu: Control, actions: VBoxContainer, cover: TextureRect) -> void:
	name = "ArtDirection"
	mouse_filter = MOUSE_FILTER_IGNORE
	menu.add_child(self)
	menu.move_child(self, actions.get_index())
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	_actions = actions
	_workshop = actions.get_node("Workshop")
	_workshop_tip = _workshop.tooltip_text
	_workshop.accessibility_description = _workshop_tip
	_cover = cover
	for prop: String in ["anchor_left", "anchor_right", "anchor_top", "anchor_bottom",
			"offset_left","offset_top","offset_right","offset_bottom","theme"]:
		_saved[prop] = actions.get(prop)
	_mode = Button.new()
	_mode.name = "SwitchArt"
	_mode.focus_mode = FOCUS_ALL
	_mode.add_theme_font_size_override("font_size", 16)
	_mode.add_theme_stylebox_override("normal", FOLIO.plate(Color("#311e14cf"), Color("#ac926390"), 16))
	_mode.add_theme_stylebox_override("hover", FOLIO.plate(FOLIO.INK, FOLIO.GOLD, 16))
	_mode.add_theme_stylebox_override("pressed", FOLIO.plate(FOLIO.DEEP, FOLIO.HONEY, 16))
	_mode.add_theme_stylebox_override("focus", FOLIO.box(Color.TRANSPARENT, FOLIO.GOLD))
	_mode.add_theme_color_override("font_color", FOLIO.PAPER)
	_mode.add_theme_color_override("font_focus_color", FOLIO.GOLD)
	_mode.add_theme_color_override("font_hover_color", FOLIO.GOLD)
	_mode.pressed.connect(_switch)
	add_child(_mode)
	_mode.set_anchors_and_offsets_preset(PRESET_BOTTOM_RIGHT)
	_mode.offset_left = -198
	_mode.offset_top = -64
	_mode.offset_right = -32
	_mode.offset_bottom = -26
	_mode.visible = not ART.forced()
	_actions.visibility_changed.connect(_sync)
	for button: Button in actions.get_children():
		button.mouse_entered.connect(_enter.bind(button))
	_apply()


func _switch() -> void:
	var menu = get_parent()
	if ART.forced() or _mode.disabled or not _can_switch():
		return
	if menu._hd_prebuild_busy:
		var previous := _mode.text
		var generation: int = menu._village_prefetch_gen
		_mode.disabled = true
		_mode.text = "正在切换画面…"
		var ready_to_switch: bool = await menu.wait_for_scenery()
		_mode.disabled = false
		_mode.text = previous
		if not ready_to_switch or generation != menu._village_prefetch_gen or not _can_switch():
			return
	GameSettings.select_art(not ART.enabled())
	_apply()
	_actions.get_node("Start").grab_focus()


func _can_switch() -> bool:
	return _actions.is_visible_in_tree() and not GameSettings.panel_open() and not get_parent()._entering_village


func _enter(button: Button) -> void:
	if button.disabled or GameSettings.panel_open() or not ART.enabled():
		return
	button.grab_focus()


func _apply() -> void:
	_mode.text = "切换至经典画面" if ART.enabled() else "切换至体素画面"
	_mode.tooltip_text = "切换村庄、人物、战斗与界面美术。剧情与存档共用。"
	_cover.visible = not ART.enabled()
	if ART.enabled():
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
		_scrim = ColorRect.new()
		_scrim.mouse_filter = MOUSE_FILTER_IGNORE
		var mat := ShaderMaterial.new()
		mat.shader = preload("res://shaders/hd2d/menu_light.gdshader")
		_scrim.material = mat
		add_child(_scrim)
		_scrim.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
		_logo = TextureRect.new()
		_logo.name = "Wordmark"
		_logo.texture = preload("res://art/hd2d/ui/title.png")
		_logo.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		_logo.mouse_filter = MOUSE_FILTER_IGNORE
		_logo.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		_logo.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		add_child(_logo)
		_logo.set_anchors_and_offsets_preset(PRESET_CENTER_LEFT)
		_logo.offset_left = 53
		_logo.offset_right = 532
		_logo.offset_top = -326
		_logo.offset_bottom = -80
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
		_note.text = _workshop_tip.replace("；","。\n")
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
		move_child(_mode, -1)
		_actions.set_anchors_and_offsets_preset(PRESET_CENTER_LEFT)
		_actions.offset_left = 127
		_actions.offset_right = 459
		_actions.offset_top = -47
		_actions.offset_bottom = 258
		_actions.theme = _title_theme()
	else:
		for child in get_children():
			if child != _mode:
				remove_child(child)
				child.queue_free()
		_stage = null
		_vp = null
		_track = null
		_note = null
		_workshop.tooltip_text = _workshop_tip
		_logo = null
		_scrim = null
		for prop: String in _saved:
			_actions.set(prop, _saved[prop])
	get_parent().refresh_message_style()
	_sync()


func _sync() -> void:
	visible = _actions.visible
	var live := visible and _stage != null
	set_process(live)
	if _stage:
		_stage.process_mode = PROCESS_MODE_INHERIT if live else PROCESS_MODE_DISABLED
		_vp.render_target_update_mode = SubViewport.UPDATE_WHEN_VISIBLE if live else SubViewport.UPDATE_DISABLED


func _title_theme() -> Theme:
	var theme := Theme.new()
	for state: String in ["normal", "hover", "pressed", "focus", "disabled"]:
		theme.set_stylebox(state, "Button", StyleBoxEmpty.new())
	theme.set_font("font", "Button", FOLIO.display_font())
	theme.set_font_size("font_size", "Button", 25)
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
	var pos := _actions.position
	var x := pos.x + _actions.size.x * .5
	var y := pos.y + _actions.size.y + 24
	if not _note.visible:
		_rule(Vector2(x, y), 119.0, .52)
	var selected := get_viewport().gui_get_focus_owner() as Button
	if not selected or selected.get_parent() != _actions or selected.disabled:
		return
	var centre := Vector2(x, pos.y + selected.position.y + selected.size.y * .5)
	var light := .85 + .15 * sin(_time * 2.72)
	var h := 21.0
	var fill := Color("#b9853c")
	for dir: int in [-1, 1]:
		var side := Vector2(dir * 1.0, 0)
		var anchor := centre + side * (123.0 + light * 4.0)
		var edge := centre + side * 185
		_track.draw_polygon(PackedVector2Array([centre - Vector2(0,h), anchor - Vector2(0,h), edge,
				anchor + Vector2(0,h), centre + Vector2(0,h)]),
				PackedColorArray([Color(fill,.31),Color(fill,.10),Color(fill,0),Color(fill,.10),Color(fill,.31)]))
		for iy: int in [-1, 1]:
			var v := Vector2(0, h * iy)
			_track.draw_line(centre + v, centre + v + side * 84, Color(FOLIO.GOLD, light * .84), 1, true)
			_track.draw_line(centre + v + side * 84, anchor + v, Color(FOLIO.GOLD, .32), 1, true)
		_track.draw_line(anchor + side * 10.0, edge, Color(FOLIO.GOLD, .51), 1.0, true)
		_diamond(anchor, 6.15, 9.25, Color(FOLIO.GOLD, light))
		_diamond(anchor, 3.68, 5.85, FOLIO.INK)
		_diamond(anchor, 2.0, 3.5, FOLIO.PAPER)
		_diamond(anchor + side * 19.0, 2.2, 3.1, FOLIO.GOLD)


func _rule(centre: Vector2, width: float, alpha: float) -> void:
	for dir: int in [-1, 1]:
		var side := Vector2(dir, 0.0)
		_track.draw_line(centre + side * 15, centre + side * width, Color(FOLIO.GOLD, alpha), 1.0, true)
		_diamond(centre + side * 12, 2.3, 2.3, Color(FOLIO.GOLD, alpha))
	_diamond(centre, 4.5, 7.3, Color(FOLIO.GOLD, alpha + .22))


func _diamond(at: Vector2, w: float, h: float, tint: Color) -> void:
	_track.draw_colored_polygon(PackedVector2Array([at + Vector2(0,-h), at + Vector2(w,0),
			at + Vector2(0,h), at + Vector2(-w,0)]), tint)

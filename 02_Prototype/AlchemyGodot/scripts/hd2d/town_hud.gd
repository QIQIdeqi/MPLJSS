extends Control
## The status dial reads the same weather and sunlight as the world viewport.
## Text and input remain on the existing control nodes and follow key rebinding.
const F := preload("res://scripts/hd2d/folio.gd")
const SKY := preload("res://scripts/hd_village_weather.gd")
var _sky: Node3D
var _kind := -1
var _evening := false
var _night := false


static func install(field: Node, sky: Node3D) -> void:
	var status := field.status as Label
	var hint := field.hint as Label
	var talent := field.talent_button as Button
	for label: Label in [status, hint]:
		label.get_node("Background").hide()
		label.add_theme_color_override("font_shadow_color", Color.TRANSPARENT)
		label.add_theme_color_override("font_color", F.PAPER)
		label.add_theme_font_size_override("font_size", 18 if label == status else 16)
		label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		var surface := F.plate(Color("#311e14d9"), Color("#ac9263cc"), 16)
		if label == status:
			label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
			surface.content_margin_left = 58
			label.offset_right = 295
		else:
			label.offset_right = -24
			label.offset_bottom = -18
			label.offset_top = -56
			label.offset_left = -256
		label.add_theme_stylebox_override("normal", surface)
	var dial := new()
	dial.name = "WeatherDial"
	dial._sky = sky
	dial.size = Vector2(46, 44)
	dial.mouse_filter = Control.MOUSE_FILTER_IGNORE
	status.add_child(dial)
	talent.get_node("Background").hide()
	F.action(talent, false, 17)
	for state: String in ["normal", "disabled", "hover", "pressed"]:
		var surface := talent.get_theme_stylebox(state) as StyleBoxFlat
		surface.content_margin_left = 40
		surface.content_margin_right = 12
		if state == "normal" or state == "disabled":
			surface.bg_color = Color("#311e14d9")
			surface.border_color = Color("#ac9263cc")
	talent.draw.connect(_astrolabe.bind(talent))
	field.town_panel.visibility_changed.connect(_show_exploration.bind(field))


static func _show_exploration(field: Node) -> void:
	field.status.visible = not field.town_panel.visible
	field.talent_button.visible = not field.town_panel.visible


static func _astrolabe(button: Button) -> void:
	var p := Vector2(23, button.size.y * .5)
	var gold := F.MUTED if button.disabled else F.GOLD
	button.draw_arc(p, 10, 0, TAU, 36, gold, 1, true)
	for i in 4:
		var dir := Vector2.from_angle(i * PI * .5)
		button.draw_line(p + dir * 5, p + dir * 13, gold, 1, true)
		F.diamond(button, p + dir * 8.2 + dir.orthogonal() * 8.2, 1.5, gold)
	F.diamond(button, p, 5.5, gold)
	F.diamond(button, p, 3, F.INK)
	F.diamond(button, p, 1.6, F.MINT)


func _process(_delta: float) -> void:
	if not is_instance_valid(_sky) or not _sky.weather:
		return
	var evening: bool = _sky.dusk_amount > .5
	var night: bool = _sky.night_amount > .42
	if _kind != _sky.weather.current or _evening != evening or _night != night:
		_kind = _sky.weather.current
		_evening = evening
		_night = night
		queue_redraw()


func _draw() -> void:
	var p := size * .5 + Vector2(1,0)
	draw_line(Vector2(46,10), Vector2(46,34), F.LINE)
	draw_arc(p, 15.5, 0, TAU, 44, F.LINE, 1.0, true)
	var ink := Color("#d1eeff")
	match _kind:
		SKY.Kind.SNOW:
			for i: int in 6:
				var v := Vector2.from_angle(i * TAU / 6.0 + PI * .5)
				draw_line(p, p + v * 11, ink, 1.55, true)
				for s: int in [-1,1]:
					draw_line(p + v * 5, p + v * 8 + v.orthogonal() * s * 3, ink, 1.25, true)
		SKY.Kind.RAIN, SKY.Kind.THUNDER, SKY.Kind.STORM:
			draw_circle(p - Vector2(3,-1), 5.5, ink, true, -1, true)
			draw_circle(p + Vector2(2,-4), 6, ink, true, -1, true)
			draw_circle(p + Vector2(6,0), 4, ink, true, -1, true)
			if _kind == SKY.Kind.RAIN:
				for i: int in [-1,0,1]:
					draw_line(p + Vector2(i * 5, 6), p + Vector2(i * 5 - 2, 10), F.MINT, 1.5, true)
			else:
				draw_polyline(PackedVector2Array([p + Vector2(2,1), p + Vector2(-2,6), p + Vector2(2,6), p + Vector2(-2,12)]), F.GOLD, 2.1, true)
		_:
			if _night:
				draw_circle(p, 9, ink, true, -1, true)
				draw_circle(p + Vector2(4,-3), 8, F.DEEP, true, -1, true)
				F.diamond(self, p + Vector2(7,-6), 3, F.GOLD)
			else:
				var day := Color("#ffa05a") if _evening else F.GOLD
				draw_circle(p, 5.6, day, true, -1, true)
				for i: int in 8:
					var v := Vector2.from_angle(i * TAU / 8.0)
					draw_line(p + v * 8, p + v * (12 if i % 2 == 0 else 10), day, 1.5, true)

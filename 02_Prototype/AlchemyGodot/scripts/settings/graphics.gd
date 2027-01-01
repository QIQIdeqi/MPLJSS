extends RefCounted

## Only outdoor scene viewports are scaled. Never resize the HUD or the
## gameplay/event capture buffers, which are also used for projection.
const GROUP := &"settings_outdoor_rigs"
const SECTION := "graphics"
const WORKSHOP_LOW_FLASH := "workshop_low_flash"
const QUALITY := preload("res://scripts/settings/quality_profile.gd")
const OPTIONS := QUALITY.OPTIONS
const PRESETS := QUALITY.PRESETS
const SIZES := [Vector2i(960,540), Vector2i(1280,720), Vector2i(1366,768),
	Vector2i(1600,900), Vector2i(1920,1080), Vector2i(2560,1440), Vector2i(3840,2160)]
const FPS := [30, 60]

# The stored values are legacy slot IDs, not frame counts. Preserve slot 1
# (30 fps). Slot 0 (unlimited), higher rates and invalid values use 60.
static func _fps_index(settings: Node) -> int:
	var slot: Variant = settings.read_value(SECTION, "fps", 2)
	return 0 if slot is int and slot == 1 else 1

static func _index(settings: Node, key: String, fallback: int, count: int) -> int:
	var raw: Variant = settings.read_value(SECTION, key, fallback)
	return raw if raw is int and raw >= 0 and raw < count else fallback

static func _profile(settings: Node) -> Dictionary:
	return QUALITY.decode(settings.read_value(SECTION, "quality", {}))

static func workshop_low_flash(settings: Node) -> bool:
	if settings == null:
		return false
	var value: Variant = settings.read_value(SECTION, WORKSHOP_LOW_FLASH, false)
	return value is bool and value

static func attach(rig: Node) -> void:
	rig.add_to_group(GROUP)
	var settings := rig.get_node_or_null("/root/GameSettings")
	if settings:
		_apply_rig(rig, QUALITY.current())

static func _apply_rig(rig: Node, q: Dictionary) -> void:
	var view := rig.get_viewport()
	if view is SubViewport:
		view.scaling_3d_scale = q.render_scale
		if rig.get_tree().paused and view.render_target_update_mode == SubViewport.UPDATE_ONCE:
			view.render_target_update_mode = SubViewport.UPDATE_ONCE
	rig.sun.shadow_enabled = q.shadow_distance > 0.0
	rig.sun.directional_shadow_max_distance = q.shadow_distance if q.shadow_distance > 0.0 else 25.0
	rig.atmosphere.fog_enabled = q.fog_enabled
	rig.focus_strength = q.focus_strength
	rig.update_lens(rig.outdoor_visibility)
	if rig.puddles:
		rig.puddles.reflection_quality = q.puddle_scale
	for emitter: CPUParticles3D in [rig.weather.rain, rig.weather.snow]:
		if emitter == null:
			continue
		if not emitter.has_meta("authored_amount"):
			emitter.set_meta("authored_amount", emitter.amount)
		var desired := roundi(float(emitter.get_meta("authored_amount")) * q.weather_density)
		if emitter.amount != desired:
			emitter.amount = desired

static func _available_sizes(screen: int) -> Array:
	var usable := DisplayServer.screen_get_usable_rect(screen).size - Vector2i(24, 64)
	return SIZES.filter(func(size: Vector2i) -> bool:
		return size.x <= usable.x and size.y <= usable.y)

static func _window_supported() -> bool:
	return DisplayServer.get_name() != "headless" and not Engine.is_embedded_in_editor()

static func apply(settings: Node) -> void:
	QUALITY.set_profile(_profile(settings))
	var q := QUALITY.current()
	for rig in settings.get_tree().get_nodes_in_group(GROUP):
		_apply_rig(rig, q)
	if DisplayServer.get_name() == "headless":
		return
	Engine.max_fps = FPS[_fps_index(settings)]
	var vsync := _index(settings, "vsync", 1, 2)
	if DisplayServer.window_get_vsync_mode() != vsync:
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_ENABLED if vsync else DisplayServer.VSYNC_DISABLED)
	if not _window_supported():
		return
	var mode := _index(settings, "fullscreen", 0, 2)
	var size_id := _index(settings, "resolution", 1, SIZES.size())
	# Neither starting the game nor adjusting quality should reset a manually resized window.
	var intent := Vector2i(mode, size_id)
	if settings.get_meta("display_intent", Vector2i(0,1)) == intent:
		return
	settings.set_meta("display_intent", intent)
	var window := settings.get_window()
	if mode == 1:
		window.mode = Window.MODE_FULLSCREEN
		return
	window.mode = Window.MODE_WINDOWED
	var sizes := _available_sizes(window.current_screen)
	if sizes.is_empty():
		window.mode = Window.MODE_MAXIMIZED
		return
	window.size = SIZES[size_id] if SIZES[size_id] in sizes else sizes.back()
	window.position = DisplayServer.screen_get_usable_rect(window.current_screen).get_center() - window.size / 2

static func _row(box: VBoxContainer, title: String, items: Array, selected: int, action: Callable) -> OptionButton:
	var row := HBoxContainer.new()
	box.add_child(row)
	var label := Label.new()
	label.text = title
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(label)
	var button := OptionButton.new()
	button.custom_minimum_size = Vector2(210, 38)
	for item in items:
		button.add_item(str(item))
	button.select(selected)
	button.item_selected.connect(action)
	row.add_child(button)
	return button

static func create_tab(settings: Node) -> Control:
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 8)
	if _window_supported():
		var mode := _index(settings, "fullscreen", 0, 2)
		var sizes := _available_sizes(settings.get_window().current_screen)
		var labels: Array = sizes.map(func(s: Vector2i): return "%d × %d" % [s.x,s.y])
		var current := sizes.find(SIZES[_index(settings,"resolution",1,SIZES.size())])
		var resolution := _row(box, "窗口分辨率", labels, current if current >= 0 else sizes.size()-1,
			func(i: int): settings.write_value(SECTION, "resolution", SIZES.find(sizes[i])))
		resolution.disabled = mode == 1 or sizes.is_empty()
		var display := _row(box, "显示模式", ["窗口", "全屏（桌面分辨率）"], mode,
			func(i: int):
				resolution.disabled = i == 1 or sizes.is_empty()
				settings.write_value(SECTION, "fullscreen", i))
		box.move_child(display.get_parent(), 0)
	if DisplayServer.get_name() != "headless":
		var limit := _row(box, "帧率上限", FPS, _fps_index(settings),
			func(i: int): settings.write_value(SECTION, "fps", i + 1))
		limit.name = "FrameLimit"
		_row(box, "垂直同步", ["关闭", "开启"], _index(settings, "vsync", 1, 2),
			func(i: int): settings.write_value(SECTION, "vsync", i))
	# Keep flash comfort independent of performance presets and outdoor rig quality.
	var flash := _row(box, "炼金工房闪光", ["高闪", "低闪"], int(workshop_low_flash(settings)),
		func(i: int): settings.write_value(SECTION, WORKSHOP_LOW_FLASH, i == 1))
	flash.name = "WorkshopFlash"
	flash.tooltip_text = "低闪会减弱炼金时的光晕、粒子和炉身震动。"
	box.add_child(HSeparator.new())
	var profile := _profile(settings)
	var controls := {}
	var options := PRESETS.keys() + ["自定义"]
	var preset := _row(box, "画面预设", options, _preset_index(profile),
		func(i: int):
			if i >= PRESETS.size():
				return
			var values: Dictionary = PRESETS.values()[i]
			for key in controls:
				controls[key].select(values[key])
			settings.write_value(SECTION, "quality", QUALITY.encode(values)))
	preset.set_item_disabled(PRESETS.size(), true)
	var caps := QUALITY.capabilities(RenderingServer.get_current_rendering_method())
	for key in OPTIONS:
		if not caps.get(key, true):
			continue
		controls[key] = _row(box, OPTIONS[key][0], OPTIONS[key][1], profile[key],
			func(i: int):
				var updated := _profile(settings)
				updated[key] = i
				preset.select(_preset_index(updated))
				settings.write_value(SECTION, "quality", QUALITY.encode(updated)))
	return box

static func _preset_index(profile: Dictionary) -> int:
	return QUALITY.preset_index(profile, RenderingServer.get_current_rendering_method())

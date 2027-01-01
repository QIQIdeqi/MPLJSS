extends SceneTree
const GRAPHICS := preload("res://scripts/settings/graphics.gd")
const PROFILE := preload("res://scripts/settings/quality_profile.gd")
const RIG := preload("res://scripts/hd_outdoor_rig.gd")

class Fixture extends Node:
	var values := {}
	func read_value(_section: String, key: String, fallback: Variant) -> Variant:
		return values.get(key, fallback)
	func write_value(_section: String, key: String, value: Variant) -> void:
		values[key] = value
		GRAPHICS.apply(self)
	func reset_section(_section: String) -> void:
		values.clear()
		GRAPHICS.apply(self)

func _initialize() -> void:
	run.call_deferred()

func make_world() -> Node:
	var view := SubViewport.new()
	root.add_child(view)
	var rig := RIG.new()
	view.add_child(rig)
	rig.environment_setup()
	rig.setup_puddles(func(_at: Vector2): return 0.0, 42)
	return rig

func run() -> void:
	if not OS.get_cmdline_user_args().has("--migration-test") or DisplayServer.get_name() != "headless":
		quit(2)
		return
	var settings := root.get_node_or_null("GameSettings")
	if not settings:
		settings = Fixture.new()
		settings.name = "GameSettings"
		root.add_child(settings)
	assert(ProjectSettings.get_setting("application/run/max_fps") == 60)
	var legacy := Fixture.new()
	for slot in [null, -1, 0, 1, 2, 3, 4, 5, 6, 7, 60, "1", true]:
		legacy.values["fps"] = slot
		var expected := 30 if slot is int and slot == 1 else 60
		assert(GRAPHICS.FPS[GRAPHICS._fps_index(legacy)] == expected)
	legacy.free()
	var rig := make_world()
	var tab := GRAPHICS.create_tab(settings)
	root.add_child(tab)
	var entries := tab.find_children("*", "OptionButton", true, false)
	var flash := tab.find_child("WorkshopFlash", true, false) as OptionButton
	assert(flash != null and flash.selected == 0 and flash.get_item_text(0) == "高闪")
	assert(flash.get_item_text(1) == "低闪" and not GRAPHICS.workshop_low_flash(null))
	entries.erase(flash)
	var preset: OptionButton = entries.front()
	assert(preset.selected == 2 and rig.sun.shadow_enabled)
	assert(rig.weather.rain.amount == 850 and rig.weather.snow.amount == 500)
	flash.select(1)
	flash.item_selected.emit(1)
	assert(GRAPHICS.workshop_low_flash(settings) and PROFILE.current().tier == 2)
	preset.item_selected.emit(0)
	assert(GRAPHICS.workshop_low_flash(settings) and flash.selected == 1)
	assert(not rig.sun.shadow_enabled and not rig.lens.dof_blur_far_enabled)
	assert(rig.weather.rain.amount == 255 and rig.weather.snow.amount == 150)
	assert(rig.puddles.reflection_quality == 0.0 and not rig.atmosphere.fog_enabled)
	var other := make_world()
	assert(not other.sun.shadow_enabled)
	assert(PROFILE.current().tier == 0)
	var channels := ["ambient_density", "light_density", "loot_density", "decorative_density"]
	for i in 4:
		var opt: OptionButton = entries[entries.size()-4+i]
		opt.item_selected.emit(1)
		assert(PROFILE.current()[channels[i]] == 0.65 and preset.selected == 3)
		opt.item_selected.emit(0)
		assert(PROFILE.current().tier == 0)
	entries[entries.size()-5].item_selected.emit(1)
	assert(other.puddles.reflection_quality == 0.5)
	preset.item_selected.emit(1)
	assert(PROFILE.current().tier == 1 and rig.puddles.reflection_quality == 0.75)
	preset.item_selected.emit(0)
	entries[2].item_selected.emit(2)
	assert(preset.selected == 3 and other.sun.shadow_enabled and not rig.atmosphere.fog_enabled)
	rig.update_lens(0)
	settings.reset_section("graphics")
	assert(not GRAPHICS.workshop_low_flash(settings))
	settings.write_value("graphics", "workshop_low_flash", "invalid")
	assert(not GRAPHICS.workshop_low_flash(settings))
	var has_focus: bool = PROFILE.capabilities(RenderingServer.get_current_rendering_method()).focus
	assert(not rig.lens.dof_blur_near_enabled and other.lens.dof_blur_near_enabled == has_focus)
	assert(rig.weather.rain.amount == 850 and rig.weather.snow.amount == 500)
	rig.update_lens(1)
	assert(is_equal_approx(rig.lens.dof_blur_amount, 0.04 if has_focus else 0.0))
	settings.write_value("graphics", "quality", {"shadow": -20, "reflection": 100})
	assert(rig.sun.shadow_enabled and rig.puddles.reflection_quality == 1.0)
	print("PASS graphics defaults, preset, independent workshop flash, individual option, late scene, cutaway/reset, invalid input")
	quit()

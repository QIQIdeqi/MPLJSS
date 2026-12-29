extends SceneTree

const MIX := preload("res://scripts/settings/audio.gd")
var failed := false

class Store extends Node:
	var values := {}
	func read_value(_section: String, key: String, fallback: Variant) -> Variant:
		return values.get(key, fallback)
	func write_value(section: String, key: String, value: Variant) -> void:
		assert(section == "audio")
		values[key] = value
		MIX.apply(self)

func _initialize() -> void:
	_run.call_deferred()

func check(ok: bool, label: String) -> void:
	if not ok:
		failed = true
		push_error("Audio: " + label)

func _run() -> void:
	if not OS.get_cmdline_user_args().has("--migration-test"):
		quit(1)
		return
	var store := Store.new()
	MIX.apply(store)
	for bus in [&"Master", &"Music", &"SFX"]:
		var idx := AudioServer.get_bus_index(bus)
		check(idx >= 0 and is_zero_approx(AudioServer.get_bus_volume_db(idx)) and not AudioServer.is_bus_mute(idx), bus)
		if bus != &"Master":
			check(AudioServer.get_bus_send(idx) == &"Master", "send " + bus)
	var tab := MIX.create_tab(store)
	root.add_child(tab)
	var menu := (load("res://scenes/menu.tscn") as PackedScene).instantiate()
	root.add_child(menu)
	var music := menu.find_children("*", "AudioStreamPlayer", true, false)[0] as AudioStreamPlayer
	check(music.bus == &"Music" and music.playing, "menu")
	tab.find_child("music", true, false).value = 50
	tab.find_child("sfx", true, false).value = 0
	var sfx := AudioServer.get_bus_index(&"SFX")
	check(AudioServer.is_bus_mute(sfx) and is_equal_approx(AudioServer.get_bus_volume_db(AudioServer.get_bus_index(&"Music")), linear_to_db(0.5)), "channels independent")
	check(music.volume_db == -14 and music.playing, "no music restart or overwritten trim")
	menu.free()
	# Brewing now creates its own SFX player in WorkbenchUI (checked live below).
	for path in ["village", "skill_test_stage"]:
		var state := (load("res://scenes/" + path + ".tscn") as PackedScene).get_state()
		var routed := false
		for node_idx in state.get_node_count():
			if state.get_node_type(node_idx) != &"AudioStreamPlayer":
				continue
			for prop_idx in state.get_node_property_count(node_idx):
				if state.get_node_property_name(node_idx, prop_idx) == &"bus":
					routed = state.get_node_property_value(node_idx, prop_idx) == &"Music"
		check(routed, path)
	var battle = load("res://scenes/battle.tscn").instantiate()
	battle.field_seed = 20261213
	root.add_child(battle)
	battle.play_music(preload("res://audio/Music_Boss.wav"))
	check(battle.music.bus == &"Music", "boss music")
	var weather := preload("res://scripts/hd_village_weather.gd").new()
	var boss := preload("res://scripts/boss_arena.gd").new()
	var workbench = load("res://scenes/workbench_ui.tscn").instantiate()
	battle.add_child(weather)
	battle.add_child(boss)
	boss.setup(boss, false)
	battle.add_child(workbench)
	for player in [battle.level_sound, battle.enemy_hit_sound, battle.enemy_death_sound, battle.player.hurt_sound,
			battle.player.footsteps.voices[0], battle.player.footsteps.voices[1], weather.thunder, boss.sound, workbench.audio]:
		check(player.bus == &"SFX", str(player.get_path()))
	check(AudioServer.is_bus_mute(sfx), "mute survives scene transition")
	tab.find_child("sfx", true, false).value = 100
	tab.find_child("master", true, false).value = 0
	check(not AudioServer.is_bus_mute(sfx) and AudioServer.is_bus_mute(0), "unmute & master")
	store.values.clear()
	MIX.apply(store)
	check(not AudioServer.is_bus_mute(0) and is_zero_approx(AudioServer.get_bus_volume_db(0)), "defaults")
	battle.free()
	tab.free()
	store.free()
	await create_timer(0.2).timeout
	if not failed:
		print("SETTINGS_AUDIO_PASS")
	quit(int(failed))

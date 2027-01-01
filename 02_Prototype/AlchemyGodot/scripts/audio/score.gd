extends Node
## One Music player for village, field and arena. Only ambience and feedback
## get additional voices, all on SFX. Never publishes changes to the run.

const MIX := preload("res://scripts/audio/chip_arrangement.gd")
const STOCK_QA := "--mpljss-stock-audio"
const VILLAGE := &"village_greyford"
const WEATHER_RAIN := 1
const WEATHER_STORM := 3
const SAMPLES := {
	"river": preload("res://audio/candidate_v0217/shared/river.wav"),
	"wheel": preload("res://audio/candidate_v0217/shared/wheel.wav"),
	"rain": preload("res://audio/candidate_v0217/shared/rain.wav"),
	"greyford_enter": preload("res://audio/candidate_v0217/shared/greyford_enter.wav"),
	"greyford_ok": preload("res://audio/candidate_v0217/shared/greyford_ok.wav"),
	"greyford_fail": preload("res://audio/candidate_v0217/shared/greyford_fail.wav"),
}

var music := MIX.new()
var _id: StringName
var _sky: Node
var _hero: Node2D
var _amb := {}
var _river_segments: Array[Vector2] = []
var _wheel_pos := Vector2.INF
var _event_open := false
var _last_sfx: AudioStreamPlayer

static func enabled() -> bool:
	return not OS.get_cmdline_user_args().has(STOCK_QA)

func attach(stage_id: StringName, sky: Node, hero: Node2D) -> void:
	_id = stage_id
	_sky = sky
	_hero = hero
	process_mode = Node.PROCESS_MODE_ALWAYS
	if _id == VILLAGE:
		# Finish any in-progress dusk/dawn fade while the sky is paused.
		process_mode = Node.PROCESS_MODE_ALWAYS
	if _id == VILLAGE and is_instance_valid(_sky):
		_install_village_geometry()

func _voice() -> AudioStreamPlayer:
	var voice := AudioStreamPlayer.new()
	voice.bus = &"SFX"
	voice.process_mode = Node.PROCESS_MODE_PAUSABLE
	add_child(voice)
	return voice

func event_changed(active: bool, success: bool) -> void:
	if _event_open == active:
		return
	_event_open = active
	music.event_changed(active)
	if _id == &"greyford_01":
		if not is_instance_valid(_last_sfx):
			_last_sfx = _voice()
		_last_sfx.stream = SAMPLES["greyford_enter" if active else "greyford_ok" if success else "greyford_fail"]
		_last_sfx.volume_db = -20.0
		_last_sfx.play()

func _install_village_geometry() -> void:
	var map: Variant = _sky.get("mapping")
	if not is_instance_valid(map):
		return
	if map.anchors.has("Watermill"):
		_wheel_pos = map.to_pixel(map.anchors["Watermill"])
	# Use the wheel axle, not the origin of the mill.
	var scenery: Variant = _sky.get("scenery")
	if is_instance_valid(scenery) and is_instance_valid(scenery.full_layout):
		var wheel: Node3D = scenery.full_layout.get_node_or_null("Watermill/WatermillFacets")
		if wheel != null and "wheel_bearing_center" in wheel:
			_wheel_pos = map.to_pixel(wheel.to_global(wheel.wheel_bearing_center))
	var paths: Dictionary = map.layout.get("paths", {})
	for bank in ["north_bank", "south_bank"]:
		var row: Array = paths.get(bank, [])
		for i in range(1, row.size()):
			for xyz: Array in [row[i - 1], row[i]]:
				_river_segments.append(map.to_pixel(Vector3(xyz[0], xyz[1], xyz[2])))

func _process(dt: float) -> void:
	var night := 0.0
	if _id == VILLAGE and is_instance_valid(_sky):
		night = float(_sky.get("night_amount"))
	var stage := get_parent()
	var reward_open := false
	var pause_menu := false
	if is_instance_valid(stage):
		var draft: Variant = stage.get("quality_rune_panel")
		reward_open = is_instance_valid(draft) and draft.visible and draft.mode == "reward"
		var hud := stage.get_node_or_null("Interface/CombatHUD")
		pause_menu = is_instance_valid(hud) and hud.get("panel") == "pause"
	music.advance(dt, night, get_tree().paused, reward_open, pause_menu)
	if get_tree().paused or not is_instance_valid(_sky):
		return
	var weather: Variant = _sky.get("weather")
	var raining := is_instance_valid(weather) and int(weather.current) in [WEATHER_RAIN, WEATHER_STORM]
	var indoor := 0.0
	if _id == VILLAGE:
		var cottage: Variant = _sky.get("cottage_state")
		if is_instance_valid(cottage):
			indoor = clampf(float(cottage.interior_t), 0.0, 1.0)
	_spatial("rain", db_to_linear(lerpf(-25.0, -42.0, indoor)) if raining else 0.0, dt)
	if _id != VILLAGE or not is_instance_valid(_hero):
		return
	var pos := _hero.position
	var nearest_river := INF
	for i in range(0, _river_segments.size(), 2):
		var near := Geometry2D.get_closest_point_to_segment(pos, _river_segments[i], _river_segments[i + 1])
		nearest_river = minf(nearest_river, near.distance_to(pos))
	var wheel := 1.0 - smoothstep(25.0, 195.0, pos.distance_to(_wheel_pos)) if _wheel_pos.is_finite() else 0.0
	var river := (1.0 - smoothstep(20.0, 148.0, nearest_river)) * (1.0 - wheel * 0.48)
	var gain := db_to_linear(-23.0) * (1.0 - indoor)
	_spatial("river", river * gain, dt)
	_spatial("wheel", wheel * gain, dt)

func _spatial(key: String, amp: float, dt: float) -> void:
	if not _amb.has(key):
		if amp < 0.001:
			return
		var fresh := _voice()
		fresh.stream = MIX.looped(SAMPLES[key])
		fresh.volume_db = -80.0
		fresh.play()
		_amb[key] = fresh
	var voice: AudioStreamPlayer = _amb[key]
	voice.volume_linear = move_toward(voice.volume_linear, maxf(0.0001, amp), dt * 0.105)
	if amp < 0.001 and voice.volume_linear < 0.00034:
		voice.stop()
		voice.queue_free()
		_amb.erase(key)

func _exit_tree() -> void:
	for child: Node in get_children():
		if child is AudioStreamPlayer:
			child.stop()

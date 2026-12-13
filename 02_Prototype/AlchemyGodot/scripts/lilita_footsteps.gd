extends Node

const TAKES := {
	&"grass": [preload("res://audio/footsteps/grass_a.wav"), preload("res://audio/footsteps/grass_b.wav")],
	&"dirt": [preload("res://audio/footsteps/dirt_a.wav"), preload("res://audio/footsteps/dirt_b.wav")],
	&"stone": [preload("res://audio/footsteps/stone_a.wav"), preload("res://audio/footsteps/stone_b.wav")],
	&"wood": [preload("res://audio/footsteps/wood_a.wav"), preload("res://audio/footsteps/wood_b.wav")],
	&"snow": [preload("res://audio/footsteps/snow_a.wav"), preload("res://audio/footsteps/snow_b.wav")],
	&"water": [preload("res://audio/footsteps/water_a.wav"), preload("res://audio/footsteps/water_b.wav")],
}
const PLAYER_STEP_TRIM_DB := -5.0
const MIX_DB := {&"grass": -14.0, &"dirt": -12.5, &"wood": -10.5,
		&"stone": -10.0, &"snow": -13.5, &"water": -8.5}

var voices: Array[AudioStreamPlayer] = []
var next_voice := 0
var next_take: Dictionary = {}
var rng := RandomNumberGenerator.new()

func _ready() -> void:
	for side in ["Left", "Right"]:
		var voice := AudioStreamPlayer.new()
		voice.bus = &"SFX"
		voice.name = side
		add_child(voice)
		voices.append(voice)

func play_surface(surface: StringName) -> void:
	if not TAKES.has(surface):
		surface = &"dirt"
	var index: int = next_take.get(surface, 0)
	next_take[surface] = 1 - index
	var voice := voices[next_voice]
	next_voice = 1 - next_voice
	voice.stream = TAKES[surface][index]
	voice.pitch_scale = rng.randf_range(0.96, 1.04)
	voice.volume_db = PLAYER_STEP_TRIM_DB + float(MIX_DB[surface]) + rng.randf_range(-0.8, 0.8)
	if DisplayServer.get_name() != "headless":
		voice.play()

func _exit_tree() -> void:
	for voice in voices:
		voice.stop()
		voice.stream = null

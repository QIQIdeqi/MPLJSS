extends Node

const TAKES := {
	&"grass": [preload("res://audio/footsteps/grass_a.wav"), preload("res://audio/footsteps/grass_b.wav")],
	&"dirt": [preload("res://audio/footsteps/dirt_a.wav"), preload("res://audio/footsteps/dirt_b.wav")],
	&"stone": [preload("res://audio/footsteps/stone_a.wav"), preload("res://audio/footsteps/stone_b.wav")],
	&"wood": [preload("res://audio/footsteps/wood_a.wav"), preload("res://audio/footsteps/wood_b.wav")],
	&"snow": [preload("res://audio/footsteps/snow_a.wav"), preload("res://audio/footsteps/snow_b.wav")],
	&"water": [preload("res://audio/footsteps/water_a.wav"), preload("res://audio/footsteps/water_b.wav")],
}
const SNOW_MEDIA := ["res://audio/candidate_v0217/shared/SnowStep-Neutral-A.wav", "res://audio/candidate_v0217/shared/SnowStep-Neutral-B.wav", "res://audio/candidate_v0217/shared/SnowStep-Heavier.wav", "res://audio/candidate_v0217/shared/SnowStep-Soft.wav"]
var _candidate_snow: Array[AudioStream] = []
const PLAYER_STEP_TRIM_DB := -5.0
const MIX_DB := {&"grass": -14.0, &"dirt": -12.5, &"wood": -10.5,
		&"stone": -10.0, &"snow": -13.5, &"water": -8.5}

var voices: Array[AudioStreamPlayer] = []
var next_voice := 0
var next_take: Dictionary = {}
var rng := RandomNumberGenerator.new()

func _ready() -> void:
	if preload("res://scripts/audio/candidate_audio_v0217.gd").enabled():
		for url: String in SNOW_MEDIA:
			var f: AudioStream = load(url) as AudioStream if ResourceLoader.exists(url) else null
			if f and f.get_length()>0.25 and f.get_length()<0.70:
				_candidate_snow.append(f)
		if _candidate_snow.size()!=SNOW_MEDIA.size():
			_candidate_snow.clear()
	for side in ["Left", "Right"]:
		var voice := AudioStreamPlayer.new()
		voice.bus = &"SFX"
		voice.name = side
		add_child(voice)
		voices.append(voice)

func play_surface(surface: StringName) -> void:
	if not TAKES.has(surface):
		surface = &"dirt"
	var variants: Array = _candidate_snow if surface==&"snow" and not _candidate_snow.is_empty() else TAKES[surface]
	var index: int = next_take.get(surface, 0)
	next_take[surface] = (index + 1) % variants.size()
	var voice := voices[next_voice]
	next_voice = 1 - next_voice
	voice.stream = variants[index]
	voice.pitch_scale = rng.randf_range(0.96, 1.04)
	voice.volume_db = PLAYER_STEP_TRIM_DB + float(MIX_DB[surface]) + rng.randf_range(-0.8, 0.8)
	if DisplayServer.get_name() != "headless":
		voice.play()

func _exit_tree() -> void:
	for voice in voices:
		voice.stop()
		voice.stream = null

extends Node
## One-shots keyed to the actual duel transitions, not to the preview's timeline.
## The paired color cue is shared by tracking, the new ear and a successful stun.
const CLIPS := {
	&"enter": preload("res://audio/manor_duel/enter.ogg"),
	&"bounce": preload("res://audio/manor_duel/bounce.ogg"),
	&"gold": preload("res://audio/manor_duel/gold.ogg"),
	&"blue": preload("res://audio/manor_duel/blue.ogg"),
	&"track": preload("res://audio/manor_duel/track.ogg"),
	&"lock": preload("res://audio/manor_duel/lock.ogg"),
	&"rush": preload("res://audio/manor_duel/rush.ogg"),
	&"block": preload("res://audio/manor_duel/block.ogg"),
	&"wrong": preload("res://audio/manor_duel/wrong.ogg"),
	&"frenzy": preload("res://audio/manor_duel/frenzy.ogg"),
	&"sweep": preload("res://audio/manor_duel/sweep.ogg"),
	&"single": preload("res://audio/manor_duel/single.ogg"),
	&"swap": preload("res://audio/manor_duel/swap.ogg"),
	&"stun": preload("res://audio/manor_duel/stun.ogg"),
}
const TRIM := {
	&"block": -10.0, &"bounce": -7.0, &"enter": -4.0, &"wrong": -6.0,
	&"gold": -3.0, &"blue": -2.0, &"track": -7.0, &"sweep": -6.5,
	&"swap": -6.0, &"single": -4.5, &"rush": -6.0,
}
const MAX_VOICES := 10
var _voices: Array[AudioStreamPlayer2D] = []

func _init() -> void:
	process_mode = Node.PROCESS_MODE_PAUSABLE

func cue(event: StringName, pan := 0.0, color_id := 0, enraged := false) -> void:
	if not is_inside_tree() or not can_process() or not CLIPS.has(event):
		return
	var color := &"blue" if color_id == 1 else &"gold"
	match event:
		&"enter":
			stop_all()
		&"track":
			_play(color, pan)
		&"lock":
			_silence(&"track")
		&"wrong", &"frenzy", &"swap", &"stun":
			_silence(&"rush")
			if event == &"stun":
				_play(color, pan)
	_play(event, pan, enraged)

func _play(event: StringName, pan: float, enraged := false) -> void:
	var idle: AudioStreamPlayer2D
	for voice in _voices:
		if not voice.playing:
			idle = voice
		elif voice.stream == CLIPS[event]:
			# Damage-over-time and multiple simultaneous projectiles share the clang.
			if event == &"block" and voice.get_playback_position() < 0.24:
				return
			idle = voice
			break
	if not idle:
		if _voices.size() >= MAX_VOICES:
			return
		idle = AudioStreamPlayer2D.new()
		idle.bus = &"SFX"
		idle.max_distance = 100000.0
		idle.top_level = true
		add_child(idle)
		_voices.append(idle)
	var view := get_viewport()
	var size := view.get_visible_rect().size
	var screen_position := size * Vector2(0.5 + 0.44 * clampf(pan, -1.0, 1.0), 0.5)
	idle.global_position = view.get_canvas_transform().affine_inverse() * screen_position
	idle.stream = CLIPS[event]
	idle.volume_db = float(TRIM.get(event, -5.0))
	idle.pitch_scale = 3.0 / 2.1 if event == &"track" and enraged else 1.0
	idle.play()

func _silence(key: StringName) -> void:
	for voice in _voices:
		if voice.stream == CLIPS[key]:
			voice.stop()

func stop_all() -> void:
	for voice in _voices:
		voice.stop()
		voice.stream = null

func _exit_tree() -> void:
	stop_all()

extends Node
## The introduction owns the clock. Independent SFX keep playing across shot
## boundaries; no timers or deferred cues can escape a skip or scene change.

# The lead-in in each clip preserves the attack when a frame crosses its start.
const CUES := [
	[0.00, preload("res://audio/manor_intro/wind.ogg")],
	[1.17, preload("res://audio/manor_intro/door.ogg")],
	[2.73, preload("res://audio/manor_intro/tap.ogg")],
	[3.12, preload("res://audio/manor_intro/banners.ogg")],
	[3.46, preload("res://audio/manor_intro/lanterns.ogg")],
	[3.70, preload("res://audio/manor_intro/winch.ogg")],
	[3.90, preload("res://audio/manor_intro/chaff.ogg")],
	[4.92, preload("res://audio/manor_intro/marks.ogg")],
	[5.36, preload("res://audio/manor_intro/rollcall.ogg")],
	[5.79, preload("res://audio/manor_intro/mill.ogg")],
	[6.35, preload("res://audio/manor_intro/whip.ogg")],
	[7.02, preload("res://audio/manor_intro/formation.ogg")],
	[7.74, preload("res://audio/manor_intro/halt.ogg")],
	[8.13, preload("res://audio/manor_intro/reveal.ogg")],
	[8.28, preload("res://audio/manor_intro/threshold.ogg")],
	[9.45, preload("res://audio/manor_intro/cuffs.ogg")],
	[10.56, preload("res://audio/manor_intro/bow.ogg")],
	[11.80, preload("res://audio/manor_intro/return.ogg")],
	[12.07, preload("res://audio/manor_intro/still.ogg")],
]
const MIX_DB := -4.0

var _next := 0
var _last := -1.0
var _voices: Array[AudioStreamPlayer] = []

func _init() -> void:
	process_mode = Node.PROCESS_MODE_PAUSABLE

func seek_to(seconds: float) -> void:
	if not is_inside_tree() or not can_process():
		return
	if seconds < _last:
		stop_all()
	_last = seconds
	while _next < CUES.size() and seconds >= float(CUES[_next][0]):
		var clip: AudioStream = CUES[_next][1]
		var offset := seconds - float(CUES[_next][0])
		_next += 1
		if offset >= clip.get_length():
			continue
		var player := _voice()
		player.stream = clip
		player.play(offset)

func _voice() -> AudioStreamPlayer:
	for voice in _voices:
		if not voice.playing:
			return voice
	var voice := AudioStreamPlayer.new()
	voice.bus = &"SFX"
	voice.volume_db = MIX_DB
	add_child(voice)
	_voices.append(voice)
	return voice

func stop_all() -> void:
	_next = 0
	_last = -1.0
	for voice in _voices:
		voice.stop()
		voice.stream = null

func _exit_tree() -> void:
	stop_all()

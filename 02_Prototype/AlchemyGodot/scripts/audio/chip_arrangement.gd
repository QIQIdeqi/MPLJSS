extends RefCounted
## One playback clock per scene. All variations start on the same sample, so
## entering a fight can pick up in the current bar without resetting the tune.
## Keep the field's Music bus and player trim independent of these mix gains.

const VILLAGE := preload("res://audio/Music_Village.wav")
const FIELD := preload("res://audio/Music_Field.wav")
const MIST_AND_WHEAT := preload("res://audio/Music_MistAndWheat.wav")
const NIGHT := preload("res://audio/Music_VillageNight.wav")
const ENCOUNTER := preload("res://audio/Music_FieldEvent.wav")
const FIGHT := preload("res://audio/Music_FieldSkirmish.wav")
const TRACE := "--mpljss-audio-trace"
const REST_DB := -160.0
const VILLAGE_BEATS := 32 * 3 # 《桥边的风》, 32 bars in 3/4
const MIST_BEATS := 80 * 2 # 《雾中拾穗》, two dotted quarters per 6/8 bar
const FIELD_BEATS := 8 * 4
const RELEASE := .12
const ATTACK := .13
const QUIET_BEATS := 10
const MODAL_GAIN := 0.15
const MODAL_FADE := 0.20

var _player: AudioStreamPlayer
var _group: AudioStreamSynchronized
var _source: AudioStreamWAV
var _pending: AudioStreamWAV
var _labels: PackedStringArray
var _step := -1
var _beats := FIELD_BEATS
var _beat := 0.0
var _dark := false
var _cooldown := 0.0
var _event := false
var _current := 0
var _from := 0
var _progress := 1.0
var _trim := 1.0
var _modal_gain := 1.0
var _trace := OS.get_cmdline_user_args().has(TRACE)


static func looped(stream: AudioStreamWAV) -> AudioStreamWAV:
	var copy := stream.duplicate() as AudioStreamWAV
	copy.loop_mode = AudioStreamWAV.LOOP_FORWARD
	copy.loop_begin = 0
	# Godot 4.7's WAV mixer can decode the boundary sample inclusively.
	# With QOA, a read at N can expose a stale sample from another frame.
	# End at the last valid sample in every voice, leaving the source intact.
	copy.loop_end = maxi(1, roundi(copy.get_length() * copy.mix_rate) - 1)
	return copy


func play(output: AudioStreamPlayer, source: AudioStreamWAV) -> void:
	_player = output
	# StarterChoice pauses the village. Let its soundtrack continue under
	# the choice while gameplay, dialogue and SFX keep their normal pause.
	_player.process_mode = Node.PROCESS_MODE_ALWAYS
	if _group != null and _player.playing:
		# The V5 chamber and its surface share a player but have different
		# tempi. Release one before starting the other, even on quick exits.
		_pending = source if source != _source else null
		return
	_start(source)


func _start(source: AudioStreamWAV) -> void:
	_source = source
	_pending = null
	_cooldown = 0.
	_event = false
	_dark = false
	_current = 0
	_from = 0
	_step = -1
	_beats = FIELD_BEATS
	_progress = 1.
	var cues: Array[AudioStreamWAV] = [source]
	if source == VILLAGE:
		_beats = VILLAGE_BEATS
		cues.append(NIGHT)
		_labels = ["village", "night"]
	elif source == MIST_AND_WHEAT:
		# The same two-minute performance continues through hits and events.
		_beats = MIST_BEATS
		_labels = ["mist_and_wheat"]
	elif source == FIELD:
		cues.append_array([FIGHT, ENCOUNTER])
		_labels = ["field", "skirmish", "event"]
	else:
		_labels = ["boss"]
	_group = AudioStreamSynchronized.new()
	_group.stream_count = cues.size()
	var frames := 0
	for i in cues.size():
		var loop := looped(cues[i])
		if i == 0:
			frames = loop.loop_end
			_beat = float(frames) / source.mix_rate / _beats
		if loop.mix_rate != source.mix_rate or loop.loop_end != frames:
			push_error("Alternate score has a different beat clock: " + cues[i].resource_path)
			_group.stream_count = 1
			break
		_group.set_sync_stream(i, loop)
		_group.set_sync_stream_volume(i, REST_DB)
	_mix()
	_player.stream = _group
	_player.play()
	if _trace:
		print("MPLJSS_AUDIO ", _labels[0], " ", source.resource_path, " frames=", frames,
				" variations=", _group.stream_count, " trim=", _player.volume_db)


func contact() -> void:
	if _source == FIELD:
		_cooldown = QUIET_BEATS * _beat


func event_changed(active: bool) -> void:
	_event = active


func finish() -> void:
	_event = false
	_cooldown = 0.


func advance(dt: float, night: float, paused := false, reward_open := false, pause_menu := false) -> void:
	if _group == null or not is_instance_valid(_player) or _player.stream != _group:
		return
	var previous_gain := _modal_gain
	_modal_gain = move_toward(_modal_gain, MODAL_GAIN if reward_open or pause_menu else 1.0, dt / MODAL_FADE)
	if _pending != null:
		_trim = move_toward(_trim, 0., dt / RELEASE)
		_mix()
		if _trim <= 0.:
			_start(_pending)
		return
	var changed := _trim < 1. or not is_equal_approx(previous_gain, _modal_gain)
	_trim = move_toward(_trim, 1., dt / ATTACK)
	if not paused:
		_cooldown = maxf(0., _cooldown - dt)
	_dark = night > .44 if _dark else night >= .56
	var step := floori(_player.get_playback_position() / _beat) % _beats
	if step != _step:
		_step = step
		var wanted := 0
		if _source == VILLAGE and _dark:
			wanted = 1
		elif _source == FIELD and not pause_menu:
			wanted = 2 if _event else 1 if _cooldown > 0. else 0
		if wanted != _current and wanted < _group.stream_count and _progress >= 1.:
			_from = _current
			_current = wanted
			_progress = 0.
			if _trace:
				print("MPLJSS_CUE ", _labels[_from], " -> ", _labels[_current],
						" beat=", step, " playback=", _player.get_playback_position())
	if _progress < 1.:
		var duration := _beat * (.90 if _source == VILLAGE else .53)
		_progress = minf(1., _progress + dt / duration)
		changed = true
	if changed:
		_mix()


func _mix() -> void:
	# Day and night share the same performances. Unity-sum fades keep the
	# shared instruments level. Independent field cues still use equal power.
	var fade := smoothstep(0., 1., _progress)
	var incoming := fade if _source == VILLAGE else sin(fade * PI * .5)
	var outgoing := 1. - fade if _source == VILLAGE else cos(fade * PI * .5)
	for i in _group.stream_count:
		var gain := incoming if i == _current else outgoing if i == _from else 0.
		var db := linear_to_db(_trim * _modal_gain * gain) if _trim * _modal_gain * gain > .00000001 else REST_DB
		_group.set_sync_stream_volume(i, db)

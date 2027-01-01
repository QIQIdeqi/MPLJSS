extends SceneTree
## Use real time (no --fixed-fps). A live bus probe checks decoded audio and
## synchronized variations. It does not substitute for the menu/field listen.
const MIX := preload("res://scripts/audio/chip_arrangement.gd")
const BOSS := preload("res://audio/Music_Boss.wav")
const VILLAGE_FRAMES := 3256615
var output := AudioStreamPlayer.new()
var music := MIX.new()
var capture := AudioEffectCapture.new()
var failures := 0
var checks := 0


func _initialize() -> void:
	_run.call_deferred()


func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(message)
	else:
		print("PASS ", message)


func _listen(seconds: float, night := 0., hold := false) -> void:
	var then := Time.get_ticks_usec()
	var start := then
	var wraps := 0
	var position := output.get_playback_position()
	var sample_count := 0
	var energy := 0.
	var peak := 0.
	var worst := 0.
	capture.clear_buffer()
	while Time.get_ticks_usec() - start < seconds*1e6:
		await process_frame
		var now := Time.get_ticks_usec()
		if hold:
			music.contact()
		music.advance((now-then)*.000001, night)
		then = now
		var pos := output.get_playback_position()
		if pos < position-.15:
			wraps += 1
		position = pos
		var total := 0.
		var village := music._source == MIX.VILLAGE
		for i in music._group.stream_count:
			var gain := db_to_linear(music._group.get_sync_stream_volume(i))
			total += gain if village else gain * gain
		var expected := music._trim if village else music._trim * music._trim
		worst = maxf(worst, absf(total - expected))
		var n := capture.get_frames_available()
		if n:
			for value in capture.get_buffer(n):
				energy += value.length_squared()
				peak = maxf(peak, maxf(absf(value.x), absf(value.y)))
			sample_count += n
	var level := linear_to_db(sqrt(energy / maxf(1., sample_count*2.)))
	var cue: String = music._labels[music._current]
	print("MIX_PROBE ", cue, " frames=", sample_count, " wraps=", wraps, " dBFS=", level,
			" peak=", peak, " fade_error=", worst, " position=", position)
	check(worst < .001 and output.playing and output.bus == &"Music" and output.volume_db == -15.,
			"Single player, consistent mix, scene trim retained • " + cue)
	check(sample_count > seconds*19000 and level > -55. and peak < .5, "Decoded Music bus • " + cue)
	if seconds > music._source.get_length():
		check(wraps == 1, "One continuous wrap • " + cue)


func _check_wrap(loop: AudioStreamWAV, label: String) -> void:
	# Exercise the imported codec over the real boundary. Metadata alone
	# cannot catch the single bad sample heard when a QOA loop ends at N.
	var decoder := loop.instantiate_playback()
	decoder.start()
	var count := 0
	var window := PackedVector2Array()
	while count < loop.loop_end + 16:
		var block := decoder.mix_audio(1., 1024)
		if block.is_empty():
			break
		if count + block.size() > loop.loop_end - 16:
			window.append_array(block.slice(maxi(0, loop.loop_end - 16 - count),
					mini(block.size(), loop.loop_end + 16 - count)))
		count += block.size()
	decoder.stop()
	var jump := 0.
	for i in range(1, window.size()):
		var delta := (window[i] - window[i-1]).abs()
		jump = maxf(jump, maxf(delta.x, delta.y))
	check(window.size() == 32 and jump < .035, "Decoded loop seam " + str(jump) + " • " + label)


func _run() -> void:
	if not OS.get_cmdline_user_args().has("--migration-test"):
		quit(2)
		return
	Engine.max_fps = 60
	output.bus = &"Music"
	output.volume_db = -15.
	root.add_child(output)
	var bus := AudioServer.get_bus_index(&"Music")
	capture.buffer_length = .75
	var slot := AudioServer.get_bus_effect_count(bus)
	AudioServer.add_bus_effect(bus, capture)
	var long_test := OS.get_cmdline_user_args().has("--loops")
	for pair in [[MIX.VILLAGE, VILLAGE_FRAMES], [MIX.NIGHT, VILLAGE_FRAMES], [MIX.FIELD, 729920],
			[MIX.ENCOUNTER, 729920], [MIX.FIGHT, 729920], [BOSS, roundi(BOSS.get_length()*44100)]]:
		var loop := MIX.looped(pair[0])
		check(loop.mix_rate == 44100 and loop.stereo and loop.loop_mode == AudioStreamWAV.LOOP_FORWARD \
				and loop.loop_begin == 0 and loop.loop_end == pair[1] - 1 and pair[0].loop_mode == AudioStreamWAV.LOOP_DISABLED,
				"Last valid sample and untouched import • " + pair[0].resource_path)
		if long_test and AudioServer.get_mix_rate() == loop.mix_rate:
			_check_wrap(loop, pair[0].resource_path)
	music.play(output, MIX.VILLAGE)
	check(absf(music._beat - 60.0 / 78.0) < .0001, "Bridge Wind follows the 78 BPM village clock")
	var full_loop := MIX.VILLAGE.get_length() + .5
	await _listen(full_loop if long_test else 1.4)
	var day := music._group
	check(day.stream_count == 2 and music._current == 0, "Daylight uses Bridge Wind")
	await _listen(full_loop if long_test else 1.6, 1.)
	check(music._group == day and music._current == 1, "Night at the next beat, no playback restart")
	await _listen(.9, .50)
	check(music._current == 1, "Twilight hysteresis")
	paused = true
	var position := output.get_playback_position()
	await _listen(.55, .50)
	check(not output.stream_paused and output.get_playback_position() != position and music._group == day,
			"Village music continues through a paused starter selection")
	paused = false
	await _listen(1.6)
	check(music._current == 0 and music._group == day, "Dawn restores the original loop")
	music.play(output, MIX.FIELD)
	await _listen(1.5)
	var field := music._group
	check(absf(music._beat - 60.0 / 116.0) < .0001, "Field clock returns to 116 BPM")
	check(field.stream_count == 3 and music._source == MIX.FIELD and music._current == 0, "Exploration")
	check(output.process_mode == Node.PROCESS_MODE_ALWAYS, "Field music continues while gameplay is paused")
	music.contact()
	await _listen(17.1 if long_test else 1.5, 0., true)
	check(music._current == 1 and music._group == field, "Successful hits engage the skirmish voice")
	music.event_changed(true)
	await _listen(17.1 if long_test else 1.5, 0., true)
	check(music._current == 2 and music._group == field, "World event has priority even during combat")
	music.event_changed(false)
	await _listen(1.4)
	check(music._current == 1, "No combat chatter between hits")
	await _listen(5.)
	check(music._current == 0, "Exploration returns after ten quiet beats")
	music.play(output, BOSS)
	await _listen(1.8)
	check(music._source == BOSS and music._group.stream_count == 1, "Boss keeps its separate original tempo")
	music.play(output, MIX.FIELD)
	await _listen(1.5)
	check(music._source == MIX.FIELD and music._current == 0, "Return from the chamber")
	music.play(output, BOSS)
	music.play(output, MIX.FIELD)
	await _listen(.65)
	check(music._source == MIX.FIELD and music._pending == null, "Rapid return cancels a pending switch")
	music.play(output, MIX.MIST_AND_WHEAT)
	await _listen(.8)
	var outdoors := music._group
	var song := outdoors.get_sync_stream(0) as AudioStreamWAV
	check(music._source == MIX.MIST_AND_WHEAT and outdoors.stream_count == 1 and is_equal_approx(music._beat, .75),
			"Mist and Wheat plays alone at 80 dotted quarters per minute")
	check(song.stereo and song.mix_rate == 48000 and song.loop_mode == AudioStreamWAV.LOOP_FORWARD \
			and song.loop_begin == 0 and song.loop_end == 120 * 48000 - 1, "Full two-minute field loop")
	var before := output.get_playback_position()
	music.event_changed(true)
	await _listen(1.2, 0., true)
	music.event_changed(false)
	check(music._group == outdoors and music._current == 0 and output.get_playback_position() > before,
			"Events and hits keep the outdoor song running")
	output.seek(119.5)
	await _listen(1.2)
	check(music._group == outdoors and output.get_playback_position() < 1.5, "Field song wraps to the first bar")
	output.stop()
	AudioServer.remove_bus_effect(bus, slot)
	output.queue_free()
	await process_frame
	print("GREYFORD_SCORE ", checks-failures, "/", checks)
	quit(int(failures > 0))

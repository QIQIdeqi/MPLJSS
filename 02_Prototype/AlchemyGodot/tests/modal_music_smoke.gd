extends SceneTree

const SCORE := preload("res://scripts/audio/score.gd")
const MIX := preload("res://scripts/audio/chip_arrangement.gd")
class Draft extends Control:
	var mode := "reward"
class Hud extends Node:
	var panel := ""
class Stage extends Node:
	var quality_rune_panel: Draft

var failures := 0
func check(value: bool, message: String) -> void:
	if value:
		print("PASS ", message)
	else:
		failures += 1
		push_error(message)

func _initialize() -> void:
	_run.call_deferred()

func wait_real(seconds: float) -> void:
	var until := Time.get_ticks_msec() + int(seconds * 1000.)
	while Time.get_ticks_msec() < until:
		await process_frame

func _run() -> void:
	Engine.max_fps = 60
	var stage := Stage.new()
	root.add_child(stage)
	var interface := Node.new()
	interface.name = "Interface"
	stage.add_child(interface)
	var hud := Hud.new()
	hud.name = "CombatHUD"
	interface.add_child(hud)
	var draft := Draft.new()
	stage.quality_rune_panel = draft
	stage.add_child(draft)
	draft.hide()
	var player := AudioStreamPlayer.new()
	player.bus = &"Music"
	player.volume_db = -15.
	stage.add_child(player)
	var capture := AudioEffectCapture.new()
	capture.buffer_length = 2.0
	var bus := AudioServer.get_bus_index(&"Music")
	var slot := AudioServer.get_bus_effect_count(bus)
	AudioServer.add_bus_effect(bus, capture)
	var score := SCORE.new()
	stage.add_child(score)
	score.attach(&"test", null, null)
	score.music.play(player, MIX.FIELD)
	score.music.contact()
	await wait_real(1.5)
	check(score.music._current == 1, "real synchronized skirmish selected")
	var samples := capture.get_buffer(capture.get_frames_available())
	var energy := 0.0
	for sample in samples:
		energy += sample.length_squared()
	check(samples.size() > 1000 and energy > 0.001, "actual decoded music reaches Music bus")
	var playback := player.get_stream_playback().get_instance_id()
	var start := player.get_playback_position()
	draft.show()
	paused = true
	await wait_real(.45)
	check(player.playing and not player.stream_paused and player.get_stream_playback().get_instance_id() == playback and player.get_playback_position() > start, "reward pause keeps the same advancing playback")
	check(absf(score.music._modal_gain - .15) < .001 and is_equal_approx(player.volume_db,-15.), "reward gain 15 percent without changing user trim")
	hud.panel = "pause"
	await wait_real(1.5)
	check(score.music._current == 0 and score.music._progress >= 1., "pause menu crossfades to synchronized field layer")
	draft.hide()
	await wait_real(.25)
	check(absf(score.music._modal_gain - .15) < .001, "overlap remains ducked until both overlays close")
	hud.panel = ""
	paused = false
	await wait_real(1.5)
	check(score.music._current == 1 and score.music._modal_gain == 1. and player.get_stream_playback().get_instance_id() == playback, "close restores skirmish and gain without restart")
	print("MODAL_MUSIC failures=", failures)
	AudioServer.remove_bus_effect(bus, slot)
	quit(int(failures > 0))

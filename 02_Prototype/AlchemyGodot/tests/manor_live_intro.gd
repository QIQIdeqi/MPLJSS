extends SceneTree
## godot --path . --script res://tests/manor_live_intro.gd -- --migration-test
## The presentation normally attaches to the HD viewport; explicitly drive its
## clock for the same checkpoint / timing checks on headless CI.

const ROOM := "res://scenes/levels/greyford_01_boss.tscn"
const MANOR := preload("res://audio/Music_Manor.wav")
var failures := 0
var checks := 0

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(message)

func stage(incoming := {}):
	var f = load(ROOM).instantiate()
	f.field_seed = 82
	f.stage_active = false
	f.incoming_run = incoming
	root.add_child(f)
	current_scene = f
	f.activate_stage()
	f.set_physics_process(false)
	f.player.set_physics_process(false)
	if DisplayServer.get_name() == "headless" and not incoming.has("manor"):
		f._start_manor_intro(f.player.movement_bounds)
	return f

func key(code: Key) -> void:
	var event := InputEventKey.new()
	event.keycode = code
	event.pressed = true
	root.push_input(event)
	event.pressed = false
	root.push_input(event)

func check_silent(f, context: String) -> void:
	check(not f.music.playing and f.music.stream == null, "no pre-roll • " + context)

func check_handover(f, context: String) -> void:
	var stream: AudioStream = f.music.stream
	if stream is AudioStreamSynchronized:
		check(f._score.music._source == MANOR and stream.stream_count == 1, "dedicated cue • " + context)
		stream = stream.get_sync_stream(0)
	check(not f.player.locked and f.music.bus == &"Music" and f.music.volume_linear < .0001, "silent first frame • " + context)
	check(stream is AudioStreamWAV and stream.mix_rate == 48000 and stream.loop_begin == 0 \
			and stream.loop_end == 4799999 and stream.loop_mode == AudioStreamWAV.LOOP_FORWARD, "100s loop • " + context)
	if DisplayServer.get_name() != "headless":
		check(f.music.playing and f.music.get_playback_position() < .2, "starts at the beginning • " + context)

func run() -> void:
	if not OS.get_cmdline_user_args().has("--migration-test"):
		quit(2)
		return
	var f = stage()
	var at: Vector2 = f.player.position
	var sprite: Rect2 = f.player.art.region_rect
	var clock: float = f.run_time
	var start_hp: float = f.hp
	var cast: float = f.until_attack
	check(f.manor_intro != null and not f.get_node("Interface").visible and f.player.locked,"intro takes control")
	check_silent(f, "opening")
	check(sprite == Rect2(0,112,160,112) and f.player.direction == Vector2.UP,"back cel")
	f._physics_process(5.15)
	check(f.boss.manor.members.is_empty() and not f.boss.art.visible,"no early reveal")
	check(f.boss.manor.state.events[0].points.size()==6,"six warnings")
	key(KEY_ESCAPE)
	f._physics_process(1.0)
	check(paused and is_equal_approx(f.manor_intro.time,5.15),"pause freezes intro")
	check_silent(f, "paused")
	key(KEY_ESCAPE)
	check(not paused,"resume")
	f._physics_process(0.6)
	check(f.boss.manor.members.size()==3,"partial roll call")
	var checkpoint: Dictionary = f.quality_checkpoint_record(f.capture_run()).state
	check(checkpoint.get("resume_manor_intro",false) and not checkpoint.has("manor"),"never save a partial wave")
	f._physics_process(2.45)
	check(f.boss.manor.members.size()==6 and f.enemies.size()==7,"one wave")
	var members: Array = f.boss.manor.members.map(func(m): return m.body.get_instance_id())
	var formation: Array = f.boss.manor.members.map(func(m): return m.body.position)
	check(f.boss.manor.members.map(func(m): return m.manor_role)==["hoe","glean","whip","hoe","glean","hoe"],"roles")
	check(not f.hurt(999) and f.damage_enemy(f.boss.entry,999)==0.0 and f.strike_enemy(f.enemies[1],50)==0,"protected cast")
	f._physics_process(5.0)
	check(f.boss.art.visible and formation==f.boss.manor.members.map(func(m): return m.body.position),"bow and freeze")
	check(f.run_time==clock and f.hp==start_hp and f.boss_fight_seconds==0.0 and f.until_attack==cast,"battle clock isolation")
	check(f.player.position==at and f.player.art.region_rect==sprite,"no hero motion")
	check_silent(f, "bow")
	f._physics_process(1.31)
	check(f.manor_intro==null and f.get_node("Interface").visible and not f.player.locked,"control handed back")
	check_handover(f, "natural end")
	var song: AudioStream = f.music.stream
	check(f.boss.manor.state.events.is_empty() and f.boss.manor._step==1,"first cast consumed")
	check(members==f.boss.manor.members.map(func(m): return m.body.get_instance_id()),"same hands")
	var saved: Dictionary = f.quality_checkpoint_record(f.capture_run()).state
	check(not saved.has("resume_manor_intro") and saved.manor.hands.size()==6,"complete checkpoint")
	for tick in 30:
		f._physics_process(1.0/60.0)
	check(f.boss_fight_seconds>0 and members==f.boss.manor.members.map(func(m): return m.body.get_instance_id()),"no repeat spell")
	check(f.music.stream == song, "combat does not restart the song")
	await create_timer(.48).timeout
	var gain: float = f.music.volume_linear
	check(gain > 0. and gain < db_to_linear(-15.), "partial fade")
	paused = true
	await create_timer(.15).timeout
	check(is_equal_approx(f.music.volume_linear, gain), "pause freezes the fade")
	paused = false
	await create_timer(.95).timeout
	check(is_equal_approx(f.music.volume_db, -15.) and f.music.stream == song, "reaches scene volume once")
	f.queue_free()
	await process_frame
	await process_frame
	f = stage(checkpoint)
	f._physics_process(5.76)
	check_silent(f, "restored introduction")
	key(KEY_ENTER)
	check(f.manor_intro==null and f.enemies.size()==7 and not f.player.locked,"mid-wave skip")
	check_handover(f, "mid-wave skip")
	check(formation==f.boss.manor.members.map(func(m): return m.body.position),"identical positions after skip")
	f.queue_free()
	await process_frame
	await process_frame
	f = stage(saved)
	check(f.manor_intro==null and f.enemies.size()==7 and f.boss.manor._step==1,"combat checkpoint does not restart parade")
	check_silent(f, "restored combat")
	f._physics_process(1.0)
	check(f.player.locked, "restored preparation")
	check_silent(f, "countdown")
	for tick in 65:
		f._physics_process(1.0/60.0)
		if not f.player.locked:
			break
	check_handover(f, "restored control")
	f.queue_free()
	await process_frame
	await process_frame
	f = stage()
	key(KEY_ESCAPE)
	key(KEY_ENTER)
	check(not paused and f.manor_intro==null and f.enemies.size()==7,"skip from pause at frame zero")
	check_handover(f, "skip from pause")
	f.queue_free()
	await process_frame
	await process_frame
	await process_frame
	print("MANOR_LIVE_INTRO checks=",checks," failures=",failures)
	quit(1 if failures else 0)

extends SceneTree
## godot --path . --script res://tests/manor_live_intro.gd -- --migration-test
## The presentation normally attaches to the HD viewport; explicitly drive its
## clock for the same checkpoint / timing checks on headless CI.

const ROOM := "res://scenes/levels/greyford_01_boss.tscn"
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
	check(sprite == Rect2(0,112,160,112) and f.player.direction == Vector2.UP,"back cel")
	f._physics_process(5.15)
	check(f.boss.manor.members.is_empty() and not f.boss.art.visible,"no early reveal")
	check(f.boss.manor.state.events[0].points.size()==6,"six warnings")
	key(KEY_ESCAPE)
	f._physics_process(1.0)
	check(paused and is_equal_approx(f.manor_intro.time,5.15),"pause freezes intro")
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
	f._physics_process(1.31)
	check(f.manor_intro==null and f.get_node("Interface").visible and not f.player.locked,"control handed back")
	check(f.boss.manor.state.events.is_empty() and f.boss.manor._step==1,"first cast consumed")
	check(members==f.boss.manor.members.map(func(m): return m.body.get_instance_id()),"same hands")
	var saved: Dictionary = f.quality_checkpoint_record(f.capture_run()).state
	check(not saved.has("resume_manor_intro") and saved.manor.hands.size()==6,"complete checkpoint")
	for tick in 30:
		f._physics_process(1.0/60.0)
	check(f.boss_fight_seconds>0 and members==f.boss.manor.members.map(func(m): return m.body.get_instance_id()),"no repeat spell")
	f.queue_free()
	await process_frame
	await process_frame
	f = stage(checkpoint)
	f._physics_process(5.76)
	key(KEY_ENTER)
	check(f.manor_intro==null and f.enemies.size()==7 and not f.player.locked,"mid-wave skip")
	check(formation==f.boss.manor.members.map(func(m): return m.body.position),"identical positions after skip")
	f.queue_free()
	await process_frame
	await process_frame
	f = stage(saved)
	check(f.manor_intro==null and f.enemies.size()==7 and f.boss.manor._step==1,"combat checkpoint does not restart parade")
	f.queue_free()
	await process_frame
	await process_frame
	f = stage()
	key(KEY_ESCAPE)
	key(KEY_ENTER)
	check(not paused and f.manor_intro==null and f.enemies.size()==7,"skip from pause at frame zero")
	f.queue_free()
	await process_frame
	await process_frame
	await process_frame
	print("MANOR_LIVE_INTRO checks=",checks," failures=",failures)
	quit(1 if failures else 0)

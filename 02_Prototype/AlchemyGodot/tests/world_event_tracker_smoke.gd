extends SceneTree
const LEGACY := preload("res://tests/legacy_battle_fixture.gd")
var checks := 0
var failures := 0
func _initialize() -> void:
	run.call_deferred()
func expect(ok: bool, what: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(what)

func run() -> void:
	if not OS.get_cmdline_user_args().has("--migration-test"):
		quit(2)
		return
	var field := LEGACY.make_legacy()
	root.add_child(field)
	current_scene = field
	await process_frame
	field.set_physics_process(false)
	field.player.set_physics_process(false)
	var event = field.world_events
	var view: Node2D = event.view
	var panel: Control = field.get_node_or_null("Interface/WorldEventTracker")
	if panel == null:
		expect(false, "production battle mounts the shared tracker")
		quit(1)
		return
	var title: Label = panel.get_node("TaskTitle")
	var body: Label = panel.get_node("TaskDescription")
	var detail: Label = panel.get_node("TaskDetail")
	var icon: TextureRect = panel.get_node("TaskDiamond")
	var scrim: Control = panel.get_node("SoftScrim")
	event.offer(field.player.position + Vector2(46, 0))
	event.kind = event.C.Kind.DEFEND
	view._process(0.0)
	expect(not panel.visible and event.offer_caption() == "开启事件", "unopened event does not advertise its identity")
	var key := InputEventAction.new()
	key.action = &"interact"
	key.pressed = true
	field._unhandled_input(key)
	view._process(0.0)
	var story: Array = event.region_incident()
	expect(panel.visible and title.text == event.name_for_site() and body.text == ("守住" + event.RegionStories.OBJECTS[field.level_id] + "，拦截靠近的魔物" if not story.is_empty() else "守住物资") and icon.visible,
		"real F immediately opens the event and presents the common left tracker")
	expect(event.interaction.is_empty(), "opening event does not channel")
	expect(icon.position.x == panel.content_origin.x and title.position.x >= icon.get_rect().end.x and title.modulate.a == 0.0 and scrim.modulate.a == 0.0, "left anchored text and backdrop start transparent")
	await create_timer(0.52).timeout
	var sent_scrim: float = scrim.modulate.a
	event.elapsed = 4.3
	view._process(0.0)
	expect(detail.text == "事件剩余  %d 秒\n耐久 %d%%\n坚守 %d 秒" % [ceili(event.active_limit()-event.elapsed),ceili(event.objective_hp),ceili(event.DEFEND_TIME-event.elapsed)] and scrim.modulate.a >= sent_scrim and body.text == ("守住" + event.RegionStories.OBJECTS[field.level_id] + "，拦截靠近的魔物" if not story.is_empty() else "守住物资"),
		"hold timer refreshes only the detail, not the panel's entrance")
	await create_timer(1.04).timeout
	expect(title.modulate.a > 0.995 and scrim.modulate.a > 0.995, "text and backdrop arrive fully")
	event.finish(false, "守卫目标已损毁")
	view._process(0.0)
	var feedback = field.get_node("Interface/CombatHUD").feedback
	expect(body.text.is_empty() and title.text.is_empty() and panel.get_node("OutgoingContent").visible,
		"failure clears the tracked objective and preserves its exit fade")
	expect(feedback.visible and feedback._current.get("title")=="事件失败" and feedback._current.get("subject")==event.name_for_site() and feedback._current.get("detail")=="守卫目标已损毁",
		"event failure appears once, with its event and reason on separate lines")
	await create_timer(1.55).timeout
	event.tick(3.7)
	view._process(0.0)
	expect(not panel.visible, "expired event disappears after its exit fade")
	await create_timer(1.55).timeout
	expect(not feedback.visible, "failure banner leaves without blocking play")
	var boss := (load("res://scenes/levels/greyford_01_boss.tscn") as PackedScene).instantiate()
	root.add_child(boss)
	expect(not boss.has_node("Interface/WorldEventTracker"), "boss does not mount a random-event tracker")
	print("WORLD_EVENT_TRACKER checks=%d failures=%d" % [checks, failures])
	quit(int(failures > 0))

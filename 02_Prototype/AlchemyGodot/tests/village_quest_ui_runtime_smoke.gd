extends SceneTree

const VILLAGE := "res://scenes/levels/village_greyford.tscn"
const FIELD := "res://scenes/levels/greyford_01.tscn"
const BOSS := "res://scenes/levels/greyford_01_boss.tscn"
var checks := 0
var failed := 0
var save_dir: String

func _initialize() -> void:
	run.call_deferred()

func expect(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failed += 1
		push_error("VILLAGE_QUEST_UI_RUNTIME: " + label)

func _action(name: StringName) -> InputEventAction:
	var e := InputEventAction.new()
	e.action = name
	e.pressed = true
	return e

func _place(field: Node, target: Vector2) -> void:
	field.player.position = target
	field.update_town(0.18)
	field.update_town(0.18)

func _caption(field: Node, node: String) -> String:
	var label := field.get_node_or_null("Interface/VillageQuestHUD/" + node) as Label
	return label.text if label != null else ""

func run() -> void:
	save_dir = "user://qa/quest_ui_%d_%d" % [OS.get_process_id(), Time.get_ticks_usec()]
	DirAccess.make_dir_recursive_absolute(save_dir)
	var field := (load(VILLAGE) as PackedScene).instantiate()
	field.save_path = save_dir + "/village.cfg"
	root.add_child(field)
	field.set_physics_process(false)
	field.player.set_physics_process(false)
	field.update_town(0.016)
	expect(field.startup_complete, "real village starts")
	var hud := field.get_node_or_null("Interface/VillageQuestHUD") as Control
	var arrow := field.get_node_or_null("Interface/VillageQuestHUD/TaskCompass") as Control
	if hud == null or arrow == null:
		expect(false, "village task mounts a compass in its description row")
		quit(1)
		return
	expect(hud.visible and _caption(field,"TaskTitle") == "队长在找谁" and _caption(field,"TaskDescription") == field.story_plan.find_task("V01").description,
		"HUD shows exact authored task title and description")
	expect("主线" not in _caption(field,"TaskTitle") and not field.hint.text.contains("去西北侧的药屋"), "does not duplicate the top HUD in bottom hint")
	expect(field.town_task_tracks_npc("npc_captain") and not field.town_task_tracks_fog_gate(), "typed target points to captain")
	var turn: Dictionary = field._town_guide_render.duplicate()
	expect(bool(turn.visible) and Vector2(turn.point).is_finite(), "guidance resolves from production spawn")
	var door := Vector2(field.COTTAGE.DOOR.x, field.COTTAGE.DOOR.y - field.COTTAGE.DOOR_HYSTERESIS - 6.0)
	expect(Vector2(turn.point).is_equal_approx(door) and Vector2(turn.point).distance_to(Vector2(392,170)) > 16,
		"V01 outdoors points directly to the pharmacy entry, not a detour waypoint or the hidden captain")
	field.update_town(12.0)
	expect(float(field._town_guide_render.alpha) == 1.0 and hud.visible, "the route stays available even after the former five-second limit")
	_place(field, Vector2(341,231))
	expect(field.cottage.interior_t == 1.0, "production cottage reaches the interior")
	var target: Vector2 = field._town_quest_target(field._town_task_definition()).point
	expect(Vector2(field._town_guide_render.point).is_equal_approx(target), "indoors arrow points directly to the actual NPC")
	_place(field, Vector2(390,180))
	var world = field.village_view.world_view
	world.update_view(0.0)
	field.refresh_town_quest_direction()
	expect(not arrow.visible and hud.visible, "interactable captain hides only the compass")
	# Move only the camera, leaving the player within interaction range.
	# This makes screen-space vs world-distance semantics observable.
	var normal_camera: Vector3 = world.camera.position
	var moved := false
	for offset in range(1, 9):
		world.camera.position = normal_camera + Vector3(offset, 0, 0)
		var item: Dictionary = world.project_story_guide_target(target)
		if item.in_front and not field.QUEST_GUIDE.hides_projected_target(field.get_viewport_rect(), item.point):
			moved = true
			break
	field.refresh_town_quest_direction()
	expect(moved and not arrow.visible and field.hint.visible, "moving the camera does not bring back a bearing while F is available")
	world.camera.position = normal_camera
	field.refresh_town_quest_direction()
	expect(not arrow.visible, "returning the camera preserves interaction priority")
	field.town_input(_action(&"interact"))
	field.update_town(0.016)
	expect(field.active_dialogue != null and not hud.visible and not arrow.visible, "real F dialogue hides task UI")
	field.finish_town_dialogue(false)
	field.update_town(0.016)
	expect(field.town_done(&"V01"), "real AVG completion advanced V01")
	expect(field.town_task_tracks_npc("npc_villager_01") and _caption(field,"TaskTitle") == "药柜里缺了一味草",
		"new step refreshes text and target")
	expect(not field.town_task_tracks_npc("npc_captain") and float(field._town_guide_render.alpha) > 0.0, "new target while indoors guides to the exit")
	_place(field, Vector2(341,245))
	_place(field, Vector2(341,268))
	expect(field.cottage.interior_t == 0.0, "walk through door exits real cottage state")
	_place(field, field.town_dialogue_at(&"V02").location)
	field.town_input(_action(&"interact"))
	expect(field.active_dialogue != null, "second task can be reached and triggered")
	field.finish_town_dialogue(false)
	field.update_town(0.016)
	expect(field.town_task_tracks_fog_gate() and _caption(field,"TaskTitle") == "近郊采药", "gate task has its own typed anchor")
	# After reporting the herbs the gate remains the one objective. The bench is
	# optional, including when the previous plan ran out of stock.
	var prior:Dictionary=field.profile_store.snapshot()
	field.save.set_value("trial","starter","sk_soul_needle")
	field.save.set_value("trial","foraged",true)
	field.save.set_value("trial","seal",true)
	field.save.set_value("trial","bundle",true)
	expect(field.town_task_tracks_npc("npc_villager_01"),"bundle handoff takes priority")
	field.save.set_value("trial","bundle",false)
	field.save.set_value("quality_skills","stock",{})
	field.save.set_value("quality_skills","crafted",{})
	field.save.set_value("quality_skills","loadout",["sk_mist_flask"])
	field.profile_store.material_inventory["dew"]=1
	field.profile_store.material_inventory["mist_moss"]=1
	field.update_town(0.016)
	var journal=field.get_node("QuestJournal")
	var task:Dictionary=field._town_task_definition()
	expect(field.town_task_tracks_fog_gate() and "庄园主" in _caption(field,"TaskTitle") and "迷雾瓶" in task.get("detail","") and "直接出发" in task.get("detail",""),"optional first brew never replaces the actual destination")
	expect("魂针" in journal._formula()[1] and "露水" in journal._formula()[1],"journal explains both halves of the two-bottle route")
	field.profile_store.material_inventory["mist_moss"]=0
	expect(not field.first_mist_available() and "空手" in journal._formula()[0] and "预选" not in field._town_task_definition().get("detail",""),"no false preset or uncraftable recommendation")
	field.save.set_value("quality_skills","stock",{"sk_mist_flask":1})
	expect("已预选 1" in field._town_task_definition().get("detail","") and "已预选 1" in journal._formula()[0],"both views agree after one click at the bench")
	field.profile_store.restore(prior)
	_place(field, field.GATE)
	field.town_input(_action(&"interact"))
	field.update_town(0.016)
	expect(field.entry_select_ui.visible and not arrow.visible and not hud.visible, "outbound preparation modal suppresses village HUD")
	field.queue_free()
	await process_frame
	for scene_path: String in [FIELD, BOSS]:
		var battle := (load(scene_path) as PackedScene).instantiate()
		battle.save_path = save_dir + "/battle.cfg"
		root.add_child(battle)
		expect(battle.combat and not battle.has_node("Interface/VillageQuestHUD") and not battle.has_node("Interface/VillageQuestDirection"),
			"normal and boss battle never instantiate village task views")
		battle.queue_free()
		await process_frame
	for name: String in DirAccess.get_files_at(save_dir):
		DirAccess.remove_absolute(save_dir + "/" + name)
	DirAccess.remove_absolute(save_dir)
	print("VILLAGE_QUEST_UI_RUNTIME: %d checks, %d failed" % [checks, failed])
	quit(1 if failed else 0)

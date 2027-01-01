extends SceneTree
## Real production player input, streamed physics seams, F combat entry and
## independent settlement. Do not teleport the player between wild chunks.
const SCENE := "res://scenes/expedition_rebuild/greyford_wilds.tscn"
const GEN := preload("res://scripts/expedition_rebuild/terrain_chunk_v5.gd")
const SPACE := preload("res://scripts/expedition_rebuild/grid_space.gd")
const OLD_STAGE := "res://scenes/menu.tscn"
const DROPS := preload("res://data/materials/drop_table.gd")
const MATERIALS := preload("res://data/materials/material_data.gd")
var field
var passed := 0
var total := 0

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	root.size=Vector2i(1280,720)
	field=(load(SCENE) as PackedScene).instantiate()
	root.add_child(field)
	current_scene=field
	await frames(8)
	check(field.startup_complete and field.profile_path().is_empty() and not field.is_infinite_field(),"independent entry with empty profile and no legacy stream")
	if not field.startup_complete:
		quit(1)
		return
	check(field.world_events!=null and field.boss_gate_progress==null and not field.portal_ready,"preauthored event controller without old gate progress")
	check(field.active_key==Vector2i.ZERO and not field.boss_gates.has(Vector2i.ZERO),"spawn on plain with no boss gate")
	check(GEN.generate(field.terrain_seed,Vector2i.ZERO).biome=="plain","area-first ground")
	var first_chunk: Dictionary = field.chunks[Vector2i.ZERO]
	var site: Dictionary = first_chunk.sites.front()
	var original: Vector2 = field.player.position
	var dir := Vector2i.RIGHT
	var approach: Vector2=first_chunk.seams[dir].position-Vector2(dir)*60.0
	check(field.lab_can_walk(approach,16.0),"connector opens in actual collision mask")
	var flee: Vector2 = first_chunk.seams[dir].position+Vector2(dir)*60.0
	var a:=route(original,approach,first_chunk)
	check(not a.is_empty(),"start can reach east seam")
	var crossed := await follow(a)
	if crossed:
		crossed = await go(flee)
	await frames(3)
	check(crossed and field.chunk_at(field.player.position)==dir and field.active_key==dir,"WASD crosses real seam; no cut/teleport")
	check(field.hp>0 and field.layout.seed==field.terrain_seed and field.player.position.distance_to(flee)<12.0,"player and run state continuous")
	if not crossed:
		quit(1)
		return
	check(await go(approach),"WASD returns across same open seam")
	await frames(3)
	check(field.chunks[Vector2i.ZERO].sites.front().position==site.position,"backtracking doesn't reroll opportunities")
	check(field.world_events.registered_sites().size()>0,"world event sites registered")
	var event_probe: Vector2 = site.position
	field.player.position=event_probe
	await frames(8)
	check(not field.world_events.markers().is_empty() and not field.portal_ready,"nearby event visible without boss link")
	field.on_world_event_completed(Vector2i.ZERO,event_probe)
	check(not field.portal_ready and field.boss_gate_progress==null,"event completion cannot open a gate")

	var gate := {}
	var full_walk := "--full-walk" in OS.get_cmdline_user_args()
	if full_walk:
		var result := await follow_east_to_door()
		check(result.crossed>=5 and result.max_loaded<=4,"continuous real movement across at least five chunks with bounded streaming")
		gate = result.gate
	else:
		# Fast integration test: only the first seam was physically walked.
		gate = preload("res://tests/wilds_hunt_fixture.gd").east(field, Vector2i(6, 0))
		if not gate.is_empty():
			var point_of_entry: Vector2 = gate.position+Vector2(40,0)
			field.player.position=point_of_entry
			await frames(8)
	check(not gate.is_empty() and field.level >= 10 and field.seen_bosses.size() == 1,"one physical gate after qualifying by level")
	if gate.is_empty():
		quit(1)
		return
	check(field.seen_bosses.has(gate.id) and field.nearest_gate.id==gate.id and (full_walk or field.run_time<30.0),
		"gate is discovered by proximity and never by elapsed time")
	print("GATE SAMPLE run simulation seconds ",snappedf(field.run_time,.1),", first visual notice ",snappedf(field._first_gate_at,.1),", Lv ",field.level)
	press(KEY_F)
	await frames(12)
	check(not field.arena_gate.is_empty() and field.boss!=null and field.player.position.distance_to(gate.position)>10000.0,
		"actual F enters separate existing Boss arena")
	if not is_instance_valid(field.boss):
		quit(1)
		return
	check(field.boss.manor != null and field.boss.display_name == "庄园主", "the Wilds gate enters the granary encounter")
	var journal = field.get_node("QuestJournal")
	check(journal._field_task().title == "击败庄园主", "journal follows the in-place encounter")
	field.boss.preparation = 0.0
	for i in 120:
		await physics_frame
		if field.boss.manor.members.size() == 6:
			break
	var summons: Array = field.enemies.filter(func(e): return e.get("summoned", false))
	check(summons.size() == 6 and summons.all(func(e): return field._rift_arena.has_point(e.body.position)),
		"six scarecrows arrive within the remote chamber bounds")
	var roll: Dictionary = field._roll_material_drops("boss")
	check(roll.size() == 1 and roll.values()[0] == 1 and MATERIALS.ids().has(roll.keys()[0]), "Wilds standard roll is independent of manor victory")
	field.player.position=field._return_gate.position
	await frames(4)
	press(KEY_F)
	await frames(8)
	check(field.arena_gate.is_empty() and field.boss==null and field.seen_bosses.has(gate.id),"retreat returns to the discovered doorway")
	var outdoor_task: Dictionary = journal._field_task()
	check(outdoor_task.title == "野外探索" and "任意首领门" in outdoor_task.next, "journal restores exploration after retreat")
	check(summons.all(func(e): return not field.enemies.has(e) and not is_instance_valid(e.body)),
		"retreat removes every summoned enemy and its body")
	field.player.position=gate.position
	await frames(5)
	press(KEY_F)
	await frames(8)
	check(is_instance_valid(field.boss) and not field.arena_gate.is_empty(),"retreat does not consume the boss gate")
	if not is_instance_valid(field.boss):
		quit(1)
		return
	check(field.boss.manor != null and field.boss.manor.members.is_empty() and field.boss.entry.hp == field.boss.max_hp,
		"re-entry starts a fresh encounter at full health before the first summon")
	var ledger_before: int = field.run_manager.ledger.total()
	preload("res://tests/support/manor_finish.gd").finish(field, 99999.0)
	await frames(690)
	check(field.ended and field.run_victory and field.cleared_bosses.size()==1,"one victory ends the run via actual closure")
	check(field.victory_return_gate and is_instance_valid(field.portal) and not field.player.locked
		and not field.get_node("Interface/RunSettlement").visible and not field.victory_summary_open(),
		"victory enables the shared exit portal without the legacy summary")
	var gain: int = field.run_manager.ledger.total() - ledger_before
	check(gain >= 6 and gain <= 13 and field.save.get_value("quality_skills","manor_formulas",false), "Wilds manor yields one ordinary and 5-12 exclusive ingredients")
	check(ProjectSettings.get_setting("application/run/main_scene")==OLD_STAGE or OS.get_cmdline_user_args().has("--packed-test"),"source formal main scene unmodified")
	if field.victory_return_gate:
		var isolated := String(field.save_path)
		field.player.position = field.portal_position
		press(KEY_F)
		await frames(2)
		check(field.victory_summary_open() and current_scene == field,"standalone validation uses the same confirmation, not automatic app exit")
		if field.victory_summary_open():
			field.battle_summary.return_requested.emit()
			await frames(4)
			check(current_scene != field and current_scene.return_at_fog_gate
				and current_scene.save_path == isolated,"standalone victory reaches the village without writing the campaign profile")
	print("WILDS FLOW %d/%d" % [passed,total])
	quit(0 if total==passed else 1)

func follow_east_to_door() -> Dictionary:
	var crossed:=0
	var max_loaded:=0
	var started:float=field.run_time
	for x in range(13):
		var key:=Vector2i(x,0)
		var chunk:Dictionary=field.chunks.get(key,{})
		if chunk.is_empty():
			break
		var gate:Dictionary=field.boss_gates.get(key,{})
		var edge:Vector2=chunk.seams[Vector2i.RIGHT].position
		var stop:Vector2=edge-Vector2(60,0) if gate.is_empty() else gate.position
		var plan:=route(field.player.position,stop,chunk)
		if plan.is_empty() or not await follow(plan):
			break
		if not gate.is_empty():
			var limit:float=field.run_time-started
			print("DIRECT FIELD WALK ",snappedf(limit,0.1),"s, ordinary kills ",field.kills,", loaded ",max_loaded)
			return {"gate":gate,"crossed":crossed,"max_loaded":max_loaded}
		# This continuous walk exercises streaming. Supply the level fixture
		# only after four crossings, before stepping onto fresh ground.
		if x == 4:
			field.level = 21
		if not await go(edge+Vector2(60,0)):
			break
		await frames(3)
		max_loaded=maxi(max_loaded,field.chunks.size())
		crossed+=1
	return {"gate":{},"crossed":crossed,"max_loaded":max_loaded}

func route(a:Vector2,b:Vector2,chunk:Dictionary) -> PackedVector2Array:
	var grid = SPACE.new()
	grid.setup(chunk)
	var nav:=AStarGrid2D.new()
	nav.region=Rect2i(Vector2i.ZERO,grid.dims)
	nav.cell_size=Vector2.ONE*grid.cell
	nav.offset=grid.origin+Vector2.ONE*grid.cell*.5
	nav.diagonal_mode=AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	nav.update()
	for y in grid.dims.y:
		for x in grid.dims.x:
			var p:=Vector2i(x,y)
			nav.set_point_solid(p,not grid.clear_at(grid.cell_center(p),16.0))
	var path:=nav.get_point_path(grid.point_cell(a),grid.point_cell(b))
	if not path.is_empty():
		path.append(b)
	return path

func follow(path:PackedVector2Array) -> bool:
	for p: Vector2 in path:
		if not await go(p):
			return false
	return true

func go(goal: Vector2) -> bool:
	for i in 350:
		_resolve_upgrade()
		field.hp=76.0
		release()
		var d:Vector2=goal-field.player.position
		if d.length()<5.2:
			return true
		if absf(d.x)>2.7: Input.action_press("move_right" if d.x>0 else "move_left")
		if absf(d.y)>2.7: Input.action_press("move_down" if d.y>0 else "move_up")
		await physics_frame
	release()
	print("WALK STOP at ",field.player.position," desired ",goal)
	return false

func release() -> void:
	for a in ["move_left","move_right","move_up","move_down"]:
		Input.action_release(a)

func press(k:Key) -> void:
	for down in [true,false]:
		var event:=InputEventKey.new()
		event.keycode=k
		event.physical_keycode=k
		event.pressed=down
		root.push_input(event)

func _resolve_upgrade() -> void:
	# Closing the view alone leaves a pending level reward and immediately pauses travel again.
	if is_instance_valid(field) and field.skill_alchemy_open():
		var inv = field.quality_battle.runes
		if not inv.queue.is_empty():
			inv.decline(inv.queue[0].id)
		if field.skill_alchemy_open():
			field.toggle_skill_alchemy()

func frames(n:int) -> void:
	for i in n:
		_resolve_upgrade()
		await physics_frame

func check(ok:bool,message:String) -> void:
	total+=1
	if ok:
		passed+=1
	else:
		push_error(message)

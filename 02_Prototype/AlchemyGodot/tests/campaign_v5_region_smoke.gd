extends SceneTree
## Per-scene integration; no mocked field/renderer, no persistent user profile.
## Kind-completion receipts here are fixtures; this is not an event timing test.
const CHUNK := preload("res://scripts/expedition_rebuild/terrain_chunk_v5.gd")
const CATALOG := preload("res://levels/catalog.tres")
var checks := 0
var errors := 0
func _initialize() -> void:
	run.call_deferred()
func expect(ok: bool, why: String) -> void:
	checks += 1
	if not ok:
		errors += 1
		push_error(why)
func run() -> void:
	var only := OS.get_cmdline_user_args()
	for region: StringName in CHUNK.REGIONS:
		if not only.is_empty() and not String(region) in only: continue
		var definition = CATALOG.find_level(region)
		var stage = load(definition.scene_path).instantiate()
		stage.field_seed = 27711
		var file: String = "user://qa_campaign_%d_%s.cfg" % [OS.get_process_id(),region]
		stage.save_path = file
		root.add_child(stage)
		current_scene = stage
		expect(stage.has_method("is_campaign_stream") and stage.startup_complete and stage.stage_active, "%s V5 real entry" % region)
		if not stage.startup_complete:
			stage.free()
			continue
		expect(stage.infinite_layout == null and not stage.chunks.is_empty() and stage.world_events != null, "No legacy generator")
		var origin: Dictionary = stage.chunks[Vector2i.ZERO]
		expect(origin.campaign_region == String(region) and origin.biome == CHUNK.REGIONS[region][1], "Correct geographical identity")
		expect(stage.lab_can_walk(stage.player.position,12.0) and origin.grid.height_px.size()==CHUNK.W*CHUNK.W, "Safe spawn / full height grid")
		expect(stage.enemy_config==definition.enemy_config and not stage.world_events.registered_sites().is_empty(),"Resident events and original enemy rows")
		expect(stage.capture_run().get("campaign_generator")==5, "Marked checkpoint")
		# Neighbour seam also comes from a different signed coordinate.
		var job = load("res://scripts/expedition_rebuild/field_v5.gd").ChunkJob.new()
		job.compute(27711,Vector2i.LEFT,0.0,region)
		var neighbour: Dictionary = stage._load_chunk(Vector2i.LEFT,job.payload,job)
		var left: Dictionary=origin.seams[Vector2i.LEFT]
		var right: Dictionary=neighbour.seams[Vector2i.RIGHT]
		expect(not neighbour.is_empty() and neighbour.campaign_region==String(region) and left.position==right.position and left.width_cells==right.width_cells and left.height_px==right.height_px, "Async payload matches height/width/center on negative seam")
		expect(stage.lab_can_walk(left.position,8.0) and stage._chunk_nav.has(Vector2i.LEFT), "Both sides crossable, routes installed")
		var fingerprint := hash(neighbour.grid.open)
		stage._retire_chunk(Vector2i.LEFT)
		neighbour = stage._load_chunk(Vector2i.LEFT)
		expect(fingerprint==hash(neighbour.grid.open) and neighbour.campaign_region==String(region), "Evict/revisit deterministic")
		for seed_ in [27711,7919,1847]:
			var m1 := CHUNK.generate(seed_,Vector2i(2,1),false,region)
			var m2 := CHUNK.generate(seed_,Vector2i(2,2),false,region)
			expect(m1.seams[Vector2i.DOWN].position==m2.seams[Vector2i.UP].position and m1.seams[Vector2i.DOWN].height_px==m2.seams[Vector2i.UP].height_px,"Cross-seed seam, %d" % seed_)
		var not_loaded := Vector2i(230,230)
		expect(not stage.on_world_event_completed(not_loaded,not_loaded*CHUNK.SPAN) and stage.boss_gate_progress.completed.is_empty(), "Reject off-map receipts")
		var old_state:Dictionary = stage.capture_run()
		old_state.erase("campaign_generator")
		var scene_path: String = stage.scene_file_path
		var run_id: String = stage.run_manager.run_id
		# Issue legitimate event-completion callbacks from resident chunks.
		for n in range(6):
			var k := Vector2i(n,0)
			var c: Dictionary = stage._load_chunk(k)
			var at: Vector2 = c.start
			stage.on_world_event_completed(k,at)
			if stage.portal_ready: break
		expect(stage.portal_ready and stage.boss_gate_progress.gate_position.is_finite(),"Campaign mechanics unlock mapped Boss")
		if not stage.portal_ready:
			stage.free()
			continue
		stage.player.position=stage.portal_position
		expect(stage.request_boss_gate() and stage.portal_dialog.visible,"Actual campaign confirmation dialog")
		stage.portal_dialog.confirmed.emit()
		var arena = current_scene
		expect(arena!=stage and arena.scene_file_path != scene_path and arena.stage_is_boss and arena.level_id == definition.boss_level_id and arena.boss!=null,"Dedicated original Boss arena")
		if arena!=stage:
			expect(arena.run_manager.run_id==run_id and arena.boss.display_name==CATALOG.find_level(definition.boss_level_id).boss_name,"Run ledger and original named boss")
			var old = arena.prepare_stage(region,old_state)
			expect(old != null and not old.has_method("is_campaign_stream") and old.is_infinite_field(),"Legacy checkpoint uses original geometry")
			if old: old.free()
		current_scene=null
		arena.free()
		await process_frame
		DirAccess.remove_absolute(ProjectSettings.globalize_path(file))
		print("CAMPAIGN V5 ",region," cumulative=",checks-errors,"/",checks)
	print("CAMPAIGN V5 TOTAL ",checks-errors,"/",checks)
	quit(0 if checks>0 and not errors else 1)

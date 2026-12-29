extends SceneTree

const CATALOG := preload("res://scripts/skills/quality_skill_catalog.gd")
const STEP := 1.0 / 60.0
const RUNES := preload("res://scripts/skills/quality_rune_catalog.gd")
var stage: Variant
var failures := 0
var checks := 0
var output := ""
var use_hd := false

func _initialize() -> void:
	_run.call_deferred()

func _check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("FAIL ",label)

func _run() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--preview-dir="):
			output = arg.trim_prefix("--preview-dir=")
	change_scene_to_file("res://scenes/menu.tscn")
	await scene_changed
	current_scene.get_node("Actions/SkillTest").pressed.emit()
	await scene_changed
	stage = current_scene
	_check(stage.startup_complete and stage.quality_battle != null, "official menu opens the quality stage")
	stage.set_physics_process(false)
	stage.player.set_physics_process(false)
	stage._build_panel.hide()
	use_hd = is_instance_valid(stage.hd_view)
	_check(output.is_empty() or use_hd,"image requests use the rendered HD view")
	var count := 0
	var with_pairs := "--all-routes" in OS.get_cmdline_user_args()
	if not output.is_empty():
		DirAccess.make_dir_recursive_absolute(output)
	for id: String in CATALOG.ids():
		var variants := [[]]
		if with_pairs:
			variants.append_array(RUNES.recommendations(id))
		for runes: Array in variants:
			var bindings := []
			for rune in runes:
				bindings.append({"host":id,"rune":rune,"slot":bindings.size(),"level":1})
			var label := "%03d %s %s" % [CATALOG.number(id),id,",".join(runes)]
			var accepted: bool = stage.configure_rune_trial(id,bindings,false,"auto",false,false)
			_check(accepted,label+" accepted")
			if not accepted:
				continue
			_step(26)
			_check(stage.quality_battle.active == [id],label+" active")
			_check(stage.build_casts.has(id),label+" cast")
			for binding in bindings:
				_check(stage.quality_battle.runes.rank(id,binding.rune)==1,label+" bound")
			if not output.is_empty() and use_hd and runes.is_empty():
				await process_frame
				await RenderingServer.frame_post_draw
				var path := output.path_join("%03d-%s.png" % [CATALOG.number(id),id])
				_check(root.get_texture().get_image().save_png(path)==OK,label+" captured")
			_step(90 if not runes.is_empty() else 35)
			count += 1
			if count % 10 == 0:
				await process_frame
	_check(count == (600 if with_pairs else 200),"all previews exercised")
	print("QUALITY_PREVIEW skills=%d trials=%d checks=%d failures=%d hd=%s" % [CATALOG.ids().size(),count,checks,failures,use_hd])
	stage.queue_free()
	await process_frame
	quit(1 if failures else 0)

func _step(frames: int) -> void:
	for frame in frames:
		stage._physics_process(STEP)

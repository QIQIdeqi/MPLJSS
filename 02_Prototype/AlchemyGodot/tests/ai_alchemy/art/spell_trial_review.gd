extends SceneTree
## Real AI trial scene. Freeze a combat instant and compare the same viewport
## twice, with and without the player's spell layer. No standard profile.
const PRACTICE := preload("res://scripts/ai_alchemy/practice.gd")
const TRIAL := "res://scenes/ai_alchemy/trial.tscn"
const STEP := 1.0 / 60.0
# Shape, family, motif, trail, status, primary event, phase within that event.
const CASES := [
	["bolt", "star", "star", "spark", "burn", "flight", 0.57],
	["beam", "tide", "shard", "ribbon", "slow", "beam", 0.22],
	["fan", "crystal", "crescent", "helix", "freeze", "fan", 0.22],
	["ring", "aether", "petal", "lightning", "none", "ring", 0.69],
	["field", "star", "feather", "ribbon", "burn", "zone", 0.39],
	["chain", "tide", "rune", "lightning", "none", "flight", 0.55],
	["orbit", "crystal", "shard", "spark", "none", "orbit", 0.28],
	["sigil", "aether", "crescent", "helix", "root", "sigil", 0.56],
	["trail", "star", "feather", "ribbon", "push", "trail", 0.24],
	["ward", "tide", "petal", "spark", "none", "zone", 0.40],
]
var _folder := ""
var _mode := "hd"
var _errors := 0
var _shots := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, what: String) -> bool:
	if not ok:
		_errors += 1
		printerr("AI_ART_TRIAL_FAIL ", what)
	return ok


func _run() -> void:
	if "--migration-test" not in OS.get_cmdline_user_args() or DisplayServer.get_name() == "headless":
		printerr("需要有画面环境及 --migration-test。")
		quit(2)
		return
	_folder = OS.get_environment("AI_ART_PROOF").replace("\\", "/")
	if not _folder.is_empty() and (not _folder.is_absolute_path() or DirAccess.make_dir_recursive_absolute(_folder) != OK):
		printerr("AI_ART_PROOF 应为可写的绝对目录。")
		quit(2)
		return
	# Load only after project autoloads exist.
	var scene := load(TRIAL) as PackedScene
	if not _check(scene != null, TRIAL):
		quit(1)
		return
	var direction = load("res://scripts/hd2d/art_direction.gd")
	_mode = "hd" if direction.enabled() else "classic"
	var args := OS.get_cmdline_user_args()
	if "--classic-art" in args or "--hd2d-art" in args:
		_check((_mode == "classic") == ("--classic-art" in args), "art switch")
	for i in CASES.size():
		await _trial(scene, i)
	print("AI_ART_TRIAL mode=", _mode, " shots=", _shots, " failures=", _errors)
	quit(int(_errors > 0 or _shots != CASES.size()))


func _trial(scene: PackedScene, i: int) -> void:
	var row: Array = CASES[i]
	var shape: String = row[0]
	var spec := PRACTICE.draft("魔法书画面对照", {"family":row[1], "shape":shape, "cost":2}, i)
	spec.merge({"motif":row[2], "trail":row[3], "status":row[4], "seed":i * 137, "aim":"nearest",
			"speed":320, "power":20, "heal":12 if shape == "ward" else 0,
			"duration":1.8, "radius":2.1, "reach":4.5, "ticks":3, "targets":3,
			"trigger":"moving" if shape == "trail" else "auto", "finish":"none"}, true)
	seed(226)
	var field = scene.instantiate()
	if not _check(field.prepare_ink([spec], {}), shape + " prepare"):
		field.free()
		return
	root.add_child(field)
	current_scene = field
	if not _check(field.startup_complete and is_instance_valid(field.hd_view) and is_instance_valid(field.ink),
			shape + " startup"):
		current_scene = null
		field.queue_free()
		await process_frame
		return
	field.set_physics_process(false)
	field.player.set_physics_process(false)
	field.hd_view.set_process(false)
	var world = field.hd_view.world_view
	world.preview_environment_paused = true
	field.arrange(3)
	# Give the three forward attacks and the relay the same legible targets.
	if shape in ["bolt", "fan", "chain"]:
		for j in 3:
			field.enemies[j].body.position = field.player.position + [Vector2(126,0), Vector2(188,-67), Vector2(206,49)][j]
	field.update_camera(0.0)
	for j in 22:
		field.hd_view._process(STEP)
	await process_frame
	var fx = field.ink.fx
	_check(fx.get_parent() == field.get_node("Interface"), shape + " interface")
	var mark = _advance_to_event(field, row)
	if _check(mark != null, shape + " missing active trajectory"):
		field.hd_view._process(STEP)
		field.controls._process(0.08)
		await RenderingServer.frame_post_draw
		var frame := world.get_viewport() as SubViewport
		var was := frame.render_target_update_mode
		frame.render_target_update_mode = SubViewport.UPDATE_DISABLED
		var anchor := _anchor(world, mark)
		fx.hide()
		await RenderingServer.frame_post_draw
		var without := root.get_texture().get_image()
		fx.show()
		fx.queue_redraw()
		await RenderingServer.frame_post_draw
		var visible := root.get_texture().get_image()
		frame.render_target_update_mode = was
		var changed := _changes(without, visible, anchor)
		_check(changed >= 6, shape + " projected contact pixels " + str(changed))
		_check(fx._world == world, shape + " projected by battle camera")
		print("AI_ART_FRAME ", _mode, " ", shape, " at=", anchor.round(), " pixels=", changed,
				" age=", snappedf(mark.time, 0.001), " live=", fx.active_count())
		_shots += 1
		if not _folder.is_empty():
			var file := "trial_%s_%02d_%s.png" % [_mode, i + 1, shape]
			_check(visible.save_png(_folder.path_join(file)) == OK, file)
	for j in 165:
		field.advance_combat_skills(STEP, false)
	_check(field.ink.stats.healing > 0.0 if shape == "ward" else field.ink.stats.damage > 0.0, shape + " combat receipt")
	field.clear_combat_effects()
	_check(fx.active_count() == 0, shape + " FX cleanup")
	current_scene = null
	field.queue_free()
	await process_frame
	await process_frame


func _advance_to_event(field, row: Array):
	for frame in 210:
		field.advance_combat_skills(STEP, false)
		for mark in field.ink.fx._live:
			if mark.name != row[5] or not mark.alive():
				continue
			if row[0] == "chain" and field.ink.stats.hits < 1:
				continue
			var t: float = mark.time / mark.duration
			if mark.name == "flight":
				t = mark.source.distance_to(mark.target()) / maxf(1.0, mark.source.distance_to(mark.goal))
			if t >= row[6]:
				return mark
	return null


func _anchor(world, mark) -> Vector2:
	var pos: Vector2 = mark.target()
	var t: float = mark.time / mark.duration
	var height := 0.0
	match mark.name:
		"flight": height = 0.23
		"beam":
			height = 0.23
			pos = mark.source.lerp(mark.goal, 0.75)
		"ring": pos += Vector2.RIGHT * mark.radius * t
		"zone", "trail", "sigil": pos += Vector2.RIGHT * mark.radius
		"orbit": pos += Vector2.from_angle(TAU * t) * mark.radius
	return world.screen_at(pos, height)


func _changes(before: Image, after: Image, at: Vector2) -> int:
	var scale := Vector2(after.get_size()) / root.get_visible_rect().size
	var point := Vector2i((at * scale).round())
	var region := Rect2i(point - Vector2i(14, 14), Vector2i(29, 29)).intersection(Rect2i(Vector2i.ZERO, after.get_size()))
	var total := 0
	for y in range(region.position.y, region.end.y):
		for x in range(region.position.x, region.end.x):
			var diff := before.get_pixel(x, y) - after.get_pixel(x, y)
			if absf(diff.r) + absf(diff.g) + absf(diff.b) > 0.10:
				total += 1
	return total

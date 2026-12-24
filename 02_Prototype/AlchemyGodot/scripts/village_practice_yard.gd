extends RefCounted
## Small adapter between the existing town prompt and the existing test stage.
const PLAN := preload("res://scripts/hd2d/village/riverside_layout.gd")
const MAP := preload("res://scripts/village_v2_gameplay_runtime.gd")
const HANDLE := &"village:straw"
var stage: Node2D
var sandbox: SubViewport


func available(map: MAP, feet: Vector2, reach: float) -> bool:
	if map == null or not map.anchors.has("Alchemy"):
		return false
	var p := (feet - map.to_pixel(Vector3.ZERO)) / MAP.PIXELS_PER_METER
	if not map.practice_rect.has_point(p):
		return false
	for at: Vector3 in map.practice_targets:
		if feet.distance_squared_to(map.to_pixel(at)) < reach*reach:
			return true
	return false


func toggle(town: Node2D) -> void:
	if stage:
		stop()
		return
	if town.quest_ui_suppressed() or not available(town.village_layout,town.player.position,town.BASIC_BOLT_REACH):
		return
	sandbox = SubViewport.new()
	sandbox.name = "StrawPractice"
	sandbox.world_2d = World2D.new()
	sandbox.disable_3d = true
	sandbox.gui_disable_input = true
	sandbox.render_target_update_mode = SubViewport.UPDATE_DISABLED
	town.add_child(sandbox)
	# Lazy load breaks the dependency on field.gd (the test stage's base class).
	stage = load("res://scenes/village_practice.tscn").instantiate()
	sandbox.add_child(stage)
	stage.connect_yard(town.village_layout,town.village_view.world_view)


func stop() -> void:
	if stage:
		stage.stop_yard()
		stage = null
		sandbox.queue_free()
		sandbox = null


func present(town: Node2D) -> void:
	# Keep the entire firing line free at either zoom limit. The existing
	# prompt handles edge clamping, left/right choice, rebinding and clicks.
	var camera: Camera3D = town.village_view.world_view.camera
	var center: Vector2 = camera.unproject_position(town.village_layout.practice_targets[1] + Vector3.UP * 0.69)
	var gap := 0.0
	for target: Vector3 in town.village_layout.practice_targets:
		var side := camera.unproject_position(target + Vector3.UP * 0.69)
		gap = maxf(gap, absf(side.x - center.x))
	town.town_prompt.present(HANDLE, center, "结束练习" if stage else "练习魔法弹",
		null, gap * 1.33 + 20.0)

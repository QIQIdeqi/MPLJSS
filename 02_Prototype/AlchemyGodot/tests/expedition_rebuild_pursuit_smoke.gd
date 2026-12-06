extends SceneTree
## Existing skeleton really walks the curve between distant surface compounds;
## this isolated fixture disables the regular squad's home leash (not physics).
const STAGE := "res://scenes/expedition_rebuild/greyford_hollows.tscn"

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	var scene: Node2D=(load(STAGE) as PackedScene).instantiate()
	scene.field_seed=26
	scene._seed_prepared=true
	root.add_child(scene)
	current_scene=scene
	await physics_frame
	if not scene.startup_complete:
		quit(1)
		return
	scene.encounter._groups.clear()
	var start: Vector2=scene.area_index.fork.center
	var target: Vector2=scene.area_index.ridge.center
	scene.player.position=target
	var wave: Dictionary=scene.add_enemy_at(scene.enemy_config.row_for_kind(0),start,999.0,true)
	var route: PackedVector2Array=scene._gen.find_path(scene.nav,start,target)
	var farthest:=0.0
	var continuous:=true
	var reached:=false
	var arrived_at:=-1
	for step in 6500:
		await physics_frame
		scene.hp=76.0
		if scene.skill_alchemy_open():
			scene.skill_alchemy_panel.close_immediately()
		var at: Vector2=wave.body.position
		continuous=continuous and scene.lab_can_walk(at)
		farthest=maxf(farthest,Geometry2D.get_closest_point_to_segment(at,start,target).distance_to(at))
		if at.distance_to(target)<66:
			reached=true
			arrived_at=step
			break
	var exists: bool=route.size()>20 and not scene.v3_space.segment_clear(start,target,9.0)
	var okay: bool=exists and continuous and reached and farthest>=165.0
	print("HOLLOWS PURSUIT ", "PASS" if okay else "FAIL", " route ",route.size()," reached ",reached," at tick ",arrived_at,
		"; distance away from blocked straight line=",farthest,"; on floor=",continuous)
	quit(0 if okay else 1)

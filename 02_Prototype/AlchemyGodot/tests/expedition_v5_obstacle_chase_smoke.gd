extends SceneTree
## Actual skeleton, terrain shape and routing in the selectable Wilds.
const SCENE := "res://scenes/levels/greyford_wilds.tscn"
const ENEMY := preload("res://scripts/field_enemy.gd")
var field
var checks := 0
var errors := 0

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	field=(load(SCENE) as PackedScene).instantiate()
	field.field_seed=26
	field.stage_active=false
	field.save_path="user://wilds_obstacle_chase_isolated.cfg"
	root.add_child(field)
	current_scene=field
	field.set_physics_process(false)
	await physics_frame
	var chunk: Dictionary=field.chunks[Vector2i.ZERO]
	var long_runs: Array = chunk.dressing_props.filter(func(p: Dictionary) -> bool: return p.kind=="fence" and maxf(p.bounds.size.x,p.bounds.size.y)>=288.0)
	check(not long_runs.is_empty(),"seed has a genuinely long obstruction")
	if long_runs.is_empty():
		finish()
		return
	var marked: Dictionary = long_runs[0]
	var fence: Rect2 = marked.bounds
	var normal := Vector2.RIGHT if bool(marked.vertical) else Vector2.DOWN
	var depth := fence.size.x if bool(marked.vertical) else fence.size.y
	var a := fence.get_center()-normal*(depth*.5+61.0)
	var b := fence.get_center()+normal*(depth*.5+61.0)
	check(field.lab_can_walk(a,16) and field.lab_can_walk(b,16),"both fence shoulders fit the player")
	check(not field._clip_terrain_bolt(a,b).is_equal_approx(b),"fence also blocks a direct projectile")
	var enemy: Dictionary = field.add_enemy_at(field.enemy_config.row_for_kind(ENEMY.Kind.SKELETON),a,1.0,true,false)
	field.player.position=b
	await physics_frame
	var body: ENEMY=enemy.body
	var swung := false
	var escaped_wall := false
	var penetration := false
	var walked := 0.0
	var prev := body.position
	for i in 600:
		await physics_frame
		var step: Vector2 = field._terrain_enemy_goal(enemy,b)
		body.advance(1.0/60.0,b,func(_amount,_direction): pass,func(_a,_b,_c,_d,_e): pass,
			1.0,step,field._limit_terrain_enemy_motion,func():return true)
		walked+=body.position.distance_to(prev)
		prev=body.position
		if not field.lab_can_walk(prev,7):
			penetration=true
		var along := prev.y if bool(marked.vertical) else prev.x
		var low := fence.position.y if bool(marked.vertical) else fence.position.x
		var high := fence.end.y if bool(marked.vertical) else fence.end.x
		if along<low-7.0 or along>high+7.0:
			escaped_wall=true
		if body.committing_attack():
			swung=true
			break
	check(escaped_wall and not penetration,"ground mob goes around a real fence end, without clipping")
	check(swung and body.position.distance_to(b)<=ENEMY.RANGES[ENEMY.Kind.SKELETON]+1.0,"ordinary combat AI eventually catches the stationary player")
	print("WILDS FENCE CHASE travel ",snappedf(walked,.1)," / direct ",snappedf(a.distance_to(b),.1))
	finish()

func check(yes: bool, what: String) -> void:
	checks+=1
	if not yes:
		errors+=1
		push_error(what)

func finish() -> void:
	print("WILDS FENCE CHASE ",checks-errors,"/",checks)
	quit(int(errors>0))

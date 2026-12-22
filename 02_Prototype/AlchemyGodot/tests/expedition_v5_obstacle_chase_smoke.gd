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
	check_route_samples(a, b)
	var enemy: Dictionary = field.add_enemy_at(field.enemy_config.row_for_kind(ENEMY.Kind.SKELETON),a,1.0,true,false)
	field.player.position=b
	await physics_frame
	var body: ENEMY=enemy.body
	# A pooled body may keep its instance ID while its previous path is stale.
	var stale := {"life_id":body.life_id - 1, "key":Vector2i.ZERO, "target_key":Vector2i.ZERO,
		"radius":8.0, "direct":true, "next":999999, "last":0, "waypoint":b}
	enemy.wilds_route = stale
	field._terrain_enemy_goal(enemy, b)
	check(not is_same(enemy.wilds_route, stale) and enemy.wilds_route.life_id == body.life_id,
		"same actor after pool checkout does not inherit a clear route through a wall")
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


# Reference the original per-sample walk directly, bypassing the fast paths.
func reference_clip(a: Vector2, b: Vector2, radius: float) -> Vector2:
	var prev := a
	var steps := maxi(1, ceili(a.distance_to(b) / 8.0))
	for i in range(1, steps + 1):
		var p := a.lerp(b, float(i) / steps)
		if not field._point_open(p):
			return prev
		if radius > 0.01:
			for j in 8:
				if not field._point_open(p + Vector2.from_angle(TAU * float(j) / 8.0) * radius):
					return prev
		prev = p
	return prev


func check_route_samples(a: Vector2, b: Vector2) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 41972
	for radius: float in [0.0, 1.0, 8.0, 12.0, 27.0]:
		var same := true
		for i in 64:
			var start := a + Vector2(rng.randf_range(-245, 245), rng.randf_range(-245, 245))
			var goal := b + Vector2(rng.randf_range(-245, 245), rng.randf_range(-245, 245))
			if i < 8:
				start = Vector2(float(i), a.y)
				goal = Vector2(-20, a.y + i)
			var expected := reference_clip(start, goal, radius)
			var actual: Vector2 = field._clip_line(start, goal, radius)
			if actual != expected:
				same = false
				break
		check(same, "clip matches 8px probes around fences and chunk edges at radius %s" % radius)


func check(yes: bool, what: String) -> void:
	checks+=1
	if not yes:
		errors+=1
		push_error(what)

func finish() -> void:
	print("WILDS FENCE CHASE ",checks-errors,"/",checks)
	quit(int(errors>0))

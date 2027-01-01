extends SceneTree
const SURFACE := preload("res://scripts/expedition_rebuild/terrain_surface_v5.gd")
const TERRAIN := preload("res://scripts/expedition_rebuild/terrain_chunk_v5.gd")
const ENEMY := preload("res://scripts/field_enemy.gd")
const WILDS := "res://scenes/levels/greyford_wilds.tscn"
var checks := 0
var failures := 0

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool,label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(label)

func run() -> void:
	var grid := {"origin":Vector2(-24,0),"size":Vector2i(4,1),"cell_size":24.0,
		"height_px":PackedFloat32Array([0,0,84,84]),"height_tags":PackedByteArray([0,0,3,2])}
	check(SURFACE.sample_grid(grid,Vector2(23.9,12)) == 0.0,"low bank does not borrow cliff height")
	check(SURFACE.sample_grid(grid,Vector2(24.1,12)) == 84.0,"raised lip remains continuous with cap")
	check(absf(SURFACE.sample_grid(grid,Vector2(24,12),false)-42.0) < .01,"optional visual blend for mesh transect")
	grid.height_tags = PackedByteArray([0,1,1,2])
	check(absf(SURFACE.sample_grid(grid,Vector2(24,12))-42.0) < .01,"gentle ramp interpolates")
	check(SURFACE.sample_grid({},Vector2.ZERO) == 0.0,"legacy plane default")
	# An isolated cliff must not force blending across its lip, even when
	# nearby smooth cells in the same mounted grid use the interior path.
	var patch := {"origin": Vector2(-72, -24), "size": Vector2i(5, 3), "cell_size": 24.0,
		"height_px": PackedFloat32Array([5,8,9,81,84, 4,6,10,83,86, 2,4,11,85,88]),
		"height_tags": PackedByteArray([0,0,0,3,2, 0,0,0,3,2, 0,0,0,3,2])}
	var mounted := SURFACE.new(patch)
	for y in [-24.1, -12.0, 0.0, 6.5, 24.1, 48.0]:
		for x in [-73.0, -60.0, -41.3, -30.5, -12.0, -0.01, 0.0, 0.01, 8.25, 30.0, 48.0]:
			var at := Vector2(x, y)
			check(mounted.sample(at) == SURFACE.sample_grid(patch, at), "cliff neighborhood %s" % at)
	var stage = load(WILDS).instantiate()
	stage.field_seed = 26
	stage.stage_active = false
	root.add_child(stage)
	current_scene = stage
	stage.set_physics_process(false)
	await physics_frame
	var key := Vector2i(-3,3)
	if stage.chunks.has(key):
		stage._retire_chunk(key)
	var layout := TERRAIN.generate(26,key)
	var shape: Dictionary = layout.grid
	var values := PackedFloat32Array()
	values.resize(shape.open.size())
	var tags := PackedByteArray()
	tags.resize(values.size())
	var i := 63*TERRAIN.W+55
	values[i+1]=84.0
	tags[i+1]=3
	values[i+2]=84.0
	tags[i+2]=2
	shape.height_px = values
	shape.height_tags = tags
	stage._load_chunk(key,layout)
	var low: Vector2 = stage._chunk_space[key].cell_center(Vector2i(55,63))
	var high := low + Vector2(48.0,0.0)
	check(stage.has_elevated_surface() and stage.surface_height_px(low) == 0.0
		and stage.surface_height_px(high) == 84.0,"active terrain publishes height in logical pixels")
	check(not stage.ground_contact_between(low,high) and stage.ground_contact_between(high,high),"separate plateaus cannot overlap ground contact")
	check(not stage._loot_path_clear(low,high),"pickup does not attract up the cliff")
	check(not stage.ground_effect_reaches(low,high),"a ground area cannot tag a different plateau")
	check(stage.ground_effect_reaches(high,high) == bool(stage._chunk_space[key].contains(high)),
		"a point on the same floor follows the original movement mask")
	var enemy := ENEMY.new()
	enemy.setup(ENEMY.Kind.BAT,Rect2(-500,-500,1000,1000),GradientTexture2D.new())
	add_to_root_and_check(enemy)
	stage._retire_chunk(key)
	check(stage.surface_height_px(high) == 0.0,"unmounted chunk has no ghost elevation")
	# Remount the same key with normal rolling terrain. Match the general
	# sampler exactly, including negative coordinates and the clamped border.
	var rolling := TERRAIN.generate(26,key)
	stage._load_chunk(key,rolling)
	var origin: Vector2 = rolling.grid.origin
	var span: Vector2 = Vector2(rolling.grid.size) * rolling.grid.cell_size
	var rng := RandomNumberGenerator.new()
	rng.seed = 440321
	for edge in [Vector2.ZERO, Vector2(12,12), span-Vector2(12,12), span-Vector2.ONE]:
		var p: Vector2 = origin + edge
		check(stage.surface_height_px(p) == SURFACE.sample_grid(rolling.grid,p),"clamped border %s" % p)
	for n in 1024:
		var p := origin + Vector2(rng.randf(),rng.randf()) * (span-Vector2.ONE)
		check(stage.surface_height_px(p) == SURFACE.sample_grid(rolling.grid,p),"rolling surface %s" % p)
	stage._retire_chunk(key)
	await physics_frame
	print("WILDS SURFACE CONTACT %d/%d" % [checks-failures,checks])
	quit(1 if failures else 0)

func add_to_root_and_check(enemy: Node2D) -> void:
	root.add_child(enemy)
	var calls := [0]
	var hurt := func(_amount: float,_dir: Vector2): calls[0]+=1
	var deny := func(): return false
	var accept := func(): return true
	enemy.advance(.01,enemy.global_position,hurt,Callable(),0.0,Vector2.INF,Callable(),Callable(),deny)
	check(enemy.state == ENEMY.State.CHASE,"bat doesn't wind up across split levels")
	enemy.advance(.01,enemy.global_position,hurt,Callable(),0.0,Vector2.INF,Callable(),Callable(),accept)
	check(enemy.state == ENEMY.State.WINDUP and calls[0]==0,"legal same height retains normal windup")
	enemy.queue_free()

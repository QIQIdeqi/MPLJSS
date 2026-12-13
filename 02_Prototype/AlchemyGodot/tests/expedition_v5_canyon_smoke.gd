extends SceneTree
const CHUNK := preload("res://scripts/expedition_rebuild/terrain_chunk_v5.gd")
const ENEMY := preload("res://scripts/field_enemy.gd")
const STAGE := "res://scenes/levels/greyford_wilds.tscn"
var checks := 0
var failures := 0

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(label)

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	if not OS.get_cmdline_user_args().has("--migration-test"):
		quit(2)
		return
	var field = load(STAGE).instantiate()
	field.stage_active = false
	field.field_seed = 26
	root.add_child(field)
	current_scene = field
	field.set_physics_process(false)
	await physics_frame
	for key in [Vector2i(0,-1), Vector2i(2,2)]:
		var job = field.ChunkJob.new()
		job.compute(26,key,0.0)
		var chunk: Dictionary = field._load_chunk(key, job.payload, job) if key.x != 0 else field._load_chunk(key)
		var space = field._chunk_space[key]
		var g: Dictionary = chunk.grid
		check(chunk.canyon and g.gorge == CHUNK.generate(26,key).grid.gorge, "deterministic gorge")
		var deck_rows := {}
		for i in g.bridge.size():
			if g.bridge[i]:
				var row: int = i % CHUNK.W if chunk.bridge_axis.y else int(i / CHUNK.W)
				deck_rows[row] = true
		check(deck_rows.size() == 5 + 9, "two distinct deck widths")
		var valid := true
		for i in g.open.size():
			if g.gorge[i]:
				valid = valid and not g.open[i] and i%112 in range(3,109) and int(i/112) in range(3,109)
			if g.bridge[i]:
				valid = valid and g.open[i] != 0
		check(valid, "bridge open, gorge closed and outside seam")
		var along := Vector2(chunk.bridge_axis)
		for landmark: Dictionary in chunk.landmarks:
			if landmark.module == "ford":
				var deck: Vector2 = landmark.center
				check(field._valid_dodge_destination(deck-along*195,deck+along*195), "continuous deck")
		var lip := Vector2i(56,56)
		for j in range(38,74):
			lip = Vector2i(j,56) if along.x else Vector2i(56,j)
			if g.gorge[lip.y*112+lip.x]:
				break
		var far := lip
		while g.gorge[far.y*112+far.x]:
			far += chunk.bridge_axis
		var a: Vector2 = space.cell_center(lip-3*chunk.bridge_axis)
		var b: Vector2 = space.cell_center(far+2*chunk.bridge_axis)
		for radius in [8.0,27.0]:
			var path: Array[Vector2i] = job.routes[radius].get_id_path(space.point_cell(a),space.point_cell(b))
			var crossed := false
			var on_land := true
			for cell in path:
				crossed = crossed or g.bridge[cell.y*112+cell.x] != 0
				on_land = on_land and g.gorge[cell.y*112+cell.x] == 0
			check(on_land and crossed, "enemy route uses deck, not air; radius="+str(radius))
		field.player.position = a
		await physics_frame
		check(space.clear_at(a,28) and space.clear_at(b,28) and not field.lab_can_walk(a.lerp(b,.5)), "banks standable, void blocked")
		check(not field._valid_dodge_destination(a,b) and not field._clip_combo_walk(a,b).is_equal_approx(b), "dash and physical motion blocked")
		check(field._clip_terrain_bolt(a,b).is_equal_approx(b) and field._clip_combo_segment(a,b).is_equal_approx(b) and field._clip_skill_width(a,b,16).is_equal_approx(b), "all shot paths clear")
		var enemy: Dictionary = field.add_enemy_at(field.enemy_config.row_for_kind(ENEMY.Kind.SKELETON), b, 1.0, true, false)
		enemy.hp = 10000.0
		for pierce in [false,true]:
			var hp := float(enemy.hp)
			field.launch_basic_projectile(enemy)
			field.basic_projectiles.back().pierce = pierce
			for tick in 50:
				field.advance_basic_projectiles(0.02)
			check(enemy.hp < hp, "real basic projectile hits across void; pierce="+str(pierce))
		var rock: Vector2 = chunk.terrain_marks[0].center
		check(not field._clip_terrain_bolt(a,rock).is_equal_approx(rock) and not field._clip_combo_segment(a,rock).is_equal_approx(rock) and not field._clip_skill_width(a,rock,16).is_equal_approx(rock), "rock blocks all shot paths")
		var rid: RID = field._gorge_bodies[key].get_rid()
		field._retire_chunk(key)
		check(not field._shot_exclusions().has(rid),"old flight exclusion removed")
		check(not field._gorge_bodies.has(key) and not field._clip_combo_segment(a,b).is_equal_approx(b), "retired chunk no longer traversable")
		var restored: Dictionary = field._load_chunk(key)
		await physics_frame
		check(restored.grid.gorge == g.gorge and field._clip_terrain_bolt(a,b).is_equal_approx(b)
			and not field._clip_combo_walk(a,b).is_equal_approx(b), "restored map and collision rules")
	print("WILDS CANYON ",checks-failures,"/",checks)
	quit(int(failures>0))

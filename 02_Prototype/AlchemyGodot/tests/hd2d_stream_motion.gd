extends SceneTree
## Real renderer and continuous traversal through an actual open V5 seam.
## The view, weather, visibility, prefetch and mount code run as in production.
## Isolate terrain by freezing combat and advancing the actor along cell centres.
## Don't use --fixed-fps here. HD_FRAMES enables a separate capture pass.

const SCENE := "res://scenes/levels/greyford_wilds.tscn"
const CHUNK := preload("res://scripts/expedition_rebuild/terrain_chunk_v5.gd")
const SPACE := preload("res://scripts/expedition_rebuild/grid_space.gd")
const ROUTES := preload("res://scripts/expedition_rebuild/route_grid_v5.gd")
const QUALITY := preload("res://scripts/settings/quality_profile.gd")
const ART := preload("res://scripts/hd2d/art_direction.gd")
const EAST := Vector2i(1,0)
const FIXED_SEED := 26
const SPEED := 4.0
const DELTA := 1.0 / 60.0
var field
var world
var failures := 0
var destination := ""
var enter := 0
var leave := 0
var stages := 0
var cuts := 0
var restored := 0
var _cut_groups: Dictionary = {}
var peak_chunks := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	destination = OS.get_environment("HD_FRAMES").replace("\\","/")
	if "--migration-test" not in OS.get_cmdline_user_args() or DisplayServer.get_name() == "headless":
		push_error("Requires a rendering device and -- --migration-test")
		quit(2)
		return
	if not destination.is_empty() and (not destination.is_absolute_path() or DirAccess.make_dir_recursive_absolute(destination) != OK):
		quit(2)
		return
	var q := clampi(int(OS.get_environment("HD_QUALITY")),0,2) if OS.has_environment("HD_QUALITY") else 2
	var config := root.get_node("GameSettings")
	config.write_value("graphics", "vsync", 0)
	config.write_value("graphics", "quality", QUALITY.encode(QUALITY.PRESETS.values()[q]))
	Engine.max_fps = 0
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	if "--full-hd" in OS.get_cmdline_user_args():
		root.size = Vector2i(1920,1080)
	await process_frame
	seed(FIXED_SEED)
	field = load(SCENE).instantiate()
	field.field_seed = FIXED_SEED
	root.add_child(field)
	current_scene = field
	field.process_mode = Node.PROCESS_MODE_DISABLED
	await process_frame
	world = field.hd_view.world_view
	var route := _find_crossing()
	if route.size() < 4:
		push_error("No route across the test seam")
		quit(1)
		return
	for i in 60:
		_advance(route[0])
		await process_frame
	print("MOTION_DEVICE ", RenderingServer.get_video_adapter_name(), " ",root.size, " HD=", ART.enabled(),
			" tier=",q," seed=",FIXED_SEED," cells=",route.size()," capture=",not destination.is_empty(),
			" surface=",world.get_viewport().size)
	await _travel(route,"east")
	route.reverse()
	await _travel(route,"west")
	_check(enter == 2 and leave > 0, "real seam crossings and neighbour retirement")
	_check(stages > 0, "seeded scenery mounted incrementally")
	if ART.enabled():
		_check(cuts > 0 and restored == cuts, "all obstructing groups recover on return")
	_check(field._chunk_art.has(Vector2i.ZERO) and field.lab_can_walk(field.player.position,8), "original ground on return")
	print("MOTION_END failures=",failures," crossings=",enter," retired=",leave," mounting_frames=",stages,
			" cuts=",cuts," recovered=",restored," peak_chunks=",peak_chunks)
	unload_current_scene()
	# Let the audio thread finish releasing the area's last playing stream.
	await create_timer(0.25).timeout
	quit(int(failures > 0))


func _find_crossing() -> PackedVector2Array:
	var west: Dictionary = field.chunks[Vector2i.ZERO]
	var east := CHUNK.generate(FIXED_SEED,EAST)
	var home := SPACE.new()
	var away := SPACE.new()
	home.setup(west)
	away.setup(east)
	var a := ROUTES.build(home,10.)
	var b := ROUTES.build(away,10.)
	var start := home.point_cell(field.player.position)
	var goal := away.dims / 2
	var closest := INF
	for y in range(goal.y-22,goal.y+22):
		for x in range(away.dims.x/2-9,away.dims.x/2+9):
			var cell := Vector2i(x,y)
			var distance := cell.distance_squared_to(away.dims/2)
			if distance < closest and not b.is_point_solid(cell):
				goal = cell
				closest = distance
	if not is_finite(closest):
		return PackedVector2Array()
	for n in range(0,home.dims.y - 24):
		var row := int(home.dims.y / 2) + (n+1)/2 * (1 if n%2 else -1)
		var out := Vector2i(home.dims.x-1,row)
		var into := Vector2i(0,row)
		if a.is_point_solid(out) or b.is_point_solid(into):
			continue
		var first := a.get_point_path(start,out)
		var second := b.get_point_path(into,goal)
		if first.size() < 6 or second.size() < 6:
			continue
		if not is_equal_approx(first[-1].distance_to(second[0]),float(home.cell)):
			continue
		first.append_array(second)
		return first
	return PackedVector2Array()


func _advance(spot: Vector2) -> void:
	field.player.position = spot
	field.update_camera(DELTA)
	field._stream()
	field._refresh_location()
	field.hd_view._process(DELTA)
	for art: Node3D in field._chunk_art.values():
		art._process(DELTA)
		if not ART.enabled():
			continue
		for group in art.projection.mesh_groups:
			var handle: int = group.get_instance_id()
			if group.group_fade.coverage < .98:
				if not _cut_groups.has(handle):
					_cut_groups[handle] = true
					cuts += 1
			elif _cut_groups.erase(handle):
				restored += 1


func _travel(route: PackedVector2Array, direction: String) -> void:
	var elapsed := PackedFloat64Array()
	var calls := PackedInt32Array()
	var tris := PackedInt32Array()
	var previous: Vector2i = field.chunk_at(route[0])
	var loaded: int = field._chunk_art.size()
	var over16 := 0
	var over33 := 0
	var worst_step := ""
	var worst := 0.0
	var start := Time.get_ticks_usec()
	var tick := start
	for i in range(1,route.size()):
		var steps := ceili(route[i].distance_to(route[i-1]) / SPEED)
		for j in range(1,steps+1):
			var p := route[i-1].lerp(route[i], float(j) / steps)
			_advance(p)
			var at: Vector2i = field.chunk_at(p)
			if at != previous:
				_check(field._chunk_art.has(at) and field._chunk_physics.has(at)
						and not field._art_painters.has(at), "fully dressed ground before entering " + str(at))
				previous = at
				enter += 1
				if not destination.is_empty():
					await _save(direction+"-crossing")
			if field._chunk_art.size() < loaded:
				leave += 1
			loaded = field._chunk_art.size()
			peak_chunks = maxi(peak_chunks, loaded)
			if not field._art_painters.is_empty():
				stages += 1
			if not field.lab_can_walk(p,8.0) or not world.surface_at(p).is_finite():
				_check(false,"invalid footing at "+str(p))
				return
			if not destination.is_empty() and j == steps and i % 20 == 2:
				await _save(direction+"-%03d"%i)
			await process_frame
			var now := Time.get_ticks_usec()
			var interval := float(now-tick)/1000.
			tick = now
			elapsed.append(interval)
			calls.append(int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)))
			tris.append(int(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)))
			if interval > 16.667:
				over16 += 1
			if interval > 33.333:
				over33 += 1
			if interval > worst:
				worst = interval
				worst_step = str(p)+" mounted="+str(loaded)+" staged="+str(field._art_painters.size())
	elapsed.sort()
	calls.sort()
	tris.sort()
	var count := elapsed.size()
	print("MOTION ", JSON.stringify({"direction":direction, "samples":count,
		"ms50":elapsed[count/2],"ms95":elapsed[ceili(count*.95)-1],"ms99":elapsed[ceili(count*.99)-1],
		"worst":worst, "where":worst_step, "over16":over16, "over33":over33,
		"draws50":calls[count/2],"tris50":tris[count/2],"tris_max":tris[-1],
		"fps":snappedf(1000000.0*count/(tick-start),.1)}))


func _save(label: String) -> void:
	await RenderingServer.frame_post_draw
	_check(root.get_texture().get_image().save_png(destination.path_join(label+".png")) == OK, label)


func _check(ok: bool, details: String) -> void:
	if not ok:
		failures += 1
		push_error(details)

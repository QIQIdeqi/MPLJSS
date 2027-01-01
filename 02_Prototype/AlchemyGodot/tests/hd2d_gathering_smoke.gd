extends SceneTree
## Level-one expedition presentation. No profile writes. HD_FRAMES collects
## unedited frames with the production HUD. The two-site overlap is synthetic.
const VIEW := preload("res://scripts/hd_battle_view.gd")
const GATHER := preload("res://scripts/alchemy/quality_gathering.gd")
const STEP := 1.0 / 60
var field
var gather
var world
var failures := 0
var checks := 0
var folder := ""
var seen := {}
var shots := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(result: bool, label: String) -> void:
	checks += 1
	if not result:
		if failures < 9:
			push_error("GATHERING "+label)
		failures += 1


func _run() -> void:
	if "--migration-test" not in OS.get_cmdline_user_args():
		quit(2)
		return
	if DisplayServer.get_name() != "headless":
		folder = OS.get_environment("HD_FRAMES").replace("\\","/")
		if not folder.is_empty() and (not folder.is_absolute_path() or DirAccess.make_dir_recursive_absolute(folder)!=OK):
			quit(2)
			return
		root.size = Vector2i(1920,1080)
		await process_frame
	for id in ["greyford_01","trade_road_02","manor_03","pilgrimage_04","capital_05","greyford_wilds"]:
		await _sample(id)
	_check(seen.size()==GATHER.LANDMARKS.size(), "cover every landmark")
	var stop := Time.get_ticks_msec()+320
	while Time.get_ticks_msec()<stop:
		OS.delay_msec(4)
		await process_frame
	print("GATHERING variants=",seen.size()," checks=",checks," shots=",shots," failures=",failures)
	quit(int(failures>0))


func _sample(id: String) -> void:
	seed(6182)
	# The Wilds picks its pair from a local RNG seeded by the run identifier.
	root.get_node("RunConfig").entry_id = "gathering-index-" + id
	field = load("res://scenes/levels/"+id+".tscn").instantiate()
	field.field_seed = 26 if id=="greyford_wilds" else 4096
	root.add_child(field)
	current_scene = field
	if not is_instance_valid(field.hd_view):
		field.hd_view = VIEW.new()
		field.add_child(field.hd_view)
		field.hd_view.attach(field)
	world = field.hd_view.world_view
	world.preview_environment_paused = true
	world.view_angle = world.ViewAngle.MID
	gather = field.quality_gathering
	field.process_mode = Node.PROCESS_MODE_DISABLED
	await process_frame
	_check(field.startup_complete and field.level==1 and gather!=null, id+" stage")
	_check(is_instance_valid(gather.landmarks), id+" landmarks installed")
	var origin: Vector2 = field.player.position
	field.player.locked = false
	for i in 25:
		field.hd_view._process(STEP)
	_place()
	_check(gather.sites[0].has("position") and not gather.sites[1].has("position"),id+" first site")
	for material: String in gather.material_ids:
		seen[material] = true
	gather.sites[0] = {"position":origin+Vector2(116,-54)}
	gather.sites[1] = {"position":origin+Vector2(-126,63)}
	var stable: Dictionary = gather.snapshot()
	for i in 2:
		_place()
		await process_frame
	for i in 2:
		_check(gather.labels[i].visible and not gather.labels[i].text.contains("采集") and not gather.labels[i].key_view.visible, id+" far")
		var model: MeshInstance3D = gather.landmarks.pieces[i]
		_check(model.visible and model.get_meta("voxel_id")=="regions/site_"+gather.material_ids[i],id+" mesh")
		_check(model.position.is_equal_approx(world.surface_at(gather.sites[i].position)),id+" height")
		_check(model.get_child_count()==0,id+" decorative")
	_check(stable==gather.snapshot(),id+" presentation leaves sites unchanged")
	await _shot(id+"-pair")
	for angle in 3:
		world.view_angle = angle
		for j in 20:
			field.hd_view._process(STEP)
		for k in 32:
			var point := Vector2.from_angle(k*TAU/32)
			gather.sites[0].position = origin + point*59.8
			gather.sites[1].position = origin + point*62.5
			_place()
			_check(gather.labels[0].text.contains("采集") and not gather.labels[1].text.contains("采集"),id+" reach")
			var a: Rect2 = gather.labels[0].get_rect()
			var b: Rect2 = gather.labels[1].get_rect()
			var safe := Rect2(field.project_dash_stamina_anchor()-Vector2(42,66),Vector2(84,96))
			_check(not a.intersects(b),id+" near names intersect")
			_check(not a.intersects(safe) and not b.intersects(safe),id+" hero or meter covered")
			_check(gather.layer.get_rect().encloses(a) and gather.layer.get_rect().encloses(b), id+" canvas")
	gather.sites[0].position = origin+Vector2(60,0)
	gather.sites[1].position = origin+Vector2(132,14)
	_place()
	_check(gather.labels[0].text.contains("采集"),id+" exactly at reach")
	var plate = gather.labels[0]
	var inner := Rect2(Vector2.ZERO,plate.size).grow(-5)
	_check(plate.key_view.visible and inner.encloses(plate.key_view.get_rect()),id+" key inside rim")
	_check(inner.encloses(plate.icon_view.get_rect()) and not plate.key_view.get_rect().intersects(plate.icon_view.get_rect()),id+" item inside rim, separate from key")
	await _shot(id+"-near")
	var key := InputEventAction.new()
	key.action = "interact"
	key.pressed = true
	var drops: int = field.material_drops.size()
	gather._input(key)
	gather._input(key)
	_check(gather.sites[0].harvested and not gather.labels[0].visible, id+" harvested")
	_check(field.material_drops.size()==drops+1 and field.material_drops[-1].material_id==gather.material_ids[0],id+" one reward")
	_check(not is_instance_valid(gather.landmarks.pieces[0]),id+" remove mesh")
	gather.sites[1].position = origin+Vector2(400,0)
	_place()
	_check(not gather.labels[1].visible,id+" name range")
	gather.sites[1].position = origin+Vector2(700,0)
	_place()
	_check(not gather.landmarks.pieces[1].visible, id+" distant site")
	gather.sites[1].position = origin+Vector2(-135,20)
	_place()
	_check(gather.landmarks.pieces[1].visible and gather.landmarks.pieces[1].position.is_equal_approx(world.surface_at(gather.sites[1].position)),id+" return")
	field.player.locked = true
	_place()
	_check(not gather.layer.visible,id+" no hint when locked")
	world=null
	gather=null
	field=null
	unload_current_scene()
	await process_frame
	await process_frame


func _place() -> void:
	gather._physics_process(STEP)
	gather.landmarks._process(STEP)


func _shot(tag: String) -> void:
	if folder.is_empty():
		return
	await process_frame
	await RenderingServer.frame_post_draw
	_check(root.get_texture().get_image().save_png(folder.path_join(tag+".png"))==OK,tag+" export")
	shots += 1

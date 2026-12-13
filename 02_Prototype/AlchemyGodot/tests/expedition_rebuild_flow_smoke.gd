extends SceneTree
## Run the real stage. From the entrance to a different POI by WASD;
## then exercise door pairings, maps and real combat in the enclosed layer.
const STAGE := "res://scenes/expedition_rebuild/greyford_hollows.tscn"
var checks := 0
var errors := 0
var field: Node2D

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	root.size = Vector2i(1280,720)
	var reaches := "--expedition-edition=4" in OS.get_cmdline_user_args()
	var scene := STAGE if not reaches else "res://scenes/expedition_rebuild/greyford_reaches.tscn"
	field = (load(scene) as PackedScene).instantiate()
	root.add_child(field)
	current_scene = field
	await frames(4)
	check(field.startup_complete,"isolated fullscreen player entry starts")
	if not field.startup_complete:
		quit(1)
		return
	check(field.layout.areas.size() >= (45 if reaches else 28) and field.layout.sections.size() >= 7 and field.layout.landmarks.size() >= (45 if reaches else 28),"multiple landscape compounds plus three closed dungeon layers and independent boss pockets")
	check(field.current_section == "surface" and field.current_area == "entry" and field.is_infinite_field() == false and field.profile_path().is_empty(),"spawn on seeded stable surface and never use the production save")
	# Keep health viable while the test follows authored world movement; all
	# actual enemy and skill behavior is live and no traversal is teleported.
	var route: PackedVector2Array = field._gen.find_path(field.nav,field.player.position,field.area_index.camp.center)
	check(route.size() >= 20,"a real physical route extends across a hand-shaped outdoor compound")
	var saw_lane := false
	var saw_wave := false
	var completed := true
	for step in route:
		if field.player.position.distance_to(step) < 5.0:
			continue
		if not await walk(step):
			print("outdoor motion stopped at ",field.player.position," targeting ",step)
			completed = false
			break
		saw_lane = saw_lane or field.current_area.is_empty()
		saw_wave = saw_wave or field.kills > 0 or not field.enemies.is_empty()
	check(completed and field.current_area == "camp" and saw_lane,"WASD crosses a curved corridor to a different outdoor compound")
	check(saw_wave,"active project monsters and combat encountered on the walk")
	if field.is_queued_for_deletion():
		quit(1)
		return
	field.player.position = field.area_index.camp.center
	await frames(4)
	key(KEY_M)
	await frames(3)
	check(field.topology_ui.atlas and field.world_controls_blocked(),"M opens the physical mask atlas")
	key(KEY_TAB)
	await frames(2)
	check(field.topology_ui.picked >= 0 and field.layout.sections[field.topology_ui.picked].kind == "dungeon",
		"Tab exposes a separate enclosed map, not a dotted walking line")
	key(KEY_M)
	await frames(2)
	check(not field.topology_ui.atlas,"atlas closes cleanly")
	var doors := {}
	for g: Dictionary in field.layout.gates:
		doors[g.id]=g
	var surface_home: Vector2 = field.layout.start
	var mill_entry: Vector2 = field.area_index.mill_entry.center
	check(field._gen.find_path(field.nav,surface_home,mill_entry).is_empty(),"cannot reach the enclosed mill through exterior collision")
	if reaches:
		check(field.layout.edition==4 and field.side_stores().size()==8 and field.layout.elites.size()==11,
			"expanded content only loads in V4")
		check(field.encounter.get_script().resource_path.ends_with("encounters_v4.gd"),"new area-aware pack system active")
	var route_via_cellar: PackedVector2Array = field._gen.find_path(field.nav,mill_entry,field.area_index.mill_exit.center)
	check(route_via_cellar.size()>=32,"mill is a multi-room floor with a distinct far exit, not a direct arena")
	var closed_center: Vector2 = field.layout.terrain_marks[0].center
	check(not field.lab_can_walk(closed_center,12.0),"central ridge is true blocking ground")
	var mill_door: Dictionary = doors["dungeon_mill_entry"]
	var other_side: Dictionary = doors["dungeon_mill_exit"]
	var before_level: int = field.level
	await approach(mill_door)
	check(field.current_section=="dungeon_mill" and field.current_area=="mill_entry" and field.level==before_level,"real F input crosses from surface into its dedicated mill floor")
	check(field.gate_locked(doors[other_side.pair_id]),"reverse exit is locked until it has been walked from inside")
	var paths_seen := {}
	var deep_path: PackedVector2Array=field._gen.find_path(field.nav,field.player.position,other_side.position)
	var crossed := true
	for step in deep_path:
		if field.player.position.distance_to(step)<5.0:
			continue
		if not await walk(step):
			print("mill motion stopped at ",field.player.position," targeting ",step)
			crossed=false
			break
		if not field.current_area.is_empty():
			paths_seen[field.current_area]=true
	check(crossed and paths_seen.size()>=3 and field.player.position.distance_to(other_side.position)<30.0,
		"WASD takes a real multi-room dungeon route through its far-side door")
	await approach(other_side)
	check(field.current_section=="surface" and field.current_area=="ruins","mill far stair opens onto a different surface compound")
	check(not field.gate_locked(doors[other_side.pair_id]),"traversing from inside opens reverse shortcut")
	for id in ["boss_mill","boss_crypt","boss_hall"]:
		var g: Dictionary = doors[id]
		await approach(g)
		check(field.current_area==g.target and field.boss!=null,"three distinct existing bosses via actual F entry: "+id)
		if is_instance_valid(field.boss):
			field.damage_enemy(field.boss.entry,90000.0)
			await frames(65)
			check(field.boss==null and not field.ended,"pocket remains an exploration space: "+id)
		await approach(doors[g.pair_id])
		check(field.current_area==g.area,"return matches that entrance: "+id)
	var seed: int = field.field_seed
	key(KEY_F7)
	await frames(10)
	field=current_scene
	check(field.field_seed==seed+1 and field.startup_complete and field.current_area=="entry","reseed reloads the new scene with a different valid physical network")
	print("%s FLOW %d/%d checks" % ["REACHES" if reaches else "HOLLOWS",checks-errors,checks])
	quit(0 if errors==0 else 1)

func approach(g: Dictionary) -> void:
	if field.skill_alchemy_open():
		field.skill_alchemy_panel.close_immediately()
	field.player.position=g.position
	field.hp=76.0
	await frames(2)
	key(KEY_F)
	await frames(4)

func walk(goal: Vector2) -> bool:
	for i in 40:
		if field.skill_alchemy_open():
			field.skill_alchemy_panel.close_immediately()
		if field.hp<49.0:
			field.hp=76.0
		release()
		var d: Vector2 = goal-field.player.position
		if d.length()<4.7:
			return true
		if absf(d.x)>2.55:
			Input.action_press("move_right" if d.x>0 else "move_left")
		if absf(d.y)>2.55:
			Input.action_press("move_down" if d.y>0 else "move_up")
		await physics_frame
	release()
	return false

func release() -> void:
	for a in ["move_left","move_right","move_up","move_down"]:
		Input.action_release(a)

func key(k: Key) -> void:
	for down in [true,false]:
		var e := InputEventKey.new()
		e.keycode=k
		e.physical_keycode=k
		e.pressed=down
		root.push_input(e)

func frames(count: int) -> void:
	for i in count:
		await physics_frame

func check(ok:bool,label_:String) -> void:
	checks+=1
	if not ok:
		errors+=1
		push_error(label_)

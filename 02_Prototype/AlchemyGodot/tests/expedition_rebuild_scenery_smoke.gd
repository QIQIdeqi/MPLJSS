extends SceneTree
const SCENE_ART := preload("res://scripts/expedition_rebuild/scenery_v3.gd")
const GENERATOR := "res://scripts/expedition_rebuild/topology_v3.gd"
const CELL := 24.0
const UNIT := 0.01
var _checks := 0
var _fails := 0

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	var world := Node3D.new()
	root.add_child(world)
	var data: Dictionary = _fixture()
	if not "--fixture" in OS.get_cmdline_user_args() and ResourceLoader.exists(GENERATOR):
		var generator = load(GENERATOR)
		data = generator.generate(26)
		print("SCENERY_V3 source=real grid")
	SCENE_ART.build(world,data,UNIT)
	var scene := world.get_node_or_null("ExpeditionV3Scenery") as Node3D
	_require(scene != null, "authored scenery attaches to any real Godot 3D host")
	if scene == null:
		quit(1)
		return
	var plane := scene.get_node_or_null("WalkMaskLandscape") as MeshInstance3D
	_require(plane != null and plane.material_override is ShaderMaterial, "single continuous terrain plane")
	var raster := (plane.material_override as ShaderMaterial).get_shader_parameter("cartography") as ImageTexture
	var open: PackedByteArray = data.grid.open
	var size: Vector2i = data.grid.size
	_require(raster.get_width() == size.x and raster.get_height() == size.y, "raster dimensions match game collision data")
	var image := raster.get_image()
	var outside := 0
	var mismatch := 0
	var indoor := 0
	for y in size.y:
		for x in size.x:
			var pixel := image.get_pixel(x,y)
			if open[y*size.x+x] == 0:
				outside += 1
			if (pixel.r > .5) != (open[y*size.x+x] != 0):
				mismatch += 1
			if pixel.g > .6:
				indoor += 1
	_require(mismatch == 0 and outside > 0, "mask agrees with every sampled gameplay cell, including closed gaps")
	_require(indoor > 0 and scene.get_node_or_null("DungeonCutawayWalls") != null, "separate underground palette and wall mesh")
	_require(scene.get_node_or_null("RaisedSlateAndRootBanks") != null, "exterior slopes bound the irregular walkable areas")
	_require(scene.find_children("*","CollisionObject3D",true,false).is_empty(), "art owns no hidden movement rules")
	var silhouettes := 0
	for label: String in ["MasonryMillBody","SepulcherArch","FracturedColonnade","LoggingFrame","RiverPilings"]:
		silhouettes += int(not scene.find_children(label+"*","Node3D",true,false).is_empty())
	_require(silhouettes >= 4, "at least four different silhouette classes generated")
	for gate: Dictionary in data.gates:
		var member := scene.get_node_or_null("Outline_" + str(gate.id)) as Node3D
		_require(member != null and Vector2(member.position.x,member.position.z).is_equal_approx(Vector2(gate.position)*UNIT),
				"door sculpture agrees with traversal anchor " + str(gate.id))
	if "--capture" in OS.get_cmdline_user_args():
		await _capture(world, data)
	print("SCENERY_V3 %d/%d PASS" % [_checks-_fails,_checks])
	quit(0 if _fails==0 else 1)

func _fixture() -> Dictionary:
	var s := Vector2i(107,76)
	var open := PackedByteArray()
	open.resize(s.x*s.y)
	var landmarks := [
		{"id":"entry","center":Vector2(240,760),"radius":203.0},
		{"id":"logging_camp","center":Vector2(670,730),"radius":278.0},
		{"id":"marsh_ford","center":Vector2(1080,610),"radius":275.0},
		{"id":"watermill","center":Vector2(1560,460),"radius":184.0},
		{"id":"ruined_hall","center":Vector2(1990,700),"radius":320.0},
		{"id":"crypt","center":Vector2(1210,1420),"radius":235.0},
	]
	var paths := [
		{"points":PackedVector2Array([Vector2(210,760),Vector2(400,760),Vector2(500,700),Vector2(665,730)]),"kind":"trail"},
		{"points":PackedVector2Array([Vector2(660,730),Vector2(767,649),Vector2(911,648),Vector2(1100,610)]),"kind":"trail"},
		{"points":PackedVector2Array([Vector2(1080,640),Vector2(1190,520),Vector2(1310,580),Vector2(1480,500),Vector2(1570,440)]),"kind":"causeway"},
		{"points":PackedVector2Array([Vector2(1560,460),Vector2(1840,460),Vector2(1970,620)]),"kind":"pass"},
		{"points":PackedVector2Array([Vector2(1100,720),Vector2(1160,930),Vector2(999,1120),Vector2(1110,1290),Vector2(1230,1420)]),"kind":"tunnel"},
	]
	for p: Dictionary in paths:
		var widths := PackedFloat32Array()
		widths.resize(p.points.size())
		widths.fill(129.0)
		p.widths = widths
	for y in s.y:
		for x in s.x:
			var p := (Vector2(x,y)+Vector2.ONE*.5)*CELL
			var found := false
			for a: Dictionary in landmarks:
				var v: Vector2 = p - a.center
				var shrink := sin(v.angle()*3.0)*.14 + cos(v.angle()*5.0)*.12
				found = found or v.length() < a.radius*(.72+shrink)
			for a: Dictionary in paths:
				for i in a.points.size()-1:
					found = found or p.distance_to(Geometry2D.get_closest_point_to_segment(p,a.points[i],a.points[i+1])) < 58.0
			open[y*s.x+x] = int(found)
	return {"grid":{"size":s,"cell_size":CELL,"open":open},"seed":541,"paths":paths,
		"sections":[{"id":"dungeon","kind":"dungeon","bounds":Rect2(850,1000,730,720)}],
		"landmarks":landmarks,"gates":[{"id":"ruins","kind":"boss","position":Vector2(1950,720)},
			{"id":"crypt","kind":"dungeon","position":Vector2(1210,1440)}]}

func _capture(world:Node3D,data:Dictionary) -> void:
	if DisplayServer.get_name() == "headless":
		return
	var camera := Camera3D.new()
	camera.current=true
	camera.fov=38.0
	world.add_child(camera)
	var sun := DirectionalLight3D.new()
	sun.light_color=Color("#fff0d0")
	sun.light_energy=.92
	sun.rotation_degrees=Vector3(-50.0,-27.0,0)
	sun.shadow_enabled=true
	world.add_child(sun)
	var soft := WorldEnvironment.new()
	soft.environment=Environment.new()
	soft.environment.background_mode=Environment.BG_COLOR
	soft.environment.background_color=Color("#2f3b3a")
	soft.environment.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR
	soft.environment.ambient_light_color=Color("#cad8d5")
	soft.environment.ambient_light_energy=.45
	world.add_child(soft)
	var count := 0
	for place:Dictionary in data.get("landmarks",[]):
		var id := String(place.id)
		if id not in ["camp","marsh","ruins","mill_winch","crypt_vault","arena_hall","logging_camp","marsh_ford","watermill","crypt","ruined_hall"]:
			continue
		var at := Vector2(place.center)*UNIT
		var focus := Vector3(at.x,0,at.y)
		camera.position = focus+Vector3(0,6.4,6.6)
		camera.look_at(focus)
		await process_frame
		await RenderingServer.frame_post_draw
		var pixels := root.get_texture().get_image()
		_require(pixels != null and pixels.save_png("/tmp/expedition_v3_view_%s.png" % id)==OK, "render "+id)
		count += 1
		if count >= 6: break

func _require(ok:bool,label:String) -> void:
	_checks+=1
	if not ok:
		_fails+=1
		push_error(label)

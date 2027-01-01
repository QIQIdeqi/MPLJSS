extends SceneTree
## Geometry and visibility diagnostics from the real menu/HD-2D scene.
## The camera-envelope checks intentionally inspect edge poses; image quality
## remains a separate framebuffer review and is not claimed by headless tests.
var failures := 0
var check_count := 0
func _initialize() -> void: run.call_deferred()
func check(ok:bool, message:String) -> void:
	check_count+=1
	if not ok: failures+=1
	print(("PASS " if ok else "FAIL ")+message)

func run() -> void:
	var menu=load(ProjectSettings.get_setting("application/run/main_scene")).instantiate()
	menu.save_path="user://greyford_r5_%d.cfg"%OS.get_process_id()
	root.add_child(menu);current_scene=menu;await process_frame
	menu.get_node("Actions/Start").pressed.emit()
	menu.prologue.get_node("Controls/Skip").pressed.emit()
	menu.prologue.get_node("Modal/Confirm/Accept").pressed.emit()
	for n in 9000:
		if current_scene!=menu:break
		await process_frame
	var v=current_scene
	if v==menu:check(false,"actual menu enters village");quit(1);return
	if v.has_node("StoryQueueOverlay"):
		audit_opening_clearance(v.get_node("StoryQueueOverlay")._stage, v.village_view.world_view)
		v.get_node("StoryQueueOverlay/Skip").pressed.emit()
		for i in 120:
			await process_frame
			if not v.has_node("StoryQueueOverlay"):
				break
	if v.has_node("StoryQueueOverlay") or v.player.locked or not v.stage_active:
		push_error("The live opening did not return control to the player")
		quit(1)
		return
	var rig=v.village_view.world_view
	for n in 12:await physics_frame
	var full=rig.scenery.full_layout
	var layout=v.village_layout
	var grass=rig.scenery.grass_surface
	var scenic=full.get_node_or_null("ScenicOutskirts")
	check(scenic!=null and scenic.mesh.get_aabb().size.x>150. and scenic.mesh.get_aabb().size.z>150.,"outskirts extend past maximum normal far-clip reach")
	if scenic==null:quit(1);return
	check(scenic.get_child_count()==0 and not scenic.has_meta("high_gate_floor") and not scenic.has_meta("ground_outline_xz"),"scenic terrain has no collision or walking/grass registration")
	var solids := v.get_node("WalkBoundaries/V2Collision") as StaticBody2D
	var rail_segments := 0
	var rail_counts := {"WestPilgrimWay":0, "WellStair":0, "MillStair":0, "GardenStair":0}
	for edge in full.layout.masonry:
		if not edge.has("stair"): continue
		rail_counts[edge.stair] += 1
		rail_segments += edge.points.size() - 1
		check(full.has_node(edge.id) and solids.has_node(edge.id), edge.id + " has visible masonry and collision")
	for road in rail_counts:
		check(rail_counts[road] == 2, road + " has two side rails")
	audit_movement_shapes(rig, solids, rail_segments)
	audit_story_survey(full.layout, solids)
	var firs:=rig.get_node("AlpineRange/DistantFirs") as MultiMeshInstance3D
	audit_road_and_houses(rig, full, firs)
	var relocated:PackedVector3Array=firs.get_meta("greyford_forecourt_firs",PackedVector3Array())
	var outside:=not relocated.is_empty()
	for at in relocated:
		outside=outside and at.x < -20.39
	check(outside,"the actual distant-forest batch writes "+str(relocated.size())+" former foreground firs outside the west room sightline")
	check(not is_finite(grass.height_at(Vector2(22,0))) and is_zero_approx(layout.sample_rendered_floor(Vector3(22,0,0))),"visual terrain exterior is not registered as playable land")
	var terrain:Array[Dictionary]=[]
	for child in full.get_children():
		if child is MeshInstance3D and (child.has_meta("high_gate_floor") or child.name in [&"ScenicOutskirts",&"River"] or String(child.name).begins_with("QuayStone")):
			var tree:TriangleMesh=child.mesh.generate_triangle_mesh()
			if tree:terrain.append({"node":child,"mesh":tree})
	var misses:=0;var ground_rays:=0
	var orig_size:Vector2i=rig.get_viewport().size
	var orig_logical:Vector2i=rig.get_viewport().size_2d_override
	for size in [Vector2i(1280,720),Vector2i(2560,1080)]:
		rig.get_viewport().size=size
		rig.get_viewport().size_2d_override=size
		print("CAMERA_TEST_SIZE ",rig.camera.get_viewport().get_visible_rect())
		for street in [true,false]:
			rig.street_view=street
			for zoom in [-1.,0.,1.]:
				rig.world_zoom.amount=zoom;rig.world_zoom.target=zoom
				for pos in [layout.vec(layout.layout.markers["01"]),Vector3(-17.6,0,-11.5),Vector3(-17.6,0,0),Vector3(-17.6,0,11.5),Vector3(17.6,0,-11.5),Vector3(17.6,0,0),Vector3(17.6,0,11.5),Vector3(0,0,11.5)]:
					v.player.position=layout.to_pixel(pos)
					rig.update_view(0.)
					var cam:Camera3D=rig.camera
					var rect:=cam.get_viewport().get_visible_rect()
					for u in [.01,.25,.5,.75,.99]:
						for w in [.42,.70,.98]:
							var screen:=rect.position+rect.size*Vector2(u,w)
							var eye:=cam.project_ray_origin(screen)
							var ray:=cam.project_ray_normal(screen)
							if ray.y>=-.02 or eye.y/(-ray.y)>cam.far-2.:continue
							ground_rays+=1
							var seen:=false
							for rec in terrain:
								var n:MeshInstance3D=rec.node
								if not rec.mesh.intersect_segment(n.to_local(eye),n.to_local(eye+ray*cam.far)).is_empty():
									seen=true;break
							if not seen:
								misses+=1
								print("MISSING_SCENIC ",size," ",street," ",zoom," ",pos," ray ",ray)
	check(ground_rays>1000 and misses==0,"sampled "+str(ground_rays)+" downward normal/wide/zoom camera rays, missing terrain "+str(misses))
	rig.get_viewport().size=orig_size;rig.street_view=true;rig.world_zoom.amount=0.;rig.world_zoom.target=0.
	rig.get_viewport().size_2d_override=orig_logical
	var room:=rig.cottage_art.voxel_room as MeshInstance3D
	var slab:=preload("res://scripts/hd_cottage.gd").ROOM_FLOOR
	var roots:=0;var covered:=0;var samples:=0;var highest:=-INF
	for z in range(1,60):
		for x in range(1,87):
			var point:=room.to_global(Vector3(slab.position.x+x*.025,0,slab.position.y+z*.025))
			var local_xz:=Vector2(point.x,point.z)
			samples+=1
			if is_finite(grass.height_at(local_xz)) or is_finite(grass.puddle_ground_height(local_xz)):roots+=1
			var max_y:=-INF
			for rec in terrain:
				var n:MeshInstance3D=rec.node
				var a:=n.to_local(point+Vector3.UP*2);var b:=n.to_local(point-Vector3.UP)
				var hit:Dictionary=rec.mesh.intersect_segment(a,b)
				if not hit.is_empty():max_y=maxf(max_y,n.to_global(hit.position).y)
			highest=maxf(highest,max_y)
			if max_y>room.global_position.y-.03:covered+=1
	check(roots==0,"all "+str(samples)+" real floor-grid points exclude grass roots and exterior puddles")
	check(covered==0 and is_finite(highest),"real outdoor geometry below the room slab: highest "+str(highest)+" m (covered points "+str(covered)+")")
	for pixel in [Vector2(392,170),Vector2(262,166),Vector2(341,198.67),Vector2(341,220),Vector2(341,252)]:
		var foot:Vector3=layout.world_at(pixel)
		print("ROOM_FOOT ",pixel," ",foot," grass ",grass.height_at(Vector2(foot.x,foot.z)))
		check(absf(foot.y-.7)<.0001,"unchanged room/threshold foot plane "+str(pixel))
	var mill=null
	for g in rig.scenery.projected_scenery.mesh_groups:
		if g.has_method("update_wheel_view"):mill=g;break
	check(mill!=null,"mill uses local shell-only occlusion")
	if mill:
		var center:Vector3=mill.wheel_center.global_position
		check(center.distance_to(Vector3(-10.73688,.279545,6.671936))<.0001,"wheel outer center unchanged")
		var rotor:MeshInstance3D=mill.wheel_center.get_node("rotor")
		for p in [Vector2(-12.84,7.52),Vector2(-9.32,9.42),Vector2(-4.94,-.81)]:
			v.player.position=layout.to_pixel(Vector3(p.x,0,p.y));rig.update_view(0.)
			var feet:Vector3=layout.world_at(v.player.position)
			for i in 32:
				rig.scenery.update_occlusion(rig.camera.global_position,feet,1./60.)
			var expected:=.15 if p.y>0 else 1.
			var op:float=mill.scenic_coverage
			print("MILL_VIEW ",p," fade ",op," shell ",mill._last_shell_coverage," group ",mill.group_fade.coverage," rotor solid ",rotor.material_override.shader==preload("res://shaders/hd2d/voxel.gdshader"))
			check(absf(op-expected)<.001 and rotor.material_override.shader==preload("res://shaders/hd2d/voxel.gdshader"),"near wheel reveals shell only; normal distant shell restores "+str(p))
	print("GREYFORD_R5 "+str(check_count-failures)+"/"+str(check_count))
	quit(int(failures>0))


func audit_movement_shapes(rig: Node3D, solids: StaticBody2D, segments: int) -> void:
	var rail_count := 0
	var by_design := {}
	for shape in solids.get_children():
		if shape.has_meta(&"design"):
			var id := str(shape.get_meta(&"design"))
			by_design[id] = int(by_design.get(id, 0)) + 1
		elif shape is CollisionPolygon2D:
			for edge: Dictionary in rig.scenery.full_layout.layout.masonry:
				if edge.has("stair") and str(shape.name).begins_with(edge.id):
					rail_count += 1
					break
	check(rail_count == segments, "each stair wall follows the masonry survey")
	var active := 0
	var passes := 0
	for owner: Node3D in rig.scenery.riverside.pieces:
		var model := owner.get_child(0) as MeshInstance3D
		var parts: Array = model.get_meta(&"movement_shapes", [])
		if preload("res://scripts/hd2d/village/riverside_layout.gd").blocks(owner.get_meta(&"survey")):
			if parts.size() == 1 and parts[0].get_parent() == solids and not parts[0].disabled:
				active += 1
		elif parts.is_empty():
			passes += 1
	check(active == 174 and passes == 16, "174 mounted prop bodies and 16 open decorations")
	var count := 0
	for id in by_design:
		count += int(by_design[id])
	# Fourteen exterior landmarks plus the second gate pier,
	# two cabinet runs, wheel and support plus four mounted yard props.
	check(count == active + 15 + 2 + 2 + rig.scenery.full_layout.yards.size()
			and by_design.get("village/gate", 0) == 2
			and by_design.get("village/interior", 0) == 2
			and by_design.get("village/rotor", 0) == 1
			and by_design.get("village/mill_mount", 0) == 1
			and by_design.get("carpentry/well", 0) == 1,
			"gate gap, interior, mill, well and yards share live model footprints")


func audit_story_survey(plan: Dictionary, solids: StaticBody2D) -> void:
	# Load after SceneTree startup, then exercise the same map the story
	# workbench uses without making or saving an editor resource.
	var chart = load("res://addons/story_workbench/village_map.gd").new()
	chart._survey(plan)
	var remaining: Array[PackedVector2Array] = []
	remaining.append_array(chart._obstacles)
	remaining.append_array(chart._cabinets)
	var unmatched: Array[String] = []
	var inspected := 0
	for actor in solids.get_children():
		if not actor is CollisionShape2D or not actor.has_meta(&"design"):
			continue
		inspected += 1
		var found := false
		for i in remaining.size():
			if _same_base(actor, remaining[i]):
				found = true
				remaining.remove_at(i)
				break
		if not found:
			unmatched.append(str(actor.name) + " " + str(actor.get_meta(&"design")))
	print("STORY_MAP_BASES inspected=", inspected, " unmatched=", unmatched.size())
	check(inspected == 197 and unmatched.is_empty(), "each live model has one matching editor outline " + str(unmatched.slice(0, 5)))
	chart.actor_area = "interior"
	const HOME := preload("res://scripts/cottage_interior.gd")
	check(not chart._allowed(HOME.WORKBENCH) and chart._allowed(HOME.WORKBENCH_APPROACH)
			and chart._allowed(HOME.DOOR) and chart._allowed(HOME.CAPTAIN), "room places actors beside the desk and leaves the door open")
	chart.actor_area = "exterior"
	for bridge: Dictionary in plan.bridges:
		var a: Vector2 = chart._bank(bridge.a)
		var b: Vector2 = chart._bank(bridge.b)
		var middle := a.lerp(b, .5)
		var inner := float(bridge.get("clear_width", bridge.width - .06))
		var span := (float(bridge.width) + inner) * preload("res://scripts/village_v2_gameplay_runtime.gd").PIXELS_PER_METER
		var rail := a.direction_to(b).orthogonal() * span * .25
		check(chart._allowed(middle) and not chart._allowed(middle - rail) and not chart._allowed(middle + rail),
				"story placement keeps the bridge open between both rail faces")
	chart.free()


func _same_base(node: CollisionShape2D, outline: PackedVector2Array) -> bool:
	var center := node.transform * node.shape.get_rect().get_center()
	if not Geometry2D.is_point_in_polygon(center, outline):
		return false
	if node.shape is CircleShape2D:
		for point in outline:
			if absf(point.distance_to(center) - (node.shape as CircleShape2D).radius) > .02:
				return false
		return outline.size() == 12
	var vertices := PackedVector2Array()
	if node.shape is RectangleShape2D:
		vertices = preload("res://scripts/hd2d/model_footprint.gd").corners(node.shape.get_rect(), node.transform)
	elif node.shape is ConvexPolygonShape2D:
		vertices = node.transform * (node.shape as ConvexPolygonShape2D).points
	if vertices.size() != outline.size():
		return false
	for vertex in vertices:
		var matched := false
		for point in outline:
			if point.distance_to(vertex) <= .02:
				matched = true
				break
		if not matched:
			return false
	return true


func audit_opening_clearance(stage: Node3D, rig: Node3D) -> void:
	# Measure the *projected* gap. The captain leans and the camera moves
	# past the projecting bracket, even though the actor is outside the door.
	var sign := rig.cottage_art.exterior.get_node("LintelCrest") as MeshInstance3D
	var camera := rig.camera as Camera3D
	var captain := stage.people["c"] as Sprite3D
	var shape := sign.get_aabb()
	var least := INF
	var frames := 0
	for tick in range(116, 600):
		if tick >= 325 and tick < 565:
			continue
		stage.show_frame(tick * .1)
		var bottom := -INF
		for i in 8:
			var point := sign.to_global(shape.get_endpoint(i))
			bottom = maxf(bottom, camera.unproject_position(point).y)
		for side in [-.20, .20]:
			var hat := captain.to_global(Vector3(side, captain.pixel_size * stage.HERO.STANDING_HEIGHT, 0))
			least = minf(least, camera.unproject_position(hat).y - bottom)
		frames += 1
	var gap := least / camera.get_viewport().get_visible_rect().size.y
	check(frames == 244 and gap > .012, "Full approach and close-up clear the captain's hat in %d exterior poses (%.2f%%)" % [frames, gap * 100.])


func audit_road_and_houses(rig: Node3D, full: Node3D, firs: MultiMeshInstance3D) -> void:
	var approach: Dictionary = full.layout.roads.filter(func(r): return r.id == "WestPilgrimWay")[0]
	var line: PackedVector2Array = full.ground_outline(full.points(approach.points))
	var smallest := INF
	var count := 0
	for row: Dictionary in full.layout.props:
		if str(row.model).get_file() not in ["pine_b","pine_c","oak","oak_b","apple","goldleaf","apricot"]:
			continue
		count += 1
		var model_id := str(row.model)
		if not model_id.contains("/"):
			model_id = "greyford/" + model_id
		var owner: Node3D = rig.scenery.riverside.pieces[full.layout.props.find(row)]
		var model := owner.get_node(NodePath(model_id.get_file())) as MeshInstance3D
		var center := Vector2(model.global_position.x, model.global_position.z)
		var width: float = preload("res://scripts/hd2d/model_footprint.gd").STEM_DIAMETER[model_id]
		var scale3 := model.global_basis.get_scale()
		var radius := maxf(scale3.x, scale3.z) * width * .5
		for i in range(1, line.size()):
			var edge := Geometry2D.get_closest_point_to_segment(center, line[i-1], line[i])
			smallest = minf(smallest, center.distance_to(edge) - radius - float(approach.width)*.5)
	check(count == 83 and smallest > .15, "All 83 trees retained, nearest trunk outside the entry road by %.3f m" % smallest)
	if DisplayServer.get_name() != "headless":
		var west := 0
		var clear := true
		for i in firs.multimesh.instance_count:
			var point := firs.multimesh.get_instance_transform(i).origin
			if point.x < 0 and point.z >= -8.2:
				west += 1
				clear = clear and point.x < -20.39
		check(west == 44 and clear, "All 44 actual west-side fir transforms clear the screen approach")
	var labels := PackedStringArray()
	for plate: Label3D in rig.find_children("*","Label3D",true,false):
		if plate.text in ["药房","工房","魔法书","雾门","磨坊","训练场","观景台"]:
			labels.append(plate.text)
	check(labels.is_empty(), "No building or destination titles in the 3D world " + str(labels))
	var crests := rig.find_children("LintelCrest","MeshInstance3D",true,false)
	var styles := {}
	var mounted := 0
	var fade_count := 0
	for crest: MeshInstance3D in crests:
		var id: String = crest.get_meta("crest")
		styles[id] = true
		if crest.mesh.has_meta("solid_cells") and crest.mesh.has_meta("lintel_pin") \
				and crest.mesh.has_meta("emblem_face") and crest.get_aabb().size.z > .12 \
				and crest.find_children("*","CollisionObject3D",true,false).is_empty():
			mounted += 1
		if id == "elixir":
			var exterior = rig.cottage_art.exterior
			exterior.set_opacity(.25)
			var mat := crest.material_override as ShaderMaterial
			if mat.shader == preload("res://shaders/hd2d/voxel_fade.gdshader") \
					and is_equal_approx(mat.get_shader_parameter("card_opacity"), .25):
				fade_count += 1
			exterior.set_opacity(1.)
			continue
		for group in rig.scenery.projected_scenery.mesh_groups:
			var fade = group.group_fade
			if not fade._pieces.has(crest):
				continue
			var was_clear := is_equal_approx(fade.coverage, 1.)
			fade.update(true, 0., true)
			var mat := crest.material_override as ShaderMaterial
			if mat.shader == preload("res://shaders/hd2d/voxel_fade.gdshader") \
					and is_equal_approx(mat.get_shader_parameter("card_opacity"),fade.occluded_coverage):
				fade_count += 1
			fade.update(not was_clear, 0., true)
			break
	check(crests.size() == 31 and styles.size() == 9 and mounted == 31, "31 deep solid crests, 9 trades, no new input targets")
	check(fade_count == 31, "%d/31 crests fade with the whole building" % fade_count)
	var lanes := 0
	var stairs := 0
	var errors := 0
	for tile in full.get_children():
		if not tile.has_meta("high_gate_floor"):
			continue
		var stepped := tile.has_meta("tread_cells")
		if stepped:
			stairs += 1
		elif tile.has_meta("paving_cells"):
			lanes += 1
		else:
			continue
		var vertices: PackedVector3Array = tile.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
		for i in range(0,vertices.size(),3):
			var normal := (vertices[i+2]-vertices[i]).cross(vertices[i+1]-vertices[i])
			if stepped and absf(normal.y) < .0000001:
				continue
			if normal.y < 0.0:
				errors += 1
			for j in range(i, i+3):
				var lift: float = vertices[j].y - full.height_at(vertices[j].z)
				if lift < (.038 if stepped else .0309) or lift > (.102 if stepped else .0311):
					errors += 1
	check(lanes == 22 and stairs == 4 and errors == 0, "22 graded surfaces, 4 flights and no folded or buried top faces (%d errors)" % errors)
	var grass = rig.scenery.grass_surface
	check(grass.dry_surface_at(Vector2(-13.1364,-2.0747)) == &"stone" \
			and grass.dry_surface_at(Vector2(-14.9878,9.8529)) == &"dirt", "Approach and courtyard follow the paving material")
	check(not is_finite(grass.puddle_ground_height(Vector2(-16.253,3.652))), "No floating puddle through entry stairs")

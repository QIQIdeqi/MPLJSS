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
	var rig=v.village_view.world_view
	for n in 12:await physics_frame
	var full=rig.scenery.full_layout
	var layout=v.village_layout
	var grass=rig.scenery.grass_surface
	var scenic=full.get_node_or_null("ScenicOutskirts")
	check(scenic!=null and scenic.mesh.get_aabb().size.x>150. and scenic.mesh.get_aabb().size.z>150.,"outskirts extend past maximum normal far-clip reach")
	if scenic==null:quit(1);return
	check(scenic.get_child_count()==0 and not scenic.has_meta("high_gate_floor") and not scenic.has_meta("ground_outline_xz"),"scenic terrain has no collision or walking/grass registration")
	check(v.get_node("WalkBoundaries/V2Collision").get_child_count()==215,"unchanged 215 real gameplay collision shapes")
	var firs:=rig.get_node("AlpineRange/DistantFirs") as MultiMeshInstance3D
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

extends SceneTree
## One source scene, two distinct evidence kinds. Headless writes loaded scene
## geometry only. When a real display driver exists, write actual viewport PNGs.
var village
var rig: Node3D
var full: Node3D
var out: String
var material_cache: Dictionary={}
var pieces:=0
var tris:=0
var nverts:=0
var buf: FileAccess
var unique: Dictionary={}
var mats: Dictionary={}
var metadata: Dictionary={}
func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	out=OS.get_environment("GREYFORD_PROOF")
	if out.is_empty() or not out.is_absolute_path():quit(2);return
	DirAccess.make_dir_recursive_absolute(out)
	var start:=Time.get_ticks_usec()
	var menu=load(ProjectSettings.get_setting("application/run/main_scene")).instantiate()
	root.add_child(menu);current_scene=menu
	menu.get_node("Actions/Start").pressed.emit()
	menu.prologue.finish_prologue()
	village=current_scene
	if not village or not "village_layout" in village:push_error("Real menu did not enter village");quit(2);return
	for i in 12:await physics_frame
	rig=village.village_view.world_view;full=rig.scenery.full_layout
	var info={"elapsed_usec":Time.get_ticks_usec()-start,"source_scene":village.scene_file_path,"engine":Engine.get_version_info().string,"display":DisplayServer.get_name(),"source":"actual mounted Godot scene","markers":{},"landmarks":{},"meshes":0,"views":{},"colliders":0}
	for child:Node in full.get_children():
		if child is MeshInstance3D and child.mesh:info.meshes+=1
	for k in village.village_layout.anchors:
		var p:Vector3=village.village_layout.anchors[k];info.landmarks[k]=[p.x,p.y,p.z]
	for datum in full.layout.markers:
		var p:Vector3=full.vec(full.layout.markers[datum])
		info.markers[datum]=[p.x,p.y,p.z]
	info.colliders=village.get_node("WalkBoundaries/V2Collision").get_child_count()
	var cam:Camera3D=rig.camera
	if DisplayServer.get_name()!="headless":
		var view:SubViewport=cam.get_viewport()
		var over:=Camera3D.new();view.add_child(over);over.projection=Camera3D.PROJECTION_ORTHOGONAL;over.size=26.3;over.keep_aspect=Camera3D.KEEP_HEIGHT
		over.position=Vector3(0,42,0);over.rotation_degrees=Vector3(-90,0,0);over.make_current()
		for i in 3:await RenderingServer.frame_post_draw
		var img=view.get_texture().get_image()
		if not img or img.is_empty():push_error("Empty graphical framebuffer");quit(3);return
		img.save_png(out+"/overhead.png");over.queue_free();cam.make_current()
	for pair in [["bridge",Vector3(-9.75,.7,-1.30)],["well",full.vec(full.layout.markers["03"])],["portal",full.vec(full.layout.markers["05"])],["garden",full.vec(full.layout.markers["09"])],["apothecary",full.vec(full.layout.markers["02"])]]:
		village.player.position=village.village_layout.to_pixel(pair[1])
		rig.update_view(0.)
		for i in 3:await process_frame
		info.views[pair[0]]={"camera_transform":var_to_str(cam.global_transform),"fov":cam.fov,"feet":var_to_str(pair[1])}
		if DisplayServer.get_name()!="headless":
			await RenderingServer.frame_post_draw
			cam.get_viewport().get_texture().get_image().save_png(out+"/"+pair[0]+".png")
	# Restore outside-room visibility before capturing the actual opaque model positions.
	village.player.position=village.village_layout.to_pixel(full.vec(full.layout.markers["03"]))
	rig.update_view(0.)
	buf=FileAccess.open(out+"/survey.bin",FileAccess.WRITE)
	for node in rig.find_children("*","MeshInstance3D",true,false):
		var item:=node as MeshInstance3D
		if not item.is_visible_in_tree() or item.mesh==null or item.cast_shadow==GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY:continue
		if not (full.is_ancestor_of(item) or rig.cottage_art.is_ancestor_of(item)):continue
		_emit(item.mesh,item.global_transform,_material(item),str(item.name))
	for node in full.find_children("*","MultiMeshInstance3D",true,false):
		var item:=node as MultiMeshInstance3D
		if not item.is_visible_in_tree() or item.multimesh==null or item.multimesh.mesh==null:continue
		var mm:=item.multimesh
		var count:=mm.instance_count if mm.visible_instance_count<0 else mm.visible_instance_count
		var authored:Array=item.get_meta("survey_transforms",[])
		for i in count:
			var pose:Transform3D=authored[i] if i<authored.size() else mm.get_instance_transform(i)
			_emit(mm.mesh,item.global_transform*pose,"voxel",str(item.name))
	buf.close()
	info["surface_instances"]=pieces;info["triangles"]=tris;info["unique_mesh_surfaces"]=unique.size()
	info["binary"]={"floats":"little-endian","layout":"kind1 mesh id and buffers; kind2 instances transform+material"}
	info["materials"]=mats
	var f:=FileAccess.open(out+"/village-survey.json",FileAccess.WRITE);f.store_string(JSON.stringify(info,"  "));f.close()
	print("HIGH_GATE_SCENE mounted=",village.scene_file_path," meshes=",pieces," tris=",tris," colliders=",info.colliders," display=",info.display)
	quit(0)

func _material(m: MeshInstance3D) -> String:
	var n:=str(m.name).to_lower()
	if n=="river":return "water"
	if m.has_meta("high_gate_meadow") or n.begins_with("quietgarden"):return "grass"
	if m.has_meta("high_gate_floor"):
		if n.contains("tread") or n.contains("court") or n.contains("bridge") or n.contains("patrol"):return "stone"
		if n=="yardsand":return "sand"
		return "road"
	if n.contains("bank") or n.contains("quay") or n.contains("cap"):return "stone"
	if n=="mist":return "veil"
	if m.has_meta("voxel_id"):return "voxel"
	if n.contains("furrow") or n.contains("soil"):return "soil"
	return "unclassified"

func _emit(mesh: Mesh, pose: Transform3D, kind: String, _name: String) -> void:
	if not mats.has(kind):mats[kind]=mats.size()
	for s in mesh.get_surface_count():
		if mesh is ArrayMesh and mesh.surface_get_primitive_type(s)!=Mesh.PRIMITIVE_TRIANGLES:continue
		var key: String="%s:%s"%[mesh.get_instance_id(),s]
		if not unique.has(key):
			var arr=mesh.surface_get_arrays(s)
			if not arr or arr[Mesh.ARRAY_VERTEX]==null:continue
			var v:PackedVector3Array=arr[Mesh.ARRAY_VERTEX]
			var idx:PackedInt32Array=arr[Mesh.ARRAY_INDEX] if arr[Mesh.ARRAY_INDEX]!=null else PackedInt32Array()
			if idx.is_empty():
				idx.resize(v.size())
				for i in v.size():idx[i]=i
			var cid:=unique.size()
			unique[key]=[cid,idx.size()/3]
			buf.store_8(1);buf.store_32(cid);buf.store_32(v.size());buf.store_32(idx.size())
			buf.store_buffer(v.to_byte_array());buf.store_buffer(idx.to_byte_array())
			var colors:PackedColorArray=arr[Mesh.ARRAY_COLOR] if arr[Mesh.ARRAY_COLOR]!=null else PackedColorArray()
			buf.store_32(colors.size())
			if not colors.is_empty():buf.store_buffer(colors.to_byte_array())
		buf.store_8(2);buf.store_32(unique[key][0]);buf.store_32(int(mats[kind]))
		for axis: Vector3 in [pose.basis.x,pose.basis.y,pose.basis.z,pose.origin]:
			buf.store_float(axis.x);buf.store_float(axis.y);buf.store_float(axis.z)
		tris+=int(unique[key][1]);pieces+=1

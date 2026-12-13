extends SceneTree
const PROJECTION := preload("res://scripts/projected_scenery/world_projection.gd")
const TRAIL := preload("res://scripts/projected_scenery/trail_paint.gd")
var checks := 0
var fails := 0


func _initialize() -> void:
	run.call_deferred()


func check(ok:bool,label:String) -> void:
	checks += 1
	if not ok:
		fails += 1
		push_error(label)


func run() -> void:
	if not OS.get_cmdline_user_args().has("--migration-test"):
		quit(2)
		return
	var projection := PROJECTION.new()
	var sizes := {"fence":Vector2(4.08,.24),"crate_stack":Vector2(1.2,.72),
			"wall":Vector2(.72,.24),"stump":Vector2(.24,.24),"logs":Vector2(.72,.48)}
	for kind:String in sizes:
		for vertical in [false,true]:
			var anchor := Node3D.new()
			root.add_child(anchor)
			anchor.rotation.y = -PI*.5 if vertical else 0.
			TRAIL.new().paint(anchor,projection,kind,sizes[kind],
					func(x:float,z:float)->float:return x*.035+z*.015,26)
			var group = projection.objects.back()
			var size:Vector2 = sizes[kind]
			var extents:AABB = group.art.mesh.get_aabb()
			check(group.profile == &"painted_facets" and not group.source.visible,kind+" source")
			check(group.art.mesh is ArrayMesh and group.art.mesh.get_surface_count()==1,kind+" single draw")
			check(extents.size.x>=size.x*.86 and extents.size.z>=size.y*.33 and extents.size.y>.12,kind+" volumes")
			check(extents.size.x<=size.x*1.16 and extents.size.z<=size.y*1.16,kind+" trim")
			var valid := true
			for uv:Vector2 in group.recipe.uvs:
				valid = valid and Rect2(0,0,1.001,1.001).has_point(uv)
			check(valid,kind+" UV range")
			group.group_fade.update(true,.5)
			check(group.art.material_override != group.surface_material and group.shadow.visible,kind+" fade")
			group.group_fade.update(false,.5)
			check(group.art.material_override == group.surface_material,kind+" recovery")
			projection.remove_scope(anchor)
			anchor.free()
			check(projection.objects.is_empty(),kind+" unloaded")
	var frame := Sprite3D.new()
	frame.texture = preload("res://art/village_v2/full_restoration/gate.png")
	frame.pixel_size = 1.24 / frame.texture.get_height()
	frame.rotation_degrees.x = -24.0
	frame.offset = Vector2(0,frame.texture.get_height()*.5)
	var border := preload("res://scripts/projected_scenery/trail_gate.gd").new().from_card(frame)
	var open := true
	for i in range(0,border.indices.size(),3):
		var uv:PackedVector2Array = border.uvs
		if Geometry2D.is_point_in_polygon(Vector2(.5,.6),PackedVector2Array([uv[border.indices[i]],uv[border.indices[i+1]],uv[border.indices[i+2]]])):
			open = false
	check(open and border.indices.size()>0 and border.depth>.05,"boss frame leaves encounter portal open")
	frame.free()
	print("TRAIL PAINT %d/%d" % [checks-fails,checks])
	quit(1 if fails else 0)

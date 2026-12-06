extends Node3D

const MATERIAL := preload("res://scripts/hd_village_prop_snow.gdshader")
const OBJECT_FADE := preload("res://scripts/projected_object_fade.gd")
var layers: Array[Dictionary] = []
var object_fade := OBJECT_FADE.new()
var building_occluded := false
var building_coverage: float:
	get:
		return object_fade.coverage

func build(kind: String, width: float, height: float, depth: float, layout: Node3D) -> void:
	var x := width*0.5
	var z := depth*0.5
	var eave := height*(0.52 if kind=="barn" else 0.53)
	var p := PackedVector3Array([
		Vector3(-x,0,z),Vector3(x,0,z),Vector3(x,eave,z),Vector3(-x,eave,z),Vector3(0,height,z),
		Vector3(-x,0,-z),Vector3(x,0,-z),Vector3(x,eave,-z),Vector3(-x,eave,-z),Vector3(0,height,-z)
	])
	var more := 0.09
	var slope := (height-eave)/x
	var roof := PackedVector3Array([
		Vector3(0,height,z+more),Vector3(0,height,-z-more),
		Vector3(-x-more,eave-more*slope,z+more),Vector3(-x-more,eave-more*slope,-z-more),
		Vector3(x+more,eave-more*slope,z+more),Vector3(x+more,eave-more*slope,-z-more)
	])
	var gable := PackedVector2Array([Vector2(0,1),Vector2(1,1),Vector2(1,1-eave/height),Vector2(0.5,0),Vector2(0,1-eave/height)])
	var quad := PackedVector2Array([Vector2(0,1),Vector2(1,1),Vector2(1,0),Vector2(0,0)])
	var rect := PackedVector2Array([Vector2(0,0),Vector2(1,0),Vector2(1,1),Vector2(0,1)])
	var front_posts: Array[Rect2] = []
	front_posts.assign([Rect2(38,166,12,157),Rect2(397,164,17,159)] if kind == "barn" else [Rect2(23,123,15,128),Rect2(364,126,10,124)])
	add_face(p,[0,1,2,4,3],gable,Vector3.BACK,kind+"_front",layout,true,front_posts)
	add_face(p,[6,5,8,9,7],gable,Vector3.FORWARD,kind+"_front",layout,true,front_posts)
	if kind == "barn":
		# The painted side leaves a few transparent texels at its vertical edges.
		quad = PackedVector2Array([Vector2(0.01,0.97),Vector2(0.99,0.97),Vector2(0.99,0),Vector2(0.01,0)])
	add_face(p,[5,0,3,8],quad,Vector3.LEFT,kind+"_side",layout)
	add_face(p,[1,6,7,2],quad,Vector3.RIGHT,kind+"_side",layout)
	add_face(roof,[1,0,2,3],rect,Vector3(-slope,1,0).normalized(),kind+"_roof",layout)
	add_face(roof,[0,1,5,4],rect,Vector3(slope,1,0).normalized(),kind+"_roof",layout)
	add_face(roof,[1,0,2,3],rect,Vector3(slope,-1,0).normalized(),"eave",layout,false)
	add_face(roof,[0,1,5,4],rect,Vector3(-slope,-1,0).normalized(),"eave",layout,false)
	if kind == "smith":
		var chimney := MeshInstance3D.new()
		chimney.name = "Chimney"
		var brick := BoxMesh.new()
		brick.size = Vector3(0.26,0.92,0.26)
		chimney.mesh = brick
		var shade := StandardMaterial3D.new()
		shade.albedo_texture = layout.texture("full_restoration/chimney.png")
		shade.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST_WITH_MIPMAPS
		chimney.material_override = shade
		chimney.position = Vector3(x*0.47,height-0.12,-z*0.48)
		add_child(chimney)
		layout.card(self,"Bellows","full_restoration/bellows.png",Vector3(-x-0.25,0,z*0.8),0.47)

func add_face(pool: PackedVector3Array,ids: Array,uv: PackedVector2Array,normal: Vector3,asset: String,layout: Node3D,casts: bool = true,posts: Array[Rect2] = [], topology := PackedInt32Array(), atlas_override: Texture2D = null, painted_material: ShaderMaterial = null) -> void:
	var atlas: Texture2D = atlas_override if atlas_override != null else layout.texture("full_restoration/"+asset+".png")
	var builder := SurfaceTool.new()
	builder.begin(Mesh.PRIMITIVE_TRIANGLES)
	var triangles: Array[PackedVector3Array] = []
	var uv_triangles: Array[PackedVector2Array] = []
	var dimensions := Vector2(atlas.get_size())
	var face_topology := topology.duplicate()
	if face_topology.is_empty():
		for i in range(1, ids.size() - 1):
			face_topology.append_array([0, i, i + 1])
	for i in range(0, face_topology.size(), 3):
		var indices := [face_topology[i], face_topology[i + 1], face_topology[i + 2]]
		var a := pool[ids[indices[0]]]
		var b := pool[ids[indices[1]]]
		var c := pool[ids[indices[2]]]
		if (c - a).cross(b - a).dot(normal)<0:
			indices.reverse()
		var tri := PackedVector3Array()
		var mapping := PackedVector2Array()
		for index in indices:
			var padded_uv := (Vector2(4.5,4.5) + uv[index]*(dimensions-Vector2(9,9)))/dimensions
			builder.set_uv(padded_uv)
			builder.set_normal(normal)
			builder.add_vertex(pool[ids[index]])
			tri.append(pool[ids[index]])
			mapping.append(padded_uv)
		triangles.append(tri)
		uv_triangles.append(mapping)
	if not posts.is_empty():
		# Structural corner posts behind the cut-out facade share its fade and shadow.
		var inset := normal * 0.002
		var left := pool[ids[0]]
		var right := pool[ids[1]]
		var top := Vector3.UP * pool[ids[2]].y
		for side in posts.size():
			var outer := left if side == 0 else right
			var inner := outer.lerp(right if side == 0 else left,0.085)
			var edge_a := outer if side == 0 else inner
			var edge_b := inner if side == 0 else outer
			var panel := PackedVector3Array([edge_a-inset,edge_b-inset,edge_b+top-inset,edge_a+top-inset])
			var region := posts[side]
			var mapping := PackedVector2Array([
				Vector2(region.position.x,region.end.y),region.end,
				Vector2(region.end.x,region.position.y),region.position
			])
			for indices in [[2,1,0],[3,2,0]]:
				var tri := PackedVector3Array()
				var coords := PackedVector2Array()
				for index in indices:
					var texel := mapping[index]/dimensions
					builder.set_uv(texel)
					builder.set_normal(normal)
					builder.add_vertex(panel[index])
					tri.append(panel[index])
					coords.append(texel)
				triangles.append(tri)
				uv_triangles.append(coords)
	var mesh := builder.commit()
	var display := MeshInstance3D.new()
	display.name = asset if not asset.is_empty() else "PaintedFacet"
	display.mesh = mesh
	display.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var visual := painted_material
	if visual == null:
		visual = ShaderMaterial.new()
		visual.shader = MATERIAL
		visual.set_shader_parameter("albedo_texture",atlas)
		visual.set_shader_parameter("surface_kind",7)
		visual.set_shader_parameter("facet_front_faces_only",true)
		visual.set_shader_parameter("facet_screen_dither",true)
	display.material_override = visual
	add_child(display,true)
	var rgba := atlas.get_image()
	if rgba.is_compressed():
		rgba.decompress()
	layers.append({"node":display,"triangles":triangles,"uv":uv_triangles,"image":rgba,"normal":normal})
	if painted_material != null:
		object_fade.register_piece(display, func(alpha: float): painted_material.set_shader_parameter("card_opacity", alpha))
	else:
		object_fade.register_piece(display)
	if casts:
		var proxy := MeshInstance3D.new()
		proxy.name = "StableShadow"
		proxy.mesh = mesh
		proxy.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
		var shadow := StandardMaterial3D.new()
		shadow.cull_mode = BaseMaterial3D.CULL_DISABLED
		shadow.albedo_texture = atlas
		shadow.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
		shadow.alpha_scissor_threshold = 0.46
		proxy.material_override = shadow
		add_child(proxy,true)

func update_fade(eye: Vector3, feet: Vector3, dt: float) -> void:
	building_occluded = false
	if global_position.distance_squared_to(feet) <= 25.0:
		var origin := to_local(eye)
		var head := feet + Vector3.UP * 0.67
		var chest := feet + Vector3.UP * 0.43
		var local_head := to_local(head)
		var local_chest := to_local(chest)
		for layer in layers:
			if hit(layer, origin, local_head) or hit(layer, origin, local_chest):
				building_occluded = true
				break
		if not building_occluded:
			building_occluded = extra_occluder_blocks(eye, head) or extra_occluder_blocks(eye, chest)
	object_fade.update(building_occluded, dt)


func extra_occluder_blocks(_eye: Vector3, _sample: Vector3) -> bool:
	return false


func hit(layer: Dictionary,eye: Vector3,sample: Vector3) -> bool:
	for i in layer.triangles.size():
		var tri: PackedVector3Array = layer.triangles[i]
		if eye.dot(layer.normal) <= tri[0].dot(layer.normal):
			continue
		var point: Variant = Geometry3D.segment_intersects_triangle(eye,sample,tri[0],tri[1],tri[2])
		if point != null:
			var w := Geometry3D.get_triangle_barycentric_coords(point,tri[0],tri[1],tri[2])
			var coords: PackedVector2Array = layer.uv[i]
			var uv := coords[0]*w.x+coords[1]*w.y+coords[2]*w.z
			var atlas: Image = layer.image
			var px := Vector2i(uv*Vector2(atlas.get_size())).clamp(Vector2i.ZERO,atlas.get_size()-Vector2i.ONE)
			if atlas.get_pixelv(px).a >= 0.46:
				return true
	return false

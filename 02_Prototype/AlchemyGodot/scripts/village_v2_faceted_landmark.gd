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
	# volume_lighting bypass: cutout front + shaded sides (do not touch full_restoration sources).
	var front_tex: Texture2D = null
	var side_tex: Texture2D = null
	if kind == "smith":
		front_tex = layout.texture("volume_lighting/smith_front_cutout.png")
		side_tex = layout.texture("volume_lighting/smith_side_shaded.png")
	elif kind == "barn":
		front_tex = layout.texture("volume_interior/barn_front_cutout.png")
		side_tex = layout.texture("volume_lighting/barn_side_shaded.png")
	add_face(p,[0,1,2,4,3],gable,Vector3.BACK,kind+"_front",layout,true,front_posts, PackedInt32Array(), front_tex)
	add_face(p,[6,5,8,9,7],gable,Vector3.FORWARD,kind+"_front",layout,true,front_posts, PackedInt32Array(), front_tex)
	if kind == "barn":
		# The painted side leaves a few transparent texels at its vertical edges.
		quad = PackedVector2Array([Vector2(0.01,0.97),Vector2(0.99,0.97),Vector2(0.99,0),Vector2(0.01,0)])
	add_face(p,[5,0,3,8],quad,Vector3.LEFT,kind+"_side",layout,true,[], PackedInt32Array(), side_tex)
	add_face(p,[1,6,7,2],quad,Vector3.RIGHT,kind+"_side",layout,true,[], PackedInt32Array(), side_tex)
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
		_add_smith_inner_back(layout, width, height, depth)
		_add_smith_forge_fire(layout, width, height, depth)
	elif kind == "barn":
		_add_barn_inner_back(layout, width, height, depth)
		_add_barn_opening_liners(layout)
		_add_barn_exterior_props(layout)


func _add_smith_inner_back(layout: Node3D, width: float, height: float, depth: float) -> void:
	## volume_interior painted forge room; 0.24m behind front. Prefer 140×168 fill.
	var tex: Texture2D = layout.texture("volume_interior/smith_inner_back_interior.png")
	if tex == null:
		push_error("smith_inner_back_interior missing")
		return
	var x := width * 0.5
	var z := depth * 0.5
	var inset := 0.24
	var z_back := z - inset
	# Slightly wider/taller than 116×144 slot so 140×168 covers the arch (no sky leak).
	var half_w := 0.40
	var y0 := 0.38
	var y1 := 1.36
	var cx := x * 0.42
	var pool := PackedVector3Array([
		Vector3(cx - half_w, y0, z_back),
		Vector3(cx + half_w, y0, z_back),
		Vector3(cx + half_w, y1, z_back),
		Vector3(cx - half_w, y1, z_back),
	])
	var uv := PackedVector2Array([Vector2(0, 1), Vector2(1, 1), Vector2(1, 0), Vector2(0, 0)])
	add_face(pool, [0, 1, 2, 3], uv, Vector3.BACK, "smith_inner_back", layout, false, [], PackedInt32Array(), tex)


func _add_smith_forge_fire(layout: Node3D, width: float, height: float, depth: float) -> void:
	## pixel-draw 6-frame strip; unshaded loop at the arched furnace mouth.
	var atlas_path := "res://art/village_v2/forge_fire/forge_fire_atlas.png"
	var atlas: Texture2D = null
	if ResourceLoader.exists(atlas_path):
		atlas = load(atlas_path) as Texture2D
	if atlas == null:
		var img := Image.load_from_file(ProjectSettings.globalize_path(atlas_path))
		if img == null or img.is_empty():
			push_error("forge_fire_atlas missing")
			return
		atlas = ImageTexture.create_from_image(img)
	var frames := SpriteFrames.new()
	frames.add_animation("loop")
	frames.set_animation_loop("loop", true)
	frames.set_animation_speed("loop", 10.0)
	const FW := 32
	const FH := 32
	for i in 6:
		var cell := AtlasTexture.new()
		cell.atlas = atlas
		cell.region = Rect2(i * FW, 0, FW, FH)
		cell.filter_clip = true
		frames.add_frame("loop", cell, 1.0)
	var fire := AnimatedSprite3D.new()
	fire.name = "ForgeFire"
	fire.sprite_frames = frames
	fire.animation = &"loop"
	fire.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	fire.shaded = false
	fire.alpha_cut = SpriteBase3D.ALPHA_CUT_DISABLED
	fire.transparent = true
	fire.double_sided = true
	fire.centered = true
	fire.offset = Vector2(0, FH * 0.5)  # bottom-center anchor in pixel space
	var world_h := 0.90
	fire.pixel_size = world_h / float(FH)
	# Into cutout hearth: InnerBack ~1.035 → fire 1.18 → front ~1.273
	fire.position = Vector3(0.65, 0.50, 1.18)
	fire.render_priority = 2
	fire.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(fire)
	fire.play("loop")


func _add_barn_inner_back(layout: Node3D, width: float, height: float, depth: float) -> void:
	## Open bay interior, 0.25m behind front cutout (local z≈0.80). Does not thicken the box.
	var tex: Texture2D = layout.texture("volume_interior/barn_inner_back.png")
	if tex == null:
		push_error("barn_inner_back missing")
		return
	var x := width * 0.5
	var z_front := depth * 0.5
	var z_back := z_front - 0.25
	# Align to barn_front open bay (~png x70–380 / y182–302 on 450×330).
	var x0 := -x + width * (70.0 / 450.0)
	var x1 := -x + width * (380.0 / 450.0)
	var y0 := (1.0 - 302.0 / 330.0) * height
	var y1 := (1.0 - 182.0 / 330.0) * height
	var pool := PackedVector3Array([
		Vector3(x0, y0, z_back),
		Vector3(x1, y0, z_back),
		Vector3(x1, y1, z_back),
		Vector3(x0, y1, z_back),
	])
	var uv := PackedVector2Array([Vector2(0, 1), Vector2(1, 1), Vector2(1, 0), Vector2(0, 0)])
	add_face(pool, [0, 1, 2, 3], uv, Vector3.BACK, "barn_inner_back", layout, false, [], PackedInt32Array(), tex)


func _add_barn_opening_liners(layout: Node3D) -> void:
	## Fill the cutout bay with side/floor/sack liners (0.25m depth). No box thicken, no CARD_TILT.
	var z0 := 0.80  # InnerBack
	var z1 := 1.05  # front
	var y0 := 0.20
	var y1 := 1.05  # cover upper doorframe / eave corner (was 1.02; 77 seam)
	var xl := -1.129  # access.md doorframe; cancel 1cm inset that left a visible gap
	var xr := 1.122
	# UV: u=0 InnerBack (z0), u=1 front (z1); v=1 bottom / v=0 top for walls.
	var wall_uv := PackedVector2Array([Vector2(0, 1), Vector2(1, 1), Vector2(1, 0), Vector2(0, 0)])
	# Left wall YZ, normal +X
	var left_tex: Texture2D = layout.texture("volume_interior/opening/barn_opening_left.png")
	if left_tex != null:
		var pool := PackedVector3Array([
			Vector3(xl, y0, z0), Vector3(xl, y0, z1), Vector3(xl, y1, z1), Vector3(xl, y1, z0),
		])
		add_face(pool, [0, 1, 2, 3], wall_uv, Vector3.RIGHT, "barn_opening_left", layout, false, [], PackedInt32Array(), left_tex)
		_liner_double_sided("barn_opening_left")
	else:
		push_error("barn_opening_left missing")
	# Right wall YZ, normal -X
	var right_tex: Texture2D = layout.texture("volume_interior/opening/barn_opening_right.png")
	if right_tex != null:
		var pool := PackedVector3Array([
			Vector3(xr, y0, z0), Vector3(xr, y0, z1), Vector3(xr, y1, z1), Vector3(xr, y1, z0),
		])
		add_face(pool, [0, 1, 2, 3], wall_uv, Vector3.LEFT, "barn_opening_right", layout, false, [], PackedInt32Array(), right_tex)
		_liner_double_sided("barn_opening_right")
	else:
		push_error("barn_opening_right missing")
	# Floor XZ, normal +Y; image top (v=0)=InnerBack, bottom (v=1)=front
	var floor_tex: Texture2D = layout.texture("volume_interior/opening/barn_opening_floor.png")
	if floor_tex != null:
		var pool := PackedVector3Array([
			Vector3(xl, y0, z0), Vector3(xr, y0, z0), Vector3(xr, y0, z1), Vector3(xl, y0, z1),
		])
		var floor_uv := PackedVector2Array([Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)])
		add_face(pool, [0, 1, 2, 3], floor_uv, Vector3.UP, "barn_opening_floor", layout, false, [], PackedInt32Array(), floor_tex)
		_liner_double_sided("barn_opening_floor")
	else:
		push_error("barn_opening_floor missing")
	# Sack side thin YZ slices (~0.09m in Z), centered z=0.88, h≈0.55 at y=0.42
	var sack_half_z := 0.045
	var sack_z_c := 0.88
	var sack_y0 := 0.42 - 0.275
	var sack_y1 := 0.42 + 0.275
	var sack_uv := PackedVector2Array([Vector2(0, 1), Vector2(1, 1), Vector2(1, 0), Vector2(0, 0)])
	var sack_l: Texture2D = layout.texture("volume_interior/opening/barn_sack_side_left.png")
	if sack_l != null:
		var zs0 := sack_z_c - sack_half_z
		var zs1 := sack_z_c + sack_half_z
		var pool := PackedVector3Array([
			Vector3(-0.95, sack_y0, zs0), Vector3(-0.95, sack_y0, zs1),
			Vector3(-0.95, sack_y1, zs1), Vector3(-0.95, sack_y1, zs0),
		])
		add_face(pool, [0, 1, 2, 3], sack_uv, Vector3.RIGHT, "barn_sack_side_left", layout, false, [], PackedInt32Array(), sack_l)
		_liner_double_sided("barn_sack_side_left")
	else:
		push_error("barn_sack_side_left missing")
	var sack_r: Texture2D = layout.texture("volume_interior/opening/barn_sack_side_right.png")
	if sack_r != null:
		var zs0 := sack_z_c - sack_half_z
		var zs1 := sack_z_c + sack_half_z
		var pool := PackedVector3Array([
			Vector3(0.95, sack_y0, zs0), Vector3(0.95, sack_y0, zs1),
			Vector3(0.95, sack_y1, zs1), Vector3(0.95, sack_y1, zs0),
		])
		add_face(pool, [0, 1, 2, 3], sack_uv, Vector3.LEFT, "barn_sack_side_right", layout, false, [], PackedInt32Array(), sack_r)
		_liner_double_sided("barn_sack_side_right")
	else:
		push_error("barn_sack_side_right missing")


func _liner_double_sided(mesh_name: String) -> void:
	var mi := get_node_or_null(mesh_name) as MeshInstance3D
	if mi == null:
		return
	var mat := mi.material_override as ShaderMaterial
	if mat != null:
		mat.set_shader_parameter("facet_front_faces_only", false)


func _add_barn_exterior_props(layout: Node3D) -> void:
	## Front-of-facade props (tilt 0, yaw follows PaintedFacets). Local z ahead of front≈1.05.
	# Table Δx kept; Δz set to 0.35–0.45m ahead of front so they read as exterior, not in-bay.
	var specs: Array = [
		{"name": "CrateStack", "path": "volume_interior/props/crate_stack.png", "pos": Vector3(-1.15, 0.0, 1.50), "h": 0.55},
		{"name": "SackPileLeft", "path": "volume_interior/props/sack_pile_left.png", "pos": Vector3(-0.75, 0.0, 1.45), "h": 0.40},
		{"name": "SackPileRight", "path": "volume_interior/props/sack_pile_right.png", "pos": Vector3(1.00, 0.0, 1.45), "h": 0.38},
		{"name": "BarrelSingle", "path": "volume_interior/props/barrel_single.png", "pos": Vector3(1.20, 0.0, 1.50), "h": 0.48},
		{"name": "BarrelCluster", "path": "volume_interior/props/barrel_cluster.png", "pos": Vector3(1.45, 0.0, 1.40), "h": 0.35},
	]
	for row in specs:
		var tex: Texture2D = layout.texture(str(row.path))
		if tex == null:
			push_error("barn prop missing: " + str(row.path))
			continue
		var spr := Sprite3D.new()
		spr.name = str(row.name)
		spr.texture = tex
		spr.centered = true
		spr.offset = Vector2(0.0, float(tex.get_height()) * 0.5)
		var world_h: float = float(row.h)
		spr.pixel_size = world_h / float(tex.get_height())
		spr.position = row.pos
		spr.rotation_degrees = Vector3(0.0, 0.0, 0.0)  # tilt 0; yaw from parent barn model
		spr.shaded = true
		spr.alpha_cut = SpriteBase3D.ALPHA_CUT_DISCARD
		spr.alpha_scissor_threshold = 0.46
		spr.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST_WITH_MIPMAPS
		spr.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		spr.render_priority = 1
		add_child(spr)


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

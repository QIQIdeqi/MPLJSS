extends RefCounted

const STONE := preload("res://art/cobblestone.png")

static func stone_material() -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_texture = STONE
	material.uv1_triplanar = true
	material.uv1_world_triplanar = true
	material.uv1_scale = Vector3.ONE * 1.25
	material.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST_WITH_MIPMAPS
	material.vertex_color_use_as_albedo = true
	material.roughness = 0.93
	return material

static func quad(tool: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, outward: Vector3, tint: Color) -> void:
	var normal := (c-a).cross(b-a).normalized()
	var vertices := PackedVector3Array([a,b,c, a,c,d])
	if normal.dot(outward) < 0.0:
		normal = -normal
		vertices = PackedVector3Array([a,c,b, a,d,c])
	for p in vertices:
		tool.set_normal(normal)
		tool.set_color(tint)
		tool.add_vertex(p)

static func at(point: Vector2, height: float) -> Vector3:
	return Vector3(point.x, height, point.y)

static func build(full: Node3D, data: Dictionary, stone: StandardMaterial3D) -> MeshInstance3D:
	var start := Vector2(data.a[0],data.a[2])
	var end := Vector2(data.b[0],data.b[2])
	# A constant-radius turn opens onto a straight landing. Both sides retain
	# positive tread depth even at the inside of the tighter western turn.
	var turn := Vector2(data.turn_exit_xz[0],data.turn_exit_xz[1])
	var heading := turn.direction_to(end)
	var normal := heading.orthogonal()
	var chord := start-turn
	var pivot := turn+normal*(chord.length_squared()/(2.0*chord.dot(normal)))
	var spoke := start-pivot
	var exit_spoke := turn-pivot
	var sweep := fposmod(exit_spoke.angle()-spoke.angle(),TAU)
	if Vector2(-exit_spoke.y,exit_spoke.x).dot(heading) < 0.0:
		sweep -= TAU
	var arc_length := absf(sweep)*spoke.length()
	var length := arc_length+turn.distance_to(end)
	var landing_flare := float(data.get("outer_landing_flare", 0.0))
	var count := maxi(7,ceili(length/0.18))
	var centers := PackedVector2Array()
	var left := PackedVector2Array()
	var right := PackedVector2Array()
	for i in count+1:
		var distance := length*float(i)/count
		var center := turn+heading*(distance-arc_length)
		var tangent := heading
		if distance < arc_length:
			var radial := spoke.rotated(sweep*distance/arc_length)
			center = pivot+radial
			tangent = Vector2(-radial.y,radial.x).normalized()*signf(sweep)
		var side := tangent.orthogonal()
		var edge := side * float(data.width) * 0.5
		centers.append(center)
		left.append(center + edge)
		# Fan the garden side of the upper straight into the porch. Treads,
		# the terrace rim and the movement boundaries all use this same edge.
		right.append(center - edge - side * landing_flare * smoothstep(arc_length, length, distance))
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var ramp := SurfaceTool.new()
	ramp.begin(Mesh.PRIMITIVE_TRIANGLES)
	var lower: float = data.a[1]
	for i in count:
		var y := lerpf(data.a[1],data.b[1],float(i)/(count-1))
		var l := at(left[i], y)
		var r := at(right[i], y)
		var l_next := at(left[i+1], y)
		var r_next := at(right[i+1], y)
		var l_lip := l.lerp(l_next,0.22)
		var r_lip := r.lerp(r_next,0.22)
		quad(tool, l, r, r_lip, l_lip, Vector3.UP, Color("#fff1c8"))
		quad(tool, l_lip, r_lip, r_next, l_next, Vector3.UP, Color("#d5ad82").darkened((i%3)*0.032))
		if i > 0:
			quad(tool, at(left[i], lower), at(right[i], lower), r, l, at(centers[i]-centers[i+1],0), Color("#887356"))
		quad(tool, at(left[i],-0.035), l, l_next, at(left[i+1],-0.035), l-r, Color("#b3977b"))
		quad(tool, at(right[i],-0.035), r, r_next, at(right[i+1],-0.035), r-l, Color("#b3977b"))
		# The calibration capsule needs a continuous sloped surface. The game
		# samples the visible stone faces so Lilita's feet still meet each tread.
		var y0 := lerpf(data.a[1],data.b[1],float(i)/count)
		var y1 := lerpf(data.a[1],data.b[1],float(i+1)/count)
		# At a turn, a whole-width quad twists: its inner edge is much steeper
		# than the walking line. Triangulate narrow lanes to keep that slope local.
		for lane in 6:
			var u := lane/6.0
			var v := (lane+1)/6.0
			quad(ramp, at(left[i].lerp(right[i],u),y0), at(left[i].lerp(right[i],v),y0),
				at(left[i+1].lerp(right[i+1],v),y1), at(left[i+1].lerp(right[i+1],u),y1), Vector3.UP, Color.WHITE)
		lower = y
	var stair: MeshInstance3D = full.add_mesh(data.id,tool.commit(),stone,false)
	var body := StaticBody3D.new()
	body.name = "WalkRamp"
	stair.add_child(body)
	var collision := CollisionShape3D.new()
	collision.shape = ramp.commit().create_trimesh_shape()
	body.add_child(collision)
	var outline := left.duplicate()
	var back := right.duplicate()
	back.reverse()
	outline.append_array(back)
	stair.set_meta(&"ground_outline_xz",outline)
	stair.set_meta(&"stair_centerline_xz",centers)
	if data.id == "AlchemyWestStair":
		var timber: StandardMaterial3D = full.host._tiled_mat("tile_bridge_plank.png",Vector3.ONE)
		var previous := Vector3.ZERO
		for i in count+1:
			if i%3 != 0 and i != count:
				continue
			var foot := at(left[i],lerpf(data.a[1],data.b[1],float(mini(i,count-1))/(count-1)))
			full.host._textured_box(stair,"WestRailPost",foot+Vector3.UP*0.15,
				Vector3(0.065,0.32,0.065),"tile_bridge_plank.png",false,0)
			if i > 0:
				for y in [0.12,0.26]:
					full.mesh_beam("WestStairRail",previous+Vector3.UP*y,foot+Vector3.UP*y,0.043,0.043,timber)
			previous = foot
	return stair

static func foundation(full: Node3D, outline: PackedVector3Array, stone: StandardMaterial3D) -> void:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var center := Vector3.ZERO
	for p in outline:
		center += p
	center /= outline.size()
	for i in outline.size():
		var a := outline[i]
		var b := outline[(i+1)%outline.size()]
		var edge := b-a
		if edge.length_squared() < 0.0001:
			continue
		var facing := Vector3(-edge.z,0,edge.x).normalized()
		if facing.dot((a+b)*0.5-center) < 0.0:
			facing = -facing
		# Recessed mortar backs staggered stone courses, including the shaded ends.
		quad(tool, a-Vector3.UP*0.74, b-Vector3.UP*0.74, b, a, facing, Color("#806f57"))
		for row in 4:
			var blocks := maxi(1,roundi(edge.length() / 0.38))
			var shift := (row % 2) * 0.5
			for j in range(-1,blocks):
				var start := maxf(0,(j+shift)/blocks)
				var end := minf(1,(j+1+shift)/blocks)
				if (end-start)*edge.length() < 0.045:
					continue
				var lo := 0.018 + row*0.175
				var hi := lo+0.157
				var p := a+edge*start+edge.normalized()*0.008
				var q := a+edge*end-edge.normalized()*0.008
				var front := facing * (0.010+0.004*posmod(j*7+row,3))
				var shade := Color("#dfc89f").darkened(posmod(row*5+j,4)*0.035)
				quad(tool, p-Vector3.UP*lo+front, q-Vector3.UP*lo+front, q-Vector3.UP*hi+front, p-Vector3.UP*hi+front, facing, shade)
	full.add_mesh("TerraceFoundation",tool.commit(),stone,false)

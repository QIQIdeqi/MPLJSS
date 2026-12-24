extends "res://scripts/village_v2_full_layout.gd"
## The playable Greyford survey. Original V2 illustration calibration stays in
## its dedicated sample scene. Authoritative XYZ geometry is in metres.
const PLAN := "res://art/greyford_high_gate/layout.json"
var grade_samples: Array
var authored_plan:Dictionary={}

func build(world: Node3D) -> void:
	host = world
	layout = authored_plan if not authored_plan.is_empty() else JSON.parse_string(FileAccess.get_file_as_string(PLAN))
	grade_samples = layout.height_bands
	var left := points(layout.paths.north_bank)
	var right := points(layout.paths.south_bank)
	var grass: StandardMaterial3D = host._tiled_mat("tile_grass.png", Vector3.ONE)
	_bank("WestMeadow", left, -18.15, true, grass)
	_bank("EastMeadow", right, 18.15, false, grass)
	# The river is the seam between banks, never a flat road-block decal.
	water(left, right)
	for side in [left,right]:
		var rim := []
		for v: Vector3 in side:
			rim.append([v.x,v.y,v.z])
		_strip("BankLip", rim, 0.14, 0.007, host._tiled_mat("tile_stone_bank.png",Vector3.ONE),true)
		_quay(side)
	var dirt: StandardMaterial3D = host._tiled_mat("tile_dirt_road.png", Vector3.ONE)
	var cobble: StandardMaterial3D = host._tiled_mat("tile_stone_bank.png", Vector3.ONE)
	for row: Dictionary in layout.roads:
		var pave:=cobble if row.id in ["MarketStreet","WestMarketApproach","WellStair","GuardWalk","GardenStair","MillStair"] else dirt
		_strip(row.id,row.points,row.width,0.031,pave)
	for row: Dictionary in layout.plazas:
		var outline := points(row.points)
		var mat: Material = cobble if row.surface == "cobble" else grass if row.surface == "grass" else dirt
		# Cut plaza polygons at grade bands before triangulating.
		_graded_pad(row.id,ground_outline(outline),0.024,mat)
	for row: Dictionary in layout.bridges:
		build_bridge(row)
		get_node(NodePath(row.id)).set_meta("high_gate_floor", true)
	_build_fields()
	place_landmarks()
	for row: Dictionary in layout.buildings:
		if row.has("yaw") and row.id!="Watermill":
			get_node(NodePath(row.id)).rotation_degrees.y=row.yaw
		if row.has("size"):
			get_node(NodePath(row.id)).scale = vec(row.size)
	_well_medallion()
	_gate_threshold()
	for edge:Dictionary in layout.masonry:
		_masonry_band(edge)
	# Visible treads are thin, collision samples the same continuous grade.
	var stone := TERRACE_STAIRS.stone_material()
	for key in ["WellStair","MillStair","GardenStair","WestPilgrimWay"]:
		for row: Dictionary in layout.roads:
			if row.id == key:
				_treads(row,stone)
	for row: Dictionary in layout.walls:
		var rim := points(row.points)
		_retain_wall(row.id,rim,stone)

func height_at(z: float) -> float:
	for i in range(1,grade_samples.size()):
		var a: Array = grade_samples[i-1]
		var b: Array = grade_samples[i]
		if z <= b[0]:
			return lerpf(a[1],b[1],clampf(inverse_lerp(a[0],b[0],z),0.,1.))
	return float(grade_samples[-1][1])

func _bank(label: String, edge: PackedVector3Array, outer: float, west: bool, mat: Material) -> void:
	# Add samples on each exact break in the height field.
	var zs: Array[float] = []
	for p in edge:
		zs.append(p.z)
	for pair: Array in grade_samples:
		if float(pair[0])>edge[0].z and float(pair[0])<edge[-1].z:
			zs.append(float(pair[0]))
	zs.sort()
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var edge2 := PackedVector2Array()
	for i in zs.size():
		var z := zs[i]
		var x := _shore_x(edge,z)
		edge2.append(Vector2(x,z))
		if i==0: continue
		var z0 := zs[i-1]
		var x0 := edge2[-2].x
		var a := Vector3(outer,height_at(z0),z0)
		var b := Vector3(x0,height_at(z0),z0)
		var c := Vector3(x,height_at(z),z)
		var d := Vector3(outer,height_at(z),z)
		if west:
			emit_triangle(tool,a,b,c);emit_triangle(tool,a,c,d)
		else:
			emit_triangle(tool,a,c,b);emit_triangle(tool,a,d,c)
	var mesh := add_mesh(label,tool.commit(),mat,true)
	edge2.append(Vector2(outer,zs[-1]));edge2.append(Vector2(outer,zs[0]))
	mesh.set_meta("ground_outline_xz",edge2)
	mesh.set_meta("high_gate_floor",true)
	mesh.set_meta("high_gate_meadow",true)

static func _shore_x(edge: PackedVector3Array, z: float) -> float:
	for i in range(1,edge.size()):
		if z<=edge[i].z:
			return lerpf(edge[i-1].x,edge[i].x,clampf(inverse_lerp(edge[i-1].z,edge[i].z,z),0,1))
	return edge[-1].x

func _quay(edge: PackedVector3Array) -> void:
	var t := SurfaceTool.new();t.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in range(1,edge.size()):
		var a := edge[i-1];var b:=edge[i]
		var c:=Vector3(b.x,-0.16,b.z);var d:=Vector3(a.x,-0.16,a.z)
		emit_triangle(t,a,b,c);emit_triangle(t,a,c,d)
		emit_triangle(t,c,b,a);emit_triangle(t,d,c,a)
	add_mesh("QuayStone",t.commit(),host._tiled_mat("tile_stone_bank.png",Vector3.ONE),false)

func _strip(id: String, raw: Array, width: float, offset: float, mat: Material, shore:=false) -> void:
	var road := points(raw)
	var vertices := PackedVector3Array()
	for i in range(1,road.size()):
		var a:=road[i-1];var b:=road[i]
		var steps := maxi(1,ceili(a.distance_to(b)/0.32))
		for j in steps:
			vertices.append(a.lerp(b,j/float(steps)))
	vertices.append(road[-1])
	var l:=PackedVector3Array();var r:=PackedVector3Array()
	for i in vertices.size():
		var v:=vertices[i]
		var axis:=vertices[mini(i+1,vertices.size()-1)]-vertices[maxi(0,i-1)]
		var side:=Vector3(-axis.z,0,axis.x).normalized()*width*0.5
		var a:=v+side;var b:=v-side;a.y=height_at(a.z)+offset;b.y=height_at(b.z)+offset
		l.append(a);r.append(b)
	var t:=SurfaceTool.new();t.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in range(1,vertices.size()):
		emit_triangle(t,l[i-1],r[i-1],r[i]);emit_triangle(t,l[i-1],r[i],l[i])
	var node:=add_mesh(id,t.commit(),mat,false)
	var rim:=l.duplicate();var rev:=r.duplicate();rev.reverse();rim.append_array(rev)
	node.set_meta("ground_outline_xz",ground_outline(rim))
	node.set_meta("rain_floor_y",height_at(vertices[vertices.size()/2].z)+offset)
	node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if not shore:
		node.set_meta("high_gate_floor",true)

func _graded_pad(id: String, poly: PackedVector2Array, lift: float, mat: Material) -> void:
	for i in range(1,grade_samples.size()):
		var za:=float(grade_samples[i-1][0]);var zb:=float(grade_samples[i][0])
		var clip:=PackedVector2Array([Vector2(-30,za),Vector2(30,za),Vector2(30,zb),Vector2(-30,zb)])
		for cut in Geometry2D.intersect_polygons(poly,clip):
			if cut.size()<3: continue
			var vertices:=PackedVector3Array()
			for p in cut: vertices.append(Vector3(p.x,height_at(p.y)+lift,p.y))
			var n:=surface(id,vertices,mat,false)
			if n:
				n.set_meta("high_gate_floor",true)
				n.set_meta("rain_floor_y",vertices[0].y)
				n.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

func _treads(road: Dictionary, stone: Material) -> void:
	var centers:=points(road.points);var t:=SurfaceTool.new();t.begin(Mesh.PRIMITIVE_TRIANGLES)
	var count:=0
	for i in range(1,centers.size()):
		var a:=centers[i-1];var b:=centers[i]
		if absf(a.y-b.y)<0.05:continue
		var n:=maxi(1,ceili(a.distance_to(b)/.25));var side:=Vector3(-(b.z-a.z),0,b.x-a.x).normalized()*float(road.width)*.49
		for j in n:
			var lo:=a.lerp(b,j/float(n));var hi:=a.lerp(b,(j+1)/float(n))
			var h:=maxf(height_at(lo.z),height_at(hi.z))+.038
			var p:=lo-side;var q:=hi-side;var r:=hi+side;var s:=lo+side
			p.y=h;q.y=h;r.y=h;s.y=h
			emit_triangle(t,p,q,r);emit_triangle(t,p,r,s)
			emit_triangle(t,p,s,s-Vector3.UP*.082);emit_triangle(t,p,s-Vector3.UP*.082,p-Vector3.UP*.082)
			count+=1
	if count:
		var n:=add_mesh(road.id+"Treads",t.commit(),stone,false)
		n.set_meta("high_gate_floor",true)

func _retain_wall(id: String, rim: PackedVector3Array, stone: Material) -> void:
	for i in range(1,rim.size()):
		var a:=rim[i-1];var b:=rim[i]
		var length:=a.distance_to(b);var n:=maxi(1,roundi(length/.47))
		for j in n:
			var p:=a.lerp(b,j/float(n));var q:=a.lerp(b,(j+1)/float(n))
			mesh_beam(id+"Cap",p+Vector3.UP*.11,q+Vector3.UP*.11,.23,.22,stone)

func _masonry_band(edge:Dictionary)->void:
	var path:=points(edge.points)
	# Single merged capped stone ribbon per border, rather than a draw call per block.
	var t:=SurfaceTool.new();t.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in range(1,path.size()):
		var a:=path[i-1];var b:=path[i];var dir:=a.direction_to(b);var right:=Vector3(-dir.z,0,dir.x)*.092
		var count:=maxi(1,ceili(a.distance_to(b)/.38))
		for k in count:
			var c:=a.lerp(b,k/float(count)) + dir*.005;var e:=a.lerp(b,(k+1)/float(count))-dir*.005
			var top:=Vector3.UP*float(edge.height)
			var quad:=[c-right,e-right,e+right,c+right]
			for side in 4:
				var a0:Vector3=quad[side];var b0:Vector3=quad[(side+1)%4]
				emit_triangle(t,a0,b0,a0+top);emit_triangle(t,b0,b0+top,a0+top)
				emit_triangle(t,a0+top,b0,a0);emit_triangle(t,a0+top,b0+top,b0)
			emit_triangle(t,c-right+top,e-right+top,e+right+top);emit_triangle(t,c-right+top,e+right+top,c+right+top)
	var tile:=add_mesh(edge.id,t.commit(),host._tiled_mat("tile_stone_bank.png",Vector3.ONE),false)
	tile.set_meta("high_gate_masonry",true)

func _build_fields() -> void:
	for i in layout.farm.size():
		var sample=FARM_SAMPLE.instantiate()
		sample.name="FarmSample" if i==layout.farm.size()-1 else "FarmPlot_%d"%i
		sample.auto_build_on_ready=false
		sample.position.y=height_at(points(layout.farm[i])[0].z)
		add_child(sample)
		var crops: Array=[]
		for j in 7:
			crops.append({"id":GARDEN_CROPS[i%5][j],"along":0.40 if j%2 else 0.58,"depth":(j+.5)/7.0,"flip":j%2==0})
		sample.build(host,points(layout.farm[i]),{"furrow_count":1,"crop_layout":crops,"crop_scale":1.05,"berm_width":.08,"edge_details":false,"fence_north":false,"fence_east":false,"fence_west":false})

func _pigment(tint:Color,glow:=false)->StandardMaterial3D:
	var mat:=StandardMaterial3D.new();mat.albedo_color=tint;mat.roughness=.9
	if glow:
		mat.emission_enabled=true;mat.emission=tint;mat.emission_energy_multiplier=.55
	return mat

func _well_medallion()->void:
	var center:=vec(layout.buildings.filter(func(r):return r.id=="Well")[0].position)
	var layers:=[[.46,.65,.064,Color("#9fadaf")],[.66,.74,.045,Color("#536b64")],[.78,.90,.035,Color("#e0c49a")]]
	for layer in layers:
		var t:=SurfaceTool.new();t.begin(Mesh.PRIMITIVE_TRIANGLES)
		for i in 20:
			var a:=Vector2.from_angle(i*TAU/20.+.008);var b:=Vector2.from_angle((i+1)*TAU/20.-.008)
			var corners:=PackedVector3Array()
			for k:Vector2 in [a*float(layer[0]),a*float(layer[1]),b*float(layer[1]),b*float(layer[0])]:
				corners.append(center+Vector3(k.x,layer[2],k.y))
			emit_triangle(t,corners[0],corners[1],corners[2]);emit_triangle(t,corners[0],corners[2],corners[3])
		var n:=add_mesh("WellInlay",t.commit(),_pigment(layer[3]),false);n.set_meta("high_gate_floor",true)

func _gate_threshold()->void:
	var center:=vec(layout.buildings.filter(func(r):return r.id=="Runegate")[0].position)
	var t:=SurfaceTool.new();t.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in 9:
		var a:=center+Vector3(-.95+i*.211,.056,0.025)
		var b:=a+Vector3(.192,0,0);var c:=b+Vector3(0,0,.13);var e:=a+Vector3(0,0,.13)
		emit_triangle(t,a,b,c);emit_triangle(t,a,c,e)
	var n:=add_mesh("GateThreshold",t.commit(),_pigment(Color("#70d7cc"),true),false);n.set_meta("high_gate_floor",true)

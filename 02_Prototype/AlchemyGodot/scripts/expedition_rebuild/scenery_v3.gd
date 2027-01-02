extends RefCounted
## Expedition dressing uses the navigable grid, not room envelopes.
## All dressing is presentation-only; runtime owns combat and collisions.
const FOOT := preload("res://scripts/hd2d/model_footprint.gd")
const RIM := preload("res://scripts/hd2d/regions/rim.gd")
const TERRAIN := preload("res://art/expedition_rebuild/terrain_v3.gdshader")
const STONEWORK := preload("res://art/expedition_rebuild/stonework_v3.gdshader")
const MILL_BODY := "village/mill"
const GRASS := preload("res://art/village_v2/block1_sw/tile_grass.png")
const DIRT := preload("res://art/village_v2/block1_sw/tile_dirt_road.png")
const STONE := preload("res://art/village_v2/block1_sw/tile_stone_bank.png")
const WOOD := preload("res://art/village_v2/block1_sw/tile_bridge_plank.png")
const PINE_A := "common/pine_c"
const PINE_B := "common/pine_b"
const PINE_C := "common/pine"
const OAK := "common/oak"
const BUSH := "common/bush"
const ROCK := "common/rock"
const CART := "regions/cart"
const STELE := "regions/stele"
const LANTERN := "regions/shrine"
const WALL := "regions/ruin"
const SIGNPOST := "regions/sign"
const CRATES := "common/crates"
const WHEEL := "village/rotor"
const STEP := [Vector2i(0,-1), Vector2i(1,0), Vector2i(0,1), Vector2i(-1,0)]
const GATE_STONE := [Color("#e0b46d"), Color("#a7afd9"), Color("#d98d72"), Color("#a4c6b7")]

var _host: Node3D
var _map: Dictionary
var _grid: Vector2i
var _cells: PackedByteArray
var _section: PackedByteArray
var _wet: PackedFloat32Array
const SCENERY_MODELS := preload("res://scripts/hd2d/regions/props.gd")
var _projection: SCENERY_MODELS.PROJECTION
var _mats: Dictionary = {}
var _box_cache: Dictionary = {}
var _cell: float
var _unit: float
var _visual_rng := RandomNumberGenerator.new()

static func build(host: Node3D, map: Dictionary, unit: float,
		projection: SCENERY_MODELS.PROJECTION = null) -> void:
	if not is_instance_valid(host) or unit <= 0.0:
		return
	var painter = new()
	painter._projection = projection
	painter._build(host, map, unit)

func _build(parent: Node3D, map: Dictionary, unit: float) -> void:
	var grid: Dictionary = map.get("grid", {})
	_grid = grid.get("size", Vector2i.ZERO)
	_cells = grid.get("open", PackedByteArray())
	_cell = grid.get("cell_size", 24.0)
	if _grid.x < 2 or _grid.y < 2 or _cells.size() != _grid.x * _grid.y or _cell <= 0.0:
		return
	_map = map
	_unit = unit
	_visual_rng.seed = int(map.get("seed", 1)) ^ 0x5927
	var previous := parent.get_node_or_null("ExpeditionV3Scenery")
	if previous != null:
		parent.remove_child(previous)
		previous.queue_free()
	_host = Node3D.new()
	_host.name = "ExpeditionV3Scenery"
	parent.add_child(_host)
	var cartography := _make_mask()
	_terrain(cartography)
	_fabric_edges()
	_landform_marks()
	_landmarks()
	_doors()

func _center(g: Vector2i) -> Vector2:
	return (Vector2(g) + Vector2.ONE * 0.5) * _cell

func _contains(g: Vector2i) -> bool:
	return g.x >= 0 and g.y >= 0 and g.x < _grid.x and g.y < _grid.y

func _is_open(g: Vector2i) -> bool:
	return _contains(g) and _cells[g.y * _grid.x + g.x] != 0

func _at_is_open(point: Vector2) -> bool:
	return _is_open(Vector2i(floori(point.x / _cell), floori(point.y / _cell)))

func _overlaps_trail(rect: Rect2) -> bool:
	var first := Vector2i((rect.position / _cell).floor()).max(Vector2i.ZERO)
	var end := Vector2i((rect.end / _cell).ceil()).min(_grid)
	for y in range(first.y, end.y):
		for x in range(first.x, end.x):
			if _cells[y * _grid.x + x] != 0:
				return true
	return false

func _section_at(g: Vector2i) -> int:
	return _section[g.y * _grid.x + g.x] if _contains(g) else 0

func _distances(walkable: bool) -> PackedFloat32Array:
	var dist := PackedFloat32Array()
	dist.resize(_cells.size())
	dist.fill(36.0)
	for i in _cells.size():
		if (_cells[i] != 0) == walkable:
			dist[i] = 0.0
	for directional in [false, true]:
		var dirs: Array = [Vector2i(-1, 0), Vector2i(0, -1), Vector2i(-1, -1), Vector2i(1, -1)] if not directional else [Vector2i(1, 0), Vector2i(0, 1), Vector2i(-1, 1), Vector2i(1, 1)]
		for iy in _grid.y:
			var y := (_grid.y - 1 - iy) if directional else iy
			for ix in _grid.x:
				var x := (_grid.x - 1 - ix) if directional else ix
				var idx := y * _grid.x + x
				var v := dist[idx]
				if v <= 0.0:
					continue
				for delta: Vector2i in dirs:
					var p := Vector2i(x, y) + delta
					if _contains(p):
						v = minf(v, dist[p.y * _grid.x + p.x] + (1.4142 if delta.x != 0 and delta.y != 0 else 1.0))
					elif not walkable:
						v = minf(v, 1.0)
				dist[idx] = v
	return dist

func _make_mask() -> ImageTexture:
	var inside := _distances(false)
	var outside := _distances(true)
	var paths := PackedFloat32Array()
	paths.resize(_cells.size())
	var wet := PackedFloat32Array()
	wet.resize(_cells.size())
	_section.resize(_cells.size())
	var atmosphere := PackedByteArray()
	atmosphere.resize(_cells.size())
	for section: Dictionary in _map.get("sections", []):
		var k := String(section.get("kind", "surface"))
		if k == "surface":
			continue
		var bounds: Rect2 = section.get("bounds", Rect2())
		var clamped := bounds.intersection(Rect2(Vector2.ZERO, Vector2(_grid) * _cell))
		if not clamped.has_area():
			continue
		for y in range(maxi(0, floori(clamped.position.y / _cell)), mini(_grid.y, ceili(clamped.end.y / _cell))):
			for x in range(maxi(0, floori(clamped.position.x / _cell)), mini(_grid.x, ceili(clamped.end.x / _cell))):
				_section[y * _grid.x + x] = 255 if k == "dungeon" else 128
		var fading := bounds.grow(_cell*12.0).intersection(Rect2(Vector2.ZERO, Vector2(_grid)*_cell))
		for y in range(maxi(0,floori(fading.position.y/_cell)),mini(_grid.y,ceili(fading.end.y/_cell))):
			for x in range(maxi(0,floori(fading.position.x/_cell)),mini(_grid.x,ceili(fading.end.x/_cell))):
				var n:=y*_grid.x+x
				if _cells[n]!=0 and _section[n]==0:
					continue
				var p:=_center(Vector2i(x,y))
				var from_section:=p.distance_to(p.clamp(bounds.position,bounds.end))
				var amount:=1.0-smoothstep(_cell,_cell*12.0,from_section)
				if _cells[n]!=0 and k=="arena":
					amount*=.74
				atmosphere[n]=maxi(atmosphere[n],roundi(amount*255))
	for route: Dictionary in _map.get("paths", []):
		var points: PackedVector2Array = route.get("points", PackedVector2Array())
		var widths: PackedFloat32Array = route.get("widths", PackedFloat32Array())
		if points.size() < 2:
			continue
		for i in points.size() - 1:
			var w := widths[i] * 0.5 if i < widths.size() else 62.0
			var a := points[i]
			var b := points[i+1]
			var window := Rect2(a.min(b), (a-b).abs()).grow(w+_cell * 3.0)
			for y in range(maxi(0, floori(window.position.y / _cell)), mini(_grid.y, ceili(window.end.y / _cell))):
				for x in range(maxi(0, floori(window.position.x / _cell)), mini(_grid.x, ceili(window.end.x / _cell))):
					var idx := y*_grid.x+x
					var p := _center(Vector2i(x,y))
					var d := p.distance_to(Geometry2D.get_closest_point_to_segment(p,a,b))
					paths[idx] = maxf(paths[idx], 1.0 - smoothstep(w*.24, w*.88, d))
					if route.get("kind", "") == "causeway":
						wet[idx] = maxf(wet[idx], (1.0 - smoothstep(w *.8, w + _cell * 3.0,d)) if _cells[idx] != 0 								else 0.54 * (1.0 - smoothstep(w, w + _cell * 2.0,d)))
	for landmark: Dictionary in _map.get("landmarks", []):
		var id := String(landmark.get("id", "")) + " " + String(landmark.get("module", ""))
		if not ("marsh" in id or "canal" in id or "mill" in id or "floodplain" in id or "weir" in id):
			continue
		var mid: Vector2 = landmark.get("center", Vector2.ZERO)
		var radius := float(landmark.get("radius", 150.0)) * 1.72
		var bounds := Rect2(mid - Vector2.ONE * radius, Vector2.ONE * radius * 2.0)
		for y in range(maxi(0, floori(bounds.position.y/_cell)),mini(_grid.y,ceili(bounds.end.y/_cell))):
			for x in range(maxi(0, floori(bounds.position.x/_cell)),mini(_grid.x,ceili(bounds.end.x/_cell))):
				var idx := y * _grid.x+x
				if _cells[idx] == 0 and _section[idx] == 0:
					var d := mid.distance_to(_center(Vector2i(x,y)))
					wet[idx] = maxf(wet[idx], .60 * (1.0 - smoothstep(radius * .64, radius, d)))
	for mark: Dictionary in _map.get("terrain_marks", []):
		if mark.get("kind","") != "river":
			continue
		var r: Rect2 = mark.bounds
		var half := r.size*.5
		for y in range(maxi(0,floori(r.position.y/_cell)), mini(_grid.y,ceili(r.end.y/_cell))):
			for x in range(maxi(0,floori(r.position.x/_cell)), mini(_grid.x,ceili(r.end.x/_cell))):
				var n := y*_grid.x+x
				if _cells[n] != 0:
					continue
				var v := (_center(Vector2i(x,y))-r.get_center())/half.max(Vector2.ONE)
				var wobble := 0.1*sin(v.angle()*3.0+1.2)+.1*cos(v.angle()*5.0)
				wet[n] = maxf(wet[n], .69 * (1.0-smoothstep(.51,.96,v.length()+wobble)))
	_wet = wet
	var pix := PackedByteArray()
	pix.resize(_cells.size()*4)
	for i in _cells.size():
		var offset := i*4
		pix[offset] = clampi(roundi(128.0 + (inside[i] - outside[i]) * 32.0), 0, 255)
		pix[offset+1] = _section[i] if _cells[i]!=0 else atmosphere[i]
		pix[offset+2] = roundi(paths[i]*255.0)
		pix[offset+3] = roundi(wet[i]*255.0)
	return ImageTexture.create_from_image(Image.create_from_data(_grid.x,_grid.y,false,Image.FORMAT_RGBA8,pix))

func _terrain(cartography: ImageTexture) -> void:
	var mat := ShaderMaterial.new()
	mat.shader = TERRAIN
	mat.set_shader_parameter("cartography",cartography)
	mat.set_shader_parameter("meadow",GRASS)
	mat.set_shader_parameter("dirt",DIRT)
	mat.set_shader_parameter("stones",STONE)
	mat.set_shader_parameter("planks",WOOD)
	var size := Vector2(_grid)*_cell*_unit
	mat.set_shader_parameter("field_size",size)
	var mesh := PlaneMesh.new()
	mesh.size = size + Vector2.ONE * 90.0
	var node := _mesh(mesh,Vector3(size.x * .5,-.035,size.y * .5),mat,"WalkMaskLandscape")
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

func _fabric_edges() -> void:
	var outward := SurfaceTool.new()
	var dungeon := SurfaceTool.new()
	outward.begin(Mesh.PRIMITIVE_TRIANGLES)
	dungeon.begin(Mesh.PRIMITIVE_TRIANGLES)
	var outside_count := 0
	var inside_count := 0
	var edges := _directed_boundary_edges()
	# Chain the exact lattice boundary and then round its corners by less than
	# a cell. Adjacent sections use the same join coordinates; no spikes or slats.
	while not edges.is_empty():
		var first: Vector2i = edges.keys()[0]
		var ring := PackedVector2Array()
		var cursor := first
		var last := first - Vector2i(1,0)
		for i in 36000:
			if not edges.has(cursor):
				break
			ring.append(Vector2(cursor)*_cell)
			var options: Array = edges[cursor]
			var direction := cursor-last
			var choice := 0
			var best_turn := -80
			for j in options.size():
				var candidate: Vector2i = options[j]-cursor
				var orientation := direction.x*candidate.y - direction.y*candidate.x
				var priority := orientation * 2 + direction.x * candidate.x + direction.y * candidate.y
				if priority > best_turn:
					best_turn=priority
					choice=j
			var next: Vector2i = options.pop_at(choice)
			if options.is_empty():
				edges.erase(cursor)
			last=cursor
			cursor=next
			if cursor==first:
				break
		if ring.size()<4 or cursor!=first:
			continue
		ring = _round_loop(ring)
		var rim := PackedVector2Array()
		var heights := PackedFloat32Array()
		var types := PackedByteArray()
		for i in ring.size():
			var p := ring[i]
			var t := (ring[(i+1)%ring.size()]-ring[posmod(i-1,ring.size())]).normalized()
			var n := Vector2(t.y,-t.x)
			var area := _section_at(Vector2i(floori((p.x-n.x*5.0)/_cell),floori((p.y-n.y*5.0)/_cell)))
			var amplitude := sin(p.x*.012+p.y*.014)*.071+sin(p.x*.021-p.y*.035)*.039
			var margin := (.55 if area > 0 else .94)*_cell
			rim.append(p+n*margin)
			var h := lerpf(.30,.49,clampf((1.0-n.y)*.5,0.0,1.0)) if area == 0 else lerpf(.29,1.05,clampf((1.0-n.y)*.44,0.0,1.0))
			heights.append(h+amplitude)
			types.append(area)
		for i in ring.size():
			var j := (i+1)%ring.size()
			var a := ring[i]
			var b := ring[j]
			var n := Vector2((b-a).y,-(b-a).x).normalized()
			var inside := types[i] > 0 or types[j] > 0
			var builder := dungeon if inside else outward
			_quad(builder,_at(a,.005),_at(a.lerp(rim[i],.64),heights[i]),_at(b.lerp(rim[j],.64),heights[j]),_at(b,.005),false)
			_quad(builder,_at(a.lerp(rim[i],.64),heights[i]),_at(rim[i],.09),_at(rim[j],.09),_at(b.lerp(rim[j],.64),heights[j]),true)
			if inside:
				inside_count += 1
			else:
				outside_count += 1
			var rnd := _visual_rng.randf()
			var start := _host.get_child_count()
			if inside:
				if n.y < -.25 and i%61==0 and rnd>.20:
					_model(rim[i]+n*11.0,LANTERN,.56,Color("#c4b694"))
					_light(rim[i],Color("#b4bedf"),.23,1.19,.08)
			elif i%6==0 and n.y<.35 and rnd>.40:
				var p := rim[i]+n * _visual_rng.randf_range(24.0,59.0)
				if not _at_is_open(p) and not _at_is_wet(p):
					var pine: String = [PINE_A,PINE_B,PINE_C,OAK][_visual_rng.randi_range(0,3)]
					_model(p,pine,_visual_rng.randf_range(1.2,2.22),Color("#a4b093"))
			elif i%5==0 and rnd>.44 and not _at_is_wet(rim[i]):
				_model(rim[i],BUSH,.36+ .14*rnd,Color("#a1a98a"))
			if _host.get_child_count() > start:
				RIM.place(_host, start, _unit, _overlaps_trail)
	if outside_count>0:
		outward.generate_normals()
		_mesh(outward.commit(),Vector3.ZERO,_stone("slate ridge",Color("#575d48"),.73),"RaisedSlateAndRootBanks")
	if inside_count>0:
		dungeon.generate_normals()
		_mesh(dungeon.commit(),Vector3.ZERO,_stone("dungeon walls",Color("#747988"),.87),"DungeonCutawayWalls")

func _directed_boundary_edges() -> Dictionary:
	var edges := {}
	for y in _grid.y:
		for x in _grid.x:
			var g := Vector2i(x,y)
			if not _is_open(g):
				continue
			var corners := [g,g+Vector2i(1,0),g+Vector2i(1,1),g+Vector2i(0,1)]
			for i in 4:
				if _is_open(g+STEP[i]):
					continue
				var from: Vector2i = corners[i]
				if not edges.has(from):
					edges[from]=[]
				edges[from].append(corners[(i+1)%4])
	return edges

func _round_loop(input:PackedVector2Array) -> PackedVector2Array:
	var rounded := PackedVector2Array()
	for i in input.size():
		var a := input[i]
		var b := input[(i+1)%input.size()]
		rounded.append(a.lerp(b,.23))
		rounded.append(a.lerp(b,.77))
	var soft := PackedVector2Array()
	for i in rounded.size():
		var l := rounded[posmod(i-1,rounded.size())]
		var r := rounded[(i+1)%rounded.size()]
		soft.append(rounded[i]*.63+(l+r)*.185)
	return soft

func _quad(builder:SurfaceTool,a:Vector3,b:Vector3,c:Vector3,d:Vector3,top:bool) -> void:
	var side := (d-a).normalized()
	for point: Vector3 in [a,b,c,a,c,d]:
		var along := Vector2(point.x,point.z).dot(Vector2(side.x,side.z))
		builder.set_uv(Vector2(point.x,point.z)*.95 if top else Vector2(along,point.y)*.91)
		builder.add_vertex(point)

func _at_is_wet(p:Vector2)->bool:
	var g:=Vector2i(floori(p.x/_cell),floori(p.y/_cell))
	return _contains(g) and _wet[g.y*_grid.x+g.x]>.20

func _landform_marks() -> void:
	for mark:Dictionary in _map.get("terrain_marks",[]):
		if mark.get("kind","")=="river":
			continue
		var bounds:Rect2=mark.bounds
		var woodland:bool=mark.get("kind","")=="woods"
		for i in (26 if woodland else 12):
			var spin:=TAU*float(i)/11.0
			var arm:=sqrt(_visual_rng.randf())*.89
			var at:=bounds.get_center()+Vector2.from_angle(spin)*bounds.size*.46*arm
			if _at_is_open(at) or _at_is_wet(at):
				continue
			var start := _host.get_child_count()
			if woodland:
				var pine: String=[PINE_A,PINE_B,PINE_C][_visual_rng.randi_range(0,2)]
				_model(at,pine,_visual_rng.randf_range(1.42,2.32),Color("#92a18a"))
			else:
				var radius:=_visual_rng.randf_range(31.0,70.0)
				var half := Vector2.ONE * radius
				if not _overlaps_trail(Rect2(at - half, half * 2.0)):
					_spur(at,radius,_visual_rng.randf_range(.7,1.68),spin)
			if _host.get_child_count() > start:
				RIM.place(_host, start, _unit, _overlaps_trail)

func _spur(at:Vector2,rad:float,h:float,angle:float) -> void:
	var lower:=PackedVector2Array()
	var crown:=PackedVector2Array()
	var heights:=PackedFloat32Array()
	for i in 7:
		var d:=Vector2.from_angle(angle+TAU*float(i)/7.0)
		lower.append(at+d*rad*_visual_rng.randf_range(.82,1.0))
		crown.append(at+(d*.59+Vector2(.07,-.12))*rad)
		heights.append(h*_visual_rng.randf_range(.71,1.0))
	var mesh:=SurfaceTool.new()
	mesh.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in 7:
		var j:=(i+1)%7
		_quad(mesh,_at(lower[i],.025),_at(crown[i],heights[i]),_at(crown[j],heights[j]),_at(lower[j],.025),false)
		for point:Vector3 in [_at(crown[i],heights[i]),_at(at,h*.88),_at(crown[j],heights[j])]:
			mesh.add_vertex(point)
	mesh.generate_normals()
	_mesh(mesh.commit(),Vector3.ZERO,_stone("outcropping",Color("#67685a"),.77),"RockSpur")

func _landmarks() -> void:
	for place:Dictionary in _map.get("landmarks",[]):
		var start := _host.get_child_count()
		var at:Vector2=place.get("center",Vector2.ZERO)
		var id:=String(place.get("id",""))
		var section:=String(place.get("section","surface"))
		var module:=String(place.get("module",""))
		if id in ["entry"]:
			_entry_gatehouse(at)
		elif id in ["camp","logging_camp"]:
			_timber(at)
		elif id in ["marsh","marsh_ford"]:
			_ford(at)
		elif id in ["ruins","ruined_hall","arena_hall","hall_ring"]:
			_hall(at)
		elif id in ["mill_winch","watermill","arena_mill"]:
			_mill(at,section != "surface")
		elif id=="mill_ring":
			var rim:=_backlot(at,Vector2(-54,-78))
			_model(rim,LANTERN,.78,Color("#ead1a0"))
			_light(rim,Color("#efb46e"),.70,1.6,.24)
		elif id in ["mill_drop","mill_cistern"]:
			var rim:=_backlot(at,Vector2(46,-72))
			_model(rim,ROCK,.64,Color("#95a3a2"))
			_model(rim+Vector2(22,10),LANTERN,.57,Color("#a5c6d0"))
			_light(rim,Color("#86bacc"),.45,1.35,.15)
		elif id in ["crypt_ossuary","crypt","arena_crypt","crypt_vault"]:
			_crypt(at)
		elif id in ["ridge"]:
			var p:=_backlot(at,Vector2(40,-117))
			var mat:=_stone("ridge watch",Color("#81806c"),.8)
			_box(_at(p,.83),Vector3(.83,1.66,.71),mat,"WatchtowerBrokenShaft")
			_box(_at(p,1.63),Vector3(1.09,.18,.92),mat,"WatchLintel")
			_model(p+Vector2(44,48),STELE,.98,Color("#c3c3a6"))
		elif section=="surface" and int(_map.get("edition",3)) >= 4 and _reaches_landmark(at,id):
			pass
		elif section=="surface":
			_crossing(at,id)
		else:
			var p:=_backlot(at,Vector2(6,-61))
			if module=="gallery_ring" or module=="cistern_cross":
				_model(p,LANTERN,.65,Color("#b9b5a0"))
				_light(p+Vector2(6,18),Color("#b3b6d7"),.66,1.52,.17)
			else:
				_model(p,ROCK,.56,Color("#96958f"))
		RIM.place(_host, start, _unit, _overlaps_trail)
		if id in ["entry","fork","marsh","camp","ruins","ridge","cut","floodplain","pasture","kilns"]:
			for entry:Vector2 in place.get("entrances",[]):
				start = _host.get_child_count()
				_model(_backlot(entry,Vector2(-30,-28)),SIGNPOST,.77,Color("#d0c4a3"))
				RIM.place(_host, start, _unit, _overlaps_trail)

# The first estimate chooses the shoulder. RIM then checks the entire base of
# each assembled landmark against every occupied cell and keeps lights attached.
func _reaches_landmark(at: Vector2, id: String) -> bool:
	var p := _backlot(at,Vector2(30,-155))
	if _at_is_open(p):
		return false
	match id:
		"birches", "orchard":
			var row := 3 if id == "birches" else 2
			for i in row:
				var pos := _backlot(at,Vector2(110.0*(i-1),-155))
				if not _at_is_open(pos):
					_model(pos,PINE_B if id=="birches" else OAK,1.8+float(i)*.37,
						Color("#bac4a6") if id=="birches" else Color("#c9ae74"))
		"quarry", "cut":
			var stone := _stone("reaches quarry",Color("#89837a"),.85)
			_box(_at(p,.55),Vector3(1.05,1.10,.72),stone,"SplitAshlar")
			_box(_at(p+Vector2(77,-12),.86),Vector3(.7,1.72,.81),stone,"TallSplitAshlar")
			_model(p+Vector2(0,57),CART,.94,Color("#c0a784"))
		"pasture":
			_model(p,OAK,2.52,Color("#b0ae77"))
			_model(p+Vector2(-47,38),CRATES,.41,Color("#b4966d"))
		"floodplain", "weir":
			_ford(at)
			_model(p,ROCK,.79,Color("#7d9f96"))
		"kilns":
			var fired := _stone("fired clay",Color("#8e6250"),.75)
			_arch(p,.62,1.62,fired,"BrickKilnChamber")
			_box(_at(p+Vector2(-41,-43),1.48),Vector3(.56,2.96,.53),fired,"KilnChimney")
			_light(p,Color("#eaa15b"),.42,2.1,.17)
		_:
			return false
	return true

func _entry_gatehouse(at:Vector2) -> void:
	var p:=_backlot(at,Vector2(-18,-122))
	var ash:=_stone("gatehouse",Color("#878574"),.78)
	for side:float in [-1.0,1.0]:
		_box(_at(p+Vector2(70*side,0),.61),Vector3(.58,1.22,.65),ash,"RoadsideGatehouseFoot")
		_model(p+Vector2(96*side,24),ROCK,.66,Color("#b2ac93"))
	_pitched_roof(p,1.21,1.90,.96,.49,_mat("weathered shingles",WOOD,Color("#574940")),"RoadsideGabledRoof")
	_light(p+Vector2(10,42),Color("#e4b279"),.83,2.21,.24)

func _pitched_roof(at:Vector2,base:float,width:float,depth:float,rise:float,mat:Material,label:String)->void:
	var surface:=SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var p:=_at(at,base)
	var left_f:=p+Vector3(-width*.5,0,depth*.5)
	var right_f:=p+Vector3(width*.5,0,depth*.5)
	var left_b:=p+Vector3(-width*.5,0,-depth*.5)
	var right_b:=p+Vector3(width*.5,0,-depth*.5)
	var center_f:=p+Vector3(0,rise,depth*.5)
	var center_b:=p+Vector3(0,rise,-depth*.5)
	_quad(surface,left_f,left_b,center_b,center_f,true)
	_quad(surface,center_f,center_b,right_b,right_f,true)
	for v:Vector3 in [left_f,center_f,right_f,right_b,center_b,left_b]:
		surface.set_uv(Vector2(v.x,v.y))
		surface.add_vertex(v)
	surface.generate_normals()
	_mesh(surface.commit(),Vector3.ZERO,mat,label)

## Landmarks start with large set-building geometry, placed on an outward facing
## lot outside the walkable strip. Small props just reinforce the silhouette.
func _mill(at: Vector2, underground:bool=false) -> void:
	var p := _backlot(at,Vector2(-74.0,-118.0))
	var dry := _stone("mill stone",Color("#878574"),.71)
	var wood := _mat("dark wood",WOOD,Color("#6c5e4f"))
	if underground:
		_box(_at(p,.16),Vector3(1.62,.32,.82),dry,"MasonryMillBody")
		_box(_at(p+Vector2(-67,0),.61),Vector3(.26,1.22,.31),dry,"SluiceAnchor")
		_box(_at(p+Vector2(67,0),.61),Vector3(.26,1.22,.31),dry,"SluiceAnchor")
		_box(_at(p,.94),Vector3(1.24,.13,.20),wood,"WaterWheelAxle")
		_model(p+Vector2(3,22),WHEEL,1.42,Color("#bfb199"))
		_model(p+Vector2(91,31),CRATES,.47,Color("#a6957c"))
	else:
		_box(_at(p,.52),Vector3(1.37,1.04,.81),dry,"MasonryMillBody")
		_pitched_roof(p,1.02,1.54,.95,.55,wood,"BrokenMillRoof")
		_model(p+Vector2(-4,42),MILL_BODY,1.32,Color("#baaf9e"))
		_model(p+Vector2(76,24),WHEEL,1.25,Color("#c5af91"))
		_model(p+Vector2(-83,44),CART,.69,Color("#ab9478"))
	_light(p+Vector2(15,57),Color("#ebba7a"),.78,2.20,.28)

func _crypt(at: Vector2) -> void:
	var p := _backlot(at,Vector2(2.0,-124.0))
	var ash := _stone("hall ash",Color("#6f7481"),.74)
	_arch(p, .60, 1.08, ash,"SepulcherArch")
	_model(p+Vector2(-86,24),STELE,1.10,Color("#b0b8b5"))
	_model(p+Vector2(86,24),STELE,.91,Color("#aab3ad"))
	_light(p+Vector2(-32,62),Color("#ddb379"),.69,2.10,.27)
	_light(p+Vector2(57,64),Color("#9baad7"),.59,1.55,.23)

func _hall(at: Vector2) -> void:
	var p := _backlot(at,Vector2(0.0,-105.0))
	var ruin := _stone("manor ash",Color("#8c887c"),.79)
	for i in 4:
		var shift := (float(i)-1.5)*68.0
		var height: float = [1.45, .92, 1.72, 1.21][i]
		_box(_at(p+Vector2(shift,0),height*.5),Vector3(.34,height,.40),ruin,"FracturedColonnade")
		_model(p+Vector2(shift+21,31), WALL,.65,Color("#baaf97"))
	_arch(p+Vector2(27,0), .43, 1.47, ruin,"BrokenHallArc")
	_light(p+Vector2(14,66),Color("#d9a774"),.54,2.10,.20)

func _timber(at: Vector2) -> void:
	var p := _backlot(at,Vector2(0.0,-102.0))
	var beam := _mat("charred timber",WOOD,Color("#89725a"))
	for side: float in [-1.0,1.0]:
		_box(_at(p+Vector2(side*78,0),.79),Vector3(.18,1.58,.23),beam,"LoggingFrame")
		_box(_at(p+Vector2(side*78,-55),.57),Vector3(.18,1.14,.23),beam,"LoggingFrame")
		_model(p+Vector2(side*84,24),CRATES,.63,Color("#ccb092"))
	_box(_at(p,1.51),Vector3(1.78,.19,.22),beam,"LoggingLintel")
	_box(_at(p+Vector2(0,-22),1.34),Vector3(1.85,.14,.65),beam,"BrokenLoggingCanopy")
	_model(p+Vector2(-112,38),CART,.91,Color("#c1ad89"))
	_light(p+Vector2(39,34), Color("#e8b577"),.72,1.62,.22)

func _ford(at: Vector2) -> void:
	var p := _backlot(at,Vector2(45.0,-84.0))
	var wood := _mat("bridge marker",WOOD,Color("#826a51"))
	for side: float in [-1.0,1.0]:
		_box(_at(p+Vector2(side*43,0),.42),Vector3(.16,.84,.17),wood,"RiverPilings")
		_model(p+Vector2(side*66,35),ROCK,.51,Color("#b1b4a1"))
	_box(_at(p,.62),Vector3(.96,.10,.14),wood,"RiverCrossbar")
	_model(p+Vector2(13,-21),LANTERN,.84,Color("#cef0c4"))

func _crossing(at: Vector2, id: String) -> void:
	var p := _backlot(at,Vector2(24.0,-105.0))
	if "orchard" in id or "fork" in id or "grove" in id:
		_model(p,OAK,2.90,Color("#c1c491"))
		_model(p+Vector2(-67,28),ROCK,.55,Color("#aeb393"))
	else:
		_model(p,STELE,.86,Color("#c3c1ad"))
		_model(p+Vector2(-43.0,21.0),BUSH,.42,Color("#a4ac87"))

func _backlot(center: Vector2, ideal: Vector2) -> Vector2:
	var direction := ideal.normalized() if ideal.length_squared() > 0.0 else Vector2.UP
	# Prefer the upstage contour; keeps combat readable from the camera.
	for angle in [0.0,-0.31,0.31,-0.62,0.62,-0.92,0.92]:
		var dir := direction.rotated(angle)
		for dist in range(36,552,18):
			var candidate := center+dir*float(dist)
			if not _at_is_open(candidate) and not _at_is_open(candidate + Vector2(50,0)) 					and not _at_is_open(candidate + Vector2(-50,0)):
				return candidate
	return center + ideal

func _doors() -> void:
	var boss_idx := 0
	for door: Dictionary in _map.get("gates", []):
		var p: Vector2 = door.get("position",Vector2.ZERO)
		var kind := String(door.get("kind",""))
		var index := posmod(boss_idx,3) if kind == "boss" else 3
		var w := FOOT.stone_post(false, kind == "boss", 1.0).get_center().x
		var h := 1.25 if kind == "boss" else .88
		var node := Node3D.new()
		node.name = "Outline_" + str(door.get("id",""))
		node.position = _at(p,0.0)
		_host.add_child(node)
		var body := _stone("portal walls",Color("#8a8b7b"),.68)
		var luminous := _solid("rune %s" % index,GATE_STONE[index],.55)
		for side: float in [-1.0,1.0]:
			var base := FOOT.stone_post(false, kind == "boss", side)
			var foot := base.get_center()
			_box(Vector3(foot.x,h*.40,foot.y),Vector3(.19,h*.80,.22),body,"Jamb",node)
			_box(Vector3(foot.x,.10,foot.y),Vector3(base.size.x,.2,base.size.y),body,"Plinth",node)
			_box(Vector3((w-.06)*side,h*.48,.04),Vector3(.027,h*.33,.035),luminous,"Script",node)
			if index == 1 or index == 2:
				var b := _box(Vector3(w*side*.81,h*.83,-.08),Vector3(.17,h*.46,.23),body,"Crown",node)
				b.rotation_degrees.z = -side * 36.0 if index == 1 else side*19.0
		if index == 0 or index == 3:
			_box(Vector3(0,h*.84,-.08),Vector3(w*2.0+.1,.15,.21),body,"Lintel",node)
		var badge := _box(Vector3(0,h*.91,.045),Vector3(.11,.11,.06),luminous,"Seal",node)
		badge.rotation_degrees.z = 45.0 if index != 0 else 0.0
		if kind == "boss":
			boss_idx += 1

func _arch(at: Vector2, radius: float, height: float, stone: Material, label: String) -> void:
	var node := Node3D.new()
	node.name = label
	node.position = _at(at,0.0)
	_host.add_child(node)
	for side: float in [-1.0,1.0]:
		_box(Vector3(radius*side,height*.38,0),Vector3(.37,height*.76,.38),stone,"Pier",node)
	for i in 5:
		var angle := PI * float(i) / 4.0
		var voussoir := _box(Vector3(cos(angle)*radius,height*.75+sin(angle)*.51,0),
				Vector3(.33,.22,.37),stone,"ArchStone",node)
		voussoir.rotation.z = angle - PI*.5

func _light(at:Vector2, tint:Color, height:float, reach:float, power:float) -> void:
	var node := OmniLight3D.new()
	node.position = _at(at,height)
	node.light_color = tint
	node.light_energy = power
	node.omni_range = reach
	node.omni_attenuation = 1.7
	_host.add_child(node)

func _at(at:Vector2, y:float) -> Vector3:
	return Vector3(at.x*_unit,y,at.y*_unit)

func _mat(key:String, tex:Texture2D, c:Color) -> StandardMaterial3D:
	if not _mats.has(key):
		var m := StandardMaterial3D.new()
		m.albedo_texture = tex
		m.albedo_color = c
		m.roughness = .96
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
		m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		_mats[key]=m
	return _mats[key]

func _stone(key:String,c:Color,span:float)->ShaderMaterial:
	if not _mats.has(key):
		var mat:=ShaderMaterial.new()
		mat.shader=STONEWORK
		mat.set_shader_parameter("rock",STONE)
		mat.set_shader_parameter("tint",c)
		mat.set_shader_parameter("span",span)
		_mats[key]=mat
	return _mats[key]

func _solid(key:String, c:Color, emit:float) -> StandardMaterial3D:
	if not _mats.has(key):
		var m := StandardMaterial3D.new()
		m.albedo_color = c
		m.emission_enabled = true
		m.emission = c
		m.emission_energy_multiplier = emit
		m.roughness = .79
		_mats[key]=m
	return _mats[key]

func _box(pos:Vector3, size:Vector3, mat:Material,label:String,parent:Node3D=null) -> MeshInstance3D:
	if not _box_cache.has(size):
		var b := BoxMesh.new()
		b.size = size
		_box_cache[size] = b
	return _mesh(_box_cache[size],pos,mat,label,parent)

func _mesh(mesh:Mesh,pos:Vector3,mat:Material,label:String,parent:Node3D=null) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	m.mesh = mesh
	m.position = pos
	m.name = label
	m.material_override = mat
	(_host if parent == null else parent).add_child(m,true)
	return m

func _model(at: Vector2, id: String, height: float, tint: Color) -> void:
	var key := SCENERY_MODELS.CATALOG.stamp(int(_map.get("seed", 0)), at, id)
	var yaw := (float(key & 255) / 127.5 - 1.0) * .18
	var base := _at(at, 0.0)
	if id == WHEEL:
		# The rotor's local origin is its axle.
		base.y += height * .5
		yaw = 0.0
	var anchor := SCENERY_MODELS.mount(_host, _projection, id, base, height, yaw, 0, 0, tint)
	anchor.set_meta(&"source_kind", id)

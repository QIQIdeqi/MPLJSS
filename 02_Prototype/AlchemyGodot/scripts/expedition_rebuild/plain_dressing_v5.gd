extends RefCounted
## Landmarks and seam contracts remain the first layer. Trails express the
## routes on the existing ground; small solid footprints never cut those routes.

const DIRS := [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]
const ACCENTS := {
	1: [["logs",Vector2i(-1,0),Vector2i(3,2)],["stump",Vector2i(-4,-2),Vector2i.ONE],["stump",Vector2i(3,3),Vector2i.ONE]],
	2: [["wall",Vector2i(-2,0),Vector2i(3,1)],["wall",Vector2i(2,1),Vector2i(2,1)],["stump",Vector2i(-4,2),Vector2i.ONE]],
}
const PILES := [
	[["crate_stack",Vector2i(-3,-1),Vector2i(6,3)],["crate_stack",Vector2i(-2,2),Vector2i(3,2)]],
	[["crate_stack",Vector2i(-2,-2),Vector2i(4,4)],["crate_stack",Vector2i(2,-1),Vector2i(2,3)]],
	[["crate_stack",Vector2i(-2,-1),Vector2i(5,3)],["crate_stack",Vector2i(-1,2),Vector2i(2,2)]],
]
const TRACK_CLEAR := 4
const FENCE_MIN_CELLS := 12
const RUN_MARGIN := 3

var _w: int
var _cell: float
var _origin: Vector2
var _grid: PackedByteArray
var _routing := AStarGrid2D.new()
var _rng := RandomNumberGenerator.new()
var _protected_track := PackedByteArray()
var _protected_walk := PackedByteArray()
var _protected_site := PackedByteArray()
var _props: Array[Dictionary] = []
var _clusters: Array[Dictionary] = []

static func dress(seed: int, key: Vector2i, width: int, cell: float, mask: PackedByteArray,
		ports: Dictionary, oak: Vector2, spawn: Vector2, sites: Array, combat: Array, gates: Array) -> Dictionary:
	var decorator := new()
	decorator._w = width
	decorator._cell = cell
	decorator._origin = Vector2(key)*width*cell
	decorator._grid = mask
	decorator._rng.seed = hash([seed,key,"plain-road-dressing"])
	return decorator._build(ports, oak, spawn, sites, combat, gates)

func _build(ports: Dictionary, oak_world: Vector2, spawn: Vector2, sites: Array, combat: Array, gates: Array) -> Dictionary:
	_routing.region = Rect2i(0,0,_w,_w)
	_routing.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	_routing.update()
	for y in _w:
		for x in _w:
			var p := Vector2i(x,y)
			_routing.set_point_solid(p,not _clear(p,1))
	var oak := Vector2i(((oak_world-_origin)/_cell).floor())
	# One pair of recognizable shoulders, never a compulsory ring around the oak.
	var sx := -1 if _rng.randf()<.5 else 1
	var sy := -1 if _rng.randf()<.5 else 1
	var shoulders := [oak+Vector2i(0,sy*22), oak+Vector2i(sx*24,0)]
	_protected_track.resize(_w*_w)
	_protected_walk.resize(_w*_w)
	_protected_site.resize(_w*_w)
	var paths: Array[Dictionary] = []
	var routes: Array = []
	for k in 2:
		var a: Vector2i = ports[DIRS[k*2]].cell - DIRS[k*2]*4
		var b: Vector2i = ports[DIRS[k*2+1]].cell - DIRS[k*2+1]*4
		var middle := _shoulder(shoulders[k])
		var points := _routing.get_id_path(a,b) if middle.x<0 else _routing.get_id_path(a,middle)
		if middle.x>=0:
			var rest := _routing.get_id_path(middle,b)
			if points.is_empty() or rest.is_empty():
				points = _routing.get_id_path(a,b)
			else:
				points.append_array(rest.slice(1))
		if points.size()<14:
			continue
		routes.append(points)
		var world := PackedVector2Array()
		var widths := PackedFloat32Array()
		for i in points.size():
			_cover_track(points[i])
			# Average the travel strip so the worn grass doesn't trace grid stairs.
			var p := Vector2(points[i])*.48+Vector2(points[maxi(0,i-2)]+points[mini(points.size()-1,i+2)])*.26
			world.append(_world(p))
			widths.append(lerpf(155.0,218.0,.5+.5*sin(i*.13+float(k))))
		paths.append({"kind":"plain_worn_track","section":"surface","points":world,"widths":widths})
	var reserved: Array[Dictionary] = [{"position":spawn,"radius":238.0},{"position":oak_world,"radius":373.0}]
	for site: Dictionary in sites:
		reserved.append({"position":site.position,"radius":float(site.radius)+45.0})
	for pack: Dictionary in combat:
		reserved.append({"position":pack.position,"radius":maxf(115.,float(pack.radius)+28.0)})
	for gate: Vector2 in gates:
		reserved.append({"position":gate,"radius":72.0 if _origin==Vector2.ZERO else 148.0})
	for keep: Dictionary in reserved:
		_reserve_pad(keep.position,keep.radius)
	# Give the high-value obstacle compositions first claim on the good land.
	# Long barriers can never use the unvetted arbitrary-position fallback.
	if not _place_long_fence(routes):
		_place_waystation_fence(routes,paths)
	_place_crate_pile(routes)
	# A second long fence is useful on some chunks, but do not make a maze of
	# the meadow. Leave recognizably large uncommitted fields between pockets.
	if posmod(hash([oak,"second fence"]),4)==0:
		_place_long_fence(routes, false)
	for i in 100:
		if _clusters.size()>=6:
			break
		var q := Vector2i(_rng.randi_range(13,_w-14),_rng.randi_range(13,_w-14))
		_try_accent(q,_rng.randf()<.35,1+i%2,10.0 if i<45 else 8.0,i>=50)
	return {"paths":paths,"props":_props,"clusters":_clusters,"open":_grid}

func _place_long_fence(routes: Array, essential: bool = true) -> bool:
	var phases := [17,15,13,FENCE_MIN_CELLS] if essential else [17,15,13]
	for length: int in phases:
		for line: Array[Vector2i] in routes:
			var off := _rng.randi_range(0,line.size()-1)
			for n in line.size():
				var i := posmod(off+n,line.size())
				if i<8 or i>=line.size()-8:
					continue
				var heading: Vector2i = line[i+6]-line[i-6]
				var vertical := absi(heading.y)>absi(heading.x)
				var normal := Vector2i.RIGHT if vertical else Vector2i.DOWN
				for side: int in [-1,1]:
					for dist: int in [6,8,10,12,14,16]:
						var anchor: Vector2i = line[i]+normal*side*dist
						var box := Rect2i(anchor-Vector2i(0,length/2) if vertical else anchor-Vector2i(length/2,0),
							Vector2i(1,length) if vertical else Vector2i(length,1))
						if not _can_fit_box(box.grow(1),false) or not _along_track(line,i,box,vertical,side):
							continue
						if not _spacing_ok(anchor,15.0):
							continue
						var ring := _walk_ring(box)
						if ring.is_empty():
							continue
						var group := _clusters.size()
						_clusters.append({"center":_world(Vector2(anchor)),"kit":0,"loop":ring,
							"track_reference":_world(Vector2(line[i])),"bounds":_rect_world(box)})
						_mount("fence",box,vertical,group)
						_protect_ring(box)
						return true
	return false

func _place_waystation_fence(routes: Array, paths: Array[Dictionary]) -> bool:
	# If the main-road shoulders are battle pads, build a short playable
	# side lane that joins the main network at both ends instead.
	var side_cells := (_w-32)/2
	var cursor := _rng.randi_range(0,side_cells*side_cells*2-1)
	for i in 140+side_cells*side_cells*2:
		var scan := posmod(cursor+i-140,side_cells*side_cells*2)
		var anchor := Vector2i(_rng.randi_range(16,_w-17),_rng.randi_range(16,_w-17)) if i<140 \
			else Vector2i(16+((scan/2)%side_cells)*2,16+((scan/2)/side_cells)*2)
		var vertical := i%2==0
		var length := 15 if i<70 else FENCE_MIN_CELLS
		var box := Rect2i(anchor-Vector2i(0,length/2) if vertical else anchor-Vector2i(length/2,0),
			Vector2i(1,length) if vertical else Vector2i(length,1))
		if not _can_fit_box(box,false):
			continue
		var ring := _walk_ring(box)
		if ring.is_empty():
			continue
		var first := _local(ring[0])
		var second := _local(ring[3] if vertical else ring[1])
		var left := _nearest_track(routes,first)
		var right := _nearest_track(routes,second)
		var alternative := _local(ring[1] if vertical else ring[3])
		var last := _local(ring[2])
		var alt_left := _nearest_track(routes,alternative)
		var alt_right := _nearest_track(routes,last)
		if alt_left.distance_squared_to(alternative)+alt_right.distance_squared_to(last) < left.distance_squared_to(first)+right.distance_squared_to(second):
			first=alternative
			second=last
			left=alt_left
			right=alt_right
		if left.x<0 or right.x<0 or left.distance_squared_to(right)<25.0:
			continue
		var forbidden := box.grow(1)
		for y in range(forbidden.position.y,forbidden.end.y):
			for x in range(forbidden.position.x,forbidden.end.x):
				_routing.set_point_solid(Vector2i(x,y),true)
		var approach := _routing.get_id_path(left,first)
		var departure := _routing.get_id_path(second,right)
		for y in range(forbidden.position.y,forbidden.end.y):
			for x in range(forbidden.position.x,forbidden.end.x):
				_routing.set_point_solid(Vector2i(x,y),not _clear(Vector2i(x,y),1))
		if approach.is_empty() or departure.is_empty() or approach.size()+departure.size()>100:
			continue
		var step := (second-first).sign()
		for j in range(1,maxi(absi(second.x-first.x),absi(second.y-first.y))+1):
			approach.append(first+step*j)
		approach.append_array(departure.slice(1))
		var world := PackedVector2Array()
		var widths := PackedFloat32Array()
		for at: Vector2i in approach:
			_cover_track(at)
			world.append(_world(Vector2(at)))
			widths.append(125.0)
		paths.append({"kind":"plain_worn_track","section":"surface","points":world,"widths":widths,"waystation":true})
		var group := _clusters.size()
		_clusters.append({"center":_world(Vector2(anchor)),"kit":0,"loop":ring,
			"track_reference":_world(Vector2(first)),"bounds":_rect_world(box),"waystation":true})
		_mount("fence",box,vertical,group)
		_protect_ring(box)
		return true
	return false

func _nearest_track(routes: Array,point: Vector2i) -> Vector2i:
	var best := INF
	var found := Vector2i(-1,-1)
	for track: Array[Vector2i] in routes:
		for at: Vector2i in track:
			var d := point.distance_squared_to(at)
			if d<best:
				found=at
				best=d
	return found

func _local(p: Vector2) -> Vector2i:
	return Vector2i(((p-_origin)/_cell).floor())

func _along_track(line: Array[Vector2i], index: int, box: Rect2i, vertical: bool, side: int) -> bool:
	var f := Vector2i.DOWN if vertical else Vector2i.RIGHT
	var n := Vector2i.RIGHT if vertical else Vector2i.DOWN
	var ctr := box.get_center()
	var length := maxi(box.size.x,box.size.y)
	# Ask both end-halves to actually lie beside this track. A fence which
	# only kisses one corner of a road or has a road on both sides is rejected.
	for shift: int in [-length/2+1,length/2-1]:
		var point := ctr+f*shift
		var found := false
		for j in range(maxi(0,index-length-3),mini(line.size(),index+length+4)):
			var d: Vector2i = point-line[j]
			var across: int = (d.x*n.x+d.y*n.y)*side
			if absi(int((d.x*f.x+d.y*f.y)))<=3 and across>=TRACK_CLEAR and across<=17:
				found = true
				break
		if not found:
			return false
	return true

func _place_crate_pile(routes: Array) -> bool:
	for line: Array[Vector2i] in routes:
		var off := _rng.randi_range(0,line.size()-1)
		for n in line.size():
			var i := posmod(off+n,line.size())
			if i<7 or i>=line.size()-7:
				continue
			var move: Vector2i = line[i+4]-line[i-4]
			var vertical := absi(move.y)>absi(move.x)
			var normal := Vector2i.RIGHT if vertical else Vector2i.DOWN
			for side: int in [-1,1]:
				for dist: int in [7,11,14]:
					var anchor: Vector2i = line[i]+normal*dist*side
					if _try_pile(anchor,vertical):
						return true
	for i in 160:
		var q := Vector2i(_rng.randi_range(13,_w-14),_rng.randi_range(13,_w-14))
		if _try_pile(q,_rng.randf()<.35):
			return true
	return false

func _try_pile(anchor: Vector2i, vertical: bool) -> bool:
	if not _spacing_ok(anchor,12.0):
		return false
	var offset := _rng.randi_range(0,PILES.size()-1)
	for i in PILES.size():
		var group_data: Array = PILES[(i+offset)%PILES.size()]
		var chunks := _compose(anchor,vertical,group_data)
		if chunks.is_empty():
			continue
		var union: Rect2i = chunks[0].cells
		for prop: Dictionary in chunks:
			union = union.merge(prop.cells)
		var ring := _walk_ring(union)
		if ring.is_empty():
			continue
		var group := _clusters.size()
		_clusters.append({"center":_world(Vector2(anchor)),"kit":3,"loop":ring,"bounds":_rect_world(union)})
		for prop: Dictionary in chunks:
			_mount(prop.kind,prop.cells,vertical,group)
		_protect_ring(union)
		return true
	return false

func _try_accent(anchor: Vector2i, vertical: bool, kit: int, spacing: float, compact: bool) -> bool:
	if not _spacing_ok(anchor,spacing):
		return false
	if _clusters.filter(func(c: Dictionary) -> bool: return c.kit==kit).size()>=2:
		return false
	var chunks := _compose(anchor,vertical,ACCENTS[kit].slice(0,2) if compact else ACCENTS[kit])
	if chunks.is_empty():
		return false
	for prop: Dictionary in chunks:
		var r: Rect2 = _rect_world(prop.cells)
		var normal := Vector2.RIGHT if vertical else Vector2.DOWN
		var reach := (r.size.x if vertical else r.size.y)*.5+17.0
		for side: int in [-1,1]:
			var p: Vector2 = r.get_center()+normal*reach*float(side)
			for other: Dictionary in chunks:
				var box := _rect_world(other.cells)
				if p.distance_squared_to(p.clamp(box.position,box.end))<16.0*16.0:
					return false
	var group := _clusters.size()
	_clusters.append({"center":_world(Vector2(anchor)),"kit":kit})
	for prop: Dictionary in chunks:
		_mount(prop.kind,prop.cells,vertical,group)
	return true

func _compose(anchor: Vector2i, vertical: bool, parts: Array) -> Array[Dictionary]:
	var chunks: Array[Dictionary] = []
	for part: Array in parts:
		var offset: Vector2i = part[1]
		var size: Vector2i = part[2]
		if vertical:
			offset=Vector2i(-offset.y-size.y+1,offset.x)
			size=Vector2i(size.y,size.x)
		var box := Rect2i(anchor+offset,size)
		if not _can_fit_box(box,true):
			return []
		chunks.append({"kind":part[0],"cells":box})
	return chunks

func _can_fit_box(box: Rect2i, conservative: bool) -> bool:
	if box.position.x<10 or box.position.y<10 or box.end.x>=_w-10 or box.end.y>=_w-10:
		return false
	for y in range(box.position.y,box.end.y):
		for x in range(box.position.x,box.end.x):
			var i := y*_w+x
			if _grid[i]==0 or _protected_site[i]!=0 or _protected_track[i]!=0 or _protected_walk[i]!=0:
				return false
			if conservative and not _clear(Vector2i(x,y),2):
				return false
	return true

func _spacing_ok(anchor: Vector2i, spacing: float) -> bool:
	var pos := _world(Vector2(anchor))
	for group: Dictionary in _clusters:
		if pos.distance_squared_to(group.center)<spacing*spacing*_cell*_cell:
			return false
	return true

func _walk_ring(box: Rect2i) -> PackedVector2Array:
	var frame := box.grow(RUN_MARGIN)
	var a := frame.position
	var c := frame.end-Vector2i.ONE
	for x in range(a.x,c.x+1):
		if not _clear(Vector2i(x,a.y),1) or not _clear(Vector2i(x,c.y),1):
			return PackedVector2Array()
	for y in range(a.y+1,c.y):
		if not _clear(Vector2i(a.x,y),1) or not _clear(Vector2i(c.x,y),1):
			return PackedVector2Array()
	return PackedVector2Array([_world(Vector2(a)),_world(Vector2(c.x,a.y)),_world(Vector2(c)),
		_world(Vector2(a.x,c.y)),_world(Vector2(a))])

func _protect_ring(box: Rect2i) -> void:
	var frame := box.grow(RUN_MARGIN+2)
	# Protect the entire local chase circuit from later props, including the
	# lanes on both faces and the player-sized turn beyond each endpoint.
	for y in range(frame.position.y,frame.end.y):
		for x in range(frame.position.x,frame.end.x):
			_protected_walk[y*_w+x] = 1

func _mount(kind: String, box: Rect2i, vertical: bool, cluster: int) -> void:
	var world := _rect_world(box)
	_props.append({"kind":kind,"cells":box,"bounds":world,"center":world.get_center(),"vertical":vertical,"group":cluster})
	for y in range(box.position.y,box.end.y):
		for x in range(box.position.x,box.end.x):
			_grid[y*_w+x]=0

func _rect_world(box: Rect2i) -> Rect2:
	return Rect2(_origin+Vector2(box.position)*_cell,Vector2(box.size)*_cell)

func _cover_track(at: Vector2i) -> void:
	for y in range(maxi(0,at.y-TRACK_CLEAR),mini(at.y+TRACK_CLEAR+1,_w)):
		for x in range(maxi(0,at.x-TRACK_CLEAR),mini(at.x+TRACK_CLEAR+1,_w)):
			if (at.x-x)*(at.x-x)+(at.y-y)*(at.y-y)<=TRACK_CLEAR*TRACK_CLEAR:
				_protected_track[y*_w+x]=1

func _reserve_pad(at: Vector2, radius: float) -> void:
	var center := (at-_origin)/_cell-Vector2.ONE*.5
	var r := radius/_cell+.72
	for y in range(maxi(0,floori(center.y-r)),mini(ceili(center.y+r)+1,_w)):
		for x in range(maxi(0,floori(center.x-r)),mini(ceili(center.x+r)+1,_w)):
			if Vector2(x,y).distance_squared_to(center)<r*r:
				_protected_site[y*_w+x]=1

func _shoulder(wanted: Vector2i) -> Vector2i:
	for r in 14:
		for y in range(-r,r+1):
			for x in range(-r,r+1):
				if maxi(absi(x),absi(y))!=r:
					continue
				var p := wanted+Vector2i(x,y)
				if _clear(p,2):
					return p
	return Vector2i(-1,-1)

func _clear(p: Vector2i, margin: int) -> bool:
	if p.x<margin or p.y<margin or p.x>=_w-margin or p.y>=_w-margin:
		return false
	for y in range(p.y-margin,p.y+margin+1):
		for x in range(p.x-margin,p.x+margin+1):
			if _grid[y*_w+x]==0:
				return false
	return true

func _world(p: Vector2) -> Vector2:
	return _origin+(p+Vector2.ONE*.5)*_cell

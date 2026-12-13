extends SceneTree
## Block each road neck. The pack trail must carry traffic, and closing
## both routes must still sever the crossing (no accidental third bypass).
## Then close direct travel through each basin to probe the local side ring.
const CHUNK := preload("res://scripts/expedition_rebuild/terrain_chunk_v5.gd")
const SPACE := preload("res://scripts/expedition_rebuild/grid_space.gd")
const DIRECTIONS := [Vector2i.LEFT,Vector2i.RIGHT,Vector2i.UP,Vector2i.DOWN]
var passed := 0
var failed := 0

func _initialize() -> void:
	var rotations := {}
	var sample_count := 0
	for seed_ in [1,26,27,28,107,581,-60,84186]:
		for ky in range(-2,3):
			for kx in range(-2,3):
				var key := Vector2i(kx,ky)
				if CHUNK.biome_at(seed_,key)!="fishbone":
					continue
				var actual := CHUNK.generate(seed_,key)
				var t := posmod(hash([seed_,key,"wind"]),4)
				rotations[t]=true
				sample_count+=1
				_verify_chunk(actual,t)
	_check(rotations.size()==4,"all four world turns exercised")
	print("V5 FISHBONE %d/%d checks, %d seeds/key pairs across all orientations" %[passed,passed+failed,sample_count])
	quit(int(failed>0))

func _verify_chunk(actual: Dictionary, turns: int) -> void:
	var canonical := PackedByteArray()
	canonical.resize(CHUNK.W*CHUNK.W)
	for y in CHUNK.W:
		for x in CHUNK.W:
			var world_cell := _rotate(Vector2i(x,y),turns)
			canonical[_offset(Vector2i(x,y))]=actual.grid.open[_offset(world_cell)]
	var nav := SPACE.new()
	nav.setup({"grid":{"size":CHUNK.SIZE,"origin":Vector2.ZERO,"cell_size":CHUNK.CELL,"open":canonical}})
	var identity := "%d/%s turn %d" %[actual.seed,actual.key,turns]
	var left: Vector2i = _rotate(actual.seams[_turn_direction(Vector2i.LEFT,turns)].cell,4-turns)+Vector2i(4,0)
	var right: Vector2i = _rotate(actual.seams[_turn_direction(Vector2i.RIGHT,turns)].cell,4-turns)-Vector2i(4,0)
	_check(_can_reach(nav,left,right),identity+" exterior ports connected before test cut")
	var spine := _local_points(actual.paths[0].points,actual.grid.origin,turns)
	for i in [2,4]:
		var at: Vector2i = spine[i]
		var mask := canonical.duplicate()
		_close(mask,Rect2i(at-Vector2i(1,6),Vector2i(3,13)))
		var cut := SPACE.new()
		cut.setup({"grid":{"size":CHUNK.SIZE,"origin":Vector2.ZERO,"cell_size":CHUNK.CELL,"open":mask}})
		_check(_can_reach(cut,left,right),identity+" pack trail bypasses neck %d"%i)
		var trail := _local_points(actual.paths[-1].points,actual.grid.origin,turns)
		var flank: Vector2i = trail[4 if i==2 else 13]
		_check(absi(flank.y-at.y)>13,identity+" separated shoulder %d"%i)
		_close(mask,Rect2i(flank-Vector2i(1,7),Vector2i(3,15)))
		var isolated := SPACE.new()
		isolated.setup({"grid":{"size":CHUNK.SIZE,"origin":Vector2.ZERO,"cell_size":CHUNK.CELL,"open":mask}})
		_check(not _can_reach(isolated,left,right),identity+" no hidden third bypass at neck %d"%i)
	var usable_rings := 0
	for j in range(1,4):
		var p: Vector2i = spine[(j-1)*2+1]
		var loop := _local_points(actual.paths[j].points,actual.grid.origin,turns)
		var side := signi(loop[2].y-p.y)
		var mask := canonical.duplicate()
		# Keep local extent x ± 12 to forbid routing through neighboring
		# chunks or fishbone basins. A player-width path must go around a
		# 13-cell wall centered on the spine, using the ring's long bank.
		var local := Rect2i(p-Vector2i(12,12) if side>0 else p-Vector2i(12,27),Vector2i(25,40))
		for y in CHUNK.W:
			for x in CHUNK.W:
				var q := Vector2i(x,y)
				if not local.has_point(q):
					mask[_offset(q)]=0
		var block_from := local.position.y if side>0 else p.y-9
		var block_to := p.y+10 if side>0 else local.end.y
		_close(mask,Rect2i(p.x-1,block_from,3,block_to-block_from))
		var loop_space := SPACE.new()
		loop_space.setup({"grid":{"size":CHUNK.SIZE,"origin":Vector2.ZERO,"cell_size":CHUNK.CELL,"open":mask}})
		if _can_reach(loop_space, loop[0], loop[4]):
			usable_rings +=1
	_check(usable_rings>=2,identity+" at least two socketed loops offer an alternate playable way inside their basin")

func _close(mask: PackedByteArray,rect: Rect2i) -> void:
	for y in range(rect.position.y,rect.end.y):
		for x in range(rect.position.x,rect.end.x):
			mask[_offset(Vector2i(x,y))]=0

func _local_points(points: PackedVector2Array,origin: Vector2,turns: int) -> Array[Vector2i]:
	var result: Array[Vector2i] = []
	for at: Vector2 in points:
		var pt := Vector2i(((at-origin)/CHUNK.CELL-Vector2.ONE*.5).round())
		result.append(_rotate(pt,4-turns))
	return result

func _rotate(v: Vector2i,turns: int) -> Vector2i:
	for n in posmod(turns,4):
		v=Vector2i(CHUNK.W-1-v.y,v.x)
	return v

func _turn_direction(v: Vector2i,turns: int) -> Vector2i:
	for n in turns:
		v=Vector2i(-v.y,v.x)
	return v

func _offset(p: Vector2i) -> int:
	return p.y*CHUNK.W+p.x

func _can_reach(nav,from: Vector2i,to: Vector2i) -> bool:
	if not nav.clear_at(nav.cell_center(from),16.0) or not nav.clear_at(nav.cell_center(to),16.0):
		return false
	var seen := PackedByteArray()
	seen.resize(CHUNK.W*CHUNK.W)
	var queue: Array[Vector2i] = [from]
	seen[_offset(from)]=1
	var head := 0
	while head<queue.size():
		var p: Vector2i = queue[head]
		head+=1
		if p==to:
			return true
		for d: Vector2i in DIRECTIONS:
			var next := p+d
			if next.x<0 or next.y<0 or next.x>=CHUNK.W or next.y>=CHUNK.W:
				continue
			if seen[_offset(next)]==0 and nav.clear_at(nav.cell_center(next),16.0) \
					and nav.clear_at((nav.cell_center(next)+nav.cell_center(p))*.5,16.0):
				seen[_offset(next)]=1
				queue.append(next)
	return false

func _check(ok: bool,message: String) -> void:
	if ok:
		passed +=1
	else:
		failed+=1
		push_error(message)

extends SceneTree
## Independent comparison against each individual walkable/blocked grid edge.
const GEN := preload("res://scripts/expedition_rebuild/terrain_chunk_v5.gd")
const ATLAS := preload("res://scripts/expedition_rebuild/atlas_v5.gd")
const TERRAIN := preload("res://scripts/expedition_rebuild/survey_terrain_v5.gd")

class TestField extends Node2D:
	var arena_gate := {}
	var active_key := Vector2i.ZERO
	var chunks := {}

var failures := 0
var count := 0
var unit_edges := 0
var merged := 0

func check(ok: bool, why: String) -> void:
	count += 1
	if not ok:
		failures += 1
		printerr("SURVEY_FAIL ",why)

func _initialize() -> void:
	run.call_deferred()

func verify(mask: PackedByteArray, n: Vector2i, runs: Array) -> bool:
	var expected := {}
	for y in n.y:
		for x in n.x:
			if not mask[x+y*n.x]:
				continue
			for k in GEN.CARDINAL.size():
				var q: Vector2i = Vector2i(x,y) - GEN.CARDINAL[k]
				if Rect2i(Vector2i.ZERO,n).has_point(q) and not mask[q.x+q.y*n.x]:
					expected[Vector3i(maxi(x,q.x),maxi(y,q.y),k)] = true
	unit_edges += expected.size()
	for k in runs.size():
		var lines: PackedVector2Array = runs[k]
		merged += lines.size() >> 1
		for j in range(0,lines.size(),2):
			var p := Vector2i(lines[j])
			var end := Vector2i(lines[j+1])
			var step := Vector2i.DOWN if k < 2 else Vector2i.RIGHT
			if end-p != step * int((end-p).length()) or p == end:
				return false
			while p != end:
				if not expected.erase(Vector3i(p.x,p.y,k)):
					return false
				p += step
	return expected.is_empty()

func run() -> void:
	var mask := PackedByteArray()
	mask.resize(35)
	mask.fill(1)
	mask[16] = 0
	mask[17] = 0
	var runs := TERRAIN.contours(mask, Vector2i(7,5))
	check(verify(mask,Vector2i(7,5),runs) and merged == 4,"rectangular obstacle")
	mask.fill(0)
	mask[14] = 1
	var image := TERRAIN.raster({},Color.GREEN,mask,Vector2i(7,5),Vector2.ZERO,24.0)
	check(image.get_pixel(0,2).a == 1.0 and image.get_pixel(1,2).a == 1.0,"open exit and rim opaque")
	check(is_equal_approx(image.get_pixel(2,2).a,107.0/255.0) and image.get_pixel(3,2).a == 0.0,"fade to transparent")
	var chart := ATLAS.new()
	var world := TestField.new()
	chart.field = world
	check(chart._capture({}).is_empty(),"invalid capture")
	for seed_value in [26,71]:
		world.active_key = Vector2i.ZERO if seed_value == 26 else Vector2i(-4,3)
		var key := world.active_key
		var chunk := GEN.generate(seed_value,key)
		world.chunks = {key:chunk}
		chart._register_active()
		var first: Dictionary = chart._survey[key]
		check(chart._survey.size() == 1,"only visited terrain visible")
		check(first.world == chunk.bounds,"real bounds")
		check(verify(chunk.grid.open,GEN.SIZE,first.edges),"center edges")
		for d: Vector2i in GEN.CARDINAL:
			var other := GEN.generate(seed_value,key+d)
			world.chunks[key+d] = other
			var page := chart._capture(other)
			check(verify(other.grid.open,GEN.SIZE,page.edges),"neighbor edges")
			var width := 0
			var agrees := true
			for i in GEN.W:
				var p := Vector2i(i,i)
				var axis := int(d.y != 0)
				p[axis] = GEN.W-1 if d[axis] > 0 else 0
				var q := p - d*(GEN.W-1)
				var here: int = chunk.grid.open[p.x+p.y*GEN.W]
				agrees = agrees and here == other.grid.open[q.x+q.y*GEN.W]
				width += here
			check(agrees and width == chunk.seams[d].width_cells,"seam agreement")
		chart._register_active()
		check(chart._survey.size() == 1 and chart._survey[key].picture == first.picture,"no leaked preloaded terrain or recapture")
	chart.free()
	world.free()
	print("WILDS_SURVEY ",count-failures,"/",count," edges=",unit_edges," runs=",merged)
	quit(int(failures != 0))

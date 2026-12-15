extends SceneTree
## Isolated feasibility test, NOT gameplay. One stepped trail over the existing
## fishbone navigation grid. Run from repo root with:
## godot --headless --path 02_Prototype/AlchemyGodot --script "$PWD/04_工具与协作/项目检查/wilds_terrace_probe.gd" -- --migration-test
const Chunk := preload("res://scripts/expedition_rebuild/terrain_chunk_v5.gd")
const Space := preload("res://scripts/expedition_rebuild/grid_space.gd")
const Routes := preload("res://scripts/expedition_rebuild/route_grid_v5.gd")
const KEY := Vector2i(0,-4)
const RISE := 84.0 # battle px = 0.84 world units; steps drawn over a smooth collider
const UPPER := Vector2i(48,36)
const LOWER := Vector2i(32,47)
const STAIR_CUT := Rect2i(39,24,3,22)
const RAMP_CUT := Rect2i(63,24,3,22)
var failures := 0

func check(ok:bool, label:String) -> void:
	if not ok:
		failures += 1
		if failures < 10:
			push_error(label)

# One owner for every walkable xz; closed cells have NO floor. The lower road
# sits beside the terrace across an actual physical bank, never underneath it.
func sample(space:Space, world:Vector2) -> float:
	if not space.contains(world):
		return NAN
	var cell := (world-space.origin)/space.cell
	if space.origin!=Vector2(KEY)*Chunk.SPAN or cell.y<24.0 or cell.y>=46.0:
		return 0.0
	return RISE*clampf(minf((cell.x-36.0)/8.0,(72.0-cell.x)/16.0),0.0,1.0)

func nav_test(original:Dictionary, radius:float, cuts:Array, expected:String) -> void:
	var layout:=original.duplicate(true)
	for cut:Rect2i in cuts:
		for y in range(cut.position.y,cut.end.y):
			for x in range(cut.position.x,cut.end.x):
				layout.grid.open[x+y*Chunk.W]=0
	var space:=Space.new()
	space.setup(layout)
	var grid:=Routes.build(space,radius)
	grid.default_estimate_heuristic=AStarGrid2D.HEURISTIC_MANHATTAN
	var path:=grid.get_id_path(LOWER,UPPER)
	var stair:=false
	var ramp:=false
	var climbed:=0.0
	for i in path.size():
		stair=stair or STAIR_CUT.has_point(path[i])
		ramp=ramp or RAMP_CUT.has_point(path[i])
		if i==0:
			continue
		var a:=space.cell_center(path[i-1])
		var b:=space.cell_center(path[i])
		check(space.segment_clear(a,b,radius),"edge blocked "+str(path[i]))
		climbed+=maxf(0.0,sample(space,b)-sample(space,a))
	var result:="blocked" if path.is_empty() else ("stair" if stair and not ramp else ("ramp" if ramp and not stair else "other"))
	check(result==expected,expected+" got "+result)
	if not path.is_empty():
		check(is_equal_approx(climbed,RISE),"route did not climb once")
	print("R",radius," ",result," edges=",path.size()-1," climb=",climbed)

func _initialize() -> void:
	var layout:=Chunk.generate(1,KEY)
	var space:=Space.new()
	space.setup(layout)
	check(layout.biome=="fishbone","wrong biome")
	var solids:=space.solid_rectangles(false)
	var count:=0
	var upper_count:=0
	for y in Chunk.W:
		for x in Chunk.W:
			var c:=Vector2i(x,y)
			var center:=space.cell_center(c)
			var height:=sample(space,center)
			var hits:=0
			for rect:Rect2 in solids:
				if rect.has_point(center):
					hits+=1
			check(hits+int(is_finite(height))==1,"ambiguous physical floor "+str(c))
			if not is_finite(height):
				continue
			count+=1
			upper_count+=int(height==RISE)
			if mini(mini(x,y),Chunk.W-1-maxi(x,y))<=Chunk.APERTURE_DEPTH:
				check(height==0.0,"edge should be flat")
			for d:Vector2i in [Vector2i.RIGHT,Vector2i.DOWN]:
				var h:=sample(space,space.cell_center(c+d))
				if is_finite(h):
					check(absf(h-height)<=RISE/8.0,"open cliff "+str(c))
	var start:=space.cell_center(Vector2i(55,36))
	var end:=space.cell_center(Vector2i(55,55))
	check(sample(space,start)==RISE and sample(space,end)==0 and not space.segment_clear(start,end,9.0),"direct cliff shortcut")
	for y in range(44,51):
		check(not space.is_open(55,y),"cliff lip lost")
	# Negative control: removing only the bank creates a straight shortcut
	# even with all heights intact. Height alone never blocks 2D traversal.
	var erased:=layout.duplicate(true)
	for y in range(44,51):
		for x in range(54,57):
			erased.grid.open[x+y*Chunk.W]=1
	var control:=Space.new()
	control.setup(erased)
	check(control.segment_clear(start,end,9.0),"control should expose a cliff shortcut")
	check(sample(control,start)==RISE and sample(control,end)==0.0,"control changed endpoint heights")
	for d:Vector2i in Chunk.CARDINAL:
		var peer:=Space.new()
		peer.setup(Chunk.generate(1,KEY+d))
		var edge:Vector2i=layout.seams[d].cell
		var tangent:=Vector2i(absi(d.y),absi(d.x))
		for offset in range(-int(layout.seams[d].width_cells/2),int(layout.seams[d].width_cells/2)+1):
			var near:=space.cell_center(edge+tangent*offset)
			var far:=near+Vector2(d)*space.cell
			check(sample(space,near)==0.0 and sample(peer,far)==0.0,"mismatched neighbour seam")
	print("cells=",count," terrace=",upper_count," physical_rects=",solids.size())
	for radius:float in [16.0,28.0]:
		nav_test(layout,radius,[],"stair")
		nav_test(layout,radius,[STAIR_CUT],"ramp")
		nav_test(layout,radius,[RAMP_CUT],"stair")
		nav_test(layout,radius,[STAIR_CUT,RAMP_CUT],"blocked")
	print("TERRACE failures=",failures)
	quit(int(failures>0))

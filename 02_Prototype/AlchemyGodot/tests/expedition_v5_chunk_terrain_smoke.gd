extends SceneTree
const CHUNK := preload("res://scripts/expedition_rebuild/terrain_chunk_v5.gd")
const SPACE := preload("res://scripts/expedition_rebuild/grid_space.gd")
const CARDINAL := [Vector2i.LEFT,Vector2i.RIGHT,Vector2i.UP,Vector2i.DOWN]
var _checks := 0
var _errors := 0

func _initialize() -> void:
	var discovered: Dictionary = {}
	var start_time := Time.get_ticks_msec()
	var generated := 0
	var generation_msec := 0
	var slowest := 0
	for seed_ in [-931, 1, 17, 26, 77, 1388]:
		for key in [Vector2i.ZERO,Vector2i(-1,0),Vector2i(0,-1),Vector2i(1,0),Vector2i(0,1),Vector2i(-12,14),Vector2i(300,-360)]:
			var t := Time.get_ticks_msec()
			var map := CHUNK.generate(seed_,key)
			var wall_time := Time.get_ticks_msec()-t
			generation_msec += wall_time
			slowest = maxi(slowest,wall_time)
			generated += 1
			var d: String = map.biome
			var stats: Dictionary = discovered.get(d,{"min_area":999999,"max_area":0,"min_sites":90,"min_radius":99999.0,"max_radius":0.0})
			var grid: Dictionary = map.grid
			var count: int = grid.open.count(1)
			stats.min_area = mini(stats.min_area,count)
			stats.max_area = maxi(stats.max_area,count)
			stats.min_sites = mini(stats.min_sites,map.sites.size())
			for site: Dictionary in map.sites:
				stats.max_radius = maxf(stats.max_radius,site.radius)
				stats.min_radius = minf(stats.min_radius,site.radius)
			discovered[d] = stats
			_check(map.bounds.position==Vector2(key)*CHUNK.SPAN,"%s origin"%key)
			_check(key!=Vector2i.ZERO or d=="plain","entry is broad open ground")
			var space := SPACE.new()
			space.setup(map)
			_check(space.clear_at(map.start,16.0),"%s safe spawn in %s"%( [key,d]))
			var reachable := _flood(space,map.start)
			if map.major_event:
				_check(map.sites.size() in [1,2] and map.sites[0].placements.size()==3
					and map.combat_sites.size()<=1 and map.boss_candidates.size()<=1,"one large opportunity, optional non-overlapping periphery")
			else:
				_check(map.sites.size()>=2,"%s/%s two viable event spaces in %s"%( [seed_,key,d]))
				_check(map.combat_sites.size()>=3,"%s/%s diverse combat anchors in %s"%( [seed_,key,d]))
				_check(not map.boss_candidates.is_empty(),"%s/%s reachable gate grove in %s"%( [seed_,key,d]))
			for p: Vector2 in map.boss_candidates:
				_check(reachable.has(space.point_cell(p)) and space.clear_at(p,55.0),"checked boss door pad")
				for site: Dictionary in map.sites:
					if not site.get("major",false):
						_check(p.distance_to(site.position)>=float(site.radius)+110.0,"boss pad out of ordinary event envelope")
			for site: Dictionary in map.sites+map.combat_sites:
				_check(reachable.has(space.point_cell(site.position)) and space.clear_at(site.position,40.0 if site.get("major",false) else site.radius),"%s reachable safe pad %s"%[d,site.id])
				if site.get("major",false):
					for pad: Vector2 in site.placements:
						_check(reachable.has(space.point_cell(pad)) and space.clear_at(pad,140.0),"all three reserved battle sites are player-clear and reachable")
			for direction: Vector2i in CARDINAL:
				var own: Dictionary = map.seams[direction]
				var paired := CHUNK.shared_seam(seed_,key+direction,-direction)
				var inside: Vector2i = own.cell - direction*4
				_check(own.token==paired.token and own.position==paired.position and own.width_cells==paired.width_cells and own.surface==paired.surface,"same seam contract from either side")
				_check(reachable.has(inside) and space.clear_at(space.cell_center(inside),16.0),"%s %s %s reach exit"%( [seed_,key,direction]))
				for u in CHUNK.W:
					var p:=Vector2i(own.cell.x,u) if direction.x != 0 else Vector2i(u,own.cell.y)
					_check(space.is_open(p.x,p.y)==(absi(u-int(own.center))<=int(own.width_cells)/2),"%s exact seam mask %d"%( [own.token,u]))
	var sample := CHUNK.generate(26,Vector2i.ZERO)
	var repeat := CHUNK.generate(26,Vector2i.ZERO)
	_check(sample.grid.open == repeat.grid.open and sample.sites == repeat.sites,"unload and reload reproduces selected geometry and reserved sites")
	for mark: Dictionary in sample.terrain_marks:
		if mark.kind=="giant_tree":
			var ground := SPACE.new()
			ground.setup(sample)
			_check(not ground.contains(mark.center) and not ground.contains(mark.center+Vector2(0.0,160.0)),"tree trunk and roots are truly solid")
	_check(["plain","valley","maze","fishbone"].all(func(id): return discovered.has(id)),"all four ordinary algorithms reached")
	_check(discovered.plain.min_area>CHUNK.W*CHUNK.W*.69 and discovered.fishbone.max_area<CHUNK.W*CHUNK.W*.44,
		"plain is an actual continuous expanse, not widened corridors")
	for direction: Vector2i in CARDINAL:
		_pair_clearance(26, Vector2i.ZERO, direction)
		_pair_clearance(-931, Vector2i(-6,3), direction)
	print("isolated generator wall time: ",float(generation_msec)/generated," mean, ",slowest," max ms (concurrent environment)")
	for d in discovered:
		print(d,": ",discovered[d])
	print("V5 CHUNK TERRAIN ",_checks-_errors,"/",_checks," checks; ",generated," signed-coordinate generations in ",Time.get_ticks_msec()-start_time," ms (includes repeated walk/foot-clearance floods)")
	quit(int(_errors>0))

func _pair_clearance(seed_: int,key: Vector2i,d: Vector2i) -> void:
	var home := CHUNK.generate(seed_,key)
	var away := CHUNK.generate(seed_,key+d)
	var left_key := Vector2i(mini(key.x,key.x+d.x),mini(key.y,key.y+d.y))
	var pair_size := CHUNK.SIZE + CHUNK.SIZE*Vector2i(abs(d.x),abs(d.y))
	var merged := PackedByteArray()
	merged.resize(pair_size.x*pair_size.y)
	for chunk: Dictionary in [home,away]:
		var offset: Vector2i = (chunk.key-left_key)*CHUNK.SIZE
		for y in CHUNK.W:
			var n := (y+offset.y)*pair_size.x+offset.x
			for x in CHUNK.W:
				merged[n+x] = chunk.grid.open[y*CHUNK.W+x]
	var space := SPACE.new()
	space.setup({"grid":{"size":pair_size,"open":merged,"cell_size":CHUNK.CELL,"origin":Vector2(left_key)*CHUNK.SPAN}})
	var at: Vector2 = home.seams[d].position
	var toward := Vector2(d)*CHUNK.CELL*2.5
	_check(space.segment_clear(at-toward,at+toward,16.0),"two actual chunks join at signed seam with player clearance")

func _flood(space,at: Vector2) -> Dictionary:
	var start: Vector2i = space.point_cell(at)
	var seen: Dictionary = {start:true}
	var queue: Array[Vector2i] = [start]
	var head := 0
	while head<queue.size():
		var p: Vector2i = queue[head]
		head+=1
		for d: Vector2i in CARDINAL:
			var q := p+d
			if not seen.has(q) and space.clear_at(space.cell_center(q),16.0) \
					and space.clear_at((space.cell_center(q)+space.cell_center(p))*.5,16.0):
				seen[q]=true
				queue.append(q)
	return seen

func _check(ok: bool,why: String) -> void:
	_checks+=1
	if not ok:
		_errors+=1
		push_error(why)

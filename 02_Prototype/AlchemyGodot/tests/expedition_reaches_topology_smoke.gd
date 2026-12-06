extends SceneTree
const V3=preload("res://scripts/expedition_rebuild/topology_v3.gd")
const V4=preload("res://scripts/expedition_rebuild/topology_v4.gd")
var failures := 0
var variants := {}
func _initialize():
	var seeds: Array = [26,27,28,29,30,1,2,3,4,5,6,15,1001,68491,2034620]
	for seed_: int in seeds:
		var t := Time.get_ticks_msec()
		var new := V4.generate(seed_)
		var old := V3.generate(seed_)
		var nav := V4.build_navigation(new)
		var figures := []
		var total := 0
		var base_total := 0
		var surface_metrics := Vector2i.ZERO
		var links := PackedStringArray()
		for road: Dictionary in new.paths:
			if road.section=="surface":
				links.append(String(road.a)+":"+String(road.b))
		variants[new.variant] = ";".join(links)
		var all := true
		for j in new.sections.size():
			var sec: Dictionary = new.sections[j]
			var a := measure(new,sec)
			var b := measure(old,old.sections[j])
			figures.append(snappedf(float(a)/float(b),0.01))
			total+=a
			base_total+=b
			if sec.id=="surface":
				surface_metrics=Vector2i(a,b)
			var pivot := Vector2.ZERO
			for room: Dictionary in new.areas:
				if room.section!=sec.id: continue
				if pivot==Vector2.ZERO: pivot=room.center
				var route := V4.find_path(nav,pivot,room.center)
				if route.is_empty() or not V4.point_walkable(new,room.center,16.0):
					push_error("room path "+ room.id+" seed "+str(seed_))
					all=false
				for i in range(1,route.size()):
					if not V4.point_walkable(new,route[i-1].lerp(route[i],0.5),16.0):
						push_error("clearance "+room.id+" seed "+str(seed_))
						all=false
						break
		var door_index := {}
		for gate: Dictionary in new.gates:
			door_index[gate.id] = gate
		for gate: Dictionary in new.gates:
			if V4.find_path(nav,gate.position,door_index[gate.pair_id].arrival).is_empty() or not V4.point_walkable(new,gate.position,16.0) or not V4.point_walkable(new,gate.arrival,16.0):
				push_error("gate path "+gate.id+" seed "+str(seed_))
				all=false
		var total_factor := float(total)/float(base_total)
		if total_factor<3.4 or float(surface_metrics.x)/surface_metrics.y<4.0 or new.areas.size()!=45 or new.elites.size()!=11:
			push_error("Reaches scale or content regressed in seed "+str(seed_))
			all=false
		if not all:
			failures+=1
		print(seed_," total x",snappedf(total_factor,0.01)," section ratios ",figures," ",all,
			" cells v3/v4 ",base_total,"/",total," ms ",Time.get_ticks_msec()-t)
	if variants.size()!=3 or variants.values()[0]==variants.values()[1] or variants.values()[1]==variants.values()[2] or variants.values()[0]==variants.values()[2]:
		push_error("Route families must have different actual connections.")
		failures+=1
	print("REACHES TOPOLOGY %d seeds, %d failures" % [seeds.size(),failures])
	quit(0 if failures==0 else 1)
func measure(map:Dictionary,sec:Dictionary) -> int:
	var n:=0
	var sz:Rect2i=sec.grid_bounds
	for y in range(sz.position.y,sz.end.y):
		for x in range(sz.position.x,sz.end.x):
			n+=map.grid.open[y*map.grid.size.x+x]
	return n

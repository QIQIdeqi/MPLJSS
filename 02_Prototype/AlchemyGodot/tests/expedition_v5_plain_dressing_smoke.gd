extends SceneTree
const GEN := preload("res://scripts/expedition_rebuild/terrain_chunk_v5.gd")
const SPACE := preload("res://scripts/expedition_rebuild/grid_space.gd")
const STAGE := "res://scenes/levels/greyford_wilds.tscn"
var checks := 0
var failures := 0

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	var sampled := 0
	var kits := {}
	var min_groups := 20
	var max_groups := 0
	var open_min := 1.0
	var began := Time.get_ticks_msec()
	var longest := 0.0
	var shortest := INF
	var largest_pile := 0
	var min_fences := 99
	var min_piles := 99
	for seed_: int in [-931,1,5,17,26,77,1388,7339]:
		var matches := 0
		for y in range(-4,5):
			for x in range(-4,5):
				var key := Vector2i(x,y)
				if GEN.biome_at(seed_,key)!="plain" or (matches>=7 and key!=Vector2i.ZERO):
					continue
				matches+=1
				sampled+=1
				var chunk := GEN.generate(seed_,key)
				var space=SPACE.new()
				space.setup(chunk)
				var groups: Array = chunk.dressing_clusters
				min_groups=mini(min_groups,groups.size())
				max_groups=maxi(max_groups,groups.size())
				open_min=minf(open_min,float(chunk.grid.open.count(1))/(GEN.W*GEN.W))
				check(chunk.paths.size() in [2,3] and groups.size()>=3,"%s %s tracks=%d groups=%d"%[seed_,key,chunk.paths.size(),groups.size()])
				var occupied := 0
				for prop: Dictionary in chunk.dressing_props:
					occupied += prop.cells.get_area()
				check(chunk.grid.open.count(1)>GEN.W*GEN.W*.67 and occupied<GEN.W*GEN.W*.01,"clearing remains an expanse; props use less than 1%")
				var count_fences := 0
				var count_piles := 0
				for gi in groups.size():
					var group: Dictionary = groups[gi]
					var kit: int = group.kit
					kits[kit]=true
					if kit not in [0,3]:
						continue
					var components: Array = chunk.dressing_props.filter(func(piece: Dictionary)->bool: return piece.group==gi)
					var inside: Rect2 = group.bounds
					var loop: PackedVector2Array = group.loop
					var safe := loop.size()==5
					for i in range(1,loop.size()):
						safe=safe and space.segment_clear(loop[i-1],loop[i],16.0)
					check(safe,"16px body can round either end and complete the obstacle circuit")
					var left: Vector2 = loop[0].lerp(loop[1],.5) if inside.size.y < inside.size.x else loop[0].lerp(loop[3],.5)
					var right: Vector2 = loop[2].lerp(loop[3],.5) if inside.size.y < inside.size.x else loop[1].lerp(loop[2],.5)
					if kit==0:
						count_fences+=1
						var length:=maxf(inside.size.x,inside.size.y)
						shortest=minf(shortest,length)
						longest=maxf(longest,length)
						check(components.size()==1 and length>=288.0,"continuous fence extends at least twelve terrain cells")
						check(not space.segment_clear(left,right,16.0),"fence interrupts a direct short path across it")
						var axis:=Vector2.RIGHT if inside.size.x>inside.size.y else Vector2.DOWN
						var along:=true
						for sign_: float in [-1.0,1.0]:
							var tip: Vector2=inside.get_center()+axis*length*.42*sign_
							var nearest:=INF
							for track: Dictionary in chunk.paths:
								for point: Vector2 in track.points:
									nearest=minf(nearest,tip.distance_to(point))
							along=along and nearest>=66.0 and nearest<=420.0
						check(along,"both fence end-halves run along a legible road shoulder")
					elif kit==3:
						count_piles+=1
						var total:=0
						var a: Rect2i=components[0].cells
						var b: Rect2i=components[1].cells
						check(components.size()>=2 and a.grow(1).intersects(b),"crates group edge-to-edge into one shape")
						for part:Dictionary in components:
							total+=part.cells.get_area()
						largest_pile=maxi(largest_pile,total)
						check(total>=15,"crate pile forms a meaningful solid area rather than scattered pickups")
				min_fences=mini(min_fences,count_fences)
				min_piles=mini(min_piles,count_piles)
				check(count_fences>0 and count_piles>0,"%s %s prioritizes long fence and crate pile (count %d/%d)"%[seed_,key,count_fences,count_piles])
				for path: Dictionary in chunk.paths:
					var good := true
					for i in range(1,path.points.size()):
						if not space.segment_clear(path.points[i-1],path.points[i],16):
							good=false
							break
					check(good,"readable tracks also walkable")
				for prop: Dictionary in chunk.dressing_props:
					var rect: Rect2 = prop.bounds
					check(not space.contains(rect.get_center()),"visible obstacle is solid")
					if prop.kind not in ["fence","crate_stack"]:
						var direction := Vector2.RIGHT if prop.vertical else Vector2.DOWN
						var reach := .5*(rect.size.x if prop.vertical else rect.size.y)+17.0
						check(space.clear_at(rect.get_center()+direction*reach,16)
							and space.clear_at(rect.get_center()-direction*reach,16),"player fits either side of compact accents")
					for event: Dictionary in chunk.sites:
						var nearest: Vector2 = event.position.clamp(rect.position, rect.end)
						check(nearest.distance_to(event.position)>event.radius+20.0,"world event keeps full pad")
				for site: Dictionary in chunk.sites+chunk.combat_sites:
					check(space.clear_at(site.position,site.radius),"event or combat footprint unchanged")
				for p: Vector2 in chunk.boss_candidates:
					check(space.clear_at(p,55.0),"boss pad remains clear")
				if key==Vector2i.ZERO:
					var repeat := GEN.generate(seed_,key)
					check(repeat.dressing_props==chunk.dressing_props and repeat.paths==chunk.paths
						and repeat.grid.open==chunk.grid.open,"restream or reload reconstructs tracks and props")
	check(kits.size()==4,"four authored woodland activity groups")
	var stage=(load(STAGE) as PackedScene).instantiate()
	stage.field_seed=26
	stage.save_path="user://plain_dressing_smoke.cfg"
	root.add_child(stage)
	await physics_frame
	await process_frame
	var origin: Dictionary=stage.chunks[Vector2i.ZERO]
	for prop: Dictionary in origin.dressing_props:
		var p: Vector2=prop.center
		var query := PhysicsPointQueryParameters2D.new()
		query.position=p
		query.collide_with_areas=false
		query.collide_with_bodies=true
		var body: StaticBody2D=stage._chunk_physics[Vector2i.ZERO]
		var result: Array[Dictionary] = stage.get_world_2d().direct_space_state.intersect_point(query,16)
		check(result.any(func(hit: Dictionary) -> bool: return hit.collider==body),"formal scene mounts prop in real physics")
		check(not stage.lab_can_walk(p,16.0),"formal scene movement and enemy routing see the same solid")
	# Use the formal scene's actual player collision body, not only algebraic
	# mask probes, to verify one full chase route including both end turns.
	for group: Dictionary in origin.dressing_clusters:
		if group.kit!=0:
			continue
		var runner: CharacterBody2D = stage.player
		var circuit: PackedVector2Array = group.loop
		runner.set_physics_process(false)
		runner.position = circuit[0]
		for i in range(1,circuit.size()):
			var collision := runner.move_and_collide(circuit[i]-runner.position)
			check(collision==null and runner.position.distance_to(circuit[i])<.5,
				"actual player body rounds each long fence corner")
		var r: Rect2 = group.bounds
		runner.position=circuit[0].lerp(circuit[1],.5) if r.size.x>r.size.y else circuit[0].lerp(circuit[3],.5)
		var other := circuit[2].lerp(circuit[3],.5) if r.size.x>r.size.y else circuit[1].lerp(circuit[2],.5)
		var impact := runner.move_and_collide(other-runner.position)
		check(impact!=null and impact.get_collider()==stage._chunk_physics[Vector2i.ZERO],
			"actual player body cannot shortcut through a long fence")
		break
	print("long fences ",shortest,"–",longest," px; largest contiguous crate pile ",largest_pile," footprint cells; minimum fences/piles ",min_fences,"/",min_piles)
	print("V5 PLAIN DRESSING ",checks-failures,"/",checks,"; ",sampled," chunks; ",min_groups,"–",max_groups,
		" groups each; open area min ",snappedf(open_min*100,.1),"%; ",Time.get_ticks_msec()-began," ms")
	quit(int(failures>0))

func check(yes: bool, cause: String) -> void:
	checks+=1
	if not yes:
		failures+=1
		push_error(cause)

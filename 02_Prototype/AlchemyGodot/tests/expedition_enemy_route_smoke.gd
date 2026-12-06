extends SceneTree
## Actual skeleton physics, same endpoints and build: an open connector vs
## taking the long lower road. The isolated test actor has no encounter leash.
const STAGE := "res://scenes/expedition_lab/greyford_expedition.tscn"
const TOPOLOGY := preload("res://scripts/expedition_lab/topology.gd")
func _initialize():
	probe.call_deferred()

func probe():
	var results: Array[Dictionary] = []
	for seed in [26,27]:
		var f: Node2D = (load(STAGE) as PackedScene).instantiate()
		f.field_seed = seed
		f._seed_prepared = true
		root.add_child(f)
		current_scene = f
		f.encounter._groups.clear()
		var a: Rect2 = f.area_index.fork.rect
		var b: Rect2 = f.area_index.ridge.rect
		var from := Vector2(a.end.x - 40, a.get_center().y + 30.0)
		var toward := Vector2(b.position.x + 45, b.get_center().y + 30.0)
		f.player.position = toward
		var e: Dictionary = f.add_enemy_at(f.enemy_config.row_for_kind(0), from, 900.0, true)
		var trace := {"seed":seed,"nav":TOPOLOGY.find_path(f.nav,from,toward).size(),"touch":-1,"count":0,"walkable":true,"y_max":from.y}
		for i in 2500:
			await physics_frame
			f.hp = 76.0
			var p: Vector2 = e.body.position
			trace.y_max = maxf(trace.y_max,p.y)
			trace.count = i+1
			trace.walkable = trace.walkable and f.lab_can_walk(p)
			if p.distance_to(toward) < 63:
				trace.touch = i
				break
		results.append(trace)
		root.remove_child(f)
		f.queue_free()
		await process_frame
	var pass_route: bool = results[0].walkable and results[1].walkable and results[0].touch > results[1].touch \
		and results[1].touch >= 0 and float(results[0].y_max) > 1000.0 and float(results[1].y_max) < 650.0
	print("EXPEDITION_ENEMY_ROUTE ", "PASS " if pass_route else "FAIL ", results)
	quit(0 if pass_route else 1)

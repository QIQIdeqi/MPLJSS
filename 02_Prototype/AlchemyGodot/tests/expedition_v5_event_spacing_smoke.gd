extends SceneTree
const STAGE := "res://scenes/levels/greyford_wilds.tscn"
## Matched 5-seed audit of reduced occurrences and expanded real coordinates.
## Baseline: 287 offers, minimum pair averages 360.6/394.3/1308.6/1159.0.
const C := preload("res://scripts/world_events/catalog.gd")
const KEYS: Array[Vector2i]=[Vector2i.ZERO,Vector2i(1,0),Vector2i(-1,0),Vector2i(0,1),Vector2i(0,-1),Vector2i(1,1),Vector2i(-1,2),Vector2i(2,-2),Vector2i(3,2),Vector2i(-4,-2),Vector2i(8,0),Vector2i(-8,1),Vector2i(-9,4),Vector2i(12,-3),Vector2i(18,9),Vector2i(-12,-7)]
func _initialize() -> void: run.call_deferred()
func run() -> void:
	var totals := {}
	var gaps := {}
	var links := {}
	var offered := 0
	var sockets := 0
	var invalid := 0
	var quota_failures := 0
	for seed_ in [26,27,28,102,306]:
		var f=(load(STAGE) as PackedScene).instantiate()
		f.stage_active=false
		f.field_seed=seed_
		f.save_path="user://perimeter_survey_only.cfg"
		root.add_child(f)
		current_scene=f
		f.set_physics_process(false)
		var e=f.world_events
		for key in KEYS:
			var chunk: Dictionary=f._load_chunk(key)
			sockets+=chunk.sites.size()
			if not chunk.major_event and chunk.sites.size() not in [2,3]:
				quota_failures+=1
			for site:Dictionary in chunk.sites:
				f.player.position=site.position
				e.tick(0)
				if e.state==e.State.OFFERED and e.center==site.position:
					offered+=1
					var kind: int = e.kind
					totals[kind]=totals.get(kind,0)+1
					var points: Array=e._current.mechanisms
					if site.get("major",false) and (points.size()!=3 or points!=site.placements):
						invalid+=1
					if points.size()>1:
						for p: Vector2 in points:
							if not f.lab_can_walk(p,30.0):
								invalid+=1
							if e.kind in [C.Kind.INTERACT,C.Kind.ALTARS] and not e._lane_clear(site.position,p,16.0):
								invalid+=1
						var nearest:=INF
						for i in points.size():
							for j in range(i+1,points.size()):
								nearest=minf(nearest,points[i].distance_to(points[j]))
						gaps[kind]=float(gaps.get(kind,0))+nearest
						links[kind]=int(links.get(kind,0))+1
			if key!=Vector2i.ZERO: f._retire_chunk(key)
		root.remove_child(f)
		f.queue_free()
		await process_frame
	print("EVENT SITES ",sockets," visible ",offered," counts ",totals)
	for k in gaps: print("MEAN MINIMUM PAIR ",C.TITLES[k]," ",snappedf(gaps[k]/links[k],.1)," n=",links[k])
	var averages := {}
	for k in gaps:
		averages[k]=gaps[k]/links[k]
	var good := offered >= 190 and offered <= 225 and totals.size()==7 and invalid==0 and quota_failures==0
	# The two dedicated yards moved to 71% of their original radii in V5.
	# Check the actual authored pads above, independent of their localized names.
	var required := {C.Kind.INTERACT:460.0,C.Kind.ALTARS:520.0,
		C.Kind.SECTORS:1420.0*0.71,C.Kind.EMPOWERED:1250.0*0.71}
	for label in required:
		good=good and float(averages.get(label,0))>=float(required[label])
	print("WILDS SPACING ", "PASS" if good else "FAIL", " | invalid paths: ",invalid," | ordinary quota violations: ",quota_failures)
	quit(int(not good))

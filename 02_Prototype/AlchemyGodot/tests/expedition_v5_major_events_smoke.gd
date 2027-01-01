extends SceneTree
## Test exact generated sector pads, exclusive metadata, and real event mechanics.
const SCENE := "res://scenes/levels/greyford_wilds.tscn"
const GEN := preload("res://scripts/expedition_rebuild/terrain_chunk_v5.gd")
const SPACE_RULE := preload("res://scripts/expedition_rebuild/major_territory_v5.gd")
const C := preload("res://scripts/world_events/catalog.gd")
var f
var w
var fails:=0
var count:=0
func _initialize() -> void: run.call_deferred()

func run() -> void:
	f=(load(SCENE) as PackedScene).instantiate()
	f.stage_active=false
	f.field_seed=26
	f.save_path="user://major_events_qa_%d.cfg" % OS.get_process_id()
	root.add_child(f)
	current_scene=f
	check(f.startup_complete and f.profile_path().is_empty(),"canonical selectable scene with isolated QA saves")
	if not f.startup_complete:
		quit(1)
		return
	f.set_physics_process(false)
	f.stage_active=true
	w=f.world_events
	var coexist := [0,0,0]
	for seed_ in [1,26,27,91,98118,32717, 250, 880238]:
		var gate_types := {}
		for macro:Vector2i in [Vector2i.ZERO,Vector2i(1,0),Vector2i(2,0),Vector2i(-1,-1),Vector2i(2,2),Vector2i(7,2),Vector2i(-9,-3)]:
			var k := GEN.major_key(seed_,macro)
			var chunk := GEN.generate(seed_,k)
			check(chunk.major_event and chunk.sites[0].major and chunk.sites.size()<=2,"one major event with optional peripheral slots")
			var plan: Dictionary = chunk.sites[0]
			for slot: Dictionary in chunk.sites.slice(1):
				check(SPACE_RULE.allows(plan,slot.position,slot.radius),"side activity has required separation")
				coexist[0]+=1
			for slot: Dictionary in chunk.combat_sites:
				check(slot.elite and SPACE_RULE.allows(plan,slot.position,slot.radius),"peripheral elite never overlaps the main encounter")
				coexist[1]+=1
			for slot: Vector2 in chunk.boss_candidates:
				check(SPACE_RULE.allows(plan,slot,115.0,205.0),"boss gate fits outside reserved combat and routes")
				coexist[2]+=1
			var stable := GEN.generate(seed_,k)
			check(chunk.grid.open==stable.grid.open and chunk.sites==stable.sites,"layout stable across requests")
			gate_types[chunk.sites[0].kind]=true
			for dir: Vector2i in [Vector2i.RIGHT,Vector2i.UP,Vector2i.LEFT,Vector2i.DOWN]:
				var neighbor := GEN.shared_seam(seed_,k+dir,-dir)
				check(neighbor.position==chunk.seams[dir].position and neighbor.width_cells==chunk.seams[dir].width_cells,"aligned common border")
		check(gate_types.size()==2,"both dedicated types in outgoing world")
	print("MIXED MAJOR examples side/elite/door: ",coexist)
	check(coexist.all(func(n): return n>0),"all three peripheral arrangements can really generate")
	await exercise_live_mix()
	await exercise(C.Kind.SECTORS,GEN.major_key(26,Vector2i.ZERO))
	await exercise(C.Kind.EMPOWERED,GEN.major_key(26,Vector2i(1,0)))
	print("WILDS MAJOR %d/%d" % [count-fails,count])
	quit(0 if fails==0 else 1)

func exercise_live_mix() -> void:
	var seen := [false,false,false]
	for y in range(-1,3):
		for x in range(5,10):
			var key := GEN.major_key(26,Vector2i(x,y))
			var chunk: Dictionary = f._load_chunk(key)
			var plan: Dictionary = chunk.sites[0]
			if chunk.sites.size()==2 and not seen[0]:
				f.player.position=chunk.sites[1].position
				w.tick(0.0)
				seen[0]=w.state==w.State.OFFERED and w.center==chunk.sites[1].position and not w._is_major()
				if seen[0]:
					f.player.position=plan.position
					w.tick(0.0)
					press_f()
					f.player.position=chunk.sites[1].position
					w.tick(.1)
					check(w.state==w.State.RESULT and w.result=="已离开事件范围","inside the chunk but outside large-event territory resets this attempt")
					w.tick(4.0)
					check(w.state==w.State.OFFERED and w.center==chunk.sites[1].position,"side opportunity is available after leaving the local event")
			if not chunk.combat_sites.is_empty() and not seen[1]:
				var mark: Vector2 = chunk.combat_sites[0].position
				seen[1]=f.encounter.elite_states.values().any(func(e): return e.center==mark and e.elite)
			if not seen[2]:
				preload("res://tests/wilds_hunt_fixture.gd").visit(f, key)
			if f.boss_gates.has(key) and not seen[2]:
				var g: Dictionary = f.boss_gates[key]
				f.player.position=g.position
				f._refresh_location()
				seen[2]=f.seen_bosses.has(g.id) and f.nearest_gate.get("id")==g.id
			f._retire_chunk(key)
			if seen.all(func(hit): return hit):
				break
		if seen.all(func(hit): return hit):
			break
	check(seen.all(func(hit): return hit),"ordinary event, ambient elite, and navigable boss gate each work in real shared region")
	await process_frame


func exercise(kind: int, key: Vector2i) -> void:
	var chunk: Dictionary=f._load_chunk(key)
	var site: Dictionary=chunk.sites[0]
	f.player.position=site.position
	w.tick(0.0)
	check(w.state==w.State.OFFERED and w.kind==kind and w.center==site.position,"actual site resolves only to its specific major type")
	check(not f.boss_gates.has(key) and w.registered_sites().filter(func(x): return x.chunk==key and x.major).size()==1,"one large event, no early boss gate")
	if w.state!=w.State.OFFERED or w.kind!=kind: return
	for a: Vector2 in site.placements:
		for b: Vector2 in site.placements:
			if a!=b: check(a.distance_to(b)>540.0,"three true distant points")
	press_f()
	check(w.state==w.State.ACTIVE and w.interaction.is_empty(),"F activates same site without channel")
	if w.state!=w.State.ACTIVE: return
	check(w.mastery_limit()>=24 and w.mastery_limit()<=32 and w.active_limit()>=w.mastery_limit()+9 and w.active_limit()<=52,"major routes target half a minute with recovery headroom")
	if kind==C.Kind.SECTORS:
		check(w.targets==site.placements and w.active_objective_markers().size()==3,"generated districts used directly on map and in gameplay")
		for i in [2,0,1]:
			f.player.position=w.targets[i]
			w.tick(0.1)
			check(w.navigation_target()==site.placements[i] and not w.mobs("sector").is_empty(),"choosing a different district opens its real wave")
			for e: Dictionary in w.mobs("sector").duplicate():
				f.damage_enemy(e,99999)
			if i!=1: check(w.state==w.State.ACTIVE and w.done[i],"partial clear doesn't complete the event")
	else:
		var spawns: Array[Dictionary] = w.mobs("support")
		check(w.mobs("elite").is_empty() and spawns.size()>=6,"three reserve squads screen the real leader")
		var origins: Dictionary={}
		for e: Dictionary in spawns:
			origins[e.event_sector]=true
			check(e.body.position.distance_to(site.placements[e.event_sector])<350.0,"reserve spawned near its dedicated position")
		check(origins.size()==3 and w.active_objective_markers().size()==3,"three readable relief positions")
		for e:Dictionary in spawns.duplicate():
			if e.event_sector==0: f.damage_enemy(e,99999)
		w.tick(.05)
		check(w.mobs("elite").is_empty(),"one sector alone cannot skip the objective")
		for e:Dictionary in w.mobs("support").duplicate():
			if e.event_sector==1: f.damage_enemy(e,99999)
		w.tick(.05)
		check(w.mobs("elite").size()==1 and w.active_objective_markers().size()==1,"two real squads draw the leader; the third can still empower")
		w.tick(w.support_charge_delay(true)+.05)
		check(w.buffs==1,"living reserves grant actual buff")
		for e: Dictionary in w.mobs("support").duplicate():
			f.damage_enemy(e,99999)
		w.tick(w.support_charge_delay(false)+.05)
		check(w.buffs==1,"clearing reserves prevents the next enhancement")
		for e: Dictionary in w.mobs("elite").duplicate():
			f.damage_enemy(e,99999)
	check(w.state==w.State.RESULT and w.result=="精通达成" and not f.portal_ready,"complete and pay out, never open a world boss gate")
	check(w._event_rewards(false).size()==4 and w._event_rewards(true).size()==6,"large event doubles the ordinary and mastery offers before pacing")
	f.player.position=site.position
	w.tick(4.0)
	f._retire_chunk(key)
	f._load_chunk(key)
	w.tick(0.0)
	check(w.state!=w.State.OFFERED or w.center!=site.position,"successful event cannot respawn after reload")
	await process_frame

func press_f() -> void:
	f._refresh_location()
	var e:=InputEventKey.new()
	e.keycode=KEY_F
	e.physical_keycode=KEY_F
	e.pressed=true
	f._unhandled_input(e)

func check(ok: bool, label_:String) -> void:
	count+=1
	if not ok:
		fails+=1
		push_error(label_)

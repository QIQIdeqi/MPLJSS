extends SceneTree
## Uses actual Greyford combat, its physics and HD presentation contracts.
## Will also use the V5 runtime's true authored chunk data via its real entry.
const EVENT := preload("res://scripts/expedition_rebuild/events_v5.gd")
const C := preload("res://scripts/world_events/catalog.gd")
const FIELD := "res://scenes/expedition_rebuild/greyford_reaches.tscn"
const WILDS := "res://scenes/expedition_rebuild/greyford_wilds.tscn"

var total := 0
var errors := 0

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, why: String) -> void:
	total += 1
	if not ok:
		errors += 1
		printerr("V5_EVENT_FAIL ", why)

func run() -> void:
	var field := (load(FIELD) as PackedScene).instantiate()
	field.stage_active = false
	field.field_seed = 26
	root.add_child(field)
	current_scene = field
	await process_frame
	check(field.startup_complete, "real existing combat scene loads")
	if not field.startup_complete:
		quit(1)
		return
	field.set_physics_process(false)
	field.stage_active = true
	var rt := EVENT.new()
	field.world_events = rt
	rt.setup(field)
	var a: Vector2 = field.area_index.pasture.center
	var b: Vector2 = field.area_index.marsh.center
	var c := Vector2.INF
	for location in ["quarry", "camp", "orchard", "weir", "kilns", "ridge"]:
		var candidate: Vector2 = field.area_index[location].center
		var mechanism_candidate := {"id":"-1:1/quarry", "position":candidate, "radius":275.0}
		if not rt._fixed_mechanisms(mechanism_candidate, C.Kind.INTERACT).is_empty():
			c = candidate
			break
	check(c.is_finite(), "find an actual clear site capable of holding three mechanisms")
	var key := Vector2i(-1, 1)
	var sites := [
		{"id":"pasture","position":a,"radius":335.0,"profile":"open","kind":C.Kind.WAVES},
		{"id":"marsh","position":b,"radius":234.0,"profile":"defense","kind":C.Kind.DEFEND},
		{"id":"quarry","position":c,"radius":275.0,"profile":"ruins","kind":C.Kind.INTERACT},
	]
	rt.set_chunk_sites(key, sites)
	field.player.position = a + Vector2(-1100,0)
	rt.tick(30.0)
	check(rt.state == rt.State.NONE and rt.markers().is_empty(), "idle/timer at distance never reveals")
	field.player.position = a - Vector2(600,0)
	rt.tick(0.0)
	check(rt.center == a and rt.state == rt.State.OFFERED and rt.kind == C.Kind.WAVES and rt.walked == 0.0, "approach alone reveals fixed anchor with zero movement credit")
	check(rt.has_navigation_marker() and rt.interaction_offer().is_empty(), "screen-edge marker is not actionable from far away")

	field.player.position = a + Vector2(-1100,0)
	rt.tick(0.01)
	check(rt.state == rt.State.NONE and not rt.markers().is_empty(), "leave hides offer but retains discovered map site")
	rt.retire_chunk(key)
	rt.set_chunk_sites(key, sites)
	field.player.position = a
	rt.tick(0.0)
	check(rt.center == a and rt.kind == C.Kind.WAVES, "same location and kind after streaming out and in")
	check(rt.interact() and rt.state == rt.State.ACTIVE and rt.interaction.is_empty(), "world-event F activation is instant")
	check(rt.mobs().size() == int(rt.pressure_budget.first_wave), "first authored event reuses real enemy group")
	if rt.state == rt.State.ACTIVE:
		for foe in rt.mobs().duplicate():
			field.damage_enemy(foe, 100000.0)
		rt.tick(0.25)
		check(rt.mobs().size() == int(rt.pressure_budget.first_wave + rt.pressure_budget.wave_step), "second wave uses the new Wilds-only reinforcement budget")
		for foe in rt.mobs().duplicate():
			field.damage_enemy(foe, 100000.0)
	check(rt.state == rt.State.RESULT and not "Boss" in rt.result and not field.portal_ready, "kill loop awards event without producing a Boss gate")
	check(not field.material_drops.is_empty(), "existing reward fountain still gives materials")
	rt.tick(4.0)
	var snapshot: Dictionary = rt.checkpoint()
	rt.retire_chunk(key)
	rt.set_chunk_sites(key, sites)
	rt.restore_checkpoint(snapshot)
	rt.tick(0.0)
	check(rt.state != rt.State.OFFERED or rt.center != a, "completed opportunity cannot respawn after return/checkpoint")
	var outcomes := rt.markers()
	check(outcomes.any(func(entry: Dictionary) -> bool: return entry.position == a and entry.state == "completed"), "atlas retains the completed anchor")
	field.player.position = b
	rt.tick(0.0)
	check(rt.state == rt.State.OFFERED and rt.center == b and rt.kind == C.Kind.DEFEND, "nearby terrain-tagged defense can use same chunk separately")
	rt.set_suspended(true)
	check(rt.state == rt.State.NONE and not rt.has_navigation_marker(), "arena travel suppresses surface prompts")
	rt.set_suspended(false)
	field.player.position = c
	rt.tick(0.0)
	check(rt.state == rt.State.OFFERED and rt.center == c and rt.kind == C.Kind.INTERACT, "ruin socket deterministically fits a three-mechanism layout")
	if rt.kind == C.Kind.INTERACT and rt.interact():
		check(rt.targets.size() == 3 and rt.targets.all(func(p: Vector2) -> bool: return field.lab_can_walk(p, 27.0)), "mechanisms sit on continuously reachable terrain")
		if rt.targets.size() == 3:
			var target: Vector2 = rt.targets[0]
			field.player.position = target
			rt.interact()
			rt.tick(2.9)
			check(not rt.done[0], "existing mechanism still requires three seconds")
			rt.tick(0.11)
			check(rt.done[0], "read bar completes at three seconds")
	field.queue_free()
	await process_frame
	await check_live_wilds()
	print("REACHES PREDEFINED EVENT %d/%d" % [total-errors,total])
	quit(0 if errors == 0 else 1)


func check_live_wilds() -> void:
	if not ResourceLoader.exists(WILDS):
		check(false, "actual integrated WILDS entry scene is present")
		return
	var scene := load(WILDS) as PackedScene
	if scene == null:
		check(false, "actual WILDS entry compiles")
		return
	var field := scene.instantiate()
	field.field_seed = 26
	field.stage_active = false
	root.add_child(field)
	current_scene = field
	await process_frame
	check(field.startup_complete, "actual V5 world opens")
	if not field.startup_complete:
		field.queue_free()
		await process_frame
		return
	field.set_physics_process(false)
	field.stage_active = true
	var rt: Variant = field.world_events
	check(rt != null and rt.get_script() == EVENT, "actual V5 loads predefined controller automatically")
	if rt == null:
		return
	var authored: Array = field.chunks[Vector2i.ZERO].sites
	check(not authored.is_empty() and rt.registered_sites().filter(func(site: Dictionary) -> bool: return site.chunk == Vector2i.ZERO).size() == authored.size(), "generated terrain registers actual predefined event sockets")
	check(field.boss_gates.is_empty() and field.boss_gate_progress == null, "opening chunk and event loop are independent of Boss gates")
	for spec: Dictionary in authored:
		field.player.position = spec.position
		rt.tick(0.0)
		check(rt.has_navigation_marker() and rt.interaction_offer().get("point", Vector2.INF) == spec.position,
			"actual generated socket reveals at its position: " + String(spec.id))
	if not authored.is_empty():
		var opportunity: Vector2 = authored[0].position
		field.player.position = opportunity
		rt.tick(0.0)
		var input := InputEventAction.new()
		input.action = &"interact"
		input.pressed = true
		field._unhandled_input(input)
		check(rt.state == rt.State.ACTIVE and rt.center == opportunity, "actual field F opens configured V5 activity")
		if rt.state == rt.State.ACTIVE:
			check(not rt.targets.is_empty() or not rt.mobs().is_empty(), "automatic activity has real mechanics/enemies")
			rt.finish(true)
			check(not field.material_drops.is_empty() and field.boss_gates.is_empty() and not field.portal_ready, "winnings from actual terrain event do not open any boss portal")
	# Terrain capacity is exercised across four noninitial biomes in the
	# actual field, not merely from a mock strip with no boundaries.
	var generated := {}
	for key in [Vector2i(-2,1),Vector2i(-1,2),Vector2i(0,1),Vector2i(1,1),Vector2i(2,-2),Vector2i(3,2),Vector2i(-4,-2)]:
		var chunk: Dictionary = field._load_chunk(key)
		generated[chunk.biome] = true
		for spec: Dictionary in chunk.sites:
			field.player.position = spec.position
			rt.tick(4.0)
			rt.tick(0.0)
			check(rt.state == rt.State.OFFERED and rt.center == spec.position,
				"live site's inferred mechanics fit terrain %s: %s" % [str(chunk.biome),str(spec.id)])
	check(generated.size() >= 3, "multiple actual topology families validated")
	var probe := Vector2i(6,3)
	var candidate: Dictionary = field._load_chunk(probe)
	if candidate.major_event or candidate.sites.size()<2:
		probe += Vector2i(1,0)
		candidate=field._load_chunk(probe)
	check(candidate.sites.size()>=2,"real region has several distinct opportunity pads")
	if candidate.sites.size()>=2:
		field.player.position=candidate.sites.front().position
		rt.tick(0.0)
		var first_one := _chunk_plan(rt,probe)
		rt.retire_chunk(probe)
		for id in first_one:
			rt._known.erase(id)
		rt.set_chunk_sites(probe,candidate.sites)
		field.player.position=candidate.sites.back().position
		rt.tick(0.0)
		var other_way := _chunk_plan(rt,probe)
		check(not first_one.is_empty() and first_one==other_way,"first reveal direction does not reroll compatible event assignments")
		var different := {}
		for type in first_one.values():
			different[type]=true
		check(different.size()>1,"a compatible chunk does not keep serving one type")
	field.queue_free()
	await process_frame


func _chunk_plan(runtime, key: Vector2i) -> Dictionary:
	var out := {}
	for candidate in runtime.registered_sites():
		if candidate.chunk==key and candidate.resolved:
			out[candidate.id]=candidate.kind
	return out

extends SceneTree
const CURVE := preload("res://scripts/expedition_rebuild/pressure_v5.gd")
const LEGACY := preload("res://scripts/world_events/pressure.gd")
const GEN := preload("res://scripts/expedition_rebuild/terrain_chunk_v5.gd")
const EVENT := preload("res://scripts/world_events/catalog.gd")
const SCENE := "res://scenes/levels/greyford_wilds.tscn"
var f
var checks := 0
var errors := 0

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	for level in [1,4,10,18,40]:
		var reserved := CURVE.ambient(level,0)
		for t in range(2,95,2):
			var next := CURVE.ambient(level,t)
			check(next.batch<=reserved.batch and next.cap<=reserved.cap and next.interval>=reserved.interval,"local spawns taper monotonically")
			reserved=next
		var improved := CURVE.event(level,false)
		var major_plan:=CURVE.event(level,true)
		check(LEGACY.wave_total(improved)>=8 and LEGACY.wave_total(improved)<=24,"two real encounter waves within the matched-tier clear budget")
		check(improved.recovery>=3 and major_plan.support>=3,"enough members for all three mandatory recovery drops and reserve squads")
		check(3*int(major_plan.sector)<=int(major_plan.live_cap) and 3*int(improved.raider)<=int(improved.live_cap),"all districts and three overlapping defense waves fit without a spawn deadlock")
	f=(load(SCENE) as PackedScene).instantiate()
	f.field_seed=26
	# Old in-flight saves retain the residence-based scheduler.
	f.route_flow_enabled=false
	f.stage_active=false
	f.save_path="user://wilds_pressure_isolated.cfg"
	root.add_child(f)
	current_scene=f
	f.set_physics_process(false)
	f.stage_active=true
	var start: Vector2=f.player.position
	var enc = f.encounter
	var rt = f.world_events
	var origin := Vector2i.ZERO
	var initial := sample(12.0)
	check(initial>=14,"actual fresh chunk produces regular large packs")
	sample(70.0)
	var spent := sample(18.0)
	check(spent<=2 and initial>=7*spent,"actual exhausted chunk only gets stragglers")
	f._retire_chunk(origin)
	check(float(enc._residence[origin].age)>=78.0,"unload preserves exposure")
	var neighbor:=Vector2i(-1,0)
	var loaded: Dictionary=f._load_chunk(neighbor)
	f.player.position=loaded.start
	var new_area:=sample(12.0)
	check(new_area>=14,"a genuinely new zone restores entry density")
	f._load_chunk(origin)
	f.player.position=start
	var return_visit:=sample(18.0)
	check(return_visit<=2,"returning or boundary dancing cannot reset a used chunk")
	# This uses the event controller the selected stage mounts, with authored
	# terrain and no shortcut around F-start or the group spawn path.
	var built := GEN.major_key(26,Vector2i.ZERO)
	var major: Dictionary=f._load_chunk(built)
	var site: Dictionary=major.sites[0]
	f.player.position=site.position
	rt.tick(0.0)
	check(rt.interact() and rt.state==rt.State.ACTIVE,"major event activates")
	if rt.kind==EVENT.Kind.SECTORS:
		for i in range(site.placements.size()):
			f.player.position=site.placements[i]
			rt.tick(.3)
		check(rt.mobs("sector").size()==3*int(rt.pressure_budget.sector),"all three districts can activate their complete tuned groups concurrently")
	else:
		check(rt.mobs("support").size()==int(rt.pressure_budget.support),"all three sectors field the full tuned support party")
	for e: Dictionary in rt.mobs():
		var mark: Vector2=rt.view.head_anchor(e)
		var foot: Vector2=rt.view.project(e.body.position)
		check(mark.is_finite() and mark.y < foot.y-10.0 and e.event_anchor.is_finite(),"exclusive live enemy has a head glyph and a real objective anchor")
	print("WILDS SPAWN PRESSURE ",checks-errors,"/",checks," | 12s new=",initial,", 18s stale=",spent,", 12s neighbor=",new_area,", 18s return=",return_visit)
	quit(int(errors!=0))

func sample(seconds: float) -> int:
	var out := 0
	for i in roundi(seconds*5.0):
		f.encounter.advance(.2)
		for entry: Dictionary in f.encounter.owned_enemies.duplicate():
			if String(entry.expedition_group).ends_with(":ambient"):
				out+=1
			f.enemies.erase(entry)
			f.encounter.defeat(entry)
			entry.body.queue_free()
	return out

func check(pass_: bool, reason: String) -> void:
	checks+=1
	if not pass_:
		errors+=1
		push_error(reason)

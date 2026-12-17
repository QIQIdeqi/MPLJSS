extends SceneTree
const CURVE := preload("res://scripts/expedition_rebuild/pressure_v5.gd")
const BASE := preload("res://levels/ordinary_pressure.gd")
const E := preload("res://scripts/field_enemy.gd")
const SCENE := "res://scenes/levels/greyford_wilds.tscn"
var f
var n := 0
var failures := 0

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	if not OS.get_cmdline_user_args().has("--migration-test"):
		quit(2)
		return
	var expected_xp := [0,55,117,189,271,363,465,575]
	var expected_levels := [1,5,7,9,10,11,12,13]
	for depth in expected_levels.size():
		check(CURVE.expected_terrain_xp(depth)==expected_xp[depth]
			and CURVE.terrain_level(Vector2i(depth, depth))==expected_levels[depth]
			and CURVE.terrain_level(Vector2i(-depth, depth >> 1))==expected_levels[depth],
			"expected XP enters the same tier in every direction at depth %d" % depth)
	check(CURVE.expected_terrain_xp(18)-CURVE.expected_terrain_xp(17)==110,
		"fixed per-ring budget saturates instead of matching the player")
	var frontier := CURVE.terrain_level(Vector2i(3,0))
	var farmed := CURVE.terrain_modifiers(frontier, 9)
	var expected := CURVE.terrain_modifiers(frontier, 8)
	var rushed := CURVE.terrain_modifiers(frontier, 5)
	check(farmed.is_equal_approx(Vector2.ONE) and expected.x>1.0 and expected.x<1.20
		and rushed.x>1.75 and rushed.y>1.25,
		"same land is modestly threatening on the expected route and dangerous when rushed")
	var first_rush := CURVE.terrain_modifiers(CURVE.terrain_level(Vector2i(1,0)),1)
	check(first_rush.x<2.851 and first_rush.y<1.621 and CURVE.terrain_modifiers(5,4).x<1.3,
		"the launch edge keeps legal bounded pressure for both rush and play")
	check(CURVE.terrain_modifiers(5,5).is_equal_approx(Vector2.ONE), "equal tiers impose no modifier")
	var red := CURVE.terrain_modifiers(7,3)
	check(red.x>=1.85 and red.y>=1.25 and CURVE.terrain_modifiers(7,6).x<red.x,
		"pushing fast gets dangerous; leveling relieves that same area's penalty")
	var previous := 0.0
	for l in range(1,19):
		var fresh := CURVE.ambient(l,0)
		var rate := float(fresh.batch)/float(fresh.interval)
		check(rate>=previous, "fresh throughput grows without changing the old ground rules")
		previous=rate
	check(CURVE.ambient(4,0).batch==9 and CURVE.ambient(4,78).batch==1,
		"more enemies when exploring, stragglers after exhausting one area")

	f=(load(SCENE) as PackedScene).instantiate()
	f.field_seed=26
	f.stage_active=false
	f.save_path="user://wilds_depth_curve.cfg"
	root.add_child(f)
	current_scene=f
	f.set_physics_process(false)
	f.crit_chance = 0.0
	f.stage_active=true
	f.level=4
	f.hp=f.max_health()
	check(is_equal_approx(f.max_health(),80.6666667),"actual field uses new player maximum")
	var launch: Vector2=f.player.position
	var skull=f.enemy_config.row_for_kind(E.Kind.SKELETON)
	var slime=f.enemy_config.row_for_kind(E.Kind.SLIME)
	# Home biome: test the actual damage receipt and three-hit beginner rule.
	f.level = 1
	for kind in [E.Kind.SLIME, E.Kind.SKELETON]:
		var opening: Dictionary = f.add_enemy_at(f.enemy_config.row_for_kind(kind), launch, 1.0, true)
		var hp0: float = opening.hp
		for _step in range(2):
			f.damage_enemy(opening, f.basic_bolt_damage())
		check(f.enemies.has(opening) and opening.hp > 0.0 and hp0 <= 3.0 * f.basic_bolt_damage(),
			"an opening regular reaches exactly the third naked basic hit")
		f.damage_enemy(opening, f.basic_bolt_damage())
		check(not f.enemies.has(opening), "actual hit receipt kills the third-hit regular")
	var matched_key := Vector2i(1,0)
	var matched_level := CURVE.terrain_level(matched_key)
	f.level=matched_level
	f._load_chunk(matched_key)
	var matched_bounds: Rect2=f.chunks[matched_key].bounds
	var matched_at := matched_bounds.get_center()
	var a: Dictionary=f.add_enemy_at(skull,matched_at+Vector2(24,0),1.0,true)
	var b: Dictionary=f.add_enemy_at(slime,matched_at-Vector2(24,0),1.0,true)
	var c: Dictionary=f.add_enemy_at(f.enemy_config.row_for_kind(E.Kind.WOLF),matched_at+Vector2(0,32),1.0,true)
	var runtime=f.alchemy_system.skills.runtime_for(&"sk_soul_needle")
	var raw:float=runtime.damage()
	var would_hit:=raw*CURVE.skill_damage_scale(matched_level)
	check(float(a.max_hp)>would_hit and float(b.max_hp)>would_hit and float(c.max_hp)>would_hit + f.basic_bolt_damage(),
		"same-tier starter does not one-shot a healthy mob; heavy keeps a distinct second-response breakpoint")
	check(float(a.max_hp)<=would_hit + f.basic_bolt_damage() and float(b.max_hp)<=would_hit + f.basic_bolt_damage(),
		"matched starter skill plus one basic hit can now finish common trash and the standard skeleton")
	var hit:float=f.damage_brew_enemy(a,raw,0,1,Color.WHITE)
	check(is_equal_approx(hit,would_hit) and a.hp>0.0 and is_equal_approx(a.hp, a.max_hp-hit), "real damage path applies the same coefficient")
	var preview: UpgradeManager=f.alchemy_system.upgrades
	var rows: Array=preview.equipped_rank_stats(runtime)
	var damage_rows:=rows.filter(func(r: Dictionary)->bool: return r.key=="Damage")
	check(damage_rows.size()==1 and is_equal_approx(damage_rows[0].before,would_hit),
		"numeric skill comparison uses real stage damage")
	check(is_equal_approx(BASE.bolt_damage(matched_level),f.basic_bolt_damage()),"baseline auto attack still has its independent scale")
	check(is_equal_approx(CURVE.skill_damage_scale(1),.95) and CURVE.skill_damage_scale(4)>CURVE.skill_damage_scale(1),
		"quality skill payload includes an unconditional early character power gain")
	f.level=4
	f.hp=34.0
	f.heal_player(9999)
	check(is_equal_approx(f.hp,f.max_health()), "healing uses the new cap, not the old constant")


	var remote: Dictionary={}
	for x in range(4,10):
		var key:=Vector2i(x,0)
		f._load_chunk(key)
		if f.boss_gates.has(key):
			remote=f.boss_gates[key]
			break
	check(not remote.is_empty(), "a reachable remote chunk has a seeded gate")
	if not remote.is_empty():
		var chunk: Dictionary=f.chunks[remote.key]
		var actual: Dictionary=f.add_enemy_at(skull,remote.position,1.0,true)
		check(actual.wilds_terrain_level==CURVE.terrain_level(remote.key) and actual.hp>float(a.max_hp),
			"real enemies' stats change by their spawn land, not player position")
		f.player.position=launch
		f._refresh_location()
		check(not f.seen_bosses.has(remote.id),"gate in unentered chunk stays unknown")
		var entry_point:=far_side(chunk,remote.position)
		check(entry_point.is_finite(),"real same-chunk entrance lies beyond previous visibility")
		if entry_point.is_finite():
			f.player.position=entry_point
			f._refresh_location()
			check(f.seen_bosses.has(remote.id) and f.wilds_guided_gate().get("id","")==remote.id and f.nearest_gate.is_empty(),
				"entering the right chunk reveals and guides the gate without premature F")

	f.player.position=launch
	var k:=Vector2i.ZERO
	var enc=f.encounter
	enc._residence[k]={"age":78.0,"next":14.0,"serial":0,"spawned":0,"last_visit":45.0}
	f.run_time=57.0
	enc.advance(.02)
	check(is_equal_approx(enc._residence[k].age,78.0),"short revisit did not reset density")
	f.run_time=131.0
	enc.advance(.02)
	check(float(enc._residence[k].age)>48.0 and float(enc._residence[k].age)<74.0,
		"long absence recovers only partial local fight capacity")
	f.hp=42.0
	f.xp=BASE.xp_needed(4)
	f._physics_process(.001)
	check(f.level==5 and is_equal_approx(f.hp,81.6), "actual level up heals to the new rank cap")
	print("WILDS BALANCE DEPTH ",n-failures,"/",n," | damage=",snappedf(hit,.01)," | bad-push ratios ",red)
	quit(int(failures!=0))

func far_side(chunk: Dictionary, gate: Vector2) -> Vector2:
	var best := Vector2.INF
	var d := 800.0
	var rect: Rect2=chunk.bounds
	for y in range(6,48,3):
		for x in range(6,48,3):
			var p:=rect.position + Vector2(x,y)*rect.size/54.0
			if p.distance_to(gate)>d and f.lab_can_walk(p,24.0):
				d=p.distance_to(gate)
				best=p
	return best

func check(ok: bool, why: String) -> void:
	n+=1
	if not ok:
		failures+=1
		push_error(why)

extends SceneTree
## godot --headless --path . --script res://tests/manor_duel_flow.gd -- --migration-test
## Cross the threshold through field damage, steer the actual cast and restore a
## value-only checkpoint mid-lock. The campaign and Wilds use the same aim rules.
const SCENE := "res://scenes/levels/greyford_01_boss.tscn"
var field
var boss
var room
var player
var duel
var checks := 0
var errors := 0
var blows := 0
var last_damage := 0.0
var last_axis := Vector2.ZERO

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		errors += 1
		if errors < 10:
			push_error(label)

func hurt(amount: float, axis: Vector2) -> bool:
	blows += 1
	last_damage = amount
	last_axis = axis
	return false

func step(seconds: float) -> void:
	boss.advance(seconds,player,hurt,field.burst)

func move_to(phase: String) -> bool:
	for i in 420:
		if duel.phase == phase:
			return true
		step(1.0/60.0)
	check(false,"did not reach "+phase+" from "+duel.phase)
	return false

func point_at(grain: Vector2) -> void:
	if duel.enraged:
		player.position = boss.body.position.lerp(grain,0.5)
		return
	var aim: Vector2 = boss.body.position.direction_to(grain)
	player.position = grain + aim * (80.0 if aim.y * duel.player_side >= 0.0 else -80.0)
	check((player.position.y - duel.line_y)*duel.player_side > 6.0,"aim is reachable on the active side")

func check_invulnerability() -> void:
	var hp: float = boss.entry.hp
	var phase: String = duel.phase
	check(duel.invulnerable and field.damage_enemy(boss.entry,50000.0)==0.0 and boss.entry.hp==hp,"immune in "+phase)
	boss.entry._manor_recoil = true
	check(field.damage_enemy(boss.entry,50000.0)==0 and boss.entry.hp==hp,"immune to backlash in "+phase)

func run() -> void:
	if not OS.get_cmdline_user_args().has("--migration-test"):
		quit(2)
		return
	field = load(SCENE).instantiate()
	field.field_seed = 77
	root.add_child(field)
	current_scene = field
	field.set_physics_process(false)
	player = field.player
	player.set_physics_process(false)
	boss = field.boss
	room = boss.manor
	if field.manor_intro:
		field.manor_intro.skip()
	else:
		boss.preparation = 0.0
		step(1.95)
	check(room.members.size()==6,"first stage")
	check(boss.max_hp==2400.0 and boss.entry.max_hp==2400.0 and boss.entry.hp==2400.0,"campaign lord only gains 50 percent")
	check(room.reference_hp()==1600.0,"effect strength stays at previous reference")
	for m: Dictionary in room.members:
		var normal: float = {"hoe":68.8,"glean":54.4,"whip":62.4}[m.manor_role]
		check(is_equal_approx(m.max_hp,normal),"no incidental HP increase to "+m.manor_role)
	for lv in [1,2,10,21,42]:
		var old_hp: float = 360.0+45.0*lv
		check(room.wilds_health(lv)==old_hp*1.5,"wilds health keeps exact fractional results")
		check(room.wilds_health(lv,false)==old_hp,"non-lord does not inherit the buff")
	check(room.checkpoint_hp({"resume_boss_hp":0.5})==0.75,"migrate a sub-point survivor proportionally")
	var quarter: float = boss.max_hp * 0.25
	check(field.damage_enemy(boss.entry,50000.0)==quarter and boss.entry.hp==quarter*3,"large hit stops at 75%")
	check(room.duel_count==1,"first health gate")
	duel = room.duel
	check(duel.phase=="enter" and field.enemies.size()==1 and room.state.events.is_empty(),"clear first-stage threats")
	check_invulnerability()
	step(3.2)
	check(duel.phase=="track" and duel.grains.size()==2,"two grains")
	check_invulnerability()
	var middle: Vector2 = duel.bounds.get_center()
	player.position = middle + Vector2(0,12)
	player._phase_endpoint = middle - Vector2(0,80)
	player.dodge = 0.15
	player._step_phase_dodge(player._phase_endpoint)
	check(player.position.y>duel.line_y and player.dodge==0.0 and not player._phase_endpoint.is_finite() and player.knockback.y>0.0,"phase dash bounces")
	check_shallow_rails(middle)
	for i in 2:
		player.position = middle+Vector2(0,130.0*duel.player_side)
		check_swap()
		check(duel.grains.size()==2 and not duel.enraged,"two ears retained; miss is not a wrong hit")
	var incorrect: Dictionary = duel.grains.filter(func(g): return g.color_id!=duel.color_id)[0]
	point_at(incorrect.at)
	move_to("lock")
	check_invulnerability()
	var locked: Vector2 = duel.target
	player.position = middle+Vector2(300,180)
	step(0.2)
	check(locked==duel.target,"immutable locked line")
	var saved: Dictionary = bytes_to_var(var_to_bytes(room.snapshot()))
	room.restore(saved)
	duel = room.duel
	check(duel.phase=="lock" and duel.target==locked and duel.invulnerable,"restore lock")
	move_to("rush")
	check_invulnerability()
	move_to("frenzy")
	check(duel.grains.is_empty() and duel.enraged,"wrong color enrages")
	check_invulnerability()
	check_free(middle)
	var north := middle + Vector2(300,-180)
	player.position = north
	var count := 0
	var old: float = -10
	for i in 299:
		if i == 120:
			room.restore(bytes_to_var(var_to_bytes(room.snapshot())))
			duel = room.duel
			check(duel.phase=="frenzy" and not player.manor_boundary.is_valid(),"frenzy reload keeps the floor open")
		step(1.0/60.0)
		if duel.attack_time >= 0 and old<0: count+=1
		old = duel.attack_time
	check(count==3 and duel.phase=="frenzy" and duel.grains.is_empty(),"three sweeps, no early spawn")
	check(player.position==north and not player.manor_boundary.is_valid(),"duel updates never push a crossing player back during frenzy")
	var last: Vector2 = boss.body.position
	step(1.0/60.0)
	check(duel.phase=="track" and duel.grains.size()==1 and duel.enraged and duel.grains[0].color_id==duel.color_id,"exactly five seconds to one matching ear")
	check(not player.manor_boundary.is_valid() and not duel.line_active() and player.position==north,"retry leaves both halves open")
	check(last.distance_to(boss.body.position)<5 and duel.origin==boss.body.position,"track at current feet")
	var grain: Vector2 = duel.grains[0].at
	check_invulnerability()
	check_retries(middle,grain)
	var before_solve := blows
	point_at(grain)
	move_to("stun")
	check(blows==before_solve,"successful retry crosses player without charge damage or knockback")
	check(not duel.enraged and not duel.invulnerable and duel.grains.is_empty() and boss.entry.hp==quarter*3,"stun only, no auto-damage")
	check(room.duel_count==1,"swaps and rage consume only one health gate")
	check_free(middle)
	check(field.damage_enemy(boss.entry,12.0)>0 and boss.entry.hp<quarter*3,"stun damage")
	var after_hit: Dictionary = bytes_to_var(var_to_bytes(room.snapshot()))
	room.restore(after_hit)
	duel = room.duel
	check(duel.phase=="stun" and room.duel_count==1,"restore a vulnerable stun")
	check_free(middle)
	step(4.21)
	check(room.duel==null and room.duel_count==1,"wake into normal AI")
	check_free(middle)
	step(2.1)
	check(room.members.size()==6 and room.duel==null,"normal summon and no timed retest")
	var between: Dictionary = bytes_to_var(var_to_bytes(room.snapshot()))
	room.restore(between)
	step(17.2)
	check(room.duel==null and room.duel_count==1 and room.members.size()==6,"normal checkpoint crossed one full attack cycle")
	check_free(middle)
	var before: float = boss.entry.hp
	check(field.damage_enemy(boss.entry,room.shield+before-quarter*2-0.25)==before-quarter*2-0.25 and room.duel==null,"a quarter point above the next gate remains ordinary")
	check(field.damage_enemy(boss.entry,0.25)==0.25 and boss.entry.hp==quarter*2,"exact HP threshold at 50%")
	duel=room.duel
	check(room.duel_count==2 and duel.phase=="enter","second gate")
	check_invulnerability()
	move_to("track")
	var prior: Dictionary = field.incoming_run
	var checkpoint: Dictionary = field.quality_checkpoint_record(field.capture_run()).state
	check(checkpoint.resume_manor_max_hp==2400.0 and checkpoint.resume_boss_hp==1200.0,"save the real health denominator")
	checkpoint.erase("resume_manor_max_hp")
	checkpoint.resume_boss_hp = 800.0
	for pass_index in 3:
		field.incoming_run = bytes_to_var(var_to_bytes(checkpoint))
		field._restore_boss_checkpoint()
		duel = room.duel
		check(boss.entry.hp==1200.0 and duel.phase=="track" and room.duel_count==2,"one-time legacy migration, no new gate or stacking")
		checkpoint = field.quality_checkpoint_record(field.capture_run()).state
		check(checkpoint.resume_manor_max_hp==2400.0,"write current maximum on pass "+str(pass_index))
	field.incoming_run = prior
	var legacy: Dictionary = bytes_to_var(var_to_bytes(room.snapshot()))
	legacy.erase("duel_count")
	room.restore(legacy)
	duel=room.duel
	check(room.duel_count==2 and duel.phase=="track" and duel.grains==legacy.duel.grains,"legacy half-health duel migrated in place")
	check(player.manor_boundary.is_valid(),"legacy active line restored")
	solve()
	check_free(middle)
	var old_stun: Dictionary = bytes_to_var(var_to_bytes(room.snapshot()))
	old_stun.erase("duel_count")
	room.restore(old_stun)
	duel=room.duel
	check(room.duel_count==2 and duel.phase=="stun" and not player.manor_boundary.is_valid(),"legacy stun keeps the same window with the line released")
	check(field.damage_pure_resonance(boss.entry,50000.0)==quarter and boss.entry.hp==quarter,"stun burst reaches but never crosses 25%")
	check(room.duel_count==2 and room.duel.phase=="stun","finish the current stun before another challenge")
	for i in 8:
		boss.entry._manor_recoil=true
		check(field.damage_enemy(boss.entry,500.0)==0.0 and boss.entry.hp==quarter,"coincident DOT held")
	var queued: Dictionary = bytes_to_var(var_to_bytes(room.snapshot()))
	room.restore(queued)
	duel=room.duel
	check_free(middle)
	step(duel.duration-duel.elapsed+0.001)
	duel=room.duel
	check(room.duel_count==3 and duel.phase=="enter" and player.manor_boundary.is_valid(),"25% challenge replaces pending stun exactly once")
	check_invulnerability()
	solve()
	check_free(middle)
	for side in [-1,1]:
		duel.player_side = side
		check_bounds(middle)
	check_flat_rays(middle)
	step(4.21)
	check(room.duel==null and room.duel_count==3,"last recovery")
	var cleared: Dictionary = bytes_to_var(var_to_bytes(room.snapshot()))
	room.restore(cleared)
	step(2.1)
	check(room.duel==null and room.duel_count==3 and room.members.size()==6,"ordinary play after all three, even on reload")
	check_free(middle)
	var legacy_normal: Dictionary = bytes_to_var(var_to_bytes(room.snapshot()))
	legacy_normal.erase("duel_count")
	legacy_normal.erase("duel")
	room.restore(legacy_normal)
	step(0.1)
	check(room.duel_count==3 and room.duel==null,"old normal fight does not replay past thresholds")
	old_stun.duel.phase="reset"
	room.restore(old_stun)
	step(0.1)
	check(room.duel_count==3 and room.duel==null,"retired loop does not restart the matching game")
	field.damage_enemy(boss.entry,50000.0)
	check(boss.dying and room.duel==null and not player.manor_boundary.is_valid(),"death removes boundary")
	field.queue_free()
	await process_frame
	await process_frame
	print("MANOR_DUEL checks=",checks," failures=",errors)
	quit(1 if errors else 0)

func solve() -> void:
	move_to("track")
	var correct: Dictionary = duel.grains.filter(func(g): return g.color_id==duel.color_id)[0]
	point_at(correct.at)
	move_to("stun")
	check(not duel.enraged and not duel.invulnerable,"first-try resolution")

func check_free(mid: Vector2) -> void:
	check(not player.manor_boundary.is_valid(),"line callback removed immediately")
	check(player.knockback_time<=0.0,"no lingering rebound")
	for sign_y in [-1,1]:
		var endpoint := mid+Vector2(0,sign_y*53)
		player._step_phase_dodge(endpoint)
		check(player.position.is_equal_approx(endpoint),"free dash in both directions")

func check_swap() -> void:
	var side: int = duel.player_side
	var before := blows
	var hp: float = boss.entry.hp
	var color: int = duel.color_id
	var old_grains: Array = duel.grains.duplicate(true)
	var angry: bool = duel.enraged
	move_to("lock")
	check(duel.center_miss,"half-floor warning at lock")
	var end: Vector2 = duel.target
	move_to("rush")
	move_to("swap")
	check(player.manor_boundary.is_valid() and duel.grains.size()==old_grains.size(),"miss retains the line and targets during swap")
	check(blows==before+1 and boss.body.position.is_equal_approx(end),"one AOE at the warned endpoint")
	check((end.y-duel.line_y)*side > 0.0,"boss on the vacated side")
	check_invulnerability()
	step(0.40)
	var victim_at: Vector2 = player.position
	var saved: Dictionary = bytes_to_var(var_to_bytes(room.snapshot()))
	room.restore(saved)
	duel = room.duel
	check(duel.phase=="swap" and player.position==victim_at and player.locked,"resume moving without second debit")
	move_to("track")
	check(blows==before+1 and duel.player_side==-side and not player.locked,"no double sweep on resume")
	check((player.position.y-duel.line_y)*side < -6.0,"crossed to the new playable side")
	check(duel.origin.is_equal_approx(end) and boss.body.position.is_equal_approx(end),"no warp at next sight")
	check(duel.color_id==color and duel.enraged==angry and duel.invulnerable and boss.entry.hp==hp,"keep color, rage and invulnerability")
	if not angry:
		check(duel.grains==old_grains,"same pair after swap")
	player.position.y=duel.line_y
	duel.confine(player)
	check(player.knockback.y*duel.player_side>0.0,"bounce into current half")

func check_retries(mid: Vector2, grain: Vector2) -> void:
	var rail: Rect2 = duel._walkable
	var corner := Vector2(rail.end.x if boss.body.position.x>=grain.x else rail.position.x,rail.position.y)
	for i in 3:
		check_free(mid)
		var before := blows
		# First charge away from the ear, then along the wall. The last
		# charge faces straight into the wall and must still pay one full tell.
		var destination := Vector2(corner.x,boss.body.position.y) if i==0 else corner
		player.position = boss.body.position.lerp(destination,0.5) if i<2 else corner+Vector2.UP
		step(2.0)
		check(duel.phase=="track" and not duel.line_active() and blows==before,"each retry winds up with the floor open")
		move_to("lock")
		check(duel.center_miss and not duel.has_turn and duel.target.is_equal_approx(destination),"straight retry to the wall")
		check(duel.hint().contains("全场"),"warn the entire floor")
		if i>0:
			player.position = mid+Vector2(-120,130)
		var standing: Vector2 = player.position
		move_to("rush")
		room.restore(bytes_to_var(var_to_bytes(room.snapshot())))
		duel = room.duel
		check(duel.phase=="rush" and not player.manor_boundary.is_valid() and blows==before,"restored rush remains open")
		move_to("track")
		check(blows==before+1 and last_damage==19.0 and last_axis.is_zero_approx(),"one full-floor hit, no impulse")
		check(duel.origin.is_equal_approx(destination) and player.position==standing and not player.locked,"no forced side change")
		check(duel.grains.size()==1 and duel.grains[0].at==grain and duel.enraged and not duel.line_active(),"same stationary ear and open floor")
		check_invulnerability()
	var legacy: Dictionary = bytes_to_var(var_to_bytes(room.snapshot()))
	legacy.duel.phase = "swap"
	legacy.duel._ear_from = grain
	player.locked = true
	var prior := blows
	room.restore(legacy)
	duel = room.duel
	check(duel.phase=="track" and not player.locked and not player.manor_boundary.is_valid() and blows==prior,"old paid rage swap resumes as free retry")

func check_bounds(middle: Vector2) -> void:
	var b: Rect2 = duel._walkable
	for x in [b.position.x, middle.x-80,middle.x,middle.x+80,b.end.x]:
		for y in [b.position.y,middle.y,middle.y+60,b.end.y]:
			for i in 5:
				boss.body.position = Vector2(x,y)
				duel.enraged = true
				duel._single()
				var grain: Vector2 = duel.grains[0].at
				check(grain.distance_to(boss.body.position)>139.0 and grain.distance_to(middle)<215.0,"central ear, no point-blank awards")
				point_at(grain)
				duel._track(player.position)
				move_to("stun")
				check(not duel.invulnerable and duel.grains.is_empty(),"reach from corner or same side")

# A narrow random band previously put every fallback grain directly on the
# stationary horizontal ray. Exercise mirrored starts and several seed values.
func check_flat_rays(c: Vector2) -> void:
	for offset: Vector2 in [Vector2(-64,72),Vector2(64,72),Vector2(-145,70),Vector2(115,109)]:
		var points := {}
		var b := c+offset
		boss.body.position = b
		player.position = b + Vector2(-signf(offset.x)*123,0)
		for i in 32:
			duel._rng.seed = 710+i
			duel._single()
			var g: Vector2 = duel.grains[0].at
			var projected := Geometry2D.get_closest_point_to_segment(g,b,b+b.direction_to(player.position)*1400)
			check(g.distance_to(projected)>duel.body_radius+duel.grain_radius,"stationary aim must miss fresh target")
			points[g.round()] = true
		check(points.size()>8,"horizontal chase still randomizes the target")

func check_shallow_rails(c: Vector2) -> void:
	var original: Vector2 = duel.origin
	for half in [-1,1]:
		for edge in [-1,1]:
			for depth in [145,156,167]:
				duel.player_side = half
				boss.body.position = c-Vector2(0,half*200)
				duel._track(c+Vector2(538*edge,half*depth))
				check(duel.has_turn and duel.center_miss and (duel.target.y-duel.line_y)*half>=199,"deep runout on both shallow rails")
				duel.player_side = -half
				boss.body.position = duel.target
				var far := c+Vector2(-edge*102,0)
				var to: Vector2 = far + boss.body.position.direction_to(far)*85.0
				duel._track(to)
				check(duel._first_contact() == (0 if edge==1 else 1),"both reverse lanes can reach the farther ear")
	duel.player_side = 1
	boss.body.position = original
	duel._track(player.position)

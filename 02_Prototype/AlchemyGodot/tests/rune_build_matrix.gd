extends SceneTree

# End-to-end host eligibility, cast startup and damage checks. Individual reaction
# receipts and timings are covered separately by the paths and support tests.
const RUNES := preload("res://scripts/skills/quality_rune_catalog.gd")
const LOG := preload("res://tests/base_rune_matrix.gd").RuntimeErrors
const STEP := 1.0 / 30.0
const BOLT := "magic_bolt"
const SALT := "sk_thunder_salt"
var stage
var failures := 0
var logger := LOG.new()

func _initialize() -> void:
	_run.call_deferred()

func check(ok: bool, label: String) -> void:
	if not ok:
		failures+=1
		printerr("MATRIX_FAIL ",label)

func _run() -> void:
	OS.add_logger(logger)
	stage = load("res://scenes/skill_test_stage.tscn").instantiate()
	root.add_child(stage)
	stage.set_physics_process(false)
	stage.player.set_physics_process(false)
	stage.crit_chance = 0.0
	var total := 0
	var seen := {}
	var bindings_checked := 0
	var linked := {}
	var hosts: Array = RUNES.CHART.ids()+[BOLT]
	check(hosts.size()==45 and RUNES.NAMES.size()==41,"catalog counts")
	_slot_limits(hosts)
	for host in hosts:
		for rune in RUNES.NAMES:
			if not RUNES.supports(host,rune):
				continue
			_case(host,[rune],1)
			total+=1
			if total%10==0:
				await process_frame
		for label: String in RUNES.PAIR_HINTS:
			var pair := Array(label.split("+"))
			if RUNES.supports(host,pair[0]) and RUNES.supports(host,pair[1]):
				_case(host,pair,3)
				check(not RUNES.pair_hint(pair[1],pair[0]).is_empty(),"symmetric partner lookup "+label)
				linked[pair[0]] = true
				linked[pair[1]] = true
				seen[label] = host
				bindings_checked+=1
		if host not in RUNES.NO_DAMAGE:
			_case(host, ["crit_chance","crit_damage"], 3, 72, true)
		for route in RUNES.recommendations(host):
			_case(host,route,1)
		await process_frame
	for rune in RUNES.NAMES:
		check(linked.has(rune),"no usable synergy for "+rune)
	check(seen.size()==45 and bindings_checked==466 and total==920,"expected all host/rune and pair bindings")
	_case(SALT,["focus","split"],1)
	check(is_equal_approx(stage.build_damage,17.0),"10 × (1.35 + 0.35)")
	_case(SALT,["focus","split","concentrate"],3,22)
	check(is_equal_approx(stage.build_damage,50.35),"focused split 10 × 1.90 × 2.65, got "+str(stage.build_damage))
	_case(SALT,["focus","concentrate","damage_up"],3,22)
	check(is_equal_approx(stage.build_damage,54.0),"focused stats 10 × (1.90 + 0.80) × 2, got "+str(stage.build_damage))
	_case(SALT,["concentrate","damage_up","quick"],3,22)
	check(is_equal_approx(stage.build_damage,27.0),"damage modifiers survive quick, got "+str(stage.build_damage))
	check(is_equal_approx(stage.test_skills().runtime_for(SALT).cooldown_total,1.65),"natural cooldown")
	_case(BOLT,["rapid","pierce","bounce","reversal","kill_chain","orbit","volley","burst","split","crit_chance"],3,72,false,true)
	_mixed_build()
	_caps_and_rewards()
	stage.free()
	await process_frame
	OS.remove_logger(logger)
	print("RUNE_MATRIX hosts=",hosts.size()," individual=",total," routes=",hosts.size()*2,
			" pairs=",seen.size()," host_pairs=",bindings_checked," failures=",failures," engine_errors=",logger.errors)
	quit(1 if failures+logger.errors>0 else 0)

func _slot_limits(hosts: Array) -> void:
	for host in hosts:
		check(RUNES.socket_count(host,false)==(0 if host==BOLT else 3) and RUNES.socket_count(host,true)==(10 if host==BOLT else 3),
			"only the empty loadout enables bolt sockets: "+host)
	for host in [SALT,BOLT]:
		var bind := []
		for rune in ["rapid","split","burst","quick"]:
			bind.append({"host":host,"rune":rune,"slot":bind.size(),"level":1})
		if host==BOLT:
			check(stage.configure_rune_trial(host,bind,false,"group",false,false),"empty loadout automatically has room for a fourth rune")
			bind[3].slot = 10
		check(not stage.configure_rune_trial(host,bind,false,"group",false,false),"overflow slot rejected "+host)
		check(not stage.configure_rune_trial(host,bind,true,"group",false,false),"bare draft cannot bypass limit "+host)
		check(not stage.configure_quality_test([SALT],bind,1,true,false),"ten-bolt preset requires empty loadout "+host)

func _case(host: String, runes: Array, tier: int, frames := 72, force_crit := false, ten_bolt := false) -> void:
	var label := host+" · "+str(runes)
	var errors := logger.errors
	var bind := []
	for key in runes:
		bind.append({"host":host,"rune":key,"slot":bind.size(),"level":tier})
	if not stage.configure_rune_trial(host,bind,false,"group",ten_bolt,false,force_crit):
		check(false,label+" failed to bind")
		return
	if ten_bolt:
		check(host==BOLT and stage.quality_battle.active.is_empty() and stage.quality_battle.runes.slots[BOLT].size()==10
			and stage.quality_battle.runes.instances.size()==10,"only the empty loadout holds ten bolt runes")
	stage.hp = 25.0
	var moving := host in ["sk_dew_tonic","sk_fire_oil","sk_feather_draught"]
	for e in stage.enemies:
		e.hp = 10000.0
		e.max_hp = e.hp
		if host=="sk_fire_oil":
			e.body.position = stage.player.position+Vector2(32,0)
	if host in ["sk_return_wind_powder","sk_wind_boots"]:
		for i in (2 if host=="sk_return_wind_powder" else 1):
			var start: Vector2 = stage.player.position
			var scale: float = stage.skill_mobility.choose_dodge(start,Vector2.RIGHT,i==0,64.0)
			var end := start+Vector2.RIGHT*scale*64
			stage.skill_mobility._on_dodge_motion(start,end,false)
			stage.skill_mobility.on_dodge_finished(end,Vector2.RIGHT)
	for frame in frames:
		stage.player.walk_from = stage.player.position
		stage.player.walked_this_frame = moving
		if moving:
			stage.player.position.x+=1
		stage.advance_combat_skills(STEP,host==BOLT)
		stage.advance_basic_projectiles(STEP)
		if host=="sk_mica_armor" and frame==20:
			stage.test_skills().absorb_mica(20.0,stage.player.position)
	check(logger.errors==errors,label+" engine errors")
	if force_crit:
		check(stage.trial_breakdown().contains("! /") or stage.trial_breakdown().contains("!\n") or stage.trial_breakdown().ends_with("!"), label+" no critical damage")
	if host not in RUNES.NO_DAMAGE:
		check(stage.build_damage>0.0 and is_finite(stage.build_damage),label+" no damage")
	else:
		check(stage.quality_battle.runes.cast_sequence>0,label+" no cast")

func _mixed_build() -> void:
	_run_mixed({SALT:["burst","kill_chain","split"],
		"sk_soul_needle":["pierce","bounce","reversal"],
		"sk_mist_flask":["follow","area_up","spread"],
		"sk_mica_armor":["split","film","retort"],
		"sk_renewal_flask":["store","follow","heal_up"]})
	_run_mixed({SALT:["burst","rapid","pull"],
		"sk_soul_needle":["bounce","orbit","crit_chance"],
		"sk_mist_flask":["spread","shatter","zone_time"],
		"sk_mica_armor":["split","quick","concentrate"],
		"sk_renewal_flask":["store","film","retort"]})

func _run_mixed(kit: Dictionary) -> void:
	var bind := []
	for id in kit:
		for slot in kit[id].size():
			bind.append({"host":id,"rune":kit[id][slot],"level":3,"slot":slot})
	stage.test_dummy_count = 6
	check(stage.configure_quality_test(kit.keys(),bind,1,false,false),"all five hosts filled")
	check(stage.quality_battle.runes.instances.size()==15,"five hosts with exactly three equipped runes each")
	stage.hp = 25.0
	for i in stage.enemies.size():
		var e: Dictionary = stage.enemies[i]
		e.hp = 10000.0 if i>2 else 1.0
		e.body.position = stage.player.position+Vector2(49.0+i*18.0,0)
	var peak := 0
	for frame in 240:
		stage.advance_combat_skills(STEP,false)
		if frame%28==0:
			stage.test_skills().absorb_mica(20.0,stage.player.position)
		peak = maxi(peak,stage.quality_battle.runes.flights.size())
	check(stage.build_dummy_kills>=3 and stage.build_damage>30 and peak>0,"group reaches live paths and lethal receipts")
	check(stage.hp>25 and stage.quality_battle.active.size()==5,"healing and full composition survive")
	var q = stage.quality_battle.runes
	q.reset_practice_effects()
	check(q.traps.is_empty() and q.live_visuals.is_empty() and q.flights.is_empty() and q.chases.is_empty() and q.casts.is_empty(),"reset clears all pending phases")

func _caps_and_rewards() -> void:
	var bind := []
	for rune in ["split","rapid","burst"]:
		bind.append({"host":SALT,"rune":rune,"level":3,"slot":bind.size()})
	check(stage.configure_rune_trial(SALT,bind,false,"boss",false,false),"solo compensation build")
	for frame in 50:
		stage.advance_combat_skills(STEP,false)
	check(stage.build_damage>20 and stage.build_damage<=28.001,"solo shares 180% extras, got "+str(stage.build_damage))
	bind.clear()
	for rune in ["burst","kill_chain","gild"]:
		bind.append({"host":SALT,"rune":rune,"level":3,"slot":bind.size()})
	check(stage.configure_rune_trial(SALT,bind,false,"weak",false,false),"gild chain build")
	for frame in 85:
		stage.advance_combat_skills(STEP,false)
	check(stage.build_dummy_kills>1 and stage.pickups.size()==3,"one gild payout per chain")
	check(stage.pickups.filter(func(d):return d.get("_qr_reward",0)==2).size()==1,"two xp in one reward orb")
	var refunds := [{"host":SALT,"rune":"extract","level":3,"slot":0},{"host":SALT,"rune":"stride","level":3,"slot":1}]
	check(stage.configure_rune_trial(SALT,refunds,false,"group",false,false),"refund cap build")
	stage.advance_combat_skills(STEP,false)
	var rt = stage.test_skills().runtime_for(SALT)
	var q = stage.quality_battle.runes
	q.on_xp_pickup()
	check(is_equal_approx(rt.cooldown_left,2.4),"first extract orb grants 20%")
	for i in 8:
		q.on_xp_pickup()
	check(is_equal_approx(rt.cooldown_left,1.5) and not q._refund(SALT,0.0,1.0),"two refunds share half cap")
	refunds[1].rune = "gather"
	check(stage.configure_rune_trial(SALT,refunds,false,"group",false,false),"gather bonus build")
	stage.advance_combat_skills(STEP,false)
	q = stage.quality_battle.runes
	rt = stage.test_skills().runtime_for(SALT)
	var drop := {"_qr_pulled":true,"_qr_host":SALT,"_qr_batch":q.cast_sequence,
		"_qr_gather":q._uid(SALT,"gather"),"motes":1}
	for i in 3:
		q.on_xp_pickup()
		q.on_loot_collected(drop.duplicate())
	check(is_equal_approx(rt.cooldown_left,1.35),"three real orbs refund 50% plus a separate 5%")
	for i in 3:
		q.on_xp_pickup()
		q.on_loot_collected(drop.duplicate())
	check(is_equal_approx(rt.cooldown_left,1.35),"gather bonus cannot repeat in the same cooldown")

extends SceneTree

const STAGE := "res://scenes/skill_test_stage.tscn"
const RUNES := preload("res://scripts/skills/quality_rune_catalog.gd")
const STEP := 1.0 / 60.0

# Godot may continue after a script error in a signal, callback or draw method.
class RuntimeErrors extends Logger:
	var errors := 0

	func _log_error(_function: String, _file: String, _line: int, _code: String, _rationale: String,
			_editor_notify: bool, error_type: int, _backtraces: Array[ScriptBacktrace]) -> void:
		if error_type != Logger.ERROR_TYPE_WARNING:
			errors += 1

var stage
var logger := RuntimeErrors.new()
var cases := 0
var scaled_hosts := 0
var failed := 0

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	OS.add_logger(logger)
	stage = load(STAGE).instantiate()
	root.add_child(stage)
	stage.set_physics_process(false)
	stage.player.set_physics_process(false)
	stage.crit_chance = 0.0
	stage.open_quality_test(true)
	var panel = stage._build_panel
	var selector: OptionButton = panel.base_rune
	_check(selector.item_count == panel.BASE_RUNE_EXAMPLES.size(), "all numerical trials listed")
	for item in selector.item_count:
		selector.select(item)
		var key := String(selector.get_item_metadata(item))
		var host: String = panel.BASE_RUNE_EXAMPLES[key]
		for tier in 4:
			panel.base_tier.select(tier)
			panel.base_tier.item_selected.emit(tier)
			var m = stage.test_skills()
			var q = stage.quality_battle.runes
			var rt = m.runtime_for(host)
			var label := "%s %s %d" % [host,key,tier]
			_check(rt != null and q.rank(host,key) == tier, label+" equipped")
			if rt == null: continue
			_check(q.instances.size() == mini(tier,1), label+" clean comparison")
			if key == "quick":
				_check(is_equal_approx(q.cooldown_factor(host),RUNES.param(key,"cooldown",tier,1.0)), label+" cooldown")
			else:
				_check(is_equal_approx(m.stat_factor(rt,key),1.0+RUNES.stat_bonus(key,tier)), label+" bonus")
			for frame in 75:
				stage._physics_process(STEP)
			_check(stage.build_casts.has(host) == (key!="cast_range" or tier>0),label+" cast at configured range")
			_check(panel.base_details.text.contains(RUNES.NAMES[key]),label+" description")
			cases += 1
		await process_frame
	await _size_trials()
	await _area_trials()
	_reversing_beams()
	_close_nova()
	stage.free()
	await process_frame
	OS.remove_logger(logger)
	print("BASE_RUNE_MATRIX cases=%d scaled_hosts=%d failures=%d engine_errors=%d" % [cases, scaled_hosts, failed, logger.errors])
	quit(1 if failed or logger.errors else 0)

func _check(ok: bool, message: String) -> void:
	if not ok:
		failed += 1
		printerr("BASE_RUNE_MATRIX FAIL ", message)


# Sample each attack on launch before its state can return to the pool.
func _launch_sample(host: String,keys: Array,tier: int) -> Dictionary:
	var bind := []
	for key in keys:
		bind.append({"host":host,"rune":key,"level":tier,"slot":bind.size()})
	var bolt := host=="magic_bolt"
	if not stage.configure_rune_trial(host,bind,false,"group",bolt,false):
		return {}
	var start := 116 if bolt else 176
	if RUNES.CHART.number(host) in [20,74,109,133,168]: start = 36
	for i in stage.enemies.size():
		stage.enemies[i].body.position = stage.player.position+Vector2(start+i*48,0)
	stage.until_attack = 0.
	for i in 4:
		stage.advance_combat_skills(STEP,bolt)
		var active: Array = stage.basic_projectiles if bolt else stage.test_skills().active
		if active.is_empty(): continue
		var shot: Dictionary = active[0]
		return {"size_ratio":shot.get("body_scale",1.0),"speed":shot.speed,
			"reach":shot.reach,"travel":shot.get("travel",0.),"extent":shot.get("extent",0.)}
	return {}

func _size_trials() -> void:
	for host: String in RUNES.WHITELIST.enlarge:
		var n := RUNES.CHART.number(host)
		var area := n in [8,74,80,168] or (n>=11 and n<=70) or (n>=81 and n<=90) or (n>=101 and n<=110) or (n>=131 and n<=140) or (n>=171 and n<=180)
		var base := _launch_sample(host,[],1)
		_check(not base.is_empty(),"no baseline "+host)
		if base.is_empty(): continue
		for key in ["enlarge","shrink"]:
			for level in [1,2,3]:
				var shot := _launch_sample(host,[key],level)
				var tag := "%s %s %d" % [host,key,level]
				var delta: float = [0.,.25,.40,.55][level] if key=="enlarge" else -[0.,.2,.3,.4][level]
				_check(not shot.is_empty(),tag+" no launch")
				if shot.is_empty(): continue
				_check(is_equal_approx(shot.size_ratio,1.+delta) and is_equal_approx(shot.speed,base.speed*(1.-delta)),tag+" size and speed")
				var reach: float = base.reach*(1.+delta if n in [109,168] else 1.)
				var extent: float = base.extent*(1.+delta if area else 1.)
				_check(is_equal_approx(shot.reach,reach) and is_equal_approx(shot.extent,extent),tag+" radius and range")
				# An offset aim moves with the rim of the enlarged pool.
				var adjusted: float = shot.travel*(1.-delta)
				if n in [12,14,16,83,84]:
					_check(adjusted>=.1299 and adjusted<=.5501,tag+" offset throw time")
				else: _check(is_equal_approx(adjusted,base.travel),tag+" throw time")
		scaled_hosts+=1
		if scaled_hosts%8==0: await process_frame
	_check(scaled_hosts==161,"size roster "+str(scaled_hosts))
	var together := _launch_sample("sk_fireball",["enlarge","shrink"],2)
	var swapped := _launch_sample("sk_fireball",["shrink","enlarge"],2)
	_check(together==swapped and is_equal_approx(together.size_ratio,.98),"modifier order")
	# Move the target off a straight fireball's aim line after it has left.
	for sample in [[[],20.,true],[[],26.,false],[["enlarge"],26.,true],[["shrink"],20.,false]]:
		_launch_sample("sk_fireball",sample[0],3)
		var victim: Dictionary = stage.enemies[0]
		var hp: float = victim.hp
		victim.body.position.y += sample[1]
		for i in 65:
			stage.test_skills().runtime_for("sk_fireball").cooldown_left = 10.
			stage.advance_combat_skills(STEP,false)
		_check((victim.hp<hp)==sample[2],"actual moving collider "+str(sample))

# Aim down a line of three central targets. Place two witnesses on either
# side of the expected edge and count real receipts through the entire cast.
func _area_trials() -> void:
	for fps in [30,60,120]:
		for host in ["sk_furnace_lens","sk_ground_spike","sk_fire_hammer","sk_soul_orb_v7","sk_corrosive_flask"]:
			var n := RUNES.CHART.number(host)
			var arrival := []
			for keys in [[],["enlarge"],["shrink"],["enlarge","area_up"],["shrink","area_up"]]:
				var label := "%d fps %s %s" % [fps,host,str(keys)]
				var bind := []
				for key in keys:
					bind.append({"host":host,"rune":key,"level":3,"slot":bind.size()})
				if not stage.configure_rune_trial(host,bind,false,"group",false,false):
					_check(false,label+" bind")
					continue
				var rt = stage.test_skills().runtime_for(host)
				var factor := 1.55 if "enlarge" in keys else (.60 if "shrink" in keys else 1.)
				if "area_up" in keys: factor *= 1.+RUNES.stat_bonus("area_up",3)
				var width: float = rt.radius_px()*factor*float({41:.36,101:.31}.get(n,1.0))
				var edge := width+(6.0 if n==81 else 9.0)
				var x := 154. if n in [41,101] else (0. if n==168 else 58.)
				var offsets := [Vector2(58,0),Vector2(101,0),Vector2(184,0),Vector2(x,edge-.5),Vector2(x,-edge-.5)]
				for i in stage.enemies.size():
					var enemy: Dictionary = stage.enemies[i]
					enemy.hp = 10000.
					enemy.max_hp = enemy.hp
					enemy.body.position = stage.player.position+offsets[i]
				var first := -1
				var centre: Dictionary = stage.enemies[2 if n==101 else 0]
				for frame in 4*fps:
					stage.advance_combat_skills(1./fps,false)
					rt.cooldown_left = 10.
					if first<0 and centre.hp<10000.: first = frame
					if frame>0 and stage.test_skills().active.is_empty(): break
				var count := int(centre.get("_hit_counter",0))
				_check(first>=0 and stage.enemies[3].hp<10000. and stage.enemies[4].hp==10000.,label+" damage edge")
				if n in [41,101,31,168]:
					_check(count==int({41:5,101:1,31:1,168:4}[n]),label+" pulses "+str(count))
				arrival.append(first)
			if n in [101,31,168,81] and arrival.size()==5:
				_check(arrival[1]>arrival[0] and arrival[0]>=arrival[2],str(host)+" hit timing "+str(arrival))
		await process_frame

func _reversing_beams() -> void:
	var host := "sk_furnace_lens_v3"
	for key in ["enlarge","shrink"]:
		var bind := [{"host":host,"rune":key,"level":3,"slot":0},{"host":host,"rune":"reversal","level":1,"slot":1}]
		if not stage.configure_rune_trial(host,bind,false,"group",false,false):
			_check(false,key+" parallel beams bind")
			continue
		var rt = stage.test_skills().runtime_for(host)
		var gap: float = rt.radius_px()*(1.55 if key=="enlarge" else .60)
		for i in stage.enemies.size():
			var enemy: Dictionary = stage.enemies[i]
			enemy.hp = 10000.
			enemy.max_hp = enemy.hp
			enemy.body.position = stage.player.position+Vector2(78+44*i,-gap*[0,2,1,0,2][i])
		for frame in 130:
			stage.advance_combat_skills(STEP,false)
			rt.cooldown_left = 10.
		for i in stage.enemies.size():
			var hits := int(stage.enemies[i].get("_hit_counter",0))
			_check(hits==(0 if i==2 else 6),"%s parallel return #%d hits %d" % [key,i,hits])

func _close_nova() -> void:
	var host := "sk_fireball_v9"
	for key in ["enlarge","shrink"]:
		var bind := [{"host":host,"rune":key,"level":3,"slot":0}]
		if not stage.configure_rune_trial(host,bind,false,"group",false,false):
			_check(false,key+" nova bind")
			continue
		var r: float = stage.test_skills().runtime_for(host).radius_px()*(1.55 if key=="enlarge" else .60)
		for i in stage.enemies.size():
			var distance: float = [r-2.,r-1.,r+8.,r+10.,r+12.][i]
			stage.enemies[i].body.position = stage.player.position+Vector2.RIGHT*distance
		stage.advance_combat_skills(STEP,false)
		_check(stage.build_hits==3,key+" nova trigger and boundary")

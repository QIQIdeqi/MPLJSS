extends "res://scripts/field.gd"

const BUILD_TEST_PANEL := preload("res://scripts/quality_skill_test_panel.gd")
const RACK_HUD := preload("res://scripts/quality_reaction_hud.gd")
const BUILD_SKILLS := preload("res://scripts/skills/quality_skill_catalog.gd")
static var BUILD_PRESETS := _resonance_groups()

static func _resonance_groups() -> Dictionary:
	var result := {}
	var families := BUILD_SKILLS.FAMILY_NAMES.keys()
	var bases := BUILD_SKILLS.base_ids()
	for index in families.size():
		for pattern: String in ["5","41","32","311","221","2111"]:
			var group := []
			for offset in pattern.length():
				var first := ((index + offset) % families.size()) * 5
				for slot in int(pattern[offset]):
					group.append(bases[first + slot])
			# Keep a leading-family skill in the replaceable socket. A second
			# off-family catalyst can then preview the 4+1 → 3+1+1 transition.
			if pattern == "41":
				var minority = group.pop_back()
				group.insert(3,minority)
			result[families[index] + "_" + pattern] = group
	return result

const SETUPS := preload("res://scripts/skills/distillery_motion.gd").SETUPS
var _approach_demo := ""
var _approach_origin := Vector2.ZERO
var _approach_time := 0.0

const DUMMY := preload("res://scripts/skill_test_dummy.gd")
const ABILITIES := preload("res://data/alchemy_abilities/alchemy_ability_data.gd")
const PURSUER_ART := preload("res://art/field_fauna/radish/move.png")
const TEST_SPAWN := Vector2(540.0, 410.0)
const DUMMY_OFFSETS := [
	Vector2(114.0, -6.0), Vector2(176.0, -51.0), Vector2(158.0, 53.0),
	Vector2(236.0, -12.0), Vector2(236.0, 62.0), Vector2(292.0, 25.0),
]


var family_preset := ""
var test_dummy_count := 3
var roaming := false
var _herd := preload("res://scripts/skill_test_roaming.gd").new()
var test_basic_attack := false
var _temporary_layout := false
var _pressure_demo_left := -1.0
var _demo_extra_hits := 0
var _build_panel
var practice_rack: RACK_HUD.RACK
var build_casts := {}
var build_last_cast := ""
var build_hint := ""
var build_hits := 0
var _trial_host := ""
var _trial_force_critical := false
var _trial_crit_enabled := false
var _trial_hits := PackedStringArray()
var _trial_round := 0
var build_dummy_kills := 0
var build_damage := 0.0
var _reviving: Array[Dictionary] = []
var _test_pursuers: Array[Dictionary] = []
var _pursuit_left := 0.0
var _pursuit_stop_distance := 60.0


var _practice_source: RefCounted

# Independent of this sandbox's deliberately empty profile_path().
func use_practice_archive(slot: String) -> void:
	if not is_inside_tree() and not slot.is_empty():
		_practice_source = load("res://scripts/ai/prayer/archive.gd").for_practice(slot)

func practice_owner() -> RefCounted:
	return _practice_source if _practice_source!=null else profile_store

func practice_ids() -> Array:
	var ids := BUILD_SKILLS.ids()
	if _practice_source != null:
		ids.append_array(_practice_source.ids)
	return ids

func _ready() -> void:
	player.position = TEST_SPAWN
	setup_combat_canvas()
	layout_preset = NORMAL_LAYOUT.duplicate()
	layout_preset.object_density = 0.0
	if not generate_field(false, 120):
		startup_error = "技能测试场地图加载失败。"
		stage_active = false
		$Interface/Hint.text = startup_error
		$Interface/Hint.show()
		return
	setup_combat_skills(ABILITIES.ABILITY_INITIAL)
	setup_enemy_hazards()
	setup_contact_feedback()
	test_skills().quality_skill_started.connect(_on_quality_skill_started)
	test_skills().max_skill_slots = 5
	set_test_dummy_count(test_dummy_count)
	if DisplayServer.get_name() != "headless":
		hd_view = HD_BATTLE.new()
		add_child(hd_view)
		hd_view.attach(self)
	queue_redraw()
	_install_dash_stamina($Interface/Foot)
	$Interface/Foot.max_value = MAX_HP
	practice_rack = RACK_HUD.RACK.new()
	practice_rack.name = "ApothecaryRack"
	$Interface.add_child(practice_rack)
	RACK_HUD.place_rack(practice_rack)
	practice_rack.hide()
	_build_panel = BUILD_TEST_PANEL.new()
	_build_panel.name = "QualitySkillTestControls"
	$Interface.add_child(_build_panel)
	_build_panel.setup(self)
	startup_complete = true
	open_quality_test()


func profile_path() -> String:
	return ""

func _process(delta: float) -> void:
	if not startup_complete:
		return
	$Interface/Foot.present(project_dash_stamina_anchor(),hp,stage_active and not ended,delta)
	practice_rack.visible = quality_battle != null
	if practice_rack.is_visible_in_tree():
		practice_rack.refresh(self, quality_battle, delta)


func _physics_process(delta: float) -> void:
	if not startup_complete:
		return
	combat_pool.advance(delta)
	hit_sound_cooldown = maxf(0.0, hit_sound_cooldown - delta)
	update_camera(delta)
	hurt_cooldown = maxf(0.0, hurt_cooldown - delta)
	advance_basic_projectiles(delta)
	advance_webs(delta)
	if quality_battle:
		_update_loot(delta)
	for sleeper in _reviving.duplicate():
		sleeper.delay -= delta
		if sleeper.delay <= 0:
			var target: Dictionary = sleeper.target
			if target.has("roam_slot"):
				_herd.retire(self, target)
				_herd.spawn(self, target.roam_slot)
			else:
				target.hp = target.max_hp
				target.body.show()
				enemies.append(target)
			_reviving.erase(sleeper)
	if roaming:
		_herd.advance(self, delta)
		_enemy_contacts.solve(self, delta)
	else:
		_advance_test_pursuit(delta)
		_advance_approach(delta)
	for dummy in enemies.duplicate():
		if _temporary_layout and dummy.body is FIELD_ENEMY and not _test_pursuers.has(dummy):
			var body: FIELD_ENEMY = dummy.body
			if body.hurt_left > 0.0:
				body.hurt_left = maxf(0.0, body.hurt_left - delta)
				body.update_art()
		FAMILY_HITS.advance(dummy, delta, self)
		dummy.freeze_left = maxf(0.0, float(dummy.get("freeze_left", 0.0)) - delta)
		dummy.slow_left = maxf(0.0, float(dummy.get("slow_left", 0.0)) - delta)
		dummy.root_left = maxf(0.0, float(dummy.get("root_left", 0.0)) - delta)
		var pending: Dictionary = dummy.get("windup", {})
		if not pending.is_empty():
			pending.remaining = float(pending.remaining) - delta
			if float(pending.remaining) <= 0.0:
				dummy.windup = {}
	advance_combat_skills(delta, test_basic_attack)
	if _pressure_demo_left > 0.0:
		_pressure_demo_left -= delta
		if _pressure_demo_left <= 0.0:
			# The three scheduled armour checks can outlive the last layer.
			# As with manual practice hits, never end a run from the test room.
			if hp <= 18.0:
				hp = MAX_HP
			hurt(18.0, Vector2.ZERO, enemies[0].body if not enemies.is_empty() else null)
			if _demo_extra_hits > 0:
				_demo_extra_hits -= 1
				_pressure_demo_left = 1.0


func _input(event: InputEvent) -> void:
	if is_instance_valid(_build_panel) and event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_TAB:
		_build_panel.toggle_panel()
		get_viewport().set_input_as_handled()
	elif quality_battle and event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_F5:
		_build_panel.apply_draft()
		get_viewport().set_input_as_handled()


func _unhandled_input(event: InputEvent) -> void:
	if _pick_fire_target(event): return
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		_ask_return_to_menu()


func damage_enemy(entry: Dictionary, damage: float, critical := false) -> float:
	var cast: Dictionary = entry.get("_family_cast", {})
	entry.erase("_family_cast")
	if damage <= 0.0 or not enemies.has(entry) or float(entry.hp) <= 0.0:
		return 0.0
	var hp_before := float(entry.hp)
	var uncapped := damage if entry.get("_qr_settled",false) else apply_skill_vulnerability(entry,damage)
	var dealt := minf(hp_before,uncapped)
	entry.hp -= dealt
	show_enemy_hit_feedback(entry, dealt, critical)
	if quality_battle and dealt > 0:
		entry._hit_counter = int(entry.get("_hit_counter",0)) + 1
		build_hits += 1
		build_damage += dealt
		if not _trial_host.is_empty() and _trial_round < 2 and _trial_hits.size() < 64:
			_trial_hits.append("%.2f" % dealt + ("!" if critical else ""))
	if not entry.get("_qr_side",false):
		FAMILY_HITS.resolve(self, entry, cast, dealt, not family_preset.is_empty() and cast.get("attribute") == family_preset)
	var killed := float(entry.hp) <= 0.0
	if not entry.get("_qr_side",false):
		resonance_hit_receipt(entry,cast,hp_before,uncapped,dealt)
	if killed:
		_play_enemy_death_sound(entry.get("boss",false))
		FAMILY_HITS.on_death(self, entry)
		if entry.has("roam_slot"):
			build_dummy_kills += 1
			enemies.erase(entry)
			defeated_art[entry.body] = entry.body.art
			entry.body.play_death()
			_reviving.append({"target":entry, "delay":_herd.RESPAWN})
		elif quality_battle and entry.body is DUMMY:
			build_dummy_kills += 1
			enemies.erase(entry)
			entry.body.hide()
			_reviving.append({"target":entry, "delay":5.0 if entry.get("chain_demo",false) else 0.55})
		else:
			entry.hp = entry.max_hp
	return dealt

func open_quality_test(base_runes := false) -> void:
	_build_panel.show()
	if base_runes and not _build_panel.scroll.visible:
		_build_panel.toggle_panel()
	if base_runes and _build_panel.tabs.current_tab != BUILD_TEST_PANEL.BASE_RUNE_PAGE:
		_build_panel.tabs.current_tab = BUILD_TEST_PANEL.BASE_RUNE_PAGE
		return
	if not base_runes and _build_panel.tabs.current_tab == BUILD_TEST_PANEL.BASE_RUNE_PAGE:
		_build_panel.tabs.current_tab = 0
		return
	_build_panel.apply_draft()

func _valid_test_bindings(ids: Array, bindings: Array) -> bool:
	var empty_loadout := ids.is_empty()
	var used := {}
	for bind in bindings:
		if not bind is Dictionary:
			return false
		var host := String(bind.get("host", ""))
		var rune := String(bind.get("rune", ""))
		if host not in ids and not (host == "magic_bolt" and empty_loadout):
			return false
		if bind.get("level") not in [1,2,3] or bind.get("slot") not in BASIC_BOLT_RUNES.supported_slots(host,rune,empty_loadout):
			return false
		var sockets: Dictionary = used.get_or_add(host, {})
		if sockets.has(bind.slot) or sockets.values().has(rune):
			return false
		sockets[bind.slot] = rune
	return true

func configure_quality_test(ids: Array, bindings: Array, _actor_level: int = 1, ten_bolt_slots := false, auto_prepare := true) -> bool:
	if ids.size() > 5 or (ten_bolt_slots and not ids.is_empty()):
		return false
	var seen := []
	for id in ids:
		if not BUILD_SKILLS.available_at(id,self) or BUILD_SKILLS.in_roster(seen,id):
			return false
		seen.append(id)
	if not _valid_test_bindings(ids, bindings):
		return false
	var next := QUALITY_BATTLE.new()
	next.setup(self, ids)
	next.configure_talents({}, "practice")
	for bind in bindings:
		# Only the test inventory creates a free item; equipping uses the production slot rules.
		var uid := str(next.runes.next_item)
		next.runes.next_item += 1
		next.runes.instances[uid] = {"rune":String(bind.rune),"level":int(bind.level)}
		if not next.runes.relocate(uid,String(bind.host),int(bind.slot)):
			return false
	_clear_quality_pickups()
	set_test_dummy_count(test_dummy_count)
	test_skills().clear()
	test_skills().enable_quality_build()
	quality_battle = next
	quality_battle.fifth_changed.connect(_on_resonance_fifth_changed)
	alchemy_system.max_skill_slots = 5
	test_skills().set_quality_run_state(quality_battle)
	test_skills().set_quality_skills(quality_battle.active)
	player.position = TEST_SPAWN
	hp = MAX_HP
	hurt_cooldown = 0.0
	build_hits = 0
	_trial_host = ""
	_trial_hits.clear()
	_trial_round = 0
	build_damage = 0.0
	build_dummy_kills = 0
	build_casts.clear()
	build_last_cast = ""
	build_hint = ""
	if auto_prepare and not next.active.is_empty():
		var first: String = next.active[0]
		var first_rune := ""
		for bind in bindings:
			if bind.host == first:
				first_rune = String(bind.rune)
				break
		prepare_quality_example(first, first_rune, false)
	return true

func critical_chance() -> float:
	if _trial_host.is_empty():
		return super.critical_chance()
	if _trial_force_critical:
		return 1.0
	return super.critical_chance() if _trial_crit_enabled else 0.0

func _trial_crit_label() -> String:
	if _trial_host.is_empty() or not quality_battle:
		return ""
	if not _trial_crit_enabled and not _trial_force_critical:
		return "关闭暴击"
	var q = quality_battle.runes
	var chance := critical_chance()+BASIC_BOLT_RUNES.stat_bonus("crit_chance",q.rank(_trial_host,"crit_chance"))
	var factor := critical_multiplier()+BASIC_BOLT_RUNES.stat_bonus("crit_damage",q.rank(_trial_host,"crit_damage"))
	return "%s%d%% · 爆伤%d%%" % ["演示" if _trial_force_critical else "暴击",roundi(minf(1.0,chance)*100),roundi(minf(10.0,factor)*100)]

func trial_summary() -> String:
	if _trial_hits.is_empty():
		return "首轮实伤　"+("无伤害" if _trial_round >= 2 else "等待命中")+" · "+_trial_crit_label()
	var limit := 3 if _trial_force_critical or _trial_crit_enabled else 5
	var summary := "首轮实伤　"+" / ".join(_trial_hits.slice(0,limit))+(" …" if _trial_hits.size() > limit else "")
	return summary+"  "+_trial_crit_label() if limit==3 else summary

func trial_breakdown() -> String:
	var rows := PackedStringArray(["主招第二轮施放前的实伤，最多记录 64 段。包含辅助普攻。",_trial_crit_label()+"。带 ! 为暴击。试装关闭共鸣，仅空编魔法弹可装十枚符文。"])
	for i in range(0,_trial_hits.size(),6):
		rows.append("%02d　%s" % [i+1," / ".join(_trial_hits.slice(i,i+6))])
	if not build_hint.is_empty():
		rows.append(build_hint.strip_edges())
	return "\n".join(rows)

# Keep the same fixture for both sides of the comparison, even without equipped runes.
func configure_rune_trial(host: String, bindings: Array, bare: bool, mode: String, ten: bool, assist: bool, force_critical := false) -> bool:
	var ids := [] if host == "magic_bolt" else [host]
	# Bare comparisons retain their original loadout. Reject invalid drafts before
	# changing the fixture, even on the side of the comparison that equips nothing.
	if bindings.any(func(b): return not b is Dictionary or b.get("host") != host):
		return false
	if bare and not _valid_test_bindings(ids, bindings):
		return false
	var count := test_dummy_count
	if not roaming:
		test_dummy_count = {"boss":1,"weak":6}.get(mode,5)
	if not configure_quality_test(ids,[] if bare else bindings,1,ten,false):
		test_dummy_count = count
		return false
	_trial_host = host
	_trial_force_critical = force_critical
	_trial_crit_enabled = bindings.any(func(b): return b.rune in ["crit_chance","crit_damage"])
	test_basic_attack = host == "magic_bolt" or assist
	var setup_rune := ""
	var equipped := {}
	for item in bindings:
		equipped[item.rune] = item.level
	if mode == "auto":
		for rune in ["orbit","tracking","collision","kill_chain","decoy","store","pierce","reversal","bounce","link","extract","area_up","cast_range","enlarge","shrink","shot_speed","follow","stride","control_time","zone_time","volley"]:
			if equipped.has(rune):
				setup_rune = rune
				break
	elif mode == "weak":
		setup_rune = "kill_chain"
	prepare_quality_example(host,setup_rune,mode == "auto",equipped,mode == "auto")
	if roaming:
		return true
	if mode == "boss":
		var boss: Dictionary = enemies[0]
		boss.boss = true
		boss.anchored = true
		boss.max_hp = 100000.0
		boss.hp = boss.max_hp
		boss.body.position = player.position + Vector2(60,0)
		build_hint = "仅一根带首领判定的木桩，可观察单体补偿。"
	elif mode == "group":
		var offsets := [Vector2(58,0),Vector2(101,0),Vector2(149,0),Vector2(87,51),Vector2(118,-44)]
		for i in enemies.size():
			enemies[i].body.position = player.position + offsets[i]
		build_hint = "前后三桩，侧方两桩。切换裸招沿用同样的站位。"
	if "store" in equipped:
		hp = MAX_HP
		_pressure_demo_left = 3.0
		_demo_extra_hits = 0
	elif "retort" in equipped:
		_pressure_demo_left = 1.0
		_demo_extra_hits = 2
	return true

func play_skill_fx(info: Dictionary) -> void:
	if quality_battle != null and info.get("skill_id") == "magic_bolt" and info.get("event") == "cast":
		_on_quality_skill_started("magic_bolt")
	super.play_skill_fx(info)

func _on_quality_skill_started(id: String) -> void:
	if quality_battle != null:
		if id == _trial_host:
			var runes = quality_battle.runes
			if not runes.is_copy(runes.cast_sequence):
				_trial_round += 1
		build_casts[id] = int(build_casts.get(id, 0)) + 1
		build_last_cast = id
		if id == _approach_demo and not quality_battle.runes.is_copy(quality_battle.runes.cast_sequence):
			_approach_time = 0.0

func _advance_approach(delta: float) -> void:
	if _approach_demo.is_empty() or _approach_time>=1.24: return
	_approach_time += delta
	# A real body crosses the armed area. No calls into the trigger or damage code.
	for dummy in enemies:
		if not dummy.has("approach_lane") or dummy.get("root_left",0.0)>0: continue
		var lane: int = dummy.approach_lane
		if lane==2:
			# Keep the flask target still. A second dummy walks through the rim.
			var exit := clampf((_approach_time-.55)/.58,0.,1.)
			dummy.body.position = _approach_origin+Vector2(174.+exit*104.,17.)
			continue
		var travel := clampf((_approach_time-.16-.2*lane)*183.0,0.0,186.0)
		dummy.body.position = _approach_origin+Vector2(226.0+8*lane-travel,0.0 if lane==0 else 55.0)

# Stage fixtures only. The equipped skill still owns its targets, clock and damage.
func prepare_quality_example(id: String, rune: String = "", resize_layout := true, draft: Dictionary = {}, auto_layout := true) -> void:
	_approach_demo = ""
	for dummy in enemies: dummy.erase("approach_lane")
	if quality_battle == null or (id != "magic_bolt" and id not in quality_battle.active):
		return
	var base := BUILD_SKILLS.base_id(id)
	var number := BUILD_SKILLS.number(id)
	if roaming:
		build_hint = "%d 只小怪自由走动，不攻击，击杀后补充。" % _herd.COUNT
		if "sk_renewal_flask" in quality_battle.active.map(BUILD_SKILLS.base_id) and rune != "store":
			hp = minf(hp, MAX_HP * 0.5)
		if rune == "extract":
			_place_practice_pickups()
		return
	if resize_layout and rune in ["link","bounce","pierce","orbit","volley","area_up","spread","tracking","collision"] and test_dummy_count < 3:
		set_test_dummy_count(3)
	if resize_layout and rune == "kill_chain":
		_clear_test_pursuit()
		set_test_dummy_count(6)
		_temporary_layout = true
	if resize_layout and number in [2,3,5,10,50,140] and test_dummy_count < 5:
		set_test_dummy_count(5)
	var offsets := [Vector2(72,0),Vector2(99,16),Vector2(108,-20),Vector2(142,18),Vector2(172,-20)]
	build_hint = str(BUILD_SKILLS.tuning(id).get("trade",""))
	match base:
		"sk_mist_flask", "sk_feather_draught":
			if resize_layout and number!=98 and rune not in ["decoy","kill_chain"]:
				practice_chase()
		"sk_soul_thread", "sk_furnace_lens", "sk_iceland_prism":
			offsets = [Vector2(90,0),Vector2(158,-6),Vector2(216,10),Vector2(165,71),Vector2(120,-52)]
		"sk_ground_spike":
			offsets = [Vector2(86,0),Vector2(165,6),Vector2(246,-8),Vector2(144,48),Vector2(147,-59)]
		"sk_quartz_reed":
			offsets = [Vector2(193,0),Vector2(226,33),Vector2(230,-36),Vector2(253,0),Vector2(205,61)]
		"sk_rolling_stone":
			offsets = [Vector2(142,0),Vector2(201,22),Vector2(271,-9),Vector2(172,-42),Vector2(300,40)]
		"sk_wave", "sk_firewall":
			offsets = [Vector2(70,0),Vector2(120,0),Vector2(180,0),Vector2(140,44),Vector2(120,-44)]
		"sk_mica_armor":
			offsets = [Vector2(55,0),Vector2(39,47),Vector2(68,-54),Vector2(91,25),Vector2(126,-15)]
	# Include targets on both sides of fixed curves, plus a centreline control.
	match number:
		5: offsets = [Vector2(96,0),Vector2(220,0),Vector2(350,0),Vector2(145,-52),Vector2(240,65)]
		15: offsets = [Vector2(90,0),Vector2(195,0),Vector2(300,0),Vector2(405,0),Vector2(420,-88)]
		16: offsets = [Vector2(148,0),Vector2(208,8),Vector2(253,0),Vector2(149,74),Vector2(167,-81)]
		18:
			offsets = [Vector2(155,0),Vector2(181,48),Vector2(199,-51),Vector2(250,26),Vector2(277,-10)]
			build_hint = "看瓶子落地后引线烧尽。打开普攻，试试在引线烧完前引爆。"
		21,22,23,24,25,27,30:
			offsets = [Vector2(112,0),Vector2(122,61),Vector2(122,-61),Vector2(80,125),Vector2(138,-133)]
		39,40:
			offsets = [Vector2(136,0),Vector2(157,53),Vector2(148,-88),Vector2(221,19),Vector2(252,55)]
			if number==39: build_hint = "火印落下后走进地上的圆阵，再震一次。"
		46: offsets = [Vector2(119,0),Vector2(240,31),Vector2(240,-31),Vector2(282,0),Vector2(300,-63)]
		47: offsets = [Vector2(133,3),Vector2(224,74),Vector2(214,-85),Vector2(309,-38),Vector2(72,89)]
		44: offsets = [Vector2(92,0),Vector2(155,30),Vector2(155,-30),Vector2(210,-30),Vector2(210,30)]
		63: offsets = [Vector2(75,0),Vector2(123,68),Vector2(123,-68),Vector2(205,-68),Vector2(205,68)]
		72,74: offsets[0]=Vector2(35,0)
		75: offsets = [Vector2(230,0),Vector2(240,75),Vector2(237,-84),Vector2(247,29),Vector2(249,-37)]
		90:
			offsets = [Vector2(143,0),Vector2(230,70),Vector2(198,-109),Vector2(254,33),Vector2(145,82)]
			build_hint = "让怪走出酸池，或用普攻打中池里的怪，看酸液溅出和池子缩小。"
		102,132:
			offsets = [Vector2(123,0),Vector2(180,62),Vector2(180,-62),Vector2(202,0),Vector2(239,77)]
		104,136:
			offsets = [Vector2(152,0),Vector2(152,-79),Vector2(152,79),Vector2(160,37),Vector2(155,-42)]
		106:
			offsets = [Vector2(96,0),Vector2(175,-62),Vector2(245,34),Vector2(268,48),Vector2(96,131)]
		109:
			offsets = [Vector2(85,0),Vector2(-75,24),Vector2(198,2),Vector2(39,67),Vector2(47,-62)]
		110:
			offsets = [Vector2(123,0),Vector2(170,55),Vector2(212,-51),Vector2(79,0),Vector2(215,0)]
		115:
			offsets = [Vector2(205,0),Vector2(296,82),Vector2(296,-82),Vector2(334,0),Vector2(94,90)]
		120: offsets = [Vector2(162,0),Vector2(171,47),Vector2(172,-48),Vector2(267,14),Vector2(286,-52)]
		127: offsets = [Vector2(185,0),Vector2(185,74),Vector2(261,0),Vector2(185,-64),Vector2(236,31)]
		129:
			offsets[0] = Vector2(128,0)
			build_hint = "打开「加普攻」，再次命中留痕的目标，看法阵收拢切开。"
		134: offsets = [Vector2(95,0),Vector2(155,53),Vector2(204,-53),Vector2(220,0),Vector2(315,53)]
		157: offsets = [Vector2(141,0),Vector2(220,-41),Vector2(273,43),Vector2(122,-84),Vector2(307,0)]
		159: offsets = [Vector2(82,0),Vector2(-73,0),Vector2(0,89),Vector2(0,-91),Vector2(75,-75)]
		160:
			offsets = [Vector2(103,-50),Vector2(167,0),Vector2(215,39),Vector2(220,-98),Vector2(175,74)]
			if rune=="" and not enemies.is_empty():
				var wounded: Dictionary = enemies[mini(1,enemies.size()-1)]
				wounded.hp = wounded.max_hp*.45
		165: offsets = [Vector2(207,0),Vector2(236,36),Vector2(239,-41),Vector2(265,26),Vector2(282,-43)]
		166: offsets = [Vector2(100,0),Vector2(65,102),Vector2(65,-102),Vector2(128,-88),Vector2(133,89)]
		167,169: offsets = [Vector2(104,0),Vector2(142,-43),Vector2(161,37),Vector2(167,-83),Vector2(194,63)]
		168: offsets = [Vector2(72,0),Vector2(46,82),Vector2(88,-55),Vector2(171,25),Vector2(-81,-61)]
		170:
			offsets = [Vector2(88,0),Vector2(175,0),Vector2(252,39),Vector2(290,21),Vector2(344,-32)]
			if rune=="":
				for i in mini(2,enemies.size()):
					enemies[i].hp = 10.0 if i==0 else 7.0
					enemies[i].chain_demo = true
		174: offsets = [Vector2(110,35),Vector2(135,-83),Vector2(201,47),Vector2(225,0),Vector2(260,-58)]
		176,178:
			offsets[0] = Vector2(92,0)
			build_hint = "试着往远处走，观察丝线绷紧和拉断时的变化。"
		177:
			offsets[0] = Vector2(68,0)
			build_hint = "试试站近和走远，比较一轮内丝结到达敌人身边的次数。"
		183,184,186,190: offsets = [Vector2(49,0),Vector2(24,-63),Vector2(113,15),Vector2(36,67),Vector2(88,-62)]
		189: build_hint = "打开「加普攻」，命中两次后看余药回复。"
		65,125,135,137,155:
			offsets = [Vector2(76,0),Vector2(114,-45),Vector2(114,45),Vector2(197,-55),Vector2(250,46)]
	match rune:
		"quick":
			build_hint = "站在原地，观察同一时间内的施放次数。"
		"cast_range":
			if id != "magic_bolt":
				var reach := float(BUILD_SKILLS.tuning(id).range_units) * SKILLS.UNIT
				for i in offsets.size():
					offsets[i] = Vector2.RIGHT.rotated(0.14 * (i - 2)) * reach * 1.05
				build_hint = "木桩在原射程的 105% 处，可对比加长前后的射程。"
			else:
				build_hint = "远离木桩并比较装备前后的最远出手位置。"
		"zone_time":
			build_hint += " 观察同一轮场地从出现到消退的时间，以及额外生效的次数。"
		"enlarge","shrink","shot_speed":
			if id != "magic_bolt":
				for i in offsets.size():
					offsets[i] = Vector2((35 if number==74 else 160) + i * 20,0)
			build_hint += " 对比攻击范围和快慢。变大更慢，变小更快，冷却不变。" if rune!="shot_speed" else " 比较药弹从出手到命中目标木桩的时间。"
		"heal_up":
			build_hint += " 已预留缺失生命，可比较同一次治疗前后的生命数值。"
		"push_distance":
			build_hint += " 观察木桩被推开或拉近后最终停下的位置。"
		"control_time":
			build_hint += " 对比命中后异常状态的持续时间。"
		"area_up":
			var radius := float(BUILD_SKILLS.tuning(id).get("radius_units",1.0)) * SKILLS.UNIT
			offsets[1] = offsets[0] + Vector2.DOWN * radius * 1.12
			offsets[2] = offsets[0] + Vector2.UP * radius * 1.45
			build_hint += " 看边缘木桩是否进入作用范围。"
		"damage_up":
			build_hint += " 比较同技能命中木桩时的伤害数值。"
		"orbit":
			var q = quality_battle.runes
			var orbit_level := maxi(1, int(draft.get("orbit", q.rank(id, "orbit"))))
			var copies := int(draft.get("split", q.split_count(id, 0)))
			var distance_rank := int(draft.get("cast_range",q.rank(id,"cast_range")))
			var radius: float = q.paths.orbit_radius(orbit_level, 1 + copies, distance_rank)
			var axis: Vector2 = q.paths.orbit_back(q).rotated(PI * 0.5)
			# Keep all four split targets in basic attack range even on the widest orbit.
			var first := minf(radius, BASIC_BOLT_REACH - 4.0) if id == "magic_bolt" else radius
			offsets = [axis * first, axis.rotated(PI / 3.0) * (first + 3.0),
				axis * (radius + 72.0), axis.rotated(-0.5) * (radius + 64.0), axis.rotated(0.5) * (radius + 64.0)]
			if copies > 0:
				offsets[2] = -axis * (first + 1.0)
				offsets[3] = -axis.rotated(-PI / 3.0) * (first + 2.0)
			build_hint = "从身后入轨，命中或绕完就消失。"
			if draft.has("pierce"):
				offsets[4] = axis.rotated(-PI/3.0)*radius
				build_hint = "沿圆弧穿过木桩，绕完不会再飞出去。"
			if draft.has("volley"):
				var fan := deg_to_rad(BASIC_BOLT_RUNES.param("volley","angle",int(draft.volley)))
				offsets[2] = axis * first + axis.rotated(fan)*74.0
				offsets[3] = axis * first + axis.rotated(-fan)*74.0
				build_hint += " 齐射从第一次命中处向两侧发射。"
			if number==7: build_hint = "焰钻在环绕时碰到敌人就连钻三下，击杀后沿切线前进。"
		"volley":
			var wide := base in ["sk_furnace_lens","sk_iceland_prism"]
			var tier := maxi(1,int(draft.get("volley",quality_battle.runes.rank(id,"volley"))))
			var angle := BASIC_BOLT_RUNES.param("volley","angle",tier) + (32.0 if wide else 0.0)
			var wing := Vector2.RIGHT.rotated(deg_to_rad(minf(89.0,angle))) * 126.0
			offsets = [Vector2(54 if number==72 else 70,0),wing,Vector2(wing.x,-wing.y),Vector2(139,0),Vector2(212,0)]
			build_hint = "观察中间木桩和两侧木桩的受击次数。"
		"pierce","reversal":
			offsets = [Vector2(65,0),Vector2(127,0),Vector2(192,0),Vector2(228,0),Vector2(255,0)]
			if number==5:
				offsets = [Vector2(96,0),Vector2(225,0),Vector2(353,0),Vector2(114,16),Vector2(230,-27)]
				build_hint = "三跳后再向出手位置跳回来，回程落地也造成伤害。"
			elif number==6:
				offsets = [Vector2(42,0),Vector2(138,0),Vector2(280,0),Vector2(212,0),Vector2(314,0)]
				if rune=="reversal": offsets = [Vector2(204,0),Vector2(233,0),Vector2(227,20),Vector2(260,0),Vector2(314,0)]
				build_hint = "穿透连最远目标，途中只灼伤。折返让火星返回，在身边再炸一次。"
		"bounce":
			offsets = [Vector2(75,-6),Vector2(141,44),Vector2(205,15),Vector2(258,-24),Vector2(302,22)]
		"extract":
			_place_practice_pickups()
			build_hint = "靠近经验球拾取，观察经验与宿主技能冷却。"
		"stride","follow":
			build_hint += " 沿木桩移动，观察技能冷却或药区位置。"
		"decoy":
			build_hint += " 追兵将向角色靠近。"
			build_hint += "触发移动类宿主后，观察敌人的转向。"
			_clear_test_pursuit()
			_start_test_pursuit(player.position)
			_pursuit_left = 16.0
		"link":
			offsets = [Vector2(74,-40),Vector2(94,70),Vector2(208,-12),Vector2(241,62),Vector2(260,-62)]
			build_hint = "两根木桩之间会出现连线。单独打中一端，沿线亮起的脉冲会指向另一端。"
		"pin":
			build_hint = "观察被推开的木桩，钉痕会留在它停下的位置。"
		"tracking":
			offsets = [Vector2(128,-53),Vector2(191,51),Vector2(261,-25),Vector2(251,92),Vector2(164,-119)]
			build_hint = "左键点敌人指定目标，点空地取消。切到游走群怪，看火球拐弯。"
			if draft.has("pierce"):
				offsets = [Vector2(62,0),Vector2(128,0),Vector2(193,0),Vector2(260,0),Vector2(135,-85)]
				build_hint = "追踪最远目标，沿路穿透。左键可改选目标，点空地取消。"
		"collision":
			offsets = [Vector2(155,21),Vector2(42,-133),Vector2(-81,-34),Vector2(241,-56),Vector2(57,130)]
			build_hint = "火轮外沿碰到敌人后反射。走开一点，看看不同入射角。"
		"store":
			build_hint += " 满血储下治疗后将受到一次演示伤害，观察存药与回血的两次反馈。"
		"kill_chain":
			offsets.clear()
			for i in mini(test_dummy_count,enemies.size()):
				# Keep the left target clear of the open build panel at 1280 px.
				var distance := (72.0+i*8.0) if id == "magic_bolt" else (117.0+i*6.0)
				offsets.append(Vector2.RIGHT.rotated(TAU*i/6.0)*distance)
				enemies[i].chain_demo = true
				enemies[i].max_hp = 1.0
				enemies[i].hp = 1.0
			build_hint = "低血木桩分散在身边。击杀后再施放，含首次最多 4／5／6 次。"
	if auto_layout and number==90 and _trial_host==id and rune=="" and enemies.size()>=2:
		_approach_demo = id
		_approach_origin = player.position
		_approach_time = 0.0
		enemies[1].approach_lane = 2
		offsets = [Vector2(143,0),Vector2(174,17),Vector2(254,-24),Vector2(275,57),Vector2(145,112)]
		build_hint = "第二根木桩会走出酸池，观察池边溅出的酸液。打开普攻可改用攻击触发。"
	if auto_layout and (number in SETUPS or number in [72,74] or (number in [71,73,76,77,78,79] and rune in ["enlarge","shrink"])) and rune in ["","zone_time","control_time","shot_speed","enlarge","shrink"]:
		_approach_demo = id
		_approach_origin = player.position
		_approach_time = 0.0
		offsets = [Vector2(226,0),Vector2(234,55),Vector2(290,-64),Vector2(260,48),Vector2(300,0)]
		for i in mini(2,enemies.size()): enemies[i].approach_lane = i
		build_hint = "前方木桩会走进触发区，可对比布置和生效的时机。" + build_hint
	for i in mini(test_dummy_count, mini(enemies.size(), offsets.size())):
		enemies[i].anchored = false
		enemies[i].body.position = player.position + offsets[i]
	var active: Array = quality_battle.active.map(BUILD_SKILLS.base_id)
	if "sk_renewal_flask" in active:
		hp = minf(hp, MAX_HP * 0.5)
	if number==187 and rune=="": hp = MAX_HP-4
	if number in [187,188,200] and rune=="":
		_pressure_demo_left = 1.0
		_demo_extra_hits = 0
	if "sk_mica_armor" in active:
		_pressure_demo_left = 1.0
		_demo_extra_hits = 2
	if rune == "store":
		hp = MAX_HP
		_pressure_demo_left = 3.0
		_demo_extra_hits = 0

func prepare_quality_family(family: String) -> void:
	if quality_battle == null or not BUILD_SKILLS.FAMILY_NAMES.has(family):
		return
	family_preset = String(BUILD_SKILLS.FAMILY_NAMES[family])
	if family == "aether":
		hp = minf(hp, MAX_HP * 0.5)
	elif roaming:
		return
	elif family == "star" and not enemies.is_empty():
		enemies[0].max_hp = 20.0
		enemies[0].hp = enemies[0].max_hp
		if enemies.size() > 1:
			enemies[1].body.position = enemies[0].body.position + Vector2(33, 18)
	elif family in ["crystal", "tide"]:
		_clear_test_pursuit()
		for i in enemies.size():
			enemies[i].body.position = player.position + Vector2(330 + i * 30, 20 * (i % 2))
		_start_test_pursuit(player.position)
		_pursuit_left = INF

func _place_practice_pickups() -> void:
	_clear_quality_pickups()
	for i in 3:
		add_pickup(player.position + Vector2(95 + 18 * i, 28),1)

func _clear_quality_pickups() -> void:
	for drop in pickups:
		if is_instance_valid(drop.sprite):
			drop.sprite.queue_free()
	pickups.clear()

func shift_practice_dummies() -> void:
	for enemy: Dictionary in enemies:
		if enemy.get("body") is DUMMY:
			var offset: Vector2 = enemy.body.position - player.position
			enemy.body.position = _clip_combo_walk(player.position,player.position - offset)

func practice_hurt() -> void:
	if hp <= 15:
		heal_player(MAX_HP)
	hurt_cooldown = 0.0
	hurt(12.0)

func practice_chase() -> void:
	if roaming:
		return
	_clear_test_pursuit()
	_start_test_pursuit(player.position)
	_pursuit_left = 30.0


func test_skills() -> SkillManager:
	return alchemy_system.skills


func reset_test_cooldowns(reset_targets := false) -> void:
	if reset_targets: _approach_demo = ""
	if quality_battle:
		quality_battle.cancel_windup()
		quality_battle.runes.reset_practice_effects()
	if not family_preset.is_empty():
		for fx in get_tree().get_nodes_in_group(&"family_trait_visual"):
			if is_ancestor_of(fx):
				fx.hide()
				fx.queue_free()
		_temporary_layout = true
		family_preset = ""
	_pressure_demo_left = -1.0
	_demo_extra_hits = 0
	clear_combat_effects()
	clear_webs()
	_clear_test_pursuit()
	if _temporary_layout or reset_targets:
		_temporary_layout = false
		_spawn_practice_targets()
	var skills := test_skills()
	for runtime in skills.runtimes:
		runtime.cooldown_left = 0.0
		runtime.cooldown_total = 0.0
	player.cooldown = 0.0
	until_attack = 0.0
	for dummy in enemies:
		FAMILY_HITS.clear(dummy)
		dummy.erase("_hit_counter")
		dummy.freeze_left = 0.0
		dummy.root_left = 0.0
		dummy.slow_left = 0.0
		dummy.slow_factor = 1.0
		dummy.windup = {}


func set_test_basic_attack(enabled: bool) -> void:
	test_basic_attack = enabled
	reset_test_cooldowns()


func set_test_dummy_count(count: int) -> void:
	if count not in [1, 3, 5, 6]:
		return
	test_dummy_count = count
	reset_test_cooldowns(true)

func _release_practice_target(target: Dictionary) -> void:
	FAMILY_HITS.clear(target)
	if target.has("roam_slot"):
		_herd.retire(self, target)
	else:
		target.body.queue_free()

func _spawn_practice_targets() -> void:
	for sleeper in _reviving:
		_release_practice_target(sleeper.target)
	_reviving.clear()
	for entry in enemies:
		_release_practice_target(entry)
	enemies.clear()
	if roaming:
		_herd.reset(self)
		return
	for index in test_dummy_count:
		var dummy := DUMMY.new()
		dummy.name = "TrainingDummy%d" % (index + 1)
		dummy.position = TEST_SPAWN + DUMMY_OFFSETS[index]
		actors.add_child(dummy)
		enemies.append({"body": dummy, "hp": 100.0, "max_hp": 100.0, "boss": false, "anchored": true,
			"wall_practice": true})


func set_test_half_health(enabled: bool) -> void:
	hp = MAX_HP * 0.5 if enabled else MAX_HP
	reset_test_cooldowns()

func _start_test_pursuit(at: Vector2, stop_distance := 60.0) -> void:
	_pursuit_stop_distance = stop_distance
	for offset: Vector2 in [Vector2(190, -60), Vector2(-175, 45)]:
		var point := _clip_combo_walk(at, at + offset)
		if point.distance_to(at) < 70.0:
			continue
		var body := FIELD_ENEMY.new()
		body.setup(FIELD_ENEMY.Kind.SLIME, player.movement_bounds, PURSUER_ART)
		body.position = point
		actors.add_child(body)
		var entry := {"body":body, "hp":100.0, "max_hp":100.0, "boss":false, "anchored":false}
		enemies.append(entry)
		_test_pursuers.append(entry)
	_pursuit_left = 2.6

func _advance_test_pursuit(delta: float) -> void:
	if _test_pursuers.is_empty():
		return
	_pursuit_left -= delta
	if _pursuit_left <= 0.0:
		_clear_test_pursuit()
		return
	var stop_distance := 12.0 if family_preset == SKILLS.ATTRIBUTE_CRYSTAL_CORE else _pursuit_stop_distance
	for entry in _test_pursuers:
		var body: FIELD_ENEMY = entry.body
		body.velocity = Vector2.ZERO
		var destination: Vector2 = quality_battle.runes.enemy_goal(entry,player.position) if quality_battle else player.position
		if float(entry.get("root_left", 0.0)) <= 0.0 and float(entry.get("freeze_left", 0.0)) <= 0.0 and body.position.distance_squared_to(destination) > stop_distance * stop_distance:
			var speed_scale: float = FAMILY_HITS.walk_scale(entry)
			var target := body.position.move_toward(destination, 96.0 * delta * speed_scale)
			body.velocity = body.position.direction_to(target) * 96.0 * speed_scale
			body.face_direction(body.velocity)
			body.position = _clip_combo_walk(body.position, target)
			body.motion_time += delta
		body.hurt_left = maxf(0.0, body.hurt_left - delta)
		body.update_art()

func _clear_test_pursuit() -> void:
	for entry in _test_pursuers:
		enemies.erase(entry)
		entry.body.queue_free()
	_test_pursuers.clear()


func _leave_to_menu() -> void:
	return_to_menu()


func return_to_menu() -> void:
	var scene := load("res://scenes/menu.tscn") as PackedScene
	if scene == null:
		return
	var menu := scene.instantiate()
	menu.save_path = save_path
	if get_tree().change_scene_to_node(menu) != OK:
		menu.free()

extends "res://scripts/field.gd"

const PANEL := preload("res://scripts/skill_test_panel.gd")
const BUILD_TEST_PANEL := preload("res://scripts/quality_skill_test_panel.gd")
const RACK_HUD := preload("res://scripts/quality_reaction_hud.gd")
const BUILD_SKILLS := preload("res://scripts/skills/quality_skill_catalog.gd")
const BUILD_PRESETS := {
	"star_5": ["sk_thunder_salt", "sk_magnesium_ribbon", "sk_cinder_moths", "sk_copper_stamp", "sk_roasting_sieve"],
	"star_41": ["sk_thunder_salt", "sk_copper_stamp", "sk_magnesium_ribbon", "sk_blast_flask", "sk_renewal_flask"],
	"star_32": ["sk_thunder_salt", "sk_cinder_moths", "sk_furnace_lens", "sk_wash_bottle", "sk_gravity_stone"],
	"star_311": ["sk_fire_oil", "sk_carbon_paper", "sk_ember_flail", "sk_gravity_stone", "sk_mica_armor"],
	"star_221": ["sk_cinder_moths", "sk_copper_stamp", "sk_sandcrystal_die", "sk_quartz_reed", "sk_wash_bottle"],
	"star_2111": ["sk_cinder_moths", "sk_copper_stamp", "sk_wash_bottle", "sk_mica_armor", "sk_renewal_flask"],
	"tide_5": ["sk_mist_flask", "sk_condensing_tube", "sk_gravity_stone", "sk_flow_baffle", "sk_mercury_ring"],
	"tide_41": ["sk_gravity_stone", "sk_flow_baffle", "sk_mist_flask", "sk_thunder_salt", "sk_wind_flask"],
	"tide_32": ["sk_condensing_tube", "sk_wash_bottle", "sk_mercury_ring", "sk_sandcrystal_die", "sk_crystal_growth"],
	"tide_311": ["sk_wash_bottle", "sk_gravity_stone", "sk_corrosive_flask", "sk_copper_stamp", "sk_crystal_growth"],
	"tide_221": ["sk_wash_bottle", "sk_gravity_stone", "sk_sandcrystal_die", "sk_quartz_reed", "sk_furnace_lens"],
	"tide_2111": ["sk_mist_flask", "sk_wind_flask", "sk_brittle_mark", "sk_frost_powder", "sk_renewal_flask"],
	"crystal_5": ["sk_crystal_spring", "sk_frost_powder", "sk_rift_wedge", "sk_iceland_prism", "sk_sandcrystal_die"],
	"crystal_41": ["sk_frost_powder", "sk_crystal_spring", "sk_rift_wedge", "sk_mica_armor", "sk_corrosive_flask"],
	"crystal_32": ["sk_rift_wedge", "sk_geode_jaws", "sk_iceland_prism", "sk_cinder_moths", "sk_magnesium_ribbon"],
	"crystal_311": ["sk_geode_jaws", "sk_mica_armor", "sk_iceland_prism", "sk_carbon_paper", "sk_renewal_flask"],
	"crystal_221": ["sk_sandcrystal_die", "sk_quartz_reed", "sk_cinder_moths", "sk_copper_stamp", "sk_return_wind_powder"],
	"crystal_2111": ["sk_rift_wedge", "sk_mica_armor", "sk_thunder_salt", "sk_mist_flask", "sk_dual_chamber_needle"],
	"aether_5": ["sk_soul_needle", "sk_spirit_gel", "sk_renewal_flask", "sk_dual_chamber_needle", "sk_tuning_fork"],
	"aether_41": ["sk_soul_needle", "sk_spirit_gel", "sk_renewal_flask", "sk_tuning_fork", "sk_copper_stamp"],
	"aether_32": ["sk_renewal_flask", "sk_dew_tonic", "sk_pulse_bandage", "sk_wind_boots", "sk_mica_armor"],
	"aether_311": ["sk_soul_needle", "sk_renewal_flask", "sk_tuning_fork", "sk_mist_flask", "sk_mica_armor"],
	"aether_221": ["sk_soul_needle", "sk_dual_chamber_needle", "sk_mist_flask", "sk_wash_bottle", "sk_mica_armor"],
	"aether_2111": ["sk_soul_needle", "sk_renewal_flask", "sk_roasting_sieve", "sk_mercury_ring", "sk_crystal_growth"],
}
const DUMMY := preload("res://scripts/skill_test_dummy.gd")
const ABILITIES := preload("res://data/alchemy_abilities/alchemy_ability_data.gd")
const RUNE_CATALOG := preload("res://scripts/alchemy/workshop_catalog.gd")
const PURSUER_ART := preload("res://art/field_fauna/radish/move.png")
const RUNE_EXAMPLES := {
	"burst": ["sk_thunder_salt"], "bounce": ["sk_spirit_gel"], "pierce": ["sk_soul_needle"],
	"split": ["sk_copper_stamp"],
	"echo": ["sk_brittle_mark", "sk_thunder_salt"],
	"reversal": ["sk_magnesium_ribbon"], "reserve": ["sk_mica_armor"],
}
const TEST_SPAWN := Vector2(540.0, 410.0)
const DUMMY_OFFSETS := [
	Vector2(114.0, -6.0), Vector2(176.0, -51.0), Vector2(158.0, 53.0),
	Vector2(236.0, -12.0), Vector2(236.0, 62.0), Vector2(292.0, 25.0),
]

const FAMILY_PRESETS := {
	SKILLS.ATTRIBUTE_STARFIRE: &"sk_thunder_salt",
	SKILLS.ATTRIBUTE_AETHER: &"sk_spirit_gel",
	SKILLS.ATTRIBUTE_TIDE: &"sk_mithril_drop",
	SKILLS.ATTRIBUTE_CRYSTAL_CORE: &"sk_crystal_growth",
}

@export var start_in_legacy_demo := false

var family_preset := ""
var test_dummy_count := 3
var test_basic_attack := false
var _temporary_layout := false
var _pressure_demo_left := -1.0
var _demo_extra_hits := 0
var _panel: PANEL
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


class StarfirePreview:
	const FX := preload("res://scripts/family_trait_vfx.gd")
	const FLAME := preload("res://art/vfx/eleven/sheets/star_wick.png")
	const BLAST := preload("res://art/vfx/v2/px_blast_flask/grenade_blast_24f.png")

	static func oil(target: Node2D) -> void:
		var mark := FX._attached(target, &"TraitOil", FLAME, Vector2(0, -50), 0.65, -1.0)
		mark.hframes = 6
		mark.vframes = 4

	static func furnace(target: Node2D) -> void:
		# The ground fire marks the hit radius. The flash starts at the target's chest.
		FX.furnace(target)
		var flash := FX._burst(target, BLAST, FX.DATA.STARFIRE_MARK_RADIUS / 70.0, 0.70)
		flash.hframes = 6
		flash.vframes = 4
		# The ground pivot in each 300 x 200 PixelFX frame is (150, 170).
		flash.height = 22.0 + 70.0 * flash.scale.y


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
	test_skills().quality_skill_started.connect(_on_quality_skill_started)
	test_skills().max_skill_slots = SKILLS.ROWS.size()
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
	_panel = PANEL.new()
	_panel.name = "SkillTestPanel"
	$Interface.add_child(_panel)
	_panel.setup(self)
	_build_panel = BUILD_TEST_PANEL.new()
	_build_panel.name = "QualitySkillTestControls"
	$Interface.add_child(_build_panel)
	_build_panel.setup(self)
	startup_complete = true
	if start_in_legacy_demo:
		_build_panel.hide()
	else:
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
	update_camera(delta)
	hurt_cooldown = maxf(0.0, hurt_cooldown - delta)
	var context := skill_action_context()
	context.frame_delta = delta
	independent_field.pre_actor_tick(player.position, enemies, context)
	advance_basic_projectiles(delta)
	advance_fallback_skill_visuals(delta)
	advance_webs(delta)
	if quality_battle:
		_update_loot(delta)
		for sleeper in _reviving.duplicate():
			sleeper.delay -= delta
			if sleeper.delay <= 0:
				var target: Dictionary = sleeper.target
				target.hp = target.max_hp
				target.body.show()
				enemies.append(target)
				_reviving.erase(sleeper)
	_advance_test_pursuit(delta)
	for dummy in enemies:
		if _temporary_layout and dummy.body is FIELD_ENEMY and not _test_pursuers.has(dummy):
			var body: FIELD_ENEMY = dummy.body
			if body.hurt_left > 0.0:
				body.hurt_left = maxf(0.0, body.hurt_left - delta)
				body.update_art()
		FAMILY_HITS.advance(dummy, delta)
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
	if is_instance_valid(_panel) and event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_TAB:
		if is_instance_valid(_build_panel) and _build_panel.visible:
			_build_panel.toggle_panel()
		else:
			_panel.toggle_panel()
		get_viewport().set_input_as_handled()
	elif quality_battle and event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_F5:
		_build_panel.apply_draft()
		get_viewport().set_input_as_handled()


func _unhandled_input(event: InputEvent) -> void:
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
		build_hits += 1
		build_damage += dealt
		if not _trial_host.is_empty() and _trial_round < 2 and _trial_hits.size() < 64:
			_trial_hits.append("%.2f" % dealt + ("!" if critical else ""))
	var preview_proc: bool = not family_preset.is_empty() and cast.get("attribute") == family_preset
	if not entry.get("_qr_side",false):
		FAMILY_HITS.resolve(self, entry, cast, dealt, preview_proc, StarfirePreview)
	var killed := float(entry.hp) <= 0.0
	if not entry.get("_qr_side",false):
		resonance_hit_receipt(entry,cast,hp_before,uncapped,dealt)
	if killed:
		FAMILY_HITS.on_death(self, entry, StarfirePreview)
		if quality_battle and entry.body is DUMMY:
			build_dummy_kills += 1
			enemies.erase(entry)
			entry.body.hide()
			_reviving.append({"target":entry, "delay":5.0 if entry.get("chain_demo",false) else 0.55})
		else:
			entry.hp = entry.max_hp
	return dealt

func open_quality_test(base_runes := false) -> void:
	_panel.hide()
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

func close_quality_test() -> void:
	if _build_panel.practice.active:
		_build_panel.practice.leave()
	_trial_host = ""
	if quality_battle:
		quality_battle.cancel_windup()
		quality_battle.runes.clear_visuals()
	quality_battle = null
	test_skills().set_quality_run_state(null)
	test_skills().clear()
	test_skills().quality_mode = false
	test_skills().max_skill_slots = SKILLS.ROWS.size()
	alchemy_system.max_skill_slots = SKILLS.ROWS.size()
	reset_test_cooldowns()
	set_test_dummy_count(3)
	test_basic_attack = false
	_build_panel.hide()
	_panel.show()
	_panel._refresh()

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
	var seen := {}
	for id in ids:
		if not BUILD_SKILLS.ids().has(id) or seen.has(id):
			return false
		seen[id] = true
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
	set_test_rune(ABILITIES.ABILITY_INITIAL)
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
	skill_mobility.clear()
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
		for rune in ["kill_chain","trap","decoy","slowfield","store","overflow","gild","pierce","reversal","bounce","link","extract","gather","area_up","cast_range","shot_speed","follow","stride","control_time","zone_time","orbit","volley"]:
			if equipped.has(rune):
				setup_rune = rune
				break
	elif mode == "weak":
		setup_rune = "kill_chain"
	prepare_quality_example(host,setup_rune,mode == "auto",equipped)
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
	elif "film" in equipped or "retort" in equipped:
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

# Stage fixtures only. The equipped skill still owns its targets, clock and damage.
func prepare_quality_example(id: String, rune: String = "", resize_layout := true, draft: Dictionary = {}) -> void:
	if quality_battle == null or (id != "magic_bolt" and id not in quality_battle.active):
		return
	var fork_edges := rune == "area_up" and id == "sk_tuning_fork"
	if resize_layout and (rune in ["link","overflow","bounce","pierce","orbit","volley"] or id in ["sk_siphon_tube","sk_dual_chamber_needle"] or fork_edges) and test_dummy_count < 3:
		set_test_dummy_count(3)
	if resize_layout and rune == "kill_chain":
		_clear_test_pursuit()
		set_test_dummy_count(6)
		_temporary_layout = true
	if resize_layout and id == "sk_roasting_sieve" and test_dummy_count < 5:
		set_test_dummy_count(5)
	var offsets := [Vector2(72,0),Vector2(99,16),Vector2(108,-20),Vector2(142,18),Vector2(172,-20)]
	build_hint = ""
	match id:
		"sk_mist_flask":
			build_hint = "观察入雾后的移速，雾中不会跳出伤害数字。"
			if resize_layout and rune in ["","zone_time","control_time"]:
				_clear_test_pursuit()
				_start_test_pursuit(player.position,24.0)
				_pursuit_left = 6.0
		"sk_flow_baffle":
			build_hint = "观察水泡困敌、漂浮和破裂时的单次伤害。"
			# Use the same positions for the bare comparison. Leave enough space
			# after the pull to distinguish the smaller, control-only bubbles.
			if resize_layout and (rune == "spread" or draft.has("spread")) and rune in ["","spread","control_time","cast_range"]:
				var pull_level := int(draft.get("pull", quality_battle.runes.rank(id, "pull")))
				var spacing := 112.0 if pull_level == 0 else (3.0 + 0.5 * pull_level) * SKILLS.UNIT - 8.0
				for i in 4:
					var axis := Vector2(0.6 if i < 2 else -0.6, -0.8 if i % 2 == 0 else 0.8)
					offsets[i+1] = offsets[0] + axis * spacing
				build_hint = "大泡泡破裂时造成伤害，扩散出的小泡泡只困住旁边的敌人。"
		"sk_wash_bottle":
			build_hint = "观察直击后的下甩，鞭梢会晚于鞭身扫过。"
		"sk_fire_oil":
			offsets[0] = Vector2(25,0)
			build_hint = "沿木桩移动，观察连续的火焰足迹。"
		"sk_roasting_sieve":
			offsets = [Vector2(65,30),Vector2(129,-42),Vector2(220,20),Vector2(290,-55),Vector2(340,40)]
			build_hint = "火星从命中点跳向 3 格内下一名敌人，落单时原地回弹，最多打四次。"
		"sk_carbon_paper":
			offsets = [Vector2(69,0),Vector2(126,33),Vector2(185,-53),Vector2(223,64),Vector2(258,-26)]
			build_hint = "观察喷火管由近及远横向张开的火舌。"
		"sk_ember_flail":
			offsets = [Vector2(92,0),Vector2(-91,2),Vector2(0,92),Vector2(0,-90),Vector2(64,65)]
		"sk_siphon_tube":
			offsets = [Vector2(85,-34),Vector2(88,36),Vector2(205,2),Vector2(217,-47),Vector2(240,39)]
		"sk_dual_chamber_needle":
			offsets = [Vector2(246,0),Vector2(157,-32),Vector2(88,31),Vector2(198,78),Vector2(114,-91)]
			build_hint = "药针先打最远的木桩。移动角色改变回流路线，药流回身时自动回血。"
		"sk_wind_boots":
			build_hint = "朝空地方向闪避，观察加长的滑行。"
		"sk_return_wind_powder":
			build_hint = "先闪避一次，再在返风窗口内闪避。"
		"sk_feather_draught", "sk_dew_tonic":
			build_hint = "在木桩旁持续行走，观察角色增益。"
	match rune:
		"quick":
			build_hint = "站在原地，观察同一时间内的施放次数。"
		"cast_range":
			if id == "sk_thunder_salt":
				var base_reach := float(BUILD_SKILLS.TUNING[id].range_units) * SKILLS.UNIT
				for i in offsets.size():
					offsets[i] = Vector2.RIGHT.rotated(0.14 * (i - 2)) * base_reach * 1.05
				build_hint = "木桩在闪电瓶原射程的 105% 处。站在原地即可测试新增射程。"
			else:
				build_hint = "远离木桩并比较装备前后的最远出手位置。"
		"zone_time":
			build_hint += " 观察同一轮场地从出现到消退的时间，以及额外生效的次数。"
		"shot_speed":
			if id == "sk_dual_chamber_needle":
				for i in offsets.size():
					offsets[i] = Vector2(180 + i * 24,0)
			build_hint += " 比较药弹从出手到命中目标木桩的时间。"
		"heal_up":
			build_hint += " 已预留缺失生命，可比较同一次治疗前后的生命数值。"
		"push_distance":
			build_hint += " 观察木桩被推开或拉近后最终停下的位置。"
		"control_time":
			build_hint += " 观察冻结、夹持或减速从命中到结束的时间。"
		"area_up":
			if id == "sk_dual_chamber_needle":
				offsets[1].y = -50
				offsets[2].y = 56
				build_hint = "观察回流。一级扩域能扫到上方木桩，三级还能扫到下方木桩。"
			elif fork_edges:
				var radius := float(BUILD_SKILLS.TUNING[id].radius_units) * SKILLS.UNIT
				offsets[1] = offsets[0] + Vector2.DOWN * radius * 1.12
				offsets[2] = offsets[0] + Vector2.UP * radius * 1.65
				offsets[3] = Vector2(225,50)
				offsets[4] = Vector2(225,-50)
				build_hint = "音叉敲在中间木桩。观察上下两根木桩从哪一级开始被声波击中。"
			else:
				build_hint += " 比较实际覆盖边缘，注意哪些相邻木桩开始受到影响。"
		"damage_up":
			build_hint += " 比较同技能命中木桩时的伤害数值。"
		"orbit":
			var q = quality_battle.runes
			var orbit_level := maxi(1, int(draft.get("orbit", q.rank(id, "orbit"))))
			var copies := 0 if draft.has("focus") else int(draft.get("split", q.split_count(id, 0)))
			var radius: float = q.paths.orbit_radius(orbit_level, 1 + copies)
			var axis: Vector2 = q.paths.orbit_back(q).rotated(PI * 0.5)
			# Keep all four split targets in basic attack range even on the widest orbit.
			var first := minf(radius, BASIC_BOLT_REACH - 4.0) if id == "magic_bolt" else radius
			offsets = [axis * first, axis.rotated(PI / 3.0) * (first + 3.0),
				axis * (radius + 72.0), axis.rotated(-0.5) * (radius + 64.0), axis.rotated(0.5) * (radius + 64.0)]
			if copies > 0:
				offsets[2] = -axis * (first + 1.0)
				offsets[3] = -axis.rotated(-PI / 3.0) * (first + 2.0)
			build_hint = "投射物从身后出发。只装环绕时，命中第一根木桩就消失。出手后走开，可看它落空后绕满圈数消失。"
		"volley":
			if id in ["sk_carbon_paper","sk_magnesium_ribbon"]:
				# Leave a gap wider than the jet's 64° search window. Otherwise
				# it turns towards the examples meant only for the side lanes.
				var tier := maxi(1,int(draft.get("volley",quality_battle.runes.rank(id,"volley"))))
				var outer := Vector2.RIGHT.rotated(deg_to_rad([0,66,72,87][tier]))*142.0
				offsets = [Vector2(68,0),Vector2(126,0),Vector2(184,0),outer,Vector2(outer.x,-outer.y)]
				build_hint = "中间是原本的攻击范围，留意两侧的木桩。"
			else:
				# The dual needle aims at the farthest target. Keep both wings inside basic attack range.
				var center := 216.0 if id == "sk_dual_chamber_needle" else 84.0
				offsets = [Vector2(center,0),Vector2(124,50),Vector2(124,-50),Vector2(106,91),Vector2(106,-91)]
				build_hint = "观察中间木桩和两侧木桩的受击次数。"
		"pierce","reversal":
			offsets = [Vector2(65,0),Vector2(127,0),Vector2(192,0),Vector2(228,0),Vector2(255,0)]
		"bounce":
			offsets = [Vector2(75,-6),Vector2(141,44),Vector2(205,15),Vector2(258,-24),Vector2(302,22)]
		"trap":
			_clear_test_pursuit()
			_start_test_pursuit(player.position, 30.0)
			_pursuit_left = 16.0
			build_hint = "原地稍候，观察脚下的伏印。追兵踩入后，伏印会引发技能。"
		"gather","extract":
			_clear_quality_pickups()
			for i in 3:
				add_pickup(player.position + Vector2(95 + 18 * i, 28),1)
			build_hint = "靠近经验球拾取，观察经验与宿主技能冷却。"
		"stride","follow":
			build_hint += " 沿木桩移动，观察技能冷却或药区位置。"
		"slowfield","decoy":
			build_hint += " 追兵将向角色靠近。"
			if rune == "decoy":
				build_hint += "触发移动类宿主后，观察敌人的转向。"
			_clear_test_pursuit()
			_start_test_pursuit(player.position)
			_pursuit_left = 16.0
			if rune == "slowfield":
				fire_web(actors.to_global(player.position + Vector2(200, 0)), Vector2.LEFT)
		"link":
			offsets = [Vector2(74,-40),Vector2(94,70),Vector2(208,-12),Vector2(241,62),Vector2(260,-62)]
			build_hint = "两根木桩之间会出现连线。单独打中一端，沿线亮起的脉冲会指向另一端。"
		"film":
			build_hint = "观察角色身上的薄膜，演示攻击击中时会闪亮一次。"
		"pin":
			build_hint = "观察被推开的木桩，钉痕会留在它停下的位置。"
		"focus":
			build_hint = "观察原本分散的攻击收向同一根木桩，以及哪根木桩实际掉血。"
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
			build_hint = "低血木桩分散在身边。击杀后再施放，含首次最多 4／5／6 次。用闪电瓶可逐次观察。"
		"gild","overflow":
			if not enemies.is_empty():
				enemies[0].hp = 5.0
			if rune == "overflow":
				build_hint = "击杀低血木桩时，观察余伤飞向哪一根邻近木桩。"
	for i in mini(test_dummy_count, mini(enemies.size(), offsets.size())):
		enemies[i].anchored = false
		enemies[i].body.position = player.position + offsets[i]
	var active: Array = quality_battle.active
	for host in ["sk_pulse_bandage","sk_renewal_flask","sk_dual_chamber_needle","sk_vital_scales","sk_dew_tonic"]:
		if host in active:
			hp = minf(hp, MAX_HP * 0.5)
			break
	if "sk_mica_armor" in active or rune == "film":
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
	elif family == "star" and not enemies.is_empty():
		# Survives its first salt hit with a visible mark, dies on a subsequent hit.
		enemies[0].max_hp = 20.0
		enemies[0].hp = enemies[0].max_hp
		if enemies.size() > 1:
			enemies[1].body.position = enemies[0].body.position + Vector2(33, 18)
	elif family in ["crystal", "tide"]:
		_clear_test_pursuit()
		# Let the first real hit land on a walking pursuer so the slow or repulse is visible.
		for i in enemies.size():
			enemies[i].body.position = player.position + Vector2(330 + i * 30, 20 * (i % 2))
		_start_test_pursuit(player.position)
		_pursuit_left = INF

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
	_clear_test_pursuit()
	_start_test_pursuit(player.position)
	_pursuit_left = 30.0


func test_skills() -> SkillManager:
	return alchemy_system.skills


func toggle_test_skill(id: StringName) -> void:
	var skills := test_skills()
	var runtime := skills.runtime_for(id)
	if runtime != null:
		skills.runtimes.erase(runtime)
	elif not skills.add_skill(id):
		return
	reset_test_cooldowns()


func set_test_skill_level(id: StringName, rank: int) -> void:
	if test_skills().quality_mode:
		return
	var runtime := test_skills().runtime_for(id)
	if runtime != null:
		runtime.level = clampi(rank, 1, 5)
		reset_test_cooldowns()


func equip_test_combo(id: StringName) -> void:
	var recipe := SKILLS.combo_by_id(id)
	if recipe.is_empty():
		return
	var skills := test_skills()
	var levels := {}
	for runtime in skills.runtimes:
		levels[runtime.skill_id] = runtime.level
	skills.runtimes.clear()
	for id_value: String in recipe.parents:
		var parent_id := StringName(id_value)
		if skills.add_skill(parent_id):
			skills.runtime_for(parent_id).level = int(levels.get(parent_id, 1))
	reset_test_cooldowns()


func clear_test_skills() -> void:
	test_skills().runtimes.clear()
	reset_test_cooldowns()


func apply_family_preset(attribute: String) -> void:
	if not attribute.is_empty() and not FAMILY_PRESETS.has(attribute):
		return
	test_skills().runtimes.clear()
	set_test_rune(ABILITIES.ABILITY_INITIAL)
	set_test_dummy_count(3 if attribute in ["", SKILLS.ATTRIBUTE_STARFIRE] else 1)
	alchemy_system.synergies.clear()
	player.position = TEST_SPAWN
	test_basic_attack = false
	hp = MAX_HP * 0.5 if attribute == SKILLS.ATTRIBUTE_AETHER else MAX_HP
	hurt_cooldown = 0.0
	family_preset = attribute
	if attribute.is_empty():
		return
	test_skills().add_skill(FAMILY_PRESETS[attribute])
	match attribute:
		SKILLS.ATTRIBUTE_STARFIRE:
			enemies[0].hp = 80.0
			enemies[0].max_hp = enemies[0].hp
			enemies[1].body.position = enemies[0].body.position + Vector2(42, 32)
			enemies[2].body.position = TEST_SPAWN + Vector2(230, 30)
		SKILLS.ATTRIBUTE_TIDE, SKILLS.ATTRIBUTE_CRYSTAL_CORE:
			enemies[0].body.position = TEST_SPAWN + Vector2(330, 0)
			_start_test_pursuit(TEST_SPAWN)
			_pursuit_left = INF


func skill_action_context() -> Dictionary:
	var context := super.skill_action_context()
	if family_preset == SKILLS.ATTRIBUTE_CRYSTAL_CORE:
		context.force_crystal_proc = true
	return context


func reset_test_cooldowns() -> void:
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
	if _temporary_layout:
		_temporary_layout = false
		_spawn_practice_dummies()
	var skills := test_skills()
	for runtime in skills.runtimes:
		runtime.cooldown_left = 0.0
		runtime.cooldown_total = 0.0
	skills.chain_cooldowns.clear()
	player.cooldown = 0.0
	until_attack = 0.0
	for dummy in enemies:
		if dummy.erase("family_fire_mark"):
			FAMILY_HITS.VFX.clear_oil(dummy.body)
		FAMILY_HITS.clear_tide(dummy)
		dummy.freeze_left = 0.0
		dummy.root_left = 0.0
		dummy.slow_left = 0.0
		dummy.slow_factor = 1.0
		dummy.windup = {}


func set_test_rune(key: String) -> void:
	var item := RUNE_CATALOG.item(key)
	if key != ABILITIES.ABILITY_INITIAL and ABILITIES.by_id(item.get("base", "")).is_empty():
		return
	reset_test_cooldowns()
	workshop_combat.equip(key)
	workshop_combat.update_modifiers(test_skills())
	alchemy_system.ability_id = String(test_skills().ability_id)

func set_test_split(enabled: bool) -> void:
	set_test_rune(ABILITIES.ABILITY_SPLIT if enabled else ABILITIES.ABILITY_INITIAL)

func prepare_rune_example() -> void:
	var rune := String(test_skills().ability_id)
	if not RUNE_EXAMPLES.has(rune):
		return
	player.position = TEST_SPAWN
	test_basic_attack = false
	set_test_dummy_count(5 if rune in ["burst", "bounce", "split"] else 3)
	clear_test_skills()
	_temporary_layout = true
	for skill_id: String in RUNE_EXAMPLES[rune]:
		test_skills().add_skill(skill_id)
	var offsets := [Vector2(100, 0), Vector2(137, 8), Vector2(200, 0)]
	match rune:
		"burst":
			offsets = [Vector2(85, 0), Vector2(157, 0), Vector2(171, 18), Vector2(182, -28), Vector2(198, 0)]
		"bounce":
			offsets = [Vector2(85, -6), Vector2(148, 64), Vector2(232, 45), Vector2(290, -18), Vector2(450, -18)]
		"pierce":
			offsets = [Vector2(72, 0), Vector2(139, 0), Vector2(161, 64)]
		"split":
			offsets = [Vector2(90, 0), Vector2(0, -128), Vector2(25, 144), Vector2(-150, 0), Vector2(210, 5)]
		"echo":
			# Give the player time to see the mark before demonstrating its consumption.
			offsets = [Vector2(95, 0), Vector2(141, 10), Vector2(235, 60)]
			test_skills().runtime_for(&"sk_thunder_salt").cooldown_left = 2.0
		"reversal":
			offsets = [Vector2(75, 0), Vector2(120, 0), Vector2(160, 0)]
		"reserve":
			if hp <= 54.0:
				hp = MAX_HP
			hurt_cooldown = 0.0
			_pressure_demo_left = 1.0
			_demo_extra_hits = 2
	for i in enemies.size():
		enemies[i].body.position = TEST_SPAWN + offsets[i]


func set_test_basic_attack(enabled: bool) -> void:
	test_basic_attack = enabled
	reset_test_cooldowns()


func set_test_dummy_count(count: int) -> void:
	if count not in [1, 3, 5, 6]:
		return
	_temporary_layout = false
	reset_test_cooldowns()
	test_dummy_count = count
	_spawn_practice_dummies()

func _spawn_practice_dummies() -> void:
	for sleeper in _reviving:
		sleeper.target.body.queue_free()
	_reviving.clear()
	for entry in enemies:
		entry.body.queue_free()
	enemies.clear()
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

func prepare_test_condition(id: StringName) -> void:
	if PANEL.BASE_EXAMPLES.has(id) and test_skills().has_skill(id):
		_prepare_family_dummies()
		return
	if id == &"sk_mica_armor" and test_skills().mica_layers() > 0:
		if hp <= 20.0:
			hp = MAX_HP
		hurt_cooldown = 0.0
		var enemy := test_skills().nearest_enemy(player.position, 3.2 * SKILLS.UNIT, enemies)
		hurt(20.0, Vector2.ZERO, enemy.get("body"))
		return
	if not SKILLS.combo_by_id(id).is_empty() and test_skills().unlocked_chains().any(
			func(recipe: Dictionary) -> bool: return recipe.id == id):
		reset_test_cooldowns()
		var target: Dictionary = test_skills().nearest_enemy(player.position, 3.2 * SKILLS.UNIT, enemies)
		var at: Vector2 = player.position
		match id:
			&"combo_tilting_slab":
				_prepare_family_dummies()
			&"combo_moth_lamp", &"combo_hot_rivet", &"combo_polarizer", &"combo_crystal_rollers", &"combo_copy_film", &"combo_distilling_scales":
				_prepare_recipe_example(id)
			&"combo_thunder_coat":
				if hp < 35.0:
					hp = 60.0
				hurt_cooldown = 0.0
				var source := target.get("body") as Node2D
				hurt(20.0, Vector2.ZERO, source)
			&"combo_tide_mirror":
				var origin := at + Vector2.RIGHT * 2.5 * SKILLS.UNIT
				fire_web(actors.to_global(origin), Vector2.LEFT)
			&"combo_rewind_anchor":
				_start_test_pursuit(at)
			&"combo_crystal_wall":
				set_test_dummy_count(5)
				var offsets := [Vector2(140,-12), Vector2(145,0), Vector2(145,12), Vector2(-140,-10), Vector2(-140,10)]
				for i in offsets.size():
					enemies[i].body.position = at + offsets[i]
			&"combo_cleanser":
				var center: Vector2 = at + player.direction * SKILLS.UNIT
				fire_web(actors.to_global(center), Vector2.ZERO, FIELD_ENEMY.Kind.MUSHROOM)
			&"combo_opening_counter":
				if not target.is_empty() and at.distance_to(target.body.position) <= 1.80 * SKILLS.UNIT:
					var toward: Vector2 = (target.body.position as Vector2).direction_to(at)
					target.windup = {"token": 1, "aim": toward, "remaining": 1.05, "interruptible": false}
			&"combo_dew_pickup":
				if hp >= MAX_HP:
					hp = MAX_HP * 0.5
				var point: Vector2 = target.body.position if not target.is_empty() else at + Vector2.RIGHT * SKILLS.UNIT
				independent_field.notify_kill(point, skill_action_context())

func _prepare_family_dummies() -> void:
	set_test_dummy_count(3)
	_temporary_layout = true
	player.position = TEST_SPAWN
	test_basic_attack = false
	var offsets := [Vector2(48, 0), Vector2(61, 15), Vector2(57, -15)]
	for i in enemies.size():
		enemies[i].anchored = false
		enemies[i].body.position = TEST_SPAWN + offsets[i]

func _prepare_recipe_example(id: StringName) -> void:
	set_test_dummy_count(5 if id == &"combo_hot_rivet" else 3)
	_temporary_layout = true
	player.position = TEST_SPAWN
	test_basic_attack = false
	var offsets: Array[Vector2] = []
	match id:
		&"combo_moth_lamp":
			offsets = [Vector2(88, 0), Vector2(148, 72), Vector2(225, 44)]
		&"combo_hot_rivet":
			offsets = [Vector2(110, 0), Vector2(220, -49), Vector2(220, 0), Vector2(220, 49), Vector2(62, 120)]
			if test_skills().has_rune(&"bounce"):
				offsets[4] = Vector2(214, -116)
		&"combo_polarizer":
			offsets = [Vector2(70, -32), Vector2(150, 0), Vector2(156, 15)]
			enemies[1].elite = true
		&"combo_crystal_rollers":
			offsets = [Vector2(79, 0), Vector2(139, 22), Vector2(201, 31)]
		&"combo_copy_film":
			offsets = [Vector2(94, -47), Vector2(94, 47), Vector2(237, 60)]
			enemies[0].anchored = false
			enemies[1].anchored = false
		&"combo_distilling_scales":
			offsets = [Vector2(96, 0), Vector2(143, 0), Vector2(108, 76)]
			if hp <= 18.0:
				hp = MAX_HP
			hurt_cooldown = 0.0
			_pressure_demo_left = 1.0
	for index in offsets.size():
		enemies[index].body.position = TEST_SPAWN + offsets[index]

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
		if float(entry.get("root_left", 0.0)) <= 0.0 and float(entry.get("freeze_left", 0.0)) <= 0.0 and not crystal_recipes.holds(entry) and not independent_field.is_rewinding(entry) and body.position.distance_squared_to(destination) > stop_distance * stop_distance:
			var speed_scale: float = FAMILY_HITS.walk_scale(entry)
			if quality_battle:
				speed_scale = minf(speed_scale,quality_battle.runes.enemy_speed_scale(entry,speed_scale))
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

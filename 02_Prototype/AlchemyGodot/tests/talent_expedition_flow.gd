extends SceneTree
## Exercises purchased stars across the production menu, Wilds field, boss and village.
const PROFILE := preload("res://scripts/run/profile_store.gd")
const SERVICE := preload("res://scripts/talents/talent_service.gd")
const SHOP := preload("res://scripts/alchemy/workshop_talents.gd")
const HEROES := ["sk_fireball", "sk_soul_needle"]
var failures: Array[String] = []
var checks := 0

func _initialize() -> void:
	run.call_deferred()

func check(value: bool, label_text: String) -> void:
	checks += 1
	if not value:
		failures.append(label_text)
		push_error(label_text)

func run() -> void:
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--star-save=") or argument.begins_with("--star-resume="):
			var slot := argument.get_slice("=", 1)
			if not slot.is_valid_int():
				quit(1)
				return
			await run_restart("user://star_restart_" + slot + ".cfg", argument.begins_with("--star-resume="))
			return
	var path := "user://talent_expedition_%d.cfg" % Time.get_ticks_usec()
	var cfg := ConfigFile.new()
	var p := PROFILE.new()
	p.setup(cfg, path)
	cfg.set_value("village", "coins", 1588)
	cfg.set_value("quality_skills", "stock", {HEROES[0]:1, HEROES[1]:1})
	p.material_inventory["fire_powder"] = 8
	check(p.set_quality_loadout(HEROES), "two skills saved")
	var menu = load("res://scenes/menu.tscn").instantiate()
	menu.save_path = path
	root.add_child(menu)
	current_scene = menu
	check(await menu.enter_village(), "menu opens village")
	var town = current_scene
	check(not town.has_node("Interface/DashStamina"), "village has no stamina meter")
	var stars = town.talent_service
	for id in SERVICE.CHART.NODES:
		if id == "root":
			continue
		var info: Dictionary = stars.node_info(id)
		if info.rank == 0:
			check(stars.purchase_route(id, stars.cheapest_route(id)) == SERVICE.STATUS_PURCHASED, "purchase route to "+id)
		for rank in range(1, info.max_rank):
			check(stars.purchase(id, rank) == SERVICE.STATUS_PURCHASED, "upgrade "+id)
	check(stars.gold() == 14, "full tree costs exactly 1574")
	var data := SHOP.state(town.profile_store)
	data.charged = true
	data.samples = {HEROES[1]:1}
	data.personal = {HEROES[1]:1}
	data.incubator = {"id":HEROES[1], "kills":29}
	SHOP.put(town.profile_store, data)
	town.save.set_value(SHOP.SECTION, "draft", {"fixed_host":HEROES[0], "fixed_rune":"split",
		"elite_material":"dew", "compass":true})
	check(town.profile_store.save_profile(), "departure fixture saved to isolated profile")
	town.on_entry_confirmed(&"greyford_wilds", [])
	var field = current_scene
	if field == town:
		check(false, "village commits Wilds entry")
		finish_test()
		return
	var runes = field.quality_battle.runes
	check(field.profile_store.material_count("fire_powder") == 0 and field.quality_battle.planned == HEROES, "entry commits both four-material options")
	check(field.hp == field.max_health() and is_equal_approx(field.player.talent_walk_scale, 1.10), "full starting HP and walking speed")
	var recharge: float = field.player.dash_recovery
	check(field.has_node("Interface/DashStamina") and recharge > 0.0 and recharge < 0.65, "expedition restores stamina and talent recharge")
	field.player._spend_dash_stamina()
	field.player._advance_dash_stamina(recharge * 0.5)
	check(not field.player.has_dash_charge() and is_equal_approx(field.player.dash_slot_fill(0), 0.5), "charge recovers at the talent-adjusted rate")
	field.player._advance_dash_stamina(recharge * 0.5)
	check(field.player.has_dash_charge(), "battle charge can be used again")
	check(runes.pending_count() == 1 and "split" in runes.current_offers(), "one guaranteed opening reward")
	var host: Dictionary = runes.targets("split")[0]
	check(runes.claim(runes.queue[0].id, "split", host.host, host.slot, host.old), "claim fixed card")
	field.xp = field.xp_needed()
	field._physics_process(0.016)
	check(field.level == 2 and runes.pending_count() == 0, "Lv2 unlock without duplicate offer")
	field.set_physics_process(false)
	var xp_start: int = field.xp
	for n in 10:
		field.add_pickup(field.player.position, 1)
	field._update_loot(0.016)
	check(field.xp == xp_start + 13, "ten collected experience orbs gain 30 percent")
	field.player.dodge = 0.1
	field.web_shots.append({"position":field.player.global_position, "direction":Vector2.RIGHT,
		"remaining":1.0, "water":false})
	field._reflect_enemy_shots(0.016)
	check(field.web_shots.is_empty(), "dash destroys a real field projectile")
	field.player.dodge = 0.0
	field.hurt_cooldown = 0.0
	field.hurt(10000.0)
	check(field.talent_run.revived and not field.ended and field.hp == ceilf(field.max_health() * 0.30), "first lethal blow intercepted after mitigation")
	check(not field.hurt(10000.0), "successive hit in protection window has no effect")
	var runtime = field.world_events
	var eligible: Array = runtime.registered_sites()
	var found := false
	for site in eligible:
		field.player.position = site.position
		# A rendered field checks visibility through its camera. Teleport the
		# camera in the same test step so the new location is on screen.
		if is_instance_valid(field.hd_view):
			field.hd_view.world_view.update_view(0.0)
		runtime.tick(0.0)
		if runtime.state == runtime.State.OFFERED and runtime.interaction_offer().get("id", "") == "event_open" and runtime.interact():
			found = true
			break
	check(found, "a real optional Wilds event is discovered and activated")
	if found:
		var key: String = runtime.talent_site_key()
		var count_before: int = runes.instances.size()
		check(not field.talent_site_caption(key).is_empty(), "discovered event advertises actual rune")
		runtime.finish(true)
		field.talent_complete_site(key)
		check(runes.instances.size() == count_before + 1 and field.talent_run.compass_claim == key, "event bonus granted once, independent of normal payout")
	var row = field.enemy_config.pick_row(field.level, 0.1)
	for n in 3:
		var foe: Dictionary = field.add_enemy_at(row, field.player.position + Vector2(55 + n*4,0), 1.0, true)
		foe.elite = true
		foe.expedition_elite = true
		field.damage_enemy(foe, 99999.0)
	check(field.talent_run.elite_drops == 2 and field.material_drops.filter(func(drop): return ":elite:" in str(drop.get("quality_source",""))).size() == 2, "only two additional physical elite drops")
	var gate := {}
	for x in range(7, 16):
		var key := Vector2i(x, 0)
		field._load_chunk(key)
		if field.boss_gates.has(key):
			gate = field.boss_gates[key]
			break
	if gate.is_empty():
		check(false, "actual Wilds boss gate exists")
		finish_test()
		return
	field.player.position = gate.position
	check(field.use_gate(gate), "enters real boss arena")
	var boss = field.boss
	var entry: Dictionary = boss.entry
	var hud = field.get_node("Interface/CombatHUD")
	hud._process(0.016)
	var health = hud.get_node("Boss/Health")
	check(hud.get_node("Boss").visible and health.boss_meter and health.value==boss.max_hp, "in-place Wilds boss uses the same full bar")
	var skills = field.alchemy_system.skills
	for skill in HEROES:
		var runtime_skill = skills.runtime_for(skill)
		skills._begin_cast(runtime_skill)
		skills._hit(runtime_skill, entry, field.damage_brew_enemy, 0.1)
	check(field.basic_projectiles.filter(func(s): return s.get("talent_joint",false)).size() == 1, "two different carried skills cause one joint projectile")
	field.player.dodge = 0.1
	boss.shots.append({"point":field.player.position,"direction":Vector2.RIGHT,"life":1.0,"fade":-1.0})
	field._reflect_enemy_shots(0.016)
	check(boss.shots.is_empty(), "boss ordinary bullet also destroyed")
	field.player.dodge = 0.0
	var before := field.capture_run() as Dictionary
	check(before.talent_run.revived and before.talent_run.bounty and before.talent_run.elite_drops == 2, "checkpoint includes spent revive, bounty and elite counter")
	field.damage_enemy(entry, 999999.0)
	hud._process(0.016)
	check(not hud.get_node("Boss").visible,"in-place boss death clears the header before settlement")
	field.set_physics_process(true)
	for frame in 450:
		if field.ended:
			break
		await physics_frame
	check(field.run_rewards_saved and field.talent_run.boss_killed and field.victory_return_gate, "victory ceremony settles run")
	check(field.settle_run(), "second settlement accepted without doubling rewards")
	field.leave_run()
	for frame in 10:
		await physics_frame
	var returned = current_scene
	if returned == field:
		check(false, "victory exit reaches village")
	else:
		check(not returned.has_node("Interface/DashStamina") and returned.player.dash_recovery == 0.0,
			"returning from the boss restores free village dodges")
		var result := SHOP.state(returned.profile_store)
		check(result.get("incubator",{}).get("kills",0) == 30 and result.get("charged",false), "mature incubation and unseen furnace returned")
		check("试方赏金 +6 金" in result.get("return_notes",[]) and returned.talent_service.gold() >= 20, "bounty paid to village wallet")
	finish_test()

## Run the writer and reader in separate engine processes to test the on-disk checkpoint.
func run_restart(path: String, resume: bool) -> void:
	if not resume:
		var cfg := ConfigFile.new()
		var profile := PROFILE.new()
		profile.setup(cfg, path)
		cfg.set_value("village", "coins", 1668)
		check(profile.set_quality_loadout([]) and profile.save_profile(), "empty expedition profile")
	var menu = load("res://scenes/menu.tscn").instantiate()
	menu.save_path = path
	root.add_child(menu)
	current_scene = menu
	await menu.enter_village()
	var town = current_scene
	if not resume:
		var service = town.talent_service
		check(service.purchase_route("c5",service.cheapest_route("c5")) == SERVICE.STATUS_PURCHASED, "purchased c5 without c9")
	town.on_entry_confirmed(&"greyford_01", [])
	var field = current_scene
	if field == town:
		check(false, "real checkpoint entry")
		finish_test()
		return
	field.set_physics_process(false)
	var runes = field.quality_battle.runes
	check(runes.slots.magic_bolt.size() == 10 and not runes.has_talent("c9"), "ten actual slots without c9")
	if not resume:
		for next in range(2, 140):
			field.level = next
			field._sync_quality_skills(next)
			var key: String = runes.queue[0].id
			var acquired := false
			for rune in runes.current_offers():
				for target in runes.targets(rune):
					if target.old == "" and runes.claim(key,rune,target.host,target.slot,target.old):
						acquired = true
						break
				if acquired:
					break
			if not acquired:
				runes.decline(key)
			if not "" in runes.slots.magic_bolt:
				break
		field.hurt(100000.0)
		runes.priority_misses = 2
		field._save_quality_checkpoint()
		check(field.profile_store.save.get_value("quality_run", "active", {}).get("state",{}).get("talent_run",{}).get("revived",false), "saved spent revive")
	else:
		check(not field.incoming_run.is_empty() and field.talent_run.revived and field.hurt_cooldown >= 0.9, "restored spent revive and immunity")
		check(runes.priority_misses == 2, "two priority misses survive a process restart")
		field.hurt_cooldown = 0.0
	check(not "" in runes.slots.magic_bolt and runes.instances.size() == 10, "ten different rune instances and last equipment slot survive")
	if resume:
		field.hurt(100000.0)
		check(field.ended and field.hp == 0.0, "second lethal hit ends the resumed run")
	finish_test()

func finish_test() -> void:
	print("TALENT_EXPEDITION_FLOW checks=", checks, " failures=", failures)
	quit(0 if failures.is_empty() else 1)

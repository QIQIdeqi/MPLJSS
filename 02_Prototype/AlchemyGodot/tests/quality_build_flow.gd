extends SceneTree

const DRAFT_INPUT := preload("res://tests/support/rune_draft_fixture.gd")

const PROFILE := preload("res://scripts/run/profile_store.gd")
const REACTIONS := preload("res://scripts/run/quality_reactions.gd")
const TALENTS := preload("res://scripts/talents/talent_service.gd")
const VILLAGE := "res://scenes/levels/village_greyford.tscn"
const SPARE := "sk_firewall"
const BUILD := ["sk_fireball", "sk_soul_needle", "sk_ground_spike", "sk_mist_flask", "sk_blast_flask"]
var failures: Array[String] = []
var checks := 0

func _initialize() -> void:
	_run.call_deferred()

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures.append(label)
		push_error(label)

# Migration mode skips field._ready() disk I/O. Only reconnect this run's private
# save, including stages created by prepare_stage() and leave_run().
func _bind_test_profile(scene, path: String) -> void:
	if not scene.has_method("profile_path") or scene.save_path != path:
		return
	check(PROFILE.load_save(scene.save, path) == OK, "切场读入独立测试档 " + scene.scene_file_path)
	scene.ready.connect(func():
		if scene.profile_store != null:
			scene.profile_store.save_path = path
	, CONNECT_ONE_SHOT)

func _advance_opening_spawns(field) -> bool:
	# V5 schedules its first wave after arrival. Advance only the spawn system
	# so automatic attacks and resonance still start at zero in these checks.
	# The first replenishment now uses the viewport of the newly loaded map.
	field.update_camera(0.0)
	field.camera.force_update_scroll()
	for frame in 180:
		if not field.enemies.is_empty():
			break
		field._advance_ordinary_spawns(1.0 / 60.0)
	var ready: bool = not field.enemies.is_empty() and is_instance_valid(field.enemies[0].body) and field.enemies[0].hp > 0.0
	check(ready, "第一关进入区域后三秒内生成可交战的开场敌人")
	return ready

func _run() -> void:
	var path := "user://quality_flow_%d.cfg" % Time.get_ticks_usec()
	var file := ConfigFile.new()
	var profile := PROFILE.new()
	profile.setup(file, path)
	var stock := {SPARE:1}
	for id in BUILD:
		stock[id] = 1
	file.set_value("quality_skills", "stock", stock)
	check(profile.set_quality_loadout(BUILD), "保存本局五槽出战预设")
	check(profile.save_profile(), "独立档落盘")
	if OS.get_cmdline_user_args().has("--migration-test"):
		root.child_entered_tree.connect(_bind_test_profile.bind(path))
	var village: PackedScene = load(VILLAGE)
	var town = village.instantiate()
	town.save_path = path
	root.add_child(town)
	current_scene = town
	check(town.startup_complete, "正式村庄初始化")
	town.on_entry_confirmed(&"greyford_01", [])
	var field = current_scene
	if field == town or field.quality_battle == null:
		check(false, "村庄确认出战并进入正式第一关")
		_finish()
		return
	field.set_physics_process(false)
	var build = field.quality_battle
	var runes = build.runes
	check(field.profile_store.quality_skill_stock() == {SPARE:1} and not build.snapshot().has("levels"), "五份全部装入本局，仓库只留下未携带的一份")
	check(build.active == BUILD, "开局立即启用所带五招")
	check(field.alchemy_system.skills.runtimes.size() == BUILD.size(), "实装技能数与编成一致")
	var fifth = field.alchemy_system.skills.runtime_for(BUILD[4])
	if fifth == null or field.alchemy_system.skills.runtime_for(BUILD[0]) == null:
		check(false, "第一关需要首末槽技能，当前编成为 %s" % [build.active])
		_finish()
		return
	if not _advance_opening_spawns(field):
		_finish()
		return
	check(runes.pending_count() == 0, "开局无升级奖励")
	var actual_position: Vector2 = field.player.position
	field.player.position = actual_position + Vector2(10000, 10000)
	check(not field._quality_encounter_active(), "已加载但遥远的怪物不算近身交战")
	var idle_clock: float = build.elapsed
	build.advance(3.0, field._quality_encounter_active())
	check(is_equal_approx(build.elapsed, idle_clock + 3.0) and build.last.is_empty(), "远离敌人时照常积累共鸣")
	field.player.position = field.enemies[0].body.position
	check(field._quality_encounter_active(), "实际敌人进入交战距离")
	build.advance(3.0, field._quality_encounter_active())
	field.player.position = actual_position
	check(build.last.is_empty() and is_equal_approx(build.elapsed,6.0), "满编从一级起在赶路和交战中连续蓄能")
	var panel = field.quality_rune_panel
	var rune: String
	var target: Dictionary
	paused = true
	check(not field.open_rune_editor(BUILD[0]) and paused, "不会接管其他窗口的暂停")
	paused = false
	check(not field.open_rune_editor(SPARE) and not paused, "不能为本局未携带的技能打开改配")
	for next in range(2, 7):
		field.xp = field.xp_needed()
		field._physics_process(0.016)
		check(field.level == next, "从实际经验入口升到 %d 级" % next)
		check(build.active == BUILD and is_same(fifth,field.alchemy_system.skills.runtime_for(BUILD[4])), "等级 %d 升级不重建技能" % next)
		check(runes.pending_count() == 1, "等级 %d 恰好产生一份符文奖励" % next)
		field._physics_process(field.LEVEL_ALCHEMY_AUTO_DELAY)
		check(panel.visible and panel.mode == "reward" and panel.actor_level == next and paused and not field.level_feedback.is_active(), "升级后自动暂停，收起升级提示，打开第 %d 级选择" % next)
		panel._process(1.3)
		var offered: Array = runes.current_offers()
		if offered.size() != 3:
			check(false, "三项可落位的候选")
			_finish()
			return
		for card in offered:
			var actions: Array = runes.reward_actions(card)
			check(not actions.is_empty() and actions.all(func(a): return a.host in BUILD), "只给本局编队可用的候选 " + str(card))
		var key: String = runes.queue[0].id
		check(runes.reward_level(key) == next, "第 %d 级奖励属于本次升级" % next)
		check(not field.toggle_skill_alchemy() and not field.open_rune_editor(BUILD[0]) and paused, "奖励选择不重入、不跳过")
		_escape()
		check(paused and panel.visible and runes.current_offers() == offered, "Esc 不跳过待领选择，也不重抽")
		panel._select(offered[0])
		check(runes.has_pending() and not runes.receipts.has(key), "选中卡片只预览")
		if next == 2:
			rune = offered[0]
			target = runes.reward_actions(rune)[0]
			panel._target(target)
			panel._confirm()
			check(runes.rank(target.host, rune) == 1, "首次领取成功并绑定到所选宿主")
			check(not runes.claim(key, rune, target.host, target.slot, target.old), "重复点击不再发放")
		else:
			check(DRAFT_INPUT.equip(panel,true), "直接装入空孔")
		panel._process(1.3)
		check(runes.receipts.has(key) and not runes.has_pending() and not paused and not panel.visible, "领取第 %d 份后自动恢复战斗" % (next - 1))
	field._sync_quality_skills(6)
	check(not runes.has_pending() and runes.instances.size() == 5 and runes.reserve_ids().is_empty(), "连续五份奖励分别镶嵌，重复同步等级不重复发奖")
	check(not field.open_rune_editor("magic_bolt") and not paused, "有编队时魔法弹不能进入改配")
	check(field.open_rune_editor(target.host) and paused and panel.mode == "build" and panel.preferred == target.host, "已镶嵌技能可独立进入改配")
	check(panel.runes.rank(target.host, rune) == 1 and panel.runes.hosts == BUILD and not panel.runes.slots.has("magic_bolt"), "改配仅含真实编队与已绑定符文")
	panel.close()
	check(not paused, "关闭改配恢复战斗")
	check(field.alchemy_system.skills.runtimes.size() == BUILD.size(), "新版编成不额外释放旧组合技")
	var full: Dictionary = REACTIONS.preview(build.active)
	check(full.get("label") == "流焰变方" and REACTIONS.role(full).contains("副剂"), "星火数量最多，二带三单得到流焰变方")
	# Simulate a legacy save with four outstanding level rewards and an open picker.
	field.level = 10
	field._sync_quality_skills(10)
	field._physics_process(0.016)
	check(paused and panel.visible and runes.pending_count() == 4, "一次同步多级也只打开一层面板")
	var pending: Array = runes.current_offers()
	var priority_before: int = runes.priority_misses
	var tier_before: int = runes.queue[0].priority_step
	field.critical_hits.start(12017)
	field.roll_critical(10.0)
	var crit_before: Dictionary = field.critical_hits.capture()
	var handoff: Dictionary = field.capture_run()
	check(handoff.level_alchemy_pending, "三选一打开时中断也会保存待领取状态")
	handoff.level_alchemy_pending = false
	var first = field.alchemy_system.skills.runtime_for(BUILD[0])
	if first == null:
		check(false, "升级后首槽技能仍可用")
		_finish()
		return
	var base_damage: float = first.damage()
	check(not handoff.quality_battle.has("levels") and handoff.skills.all(func(saved): return not saved.has("level")), "新检查点不会写回永久等级")
	# Previous versions saved both the rank and rank-derived stats inside each runtime.
	handoff.quality_battle.levels = {BUILD[0]:5}
	for saved: Dictionary in handoff.skills:
		if saved.id == BUILD[0]:
			saved.level = 5
			saved.config.base_damage = base_damage * 10.0
	var arena = field.prepare_stage(&"greyford_01_boss", handoff)
	if arena == null or not is_instance_valid(arena.boss):
		check(false, "首领房准备完成")
		_finish()
		return
	field.publish_stage(arena)
	arena.set_physics_process(false)
	check(not paused and arena._level_alchemy_pending, "切场释放旧暂停，旧档的未领队列重新排入自动弹窗")
	arena.boss.preparation = 1.0
	check(not arena._maybe_open_level_alchemy(0.1) and not paused, "首领入场期间暂缓选卡")
	check(is_instance_valid(arena.boss) and arena.quality_battle.active == BUILD, "进入首领房保留五槽")
	var restored_runtime = arena.alchemy_system.skills.runtime_for(BUILD[0])
	check(restored_runtime != null and restored_runtime.level == 1 and is_equal_approx(restored_runtime.damage(), base_damage), "旧检查点的技能等级与强化伤害不会延续到本局")
	check(arena.quality_battle.runes.current_offers() == pending and arena.quality_battle.runes.pending_count() == 4, "跨房保留未领候选")
	check(arena.quality_battle.runes.priority_misses == priority_before and arena.quality_battle.runes.queue[0].priority_step == tier_before, "跨房保留保底进度与当前刷新概率")
	check(arena.quality_battle.runes.rank(target.host, rune) == 1, "跨房保留已绑定符文")
	check(arena.critical_hits.capture() == crit_before, "进首领房时延续暴击随机序列")
	check(preload("res://tests/support/manor_finish.gd").open_window(arena), "same-color stagger before low HP fixture")
	arena.boss.entry.hp = 98.0
	arena.crit_chance = 1.0
	check(arena.strike_enemy(arena.boss.entry, 10.0) == 15.0 and arena.boss.entry.hp == 83.0, "首领受到一次暴击，按倍率实扣生命")
	arena.crit_chance = 0.1
	arena.roll_critical(10.0)
	var crit_saved: Dictionary = arena.critical_hits.capture()
	arena.player.position += Vector2(12, 0)
	var saved_position: Vector2 = arena.player.position
	arena._save_quality_checkpoint()
	var record: Dictionary = arena.save.get_value("quality_run", "active", {})
	check(record.get("scene_level") == "greyford_01_boss", "磁盘检查点记录首领房")
	var restart = village.instantiate()
	restart.save_path = path
	root.add_child(restart)
	current_scene = restart
	root.remove_child(arena)
	arena.queue_free()
	var prep = restart.entry_select_ui
	prep.open()
	prep.select_level(&"greyford_wilds")
	check(not prep.resuming and "上次出战" in prep.feedback.text and restart.quality_resume_record().get("run_id") == record.run_id, "切换目的地提示上次未完成的出战，保留原局")
	prep.confirm_button.pressed.emit()
	check(prep.skill_page.visible and "结束上次" in prep.feedback.text, "在技能页明确提醒换关将结束原局")
	prep.confirm_button.pressed.emit()
	check(prep.replace_run.visible and current_scene == restart, "换关必须再次确认后才能替换原局")
	prep.replace_run.get_cancel_button().pressed.emit()
	await process_frame # ConfirmationDialog dismisses the embedded window on the next frame.
	check(not prep.replace_run.visible and restart.quality_resume_record().get("run_id") == record.run_id, "取消换关保留首领战检查点")
	prep._cancel()
	prep.select_level(&"greyford_01")
	check(prep.resuming and not prep.skill_page.visible and "继续本局" in prep.confirm_button.text, "原关卡直接续局，不允许改动已携带技能")
	check(restart.quality_resume_record().state.quality_battle.planned == BUILD, "切换目的地后仍保留首领战的五招和顺序")
	prep.confirm_button.pressed.emit()
	var recovered = current_scene
	if recovered == restart or not is_instance_valid(recovered.boss):
		check(false, "村庄出发恢复未完成首领战")
		_finish()
		return
	check(is_equal_approx(float(recovered.boss.entry.hp), 83.0) and recovered.player.position == saved_position, "恢复首领血量与玩家位置")
	check(recovered.boss.manor != null and recovered.boss.display_name == "庄园主", "格雷弗德外围续局仍由庄园主迎战")
	check(recovered.critical_hits.capture() == crit_saved, "读盘续局后暴击序列从上一次判定继续")
	check(recovered.quality_battle.runes.current_offers() == pending and recovered.quality_battle.runes.pending_count() == 4, "读盘候选与收据一致")
	check(recovered.quality_battle.runes.priority_misses == priority_before and recovered.quality_battle.runes.queue[0].priority_step == tier_before, "读档不重复消耗保底")
	check(recovered.profile_store.quality_skill_stock() == {SPARE:1} and recovered.quality_battle.active == BUILD, "续局从检查点恢复已携带技能，仓库不再扣份")
	check(recovered.run_manager.run_id == record.run_id, "读盘续用原局标识")
	recovered.boss.preparation = 0.0
	recovered._physics_process(0.016)
	check(paused and recovered.skill_alchemy_open(), "首领续局完成后自动接回选卡")
	_claim_queue(recovered, 4)
	check(recovered.damage_enemy(recovered.boss.entry, 1000) == 83.0, "真实首领伤害触发击败")
	recovered._save_quality_checkpoint()
	var during_death: Dictionary = recovered.save.get_value("quality_run", "active", {})
	check(during_death.state.get("kills") == record.state.kills and during_death.state.get("resume_boss_hp") == 83, "击败演出中途不会写入一半的胜利结算")
	recovered.boss_death.custom_step(8)
	if is_instance_valid(recovered.boss_victory):
		recovered._advance_boss_victory(8)
	check(recovered.settle_run() and recovered.profile_store.has_settled(record.run_id), "首领结算可重试，只结一次")
	recovered.player.position = recovered.portal_position
	recovered.request_victory_return()
	check(recovered.victory_summary_open(), "通过胜利传送门打开战报")
	recovered.leave_run()
	var village_after = current_scene
	if village_after == recovered or village_after.combat:
		check(false, "返回正式村庄")
		_finish()
		return
	var retained := {SPARE:1, BUILD[0]:1, BUILD[1]:1}
	check(village_after.profile_store.quality_loadout().is_empty() and village_after.profile_store.quality_skill_stock() == retained,
		"五槽进首领房结算，前两槽各留样一次，未携带的成品仍在仓库")
	_check_wilds(village_after, path, retained)
	_finish()

func _claim_queue(field, count: int) -> void:
	var panel = field.quality_rune_panel
	var runes = field.quality_battle.runes
	for left in range(count, 0, -1):
		panel._process(1.3)
		var offers: Array = runes.current_offers()
		if not paused or not panel.visible or runes.pending_count() != left or offers.size() != 3:
			check(false, "连续奖励中始终保持暂停并逐份三选一")
			panel.close()
			return
		var key: String = runes.queue[0].id
		check(DRAFT_INPUT.equip(panel), "当前候选可以直接镶嵌或升级")
		panel._process(1.3)
		check(runes.receipts.has(key) and runes.pending_count() == left - 1, "只结算当前一枚")
		check(paused == (left > 1) and panel.visible == paused, "只在最后一份镶嵌后恢复战斗")

func _check_wilds(town, path: String, retained: Dictionary) -> void:
	town.on_entry_confirmed(&"greyford_wilds", [])
	var wilds = current_scene
	if wilds == town or wilds.level_id != &"greyford_wilds":
		check(false, "进入无垠边野")
		return
	wilds.set_physics_process(false)
	check(wilds.quality_battle.planned.is_empty() and wilds.alchemy_system.skills.runtimes.is_empty() and wilds.profile_store.quality_skill_stock() == retained,
		"空编成可出战，仓库留样不会自动装入下局")
	# Preserve the single non-level reward under test. The gate fixture
	# temporarily raises the entry rank, without granting twenty drafts.
	var previous_level: int = wilds.level
	var gate := preload("res://tests/wilds_hunt_fixture.gd").east(wilds, Vector2i(3, 2))
	wilds.level = previous_level
	if gate.is_empty():
		check(false, "无垠边野找到首领门")
		return
	wilds.place_player_for_gate(gate.position)
	if not wilds.use_gate(gate) or not is_instance_valid(wilds.boss):
		check(false, "使用无垠边野首领门进入首领战")
		return
	check(preload("res://tests/support/manor_finish.gd").open_window(wilds), "same-color stagger before low HP fixture")
	wilds.boss.entry.hp = 61
	wilds.quality_battle.runes.enqueue("wilds-test")
	var offers: Array = wilds.quality_battle.runes.current_offers()
	wilds._save_quality_checkpoint()
	var restarted = load(VILLAGE).instantiate()
	restarted.save_path = path
	root.add_child(restarted)
	current_scene = restarted
	root.remove_child(wilds)
	wilds.queue_free()
	restarted.on_entry_confirmed(&"greyford_wilds", [])
	var resumed = current_scene
	if resumed == restarted or not is_instance_valid(resumed.boss):
		check(false, "无垠边野回到原首领战")
		return
	check(resumed.arena_gate.id == gate.id and resumed.boss.entry.hp == 61, "无垠边野恢复正确的门和首领血量")
	check(resumed.boss.manor != null and resumed.boss.display_name == "庄园主", "从无垠边野的门续局仍由庄园主迎战")
	check(resumed.quality_battle.runes.current_offers() == offers, "无垠边野恢复符文候选")
	resumed.boss.preparation = 0.0
	resumed._physics_process(0.016)
	check(paused and resumed.skill_alchemy_open(), "无垠边野续局自动接回非升级来源奖励")
	_claim_queue(resumed, 1)
	check(resumed.damage_enemy(resumed.boss.entry, 1000) == 61, "无垠边野击杀首领")
	resumed.boss_death.custom_step(8)
	if is_instance_valid(resumed.boss_victory):
		resumed._advance_boss_victory(8)
	resumed.leave_run()
	if current_scene == resumed or current_scene.combat:
		check(false, "无垠边野胜利后回到正式村庄")
		return
	# Spend the two reclaimed bottles through a real departure. Two slots and
	# an immediate retreat do not qualify for another sample.
	var home = current_scene
	check(home.profile_store.quality_skill_stock() == retained, "空编成边野胜利不增减任何成品")
	var samples := BUILD.slice(0, 2)
	check(home.profile_store.set_quality_loadout(samples), "前两槽留样可再次装配")
	home.on_entry_confirmed(&"greyford_01", [])
	var outing = current_scene
	if outing == home or not outing.combat:
		check(false, "携带两份留样进入第一关")
		return
	outing.set_physics_process(false)
	check(outing.quality_battle.active == samples and outing.profile_store.quality_skill_stock() == {SPARE:1}, "仅消耗两份留样")
	outing.leave_run(false)
	if current_scene == outing or current_scene.combat:
		check(false, "携带留样撤离后返回村庄")
		return
	check(current_scene.profile_store.quality_skill_stock() == {SPARE:1}, "两槽直接撤离不再返还留样")
	check(current_scene.profile_store.set_quality_loadout([SPARE]), "给下一局装入最后一份仓库余量")
	var previous = current_scene
	previous.save.set_value("village", "coins", 100)
	var stars = previous.talent_service
	var purchase: StringName = stars.purchase_route("c2", stars.cheapest_route("c2"))
	if TALENTS.ENABLED:
		check(purchase == stars.STATUS_PURCHASED, "点亮起手试配")
	else:
		check(purchase == stars.STATUS_INVALID and stars.gold() == 100, "天赋暂停时起手试配不可购买且不扣金币")
	previous.on_entry_confirmed(&"greyford_01", [])
	var final_field = current_scene
	if final_field == previous or not final_field.combat:
		check(false, "最后一份可在新局使用")
		return
	check(final_field.quality_battle.active == [SPARE] and final_field.profile_store.quality_skill_stock().is_empty(), "新局只启用新编成")
	final_field.set_physics_process(false)
	_check_opening_rewards(final_field, SPARE, false)
	final_field.hp = 1.0
	final_field.hurt_cooldown = 0
	final_field.hurt(10000)
	check(final_field.ended and not final_field.run_victory, "战败走正式本局结算")
	final_field.leave_run(false)
	check(current_scene != final_field and not current_scene.combat and current_scene.profile_store.quality_skill_stock().is_empty(), "死亡返村没有补发魂针或返还技能")
	var empty_town = current_scene
	empty_town.on_entry_confirmed(&"greyford_01", [])
	var empty = current_scene
	if empty == empty_town or not empty.combat:
		check(false, "技能库存完全耗尽仍可出战")
		return
	empty.set_physics_process(false)
	check(empty.quality_battle.planned.is_empty() and empty.alchemy_system.skills.runtimes.is_empty(), "空库存重开没有赠送技能")
	if not _advance_opening_spawns(empty):
		return
	var target: Dictionary = empty.enemies[0]
	empty.player.position = target.body.position
	empty.until_attack = 0
	empty.advance_combat_skills(0.016)
	check(not empty.basic_projectiles.is_empty(), "空编成仍可正常发射独立魔法弹")
	check(empty.quality_battle.runes.hosts == ["magic_bolt"] and empty.quality_battle.runes.slots.magic_bolt.size() == 10, "空编成只有魔法弹，默认开放十孔")
	_check_opening_rewards(empty, "magic_bolt", true)

func _escape() -> void:
	var event := InputEventKey.new()
	event.pressed = true
	event.keycode = KEY_ESCAPE
	event.physical_keycode = KEY_ESCAPE
	root.push_input(event, true)
	event.pressed = false
	root.push_input(event, true)

func _check_opening_rewards(field, host: String, quick_level: bool) -> void:
	if TALENTS.ENABLED:
		_check_early_choice(field, host, quick_level)
		return
	var runes = field.quality_battle.runes
	var panel = field.quality_rune_panel
	field._physics_process(0.016)
	check(field.level == 1 and not paused and not runes.has_talent("c2") and not runes.has_pending(),
		"天赋暂停时一级不预发二级奖励")
	check(field.open_rune_editor(host) and paused and panel.mode == "build" and panel.preferred == host,
		"一级打开宿主只进入改配")
	panel._process(1.3)
	_escape()
	panel._process(1.3)
	check(not paused and not panel.visible and not field.level_two_rune_preclaimed(), "退出改配恢复战斗且未预领")

	var quick = field.quick_alchemy
	field.run_manager.collect_material("fire_powder", 2)
	quick.draft = {"grade":3, "reward":"level" if quick_level else "rune",
		"label":"等级 +1 · 符文选择 +1" if quick_level else "符文选择 +1", "cost":{"fire_powder":2}, "misses":0}
	check(quick.settle(), "天赋暂停时快速炼金仍可结算")
	if not quick_level:
		field._physics_process(field.LEVEL_ALCHEMY_AUTO_DELAY)
		check(field.level == 1 and runes.pending_count() == 1 and runes.reward_level(runes.queue[0].id) == 0,
			"快速炼金只产生独立奖励")
		_claim_queue(field, 1)
		check(not runes.has_pending() and not field.level_two_rune_preclaimed(), "独立奖励不占用二级奖励")
		field.xp = field.xp_needed()
		field._physics_process(0.016)
	check(field.level == 2 and "符文选择 +1" in field.level_feedback.caption_lines(), "实际升至二级时提示新增一份符文选择")
	check(runes.pending_count() == 1 and runes.reward_level(runes.queue[0].id) == 2, "二级只发放一次对应等级的奖励")
	field._physics_process(field.LEVEL_ALCHEMY_AUTO_DELAY)
	var offers: Array = runes.current_offers()
	check(paused and panel.visible and panel.mode == "reward" and offers.size() == 3 and offers.all(func(r): return runes.supports(host,r)),
		"单技能或空编升至二级时自动打开三张适配唯一宿主的候选")
	_claim_queue(field, 1)

func _check_early_choice(field, host: String, take_now: bool) -> void:
	var runes = field.quality_battle.runes
	var panel = field.quality_rune_panel
	field._physics_process(0.016)
	check(runes.is_early_choice(field.level) and not paused, "起手试配在一级可选，不自动打断")
	check(field.open_rune_editor(host) and paused, "点击技能可提前试配")
	panel._process(1.3)
	var early: Array = runes.current_offers()
	check(early.size() == 3 and early.all(func(r): return runes.supports(host,r)), "单技能或空编时，三张预领卡均适配唯一宿主")
	_escape()
	panel._process(1.3)
	check(not paused and not panel.visible and early == runes.current_offers(), "一级暂不领取，退出保留原候选")
	# Both jackpot branches can arrive while the optional Lv.2 draft exists.
	var quick = field.quick_alchemy
	field.run_manager.collect_material("fire_powder", 2)
	quick.draft = {"grade":3, "reward":"level" if take_now else "rune", "label":"符文选择 +1",
		"cost":{"fire_powder":2}, "misses":0}
	if take_now:
		check(field.open_rune_editor(host) and paused, "重新打开起手试配")
		_claim_queue(field, 1)
		check(quick.settle() and "提前领取" in quick.receipt.label, "快速炼金升至二级时也识别已预领")
	else:
		check(quick.settle(), "快速炼金独立奖励入队")
		field._physics_process(field.LEVEL_ALCHEMY_AUTO_DELAY)
		check(paused and runes.pending_count() == 2 and runes.reward_level(runes.queue[0].id) == 0, "已获得的奖励优先于可选的提前试配")
		panel._process(1.3)
		check(DRAFT_INPUT.equip(panel), "快速炼金独立奖励直接镶嵌")
		panel._process(1.3)
		check(not paused and runes.is_early_choice(1) and early == runes.current_offers(), "快速炼金领取后保留原二级候选并继续战斗")
		field.xp = field.xp_needed()
		field._physics_process(0.016)
	check(field.level == 2, "预领与否都不影响正常升级")
	if take_now:
		check(not runes.has_pending() and "符文已提前领取" in field.level_feedback.caption_lines(), "已预领时二级不重复发奖或提示加一")
	else:
		field._physics_process(field.LEVEL_ALCHEMY_AUTO_DELAY)
		check(paused and panel.visible and early == runes.current_offers(), "未预领时二级自动打开原候选")
		_claim_queue(field, 1)

func _finish() -> void:
	print("QUALITY_BUILD_FLOW checks=%d failures=%d %s" % [checks, failures.size(), failures])
	quit(0 if failures.is_empty() else 1)

extends SceneTree

const PROFILE := preload("res://scripts/run/profile_store.gd")
const REACTIONS := preload("res://scripts/run/quality_reactions.gd")
const VILLAGE := "res://scenes/levels/village_greyford.tscn"
const SPARE := "sk_fire_oil"
const BUILD := ["sk_thunder_salt", "sk_soul_needle", "sk_frost_powder", "sk_mist_flask", "sk_blast_flask"]
var failures: Array[String] = []
var checks := 0

func _initialize() -> void:
	_run.call_deferred()

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures.append(label)
		push_error(label)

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
	check(runes.pending_count() == 0, "开局无升级奖励")
	var actual_position: Vector2 = field.player.position
	field.player.position = actual_position + Vector2(10000, 10000)
	check(not field._quality_encounter_active(), "已加载但遥远的怪物不会启动交战时钟")
	field.player.position = field.enemies[0].body.position
	check(field._quality_encounter_active(), "实际敌人进入交战距离")
	field.player.position = actual_position
	var idle_clock: float = build.elapsed
	build.advance(6, false)
	check(build.elapsed == idle_clock and build.last.is_empty(), "脱战不推进反应")
	build.advance(6, true)
	check(build.last.is_empty() and is_equal_approx(build.elapsed,6.0), "满编从一级开始积累共鸣")
	var first: String
	for next in range(2, 7):
		field.xp = field.xp_needed()
		field._physics_process(0.016)
		check(field.level == next, "从实际经验入口升到 %d 级" % next)
		check(build.active == BUILD and is_same(fifth,field.alchemy_system.skills.runtime_for(BUILD[4])), "等级 %d 升级不重建技能" % next)
		check(runes.pending_count() == next - 1 and field.skill_points == 0, "等级 %d 恰好产生一份符文奖励" % next)
		check(field.toggle_skill_alchemy() and paused, "从 Q 面板查看第 %d 级奖励" % next)
		check(runes.current_offers().size() == 3, "三项可落位的候选")
		if next == 2:
			first = runes.queue[0].id
		field.quality_rune_panel.close()
		check(not paused and runes.has_pending(), "关闭面板保留奖励并继续")
		field.level_feedback.advance(field.level_feedback.DURATION)
	var offered: Array = runes.current_offers()
	var rune: String = offered[0]
	var target: Dictionary = runes.targets(rune)[0]
	check(runes.claim(first, rune, target.host, target.slot, target.old), "首次领取成功")
	check(not runes.claim(first, rune, target.host, target.slot, target.old), "重复点击不再发放")
	var hud = field.get_node("Interface/CombatHUD")
	hud.open_panel("bag")
	var bag_rows: Array = hud.actions.get_children().map(func(row): return String(row.text))
	check(bag_rows.any(func(row: String): return row.begins_with("魔法弹　独立普攻")), "背包独立显示魔法弹")
	check(bag_rows.any(func(row: String): return runes.NAMES[rune] + "Ⅰ" in row), "背包列出真实符文绑定")
	hud.close_panel()
	field._sync_quality_skills(6)
	check(runes.pending_count() == 4, "重复同步等级不重复发奖")
	check(field.alchemy_system.skills.unlocked_chains().is_empty(), "新版编成不额外释放旧组合技")
	var full: Dictionary = REACTIONS.preview(build.active)
	check(full.get("label") == "余火接棒", "星火数量最多，二带三单得到余火接棒")
	var pending: Array = runes.current_offers()
	var handoff: Dictionary = field.capture_run()
	var base_damage: float = field.alchemy_system.skills.runtime_for(BUILD[0]).damage()
	check(not handoff.quality_battle.has("levels") and handoff.skills.all(func(saved): return not saved.has("level")), "新检查点不会写回永久等级")
	# Previous versions saved both the rank and rank-derived stats inside each runtime.
	handoff.quality_battle.levels = {BUILD[0]:5}
	for saved: Dictionary in handoff.skills:
		if saved.id == BUILD[0]:
			saved.level = 5
			saved.config.base_damage = base_damage * 10.0
	var arena = field.prepare_stage(&"greyford_01_boss", handoff)
	if arena == null:
		check(false, "首领房准备完成")
		_finish()
		return
	field.publish_stage(arena)
	arena.set_physics_process(false)
	check(is_instance_valid(arena.boss) and arena.quality_battle.active == BUILD, "进入首领房保留五槽")
	var restored_runtime = arena.alchemy_system.skills.runtime_for(BUILD[0])
	check(restored_runtime.level == 1 and is_equal_approx(restored_runtime.damage(), base_damage), "旧检查点的技能等级与强化伤害不会延续到本局")
	check(arena.quality_battle.runes.current_offers() == pending and arena.quality_battle.runes.pending_count() == 4, "跨房保留未领候选")
	check(arena.quality_battle.runes.rank(target.host, rune) == 1, "跨房保留已绑定符文")
	arena.boss.entry.hp = 83.0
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
	check(not prep.resuming and "结束上次" in prep.feedback.text and restart.quality_resume_record().get("run_id") == record.run_id, "选择其他目的地提示另开新局，切换预览仍保留原局")
	prep.select_level(&"greyford_01")
	check(prep.resuming and prep.edit_skills.disabled and prep.skill_list.get_child_count() == BUILD.size(), "续局准备页显示已经装入的五招")
	for row in prep.skill_list.get_children():
		check(row.get_children().any(func(label): return label is Label and "已携带" in label.text), "续局显示本局持有的技能")
	prep.confirm_button.pressed.emit()
	var recovered = current_scene
	if recovered == restart or not is_instance_valid(recovered.boss):
		check(false, "村庄出发恢复未完成首领战")
		_finish()
		return
	check(is_equal_approx(float(recovered.boss.entry.hp), 83.0) and recovered.player.position == saved_position, "恢复首领血量与玩家位置")
	check(recovered.quality_battle.runes.current_offers() == pending and recovered.quality_battle.runes.pending_count() == 4, "读盘候选与收据一致")
	check(recovered.profile_store.quality_skill_stock() == {SPARE:1} and recovered.quality_battle.active == BUILD, "续局从检查点恢复已携带技能，仓库不再扣份")
	check(recovered.run_manager.run_id == record.run_id, "读盘续用原局标识")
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
	check(village_after.profile_store.quality_loadout().is_empty() and village_after.profile_store.quality_skill_stock() == {SPARE:1}, "胜利返村只剩未携带的成品")
	_check_wilds(village_after, path)
	_finish()

func _check_wilds(town, path: String) -> void:
	town.on_entry_confirmed(&"greyford_wilds", [])
	var wilds = current_scene
	if wilds == town or wilds.level_id != &"greyford_wilds":
		check(false, "进入无垠边野")
		return
	wilds.set_physics_process(false)
	check(wilds.quality_battle.planned.is_empty() and wilds.alchemy_system.skills.runtimes.is_empty() and wilds.profile_store.quality_skill_stock() == {SPARE:1}, "空编成可出战，上局技能不会重现")
	var gate := {}
	for x in range(3, 10):
		var key := Vector2i(x, 2)
		wilds._load_chunk(key)
		if wilds.boss_gates.has(key):
			gate = wilds.boss_gates[key]
			break
	if gate.is_empty():
		check(false, "无垠边野找到首领门")
		return
	wilds.place_player_for_gate(gate.position)
	check(wilds.use_gate(gate), "使用无垠边野首领门")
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
	check(resumed.quality_battle.runes.current_offers() == offers, "无垠边野恢复符文候选")
	check(resumed.damage_enemy(resumed.boss.entry, 1000) == 61, "无垠边野击杀首领")
	resumed.boss_death.custom_step(8)
	if is_instance_valid(resumed.boss_victory):
		resumed._advance_boss_victory(8)
	resumed.leave_run()
	if current_scene == resumed or current_scene.combat:
		check(false, "无垠边野胜利后回到正式村庄")
		return
	check(current_scene.profile_store.set_quality_loadout([SPARE]), "给下一局装入最后一份仓库余量")
	var previous = current_scene
	previous.on_entry_confirmed(&"greyford_01", [])
	var final_field = current_scene
	if final_field == previous or not final_field.combat:
		check(false, "最后一份可在新局使用")
		return
	check(final_field.quality_battle.active == [SPARE] and final_field.profile_store.quality_skill_stock().is_empty(), "新局只启用新编成")
	final_field.set_physics_process(false)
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
	var target: Dictionary = empty.enemies[0]
	empty.player.position = target.body.position
	empty.until_attack = 0
	empty.advance_combat_skills(0.016)
	check(not empty.basic_projectiles.is_empty(), "空编成仍可正常发射独立魔法弹")

func _finish() -> void:
	print("QUALITY_BUILD_FLOW checks=%d failures=%d %s" % [checks, failures.size(), failures])
	quit(0 if failures.is_empty() else 1)

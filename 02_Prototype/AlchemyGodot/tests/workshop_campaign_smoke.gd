extends SceneTree

# Headless campaign with the production menu, workbench, preparation and field scenes.
# The only fixture changes are a known furnace seed, ground drops and an opened boss gate.
const MENU := "res://scenes/menu.tscn"
const PAIR := ["fire_powder", "earth_core"]
var checks := 0
var failures := 0
var regular_path := ""
var trial_path := ""
var legacy_path := ""

func _initialize() -> void:
	_run.call_deferred()

func _check(ok: bool, label: String) -> bool:
	checks += 1
	if not ok:
		failures += 1
		printerr("WORKSHOP_CAMPAIGN_FAIL ", label)
	return ok

func _key(code: Key, echo := false) -> void:
	var event := InputEventKey.new()
	event.keycode = code
	event.physical_keycode = code
	event.pressed = true
	event.echo = echo
	root.push_input(event, true)
	event = event.duplicate()
	event.pressed = false
	event.echo = false
	root.push_input(event, true)

func _open_workshop() -> void:
	var event := InputEventAction.new()
	event.action = "alchemy"
	event.pressed = true
	root.push_input(event, true)

func _enter(item_id: String) -> bool:
	var village = current_scene
	var prep = village.entry_select_ui
	prep.open()
	if not _check(prep.visible and prep.ability_buttons.has(StringName(item_id)), "出战准备展示选定成品 " + item_id):
		return false
	prep.level_buttons[&"greyford_01"].pressed.emit()
	prep.ability_buttons[StringName(item_id)].pressed.emit()
	prep.confirm_button.pressed.emit()
	var field = current_scene
	return _check(field != village and field.combat and field.stage_active and field.workshop_combat.item_key == item_id,
		"普通关卡装载成品 " + item_id)

func _pickup_pair() -> void:
	var field = current_scene
	for material_id in PAIR:
		field.spawn_material_drop(field.player.position, material_id, 1, false)
	field._physics_process(0.0)
	for material_id in PAIR:
		_check(field.run_manager.material_count(material_id) == 1, "场地实际拾取 " + material_id)

func _enter_boss() -> bool:
	var field = current_scene
	var run_id: String = field.run_manager.run_id
	var equipped: String = field.workshop_combat.item_key
	field.portal_ready = true
	field.player.position = field.portal_position
	field.enter_boss()
	var boss = current_scene
	return _check(boss != field and boss.stage_is_boss and boss.run_manager.run_id == run_id
		and boss.workshop_combat.item_key == equipped, "普通关切换首领保留本局运行号与成品")

func _return_village() -> bool:
	var field = current_scene
	field.leave_run(false)
	var village = current_scene
	return _check(village != field and not village.combat and village.save_path == trial_path,
		"实际退出结算并重开独立试玩档的村庄")

func _seed_for_example(ui) -> bool:
	var seq: int = ui.profile.workshop.next_sequence
	for seed_value in 256:
		ui.profile.workshop.seed = seed_value
		if ui.service._roll(seq, PAIR, "success") >= 0.8 and ui.service._roll(seq + 1, PAIR, "success") < 0.8 \
			and ui.service._roll(seq + 1, PAIR, "grade") >= 0.75:
			return true
	return false

func _check_first_furnace_seed() -> void:
	legacy_path = regular_path.get_basename() + ".v1.cfg"
	var legacy := ConfigFile.new()
	legacy.set_value("profile", "schema_version", 1)
	for id in PAIR:
		legacy.set_value("material_inventory", id, 1)
	if not _check(legacy.save(legacy_path) == OK, "创建独立旧档夹具"):
		return
	for path: String in [legacy_path, trial_path]:
		var before := ConfigFile.new()
		if not _check(ProfileStore.load_save(before, path) == OK, "首炉前能读取档案"):
			return
		var first := ProfileStore.new()
		# Nonexistent parent simulates a failed first atomic write, leaving the fixture untouched.
		first.setup(before, path + ".absent/progress.cfg")
		var service := AlchemyService.new()
		service.setup(first)
		var roll := service._roll(1, PAIR, "success")
		var furnace_before := first.snapshot()
		var receipt := service.experiment(PAIR)
		var after := ConfigFile.new()
		_check(not receipt.ok and first.snapshot() == furnace_before, "首炉写入失败恢复材料、库存与炉次状态")
		_check(ProfileStore.load_save(after, path) == OK, "首炉写入失败后仍能重载原档")
		var reopened := ProfileStore.new()
		reopened.setup(after, path)
		service.setup(reopened)
		_check(reopened.workshop.seed == first.workshop.seed and service._roll(1, PAIR, "success") == roll,
			"首炉重开同种子同签：" + path.get_extension())

func _brew_split(ui) -> Dictionary:
	for material_id in PAIR:
		ui.material_rows[material_id].button.pressed.emit()
	if not _check(ui.selected_materials == PAIR and ui.forecast.valid, "背包两行投入后生成有效预览"):
		return {}
	var before: int = ui.profile.workshop.next_sequence
	_key(KEY_ENTER)
	_key(KEY_ENTER, true)
	_key(KEY_ENTER)
	var result: Dictionary = ui.receipt.duplicate(true)
	_check(result.get("ok", false) and ui.profile.workshop.next_sequence == before + 1, "Enter、重复按键和确认仅提交一炉")
	_key(KEY_ESCAPE)
	_check(ui.visible and ui.cycle == "idle" and ui.feedback.text.contains(String(result.get("message","!"))),
		"锁定后 Esc 跳过演出并保留结果")
	_key(KEY_ESCAPE)
	_check(not ui.visible, "空闲工房关闭")
	return result

func _run() -> void:
	if not _check(not OS.get_cmdline_user_args().has("--migration-test"), "需开启真实隔离存档读写"):
		await _finish()
		return
	regular_path = "user://workshop_campaign_%d_%d.cfg" % [OS.get_process_id(), Time.get_ticks_usec()]
	trial_path = regular_path.get_basename() + ".workshop-demo.cfg"
	var menu = load(MENU).instantiate()
	menu.save_path = regular_path
	root.add_child(menu)
	current_scene = menu
	menu.get_node("Actions/Workshop").pressed.emit()
	var village = current_scene
	if not _check(village != menu and village.startup_complete and village.workbench_ui.visible and village.save_path == trial_path,
			"主菜单试玩按钮直达有材料的村庄工房"):
		await _finish()
		return
	await process_frame
	_check_first_furnace_seed()
	_check(root.gui_get_focus_owner() is Button, "打开工房时键盘焦点落在控件上")
	_key(KEY_ESCAPE)
	if not _enter("initial"):
		await _finish()
		return
	_pickup_pair()
	if not _return_village():
		await _finish()
		return
	await process_frame
	village = current_scene
	_open_workshop()
	var ui = village.workbench_ui
	if not _check(ui.visible and _seed_for_example(ui), "Q 的生产入口可达且设定三局样例种子"):
		await _finish()
		return
	# Exercise a focused Delete and the blueprint flip before locking anything.
	var old_fire: int = ui.profile.material_count("fire_powder")
	ui.material_rows.fire_powder.button.pressed.emit()
	ui.slot_buttons[0].grab_focus()
	_key(KEY_DELETE)
	_check(ui.selected_materials[0] == "" and ui.profile.material_count("fire_powder") == old_fire,
		"Delete 撤回投料且库存无损")
	for id in PAIR:
		ui.material_rows[id].button.pressed.emit()
	_key(KEY_B)
	_check(ui.purpose == "blueprint", "B 键预览配方夹")
	_key(KEY_B)
	for index in [0,1]:
		ui._remove_material(index)
	var miss := _brew_split(ui)
	if not _check(miss.get("outcome") == "failure" and miss.get("quantity") == 0 and miss.get("returned") == "earth_core"
			and ui.profile.workshop.residue.get("state") == "wall" and ui.profile.workshop.pity[0] == 1,
			"普通开炉自然首败零产出、保土耗火并挂壁"):
		await _finish()
		return
	if not _enter("initial"):
		await _finish()
		return
	var field = current_scene
	_check(field.profile_store.workshop.residue.get("run_id") == field.run_manager.run_id
		and field.profile_store.ability_count("split") == 0, "免费能力可绑定锅气且未凭空生成分裂")
	_pickup_pair()
	if not _enter_boss() or not _return_village():
		await _finish()
		return
	await process_frame
	village = current_scene
	_check(village.profile_store.workshop.residue.get("state") == "ready", "普通房拾取土髓，首领房结算，回村锅气可用")
	_open_workshop()
	var product := _brew_split(village.workbench_ui)
	if not _check(product.get("grade") in ["fine","superior"] and village.profile_store.workshop.residue.is_empty()
			and village.profile_store.workshop.pity[0] == 0, "自然成功产出余震分裂、消耗锅气、清空低阶保底"):
		await _finish()
		return
	if not _enter_six(product.ability_id):
		await _finish()
		return
	_check(current_scene.workshop_combat.item.get("aftershock",false)
		and current_scene.workshop_combat.item.get("grade") == product.grade, "第三局装备同一件附余震的品质成品")
	var equipped: Array = current_scene.capture_run().items
	var spark = current_scene.workshop_loadout[4]
	spark.spent = true
	if _enter_boss():
		_check(current_scene.capture_run().items == equipped and current_scene.workshop_loadout[4].spent,
			"首领房继承六件及已用状态")
		_check(current_scene.profile_store.ability_count(product.ability_id) == 0
			and current_scene.profile_store.ability_count("burst") == 1, "首领阶段不重复扣除已选道具")
		_return_village()
	_check(not FileAccess.file_exists(regular_path), "工房试玩全流程与正常战役存档隔离")
	await _finish()

func _enter_six(product: String) -> bool:
	var village = current_scene
	var profile: ProfileStore = village.profile_store
	var stock := {"burst":3, "bounce~fine":1, "spark":1, "fire_ring":1}
	profile.ability_inventory.merge(stock, true)
	if not _check(profile.save_profile(), "写入六件测试库存"):
		return false
	var prep = village.entry_select_ui
	prep.open()
	prep.ability_buttons[&"burst"].pressed.emit()
	prep.get_node("%Cancel").pressed.emit()
	_check(profile.ability_count("burst") == 3 and current_scene == village, "取消备战不扣库存")
	prep.open()
	var chosen := [product, "burst", "burst", "bounce~fine", "spark", "fire_ring"]
	for key in chosen:
		prep.ability_buttons[StringName(key)].pressed.emit()
	prep.ability_buttons[&"burst"].pressed.emit()
	_check(prep.selected_items == chosen and prep.ability_summary.text.contains("6/6"), "第七件被拦截")
	prep.remove_buttons[&"fire_ring"].pressed.emit()
	_check(prep.selected_items.size() == 5, "减号只移除一件")
	prep.ability_buttons[&"fire_ring"].pressed.emit()
	var over_limit := chosen + ["burst"]
	_check(not profile.commit_entry_items(over_limit, "greyford_01", "over_limit") and profile.ability_count("burst") == 3,
		"直接提交七件也不会扣库")
	var before := profile.snapshot()
	var save_path_before := profile.save_path
	profile.save_path += ".absent/progress.cfg"
	_check(not profile.commit_entry_items(chosen, "greyford_01", "failed_six") and profile.snapshot() == before,
		"六件入场保存失败时整组回滚")
	profile.save_path = save_path_before
	prep.level_buttons[&"greyford_01"].pressed.emit()
	prep.confirm_button.pressed.emit()
	var field = current_scene
	if not _check(field != village and field.combat and field.capture_run().items == chosen, "六件随出战进入关卡"):
		return false
	var skills: SkillManager = field.alchemy_system.skills
	_check(skills.has_rune(&"split") and skills.has_rune(&"burst") and skills.has_rune(&"bounce")
		and skills.bounce_jumps() == 2, "多枚符文同时生效且保留精良弹射")
	_check(field.profile_store.ability_count("burst") == 1 and field.profile_store.ability_count(product) == 0
		and field.profile_store.ability_count("bounce~fine") == 0 and field.profile_store.ability_count("spark") == 0
		and field.profile_store.ability_count("fire_ring") == 0, "入场按数量一次扣六件")
	var entry_id: String = root.get_node("RunConfig").entry_id
	_check(field.profile_store.commit_entry_items(chosen, "greyford_01", entry_id)
		and field.profile_store.ability_count("burst") == 1, "重放六件入场回执不重复扣库")
	return true

func _finish() -> void:
	if current_scene:
		current_scene.queue_free()
	await process_frame
	await process_frame
	if failures == 0 and trial_path != "":
		for suffix in ["", ".bak"]:
			var path := ProjectSettings.globalize_path(trial_path + suffix)
			if FileAccess.file_exists(path):
				DirAccess.remove_absolute(path)
		if FileAccess.file_exists(legacy_path):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(legacy_path))
	print("WORKSHOP_CAMPAIGN_SMOKE_%s %d checks" % ["PASS" if failures == 0 else "FAIL", checks])
	quit(0 if failures == 0 else 1)

extends SceneTree

const PROFILE := preload("res://scripts/run/profile_store.gd")
const TALENTS := preload("res://scripts/talents/talent_service.gd")
const SHOP := preload("res://scripts/alchemy/workshop_talents.gd")
const VILLAGE := "res://scenes/levels/village_greyford.tscn"
const DRAFT := ["sk_soul_needle", "sk_fireball", "sk_fire_hammer", "sk_soul_orb", "sk_mist_flask"]
const FORMER := ["sk_firewall"]
const STOCK := {"sk_soul_needle":2, "sk_fireball":1, "sk_fire_hammer":1,
	"sk_soul_orb":2, "sk_mist_flask":1, "sk_firewall":1}
const LEFT := {"sk_soul_needle":1, "sk_soul_orb":1, "sk_firewall":1}
const LEGACY := {"fixed_host":"magic_bolt", "fixed_rune":"split", "elite_material":"dew", "compass":true}
var path := ""
var checks := 0
var failures: Array[String] = []

func _initialize() -> void:
	if not OS.get_cmdline_user_args().has("--migration-test"):
		push_error("Use -- --migration-test with an isolated user directory.")
		quit(2)
		return
	_run.call_deferred()

func _check(ok: bool, message: String) -> bool:
	checks += 1
	if not ok:
		failures.append(message)
		push_error(message)
	return ok

func _disk() -> ConfigFile:
	var saved := ConfigFile.new()
	_check(PROFILE.load_save(saved, path) == OK, "已读入本测试的独立存档")
	return saved

# The production field skips player save I/O during migration tests. Only reconnect this fixture.
func _bind_test_profile(stage) -> void:
	if not stage.has_method("profile_path") or stage.save_path != path:
		return
	_check(PROFILE.load_save(stage.save, path) == OK, "切场使用独立档案")
	stage.ready.connect(func():
		if stage.profile_store != null:
			stage.profile_store.save_path = path
	, CONNECT_ONE_SHOT)

func _village():
	var old = current_scene
	var town = load(VILLAGE).instantiate()
	town.save_path = path
	root.add_child(town)
	current_scene = town
	if old:
		root.remove_child(old)
		old.queue_free()
	town.entry_select_ui.open()
	return town

func _fixture() -> void:
	path = "user://gate_skills_%d.cfg" % Time.get_ticks_usec()
	var cfg := ConfigFile.new()
	var profile := PROFILE.new()
	profile.setup(cfg, path)
	cfg.set_value("quality_skills", "stock", STOCK.duplicate())
	cfg.set_value("quality_skills", "loadout", FORMER.duplicate())
	var ranks := {}
	for id in TALENTS.CHART.NODES:
		if id != "root":
			ranks[id] = 1
	cfg.set_value("talents", "star_version", 1)
	cfg.set_value("talents", "ranks", ranks)
	cfg.set_value(SHOP.SECTION, "draft", LEGACY.duplicate())
	profile.material_inventory["fire_powder"] = 8
	_check(profile.save_profile(), "独立档案初始化")

func _run() -> void:
	root.child_entered_tree.connect(_bind_test_profile)
	_fixture()
	_check_departure()
	_fixture()
	var town = _village()
	town.entry_select_ui.confirmed.emit(&"greyford_01", [])
	if _check(current_scene != town, "空草稿也可出战"):
		var field = current_scene
		_check(field.quality_battle.planned.is_empty(), "显式空草稿不沿用旧预设")
		_check(field.profile_store.quality_loadout().is_empty() and field.profile_store.quality_skill_stock() == STOCK, "空编成保留全部库存并记住主动清空")
	print("GATE_LOADOUT checks=%d failures=%d %s" % [checks, failures.size(), failures])
	quit(0 if failures.is_empty() else 1)

func _check_departure() -> void:
	var town = _village()
	var panel = town.entry_select_ui
	var prep := SHOP.prepare_entry(town.profile_store, "greyford_wilds", FORMER)
	if TALENTS.CHART.ENABLED:
		_check(not prep.ok and prep.costs.is_empty(), "有出战技能时旧魔弹定纹不扣费")
	else:
		_check(prep.ok and prep.costs.is_empty() and prep.fixed_rune == "", "关闭天赋时旧草稿不阻止出战、不扣费")
	var valid := LEGACY.duplicate()
	valid.fixed_host = FORMER[0]
	prep = SHOP.prepare_entry(town.profile_store, "greyford_wilds", FORMER, valid)
	if TALENTS.CHART.ENABLED:
		_check(prep.ok and prep.costs.get("fire_powder") == 8, "有效定纹与罗盘费用")
	else:
		_check(prep.ok and prep.costs.is_empty() and not prep.compass and prep.fixed_rune == "", "关闭天赋时有效的旧选项也不能扣料或生效")
	var original := FileAccess.get_sha256(path)
	for invalid in [["sk_mist_flask", "sk_mist_flask"], ["sk_ground_spike"], DRAFT + FORMER]:
		panel.confirmed.emit(&"greyford_wilds", invalid)
		if not _check(current_scene == town and not town.entry_busy and FileAccess.get_sha256(path) == original, "重复、缺货和超过五槽均不可写盘"):
			return
	var blocked := ProjectSettings.globalize_path(path + ".tmp")
	if not _check(DirAccess.make_dir_absolute(blocked) == OK, "模拟临时存档写入失败"):
		return
	panel.confirmed.emit(&"greyford_wilds", DRAFT)
	_check(DirAccess.remove_absolute(blocked) == OK, "撤销失败条件")
	if not _check(current_scene == town and not town.entry_busy and panel.visible, "保存失败可原地重试"):
		return
	_check(FileAccess.get_sha256(path) == original and town.profile_store.quality_loadout() == FORMER, "失败不改变预设或磁盘档案")
	_check(town.profile_store.quality_skill_stock() == STOCK and town.save.get_value(SHOP.SECTION, "draft") == LEGACY, "失败不扣库存且不覆盖旧备战记录")
	panel.confirmed.emit(&"greyford_wilds", DRAFT)
	if not _check(current_scene != town, "原编成可重试"):
		return
	var field = current_scene
	_check(field.quality_battle.active == DRAFT and field.quality_battle.recipe.kind == "aether_221", "新局即按草稿顺序结算共鸣")
	_check(field.profile_store.quality_loadout() == [DRAFT[0], DRAFT[3]], "下次预设仅移除已用尽的成品且保留顺序")
	_check(field.profile_store.quality_skill_stock() == LEFT and field.profile_store.material_count("fire_powder") == 8, "只扣五份所选技能，不扣隐藏费用")
	var disk := _disk()
	_check(disk.get_value("talents", "ranks", {}).has("w7"), "旧天赋购买记录保留在存档中")
	_check(field.talent_run.ranks.has("w7") if TALENTS.CHART.ENABLED else field.talent_run.ranks.is_empty(), "只有启用天赋时才带入本局")
	_check(field.talent_run.prep.fixed_rune == "" and not field.talent_run.prep.compass and field.talent_run.prep.elite_material == "", "旧主动选项不生效")
	var record: Dictionary = disk.get_value("quality_run", "active", {})
	_check(record.get("state", {}).get("quality_battle", {}).get("planned", []) == DRAFT and disk.get_value("entry", "skill_copies") == DRAFT, "第一份检查点和扣款回执顺序一致")
	_check(disk.get_value("quality_skills", "loadout") == [DRAFT[0], DRAFT[3]] and disk.get_value("quality_skills", "stock") == LEFT, "库存和下次预设一并保存")
	var restarted = _village()
	restarted.entry_select_ui.confirmed.emit(&"greyford_wilds", [])
	if _check(current_scene != restarted, "同关续局可恢复"):
		var resumed = current_scene
		_check(resumed.quality_battle.active == DRAFT and resumed.run_manager.run_id == record.run_id and resumed.profile_store.quality_skill_stock() == LEFT, "续局使用已付费快照，无需重复扣库")

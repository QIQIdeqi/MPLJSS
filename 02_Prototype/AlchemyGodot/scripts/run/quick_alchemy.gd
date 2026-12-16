extends RefCounted

const POINT_ID := "greyford_trial"
const SECTION := "quick_alchemy"
const MIN_MATERIALS := 2
const MAX_MATERIALS := 4
const REVEAL_SECONDS := 0.65
const NAMES := ["未中奖", "小奖", "大奖", "头奖"]
# First-playtest values. Order matches the result art and reward table.
const WEIGHTS := [4000, 4500, 1300, 200]
const WEIGHT_TOTAL := 10000
const COINS := [0, 4, 10, 0]
const PITY_LIMIT := 7
const MATERIALS := preload("res://data/materials/material_data.gd")

var field: Node2D
var receipt: Dictionary = {}
var draft: Dictionary = {}
var reveal_left := 0.0

func setup(source: Node2D) -> void:
	field = source
	receipt = saved_receipt(field.save, field.run_manager.run_id)

static func saved_receipt(save: ConfigFile, run_id: String) -> Dictionary:
	if run_id.is_empty():
		return {}
	return save.get_value(SECTION, run_id + ":" + POINT_ID, {}).duplicate(true)

static func resume_state(saved: Dictionary) -> Dictionary:
	var state: Dictionary = saved.get("state", {}).duplicate(true)
	var chosen: Dictionary = saved.get("selected", {})
	if not chosen.is_empty():
		state.quick_alchemy_pick = chosen
	elif saved.get("reward") == "level" and not state.has("quality_battle") and not state.has("skill_points"):
		state.skill_points = 1
	return state

func available_materials() -> Dictionary:
	var ledger: RunMaterialLedger = field.run_manager.ledger
	var eligible := {}
	for id in MATERIALS.ids():
		if ledger.count(id) > 0 and not MATERIALS.by_id(id).get("skill_only", false):
			eligible[id] = ledger.count(id)
	return eligible

func material_count() -> int:
	var total := 0
	for count: int in available_materials().values():
		total += count
	return total

func missing() -> int:
	return maxi(0, MIN_MATERIALS - material_count())

func pity_misses() -> int:
	return int(field.save.get_value(SECTION, "misses", 0))

static func weights_for(misses: int) -> Array:
	if misses >= PITY_LIMIT:
		return [0, 0, 0, WEIGHT_TOTAL]
	var steps := maxi(0, misses)
	return [WEIGHTS[0] - 100 * steps, WEIGHTS[1] - 75 * steps,
		WEIGHTS[2] - 25 * steps, WEIGHTS[3] + 200 * steps]

static func grade_for(roll: int, misses: int) -> int:
	var weights := weights_for(misses)
	for grade in weights.size():
		roll -= weights[grade]
		if roll < 0:
			return grade
	return 3

func lock_draw(materials: Dictionary) -> Dictionary:
	var units: Array[String] = []
	for id in materials:
		for _unit in int(materials[id]):
			units.append(id)
	var rng := RandomNumberGenerator.new()
	rng.seed = (field.run_manager.run_id + ":" + POINT_ID).hash()
	var cost := {}
	for _unit in rng.randi_range(MIN_MATERIALS, mini(MAX_MATERIALS, units.size())):
		var index := rng.randi_range(0, units.size() - 1)
		var id := units[index]
		cost[id] = int(cost.get(id, 0)) + 1
		units.remove_at(index)
	var misses := pity_misses()
	var grade := grade_for(rng.randi_range(0, WEIGHT_TOTAL - 1), misses)
	var reward := "none"
	var material := ""
	var skill_id := &""
	var label := ""
	var amount := 2 if grade == 1 else 5
	if grade in [1, 2]:
		reward = ["xp", "material", "coins"][rng.randi_range(0, 2)]
		match reward:
			"xp":
				label = "经验 +%d" % amount
			"material":
				material = ["fire_powder", "dew"][rng.randi_range(0, 1)]
				label = "%s +%d" % ["火粉" if material == "fire_powder" else "露水", amount]
			"coins":
				amount = COINS[grade]
				label = "金币 +%d" % amount
	elif grade == 3:
		reward = "level"
		label = "等级 +1 · 技能点 +1"
		if field.quality_battle:
			label = "等级 +1 · 符文选择 +1"
			if rng.randi_range(0, 1) == 1:
				reward = "rune"
				label = "符文选择 +1"
		elif rng.randi_range(0, 1) == 1:
			var eligible := []
			for runtime in field.alchemy_system.skills.runtimes:
				if runtime.level < UpgradeManager.MAX_SKILL_LEVEL:
					eligible.append(runtime)
			if not eligible.is_empty():
				var skill: SkillRuntime = eligible[rng.randi_range(0, eligible.size() - 1)]
				reward = "skill"
				skill_id = skill.skill_id
				label = "%s +1级" % skill.base.name
	return {"reward": reward, "label": label, "amount": amount, "material": material, "skill_id": skill_id, "cost": cost, "grade": grade, "misses": 0 if grade == 3 else misses + 1}

func settle() -> bool:
	if not receipt.is_empty():
		return true
	if not field.run_manager.is_run_active() or field.profile_store.has_settled(field.run_manager.run_id) or missing() > 0 or not field.startup_error.is_empty():
		return false
	if draft.is_empty():
		draft = lock_draw(available_materials())
	var state := checkpoint()
	for id in draft.cost:
		var remaining := int(state.materials.get(id, 0)) - int(draft.cost[id])
		if remaining < 0:
			return false
		if remaining == 0:
			state.materials.erase(id)
		else:
			state.materials[id] = remaining
	match draft.reward:
		"coins":
			state.coins += draft.amount
		"xp":
			state.xp += field.experience_award(draft.amount)
		"material":
			var ledger := RunMaterialLedger.new()
			ledger.materials = state.materials
			ledger.add_material(draft.material, draft.amount)
		"skill":
			var runtime: SkillRuntime = field.alchemy_system.skills.runtime_for(draft.skill_id)
			if runtime == null or runtime.level >= UpgradeManager.MAX_SKILL_LEVEL:
				draft.reward = "level"
				draft.label = "等级 +1 · 技能点 +1"
			else:
				for skill in state.skills:
					if skill.id == draft.skill_id:
						skill.level += 1
	var result := draft.duplicate(true)
	if draft.reward == "level":
		state.level += 1
		if not field.quality_battle:
			state.skill_points = int(state.get("skill_points", 0)) + 1
		if state.level == 2 and field.level_two_rune_preclaimed():
			result.label = "等级 +1 · 符文已提前领取"
			state.level_alchemy_pending = field.quality_battle.runes.has_pending()
		else:
			state.level_alchemy_pending = field.quality_battle != null or field.has_free_skill_slot()
		state.level_alchemy_remaining = field.LEVEL_ALCHEMY_AUTO_DELAY if state.level_alchemy_pending else 0.0
		state.hp = field.max_health()
	if draft.reward == "rune":
		state.quality_quick_reward = String(field.run_manager.run_id) + ":" + POINT_ID
		state.level_alchemy_pending = true
		state.level_alchemy_remaining = field.LEVEL_ALCHEMY_AUTO_DELAY
	result.state = state
	var before: Dictionary = field.profile_store.snapshot()
	field.save.set_value(SECTION, "misses", result.misses)
	field.save.set_value(SECTION, field.run_manager.run_id + ":" + POINT_ID, result)
	if field.quality_battle:
		field.save.set_value("quality_run", "active", field.quality_checkpoint_record(state))
	if not field.profile_store.save_profile():
		field.profile_store.restore(before)
		return false
	receipt = result
	field.run_manager.ledger.materials = state.materials.duplicate(true)
	field.coins = state.coins
	field.level = state.level
	field.xp = state.xp
	field.skill_points = state.skill_points
	if result.reward == "rune":
		field.quality_battle.runes.enqueue(state.quality_quick_reward)
		field._level_alchemy_pending = state.level_alchemy_pending
		field._level_alchemy_remaining = state.level_alchemy_remaining
	if result.reward == "level":
		if field.quality_battle:
			field._sync_quality_skills(state.level)
		var restored: float = state.hp - field.hp
		field.hp = state.hp
		if restored > 0.0:
			field._show_restored_health(restored,field.player.position)
		field.present_level_gain()
	if result.reward == "skill":
		field.alchemy_system.apply_upgrade({"type": UpgradeManager.CAT_SKILL_UPGRADE, "skill_id": result.skill_id})
	field.alchemy_system.upgrades.rng.state = state.upgrade_rng_state
	field.workshop_combat.refresh_tracking(field.profile_store, field.run_manager.ledger)
	reveal_left = REVEAL_SECONDS
	return true

func tick(delta: float) -> void:
	reveal_left = maxf(0.0, reveal_left - delta)

func checkpoint() -> Dictionary:
	var state: Dictionary = field.capture_run()
	if field.field_events:
		state.quick_alchemy_position = field.player.position
	return state

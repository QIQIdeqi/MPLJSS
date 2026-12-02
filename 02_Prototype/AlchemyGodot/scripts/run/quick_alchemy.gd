extends RefCounted

const POINT_ID := "greyford_trial"
const SECTION := "quick_alchemy"
const MIN_MATERIALS := 2
const MAX_MATERIALS := 4
const REVEAL_SECONDS := 0.65
const RESULT_BEFORE_CHOICE_SECONDS := 0.55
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
var choosing := false

func setup(source: Node2D) -> void:
	field = source
	receipt = saved_receipt(field.save, field.run_manager.run_id)

static func saved_receipt(save: ConfigFile, run_id: String) -> Dictionary:
	if run_id.is_empty():
		return {}
	return save.get_value(SECTION, run_id + ":" + POINT_ID, {}).duplicate(true)

func available_materials() -> Dictionary:
	var ledger: RunMaterialLedger = field.run_manager.ledger
	var eligible := {}
	for id in MATERIALS.ids():
		if ledger.count(id) > 0:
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
		label = "等级 +1"
		if rng.randi_range(0, 1) == 1:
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
			state.xp += draft.amount
		"material":
			var ledger := RunMaterialLedger.new()
			ledger.materials = state.materials
			ledger.add_material(draft.material, draft.amount)
		"skill":
			var runtime: SkillRuntime = field.alchemy_system.skills.runtime_for(draft.skill_id)
			if runtime == null or runtime.level >= UpgradeManager.MAX_SKILL_LEVEL:
				draft.reward = "level"
				draft.label = "等级 +1"
			else:
				for skill in state.skills:
					if skill.id == draft.skill_id:
						skill.level += 1
	var result := draft.duplicate(true)
	result.candidates = []
	result.selected = {}
	if draft.reward == "level":
		state.level += 1
		var upgrades: RandomNumberGenerator = field.alchemy_system.upgrades.rng
		var previous_rng_state := upgrades.state
		result.candidates = field.alchemy_system.roll_upgrades()
		state.upgrade_rng_state = upgrades.state
		upgrades.state = previous_rng_state
	result.state = state
	var before: Dictionary = field.profile_store.snapshot()
	field.save.set_value(SECTION, "misses", result.misses)
	field.save.set_value(SECTION, field.run_manager.run_id + ":" + POINT_ID, result)
	if not field.profile_store.save_profile():
		field.profile_store.restore(before)
		return false
	receipt = result
	field.run_manager.ledger.materials = state.materials.duplicate(true)
	field.coins = state.coins
	field.level = state.level
	field.xp = state.xp
	if result.reward == "skill":
		field.alchemy_system.apply_upgrade({"type": UpgradeManager.CAT_SKILL_UPGRADE, "skill_id": result.skill_id})
	field.alchemy_system.upgrades.rng.state = state.upgrade_rng_state
	field.workshop_combat.refresh_tracking(field.profile_store, field.run_manager.ledger)
	reveal_left = REVEAL_SECONDS
	return true

func pending() -> bool:
	return not receipt.get("candidates", []).is_empty() and receipt.get("selected", {}).is_empty()

func tick(delta: float) -> void:
	reveal_left = maxf(-RESULT_BEFORE_CHOICE_SECONDS, reveal_left - delta)
	if reveal_left > -RESULT_BEFORE_CHOICE_SECONDS or not pending() or choosing or field.upgrade_ui.visible:
		return
	choosing = true
	field.upgrade_ui.offer(receipt.candidates)

func choose(pick: Dictionary) -> bool:
	if not choosing or not pending() or not receipt.candidates.has(pick):
		return false
	choosing = false
	var result := receipt.duplicate(true)
	result.selected = pick
	# Save the pre-choice state and the choice together. Restoring applies it once
	# to that state, even if the scene closed before it could apply live.
	if field.field_events:
		result.state = checkpoint()
	var before: Dictionary = field.profile_store.snapshot()
	field.save.set_value(SECTION, field.run_manager.run_id + ":" + POINT_ID, result)
	if not field.profile_store.save_profile():
		field.profile_store.restore(before)
		return false
	receipt = result
	return true

func checkpoint() -> Dictionary:
	var state: Dictionary = field.capture_run()
	if field.field_events:
		state.quick_alchemy_position = field.player.position
		state.quick_alchemy_branches = field.field_events.completed.duplicate(true)
		state.quick_alchemy_gate_cuts = field.boss_gate_cuts
		state.quick_alchemy_gate_ready = field.portal_ready
	return state

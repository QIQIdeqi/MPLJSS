extends RefCounted

const STAR_WORKSHOP := preload("res://scripts/alchemy/workshop_talents.gd")

const SKILLS := preload("res://scripts/skills/quality_skill_catalog.gd")
const MAIN := {"star":"fire_powder", "tide":"dew", "crystal":"earth_core", "aether":"magic_shard"}
const AUX := {
	"star":["dew","slag","nitrate_frost","copper_filings","ember_core"],
	"tide":["nitrate_frost","wind_crystal","gel_bead","poison_sac","mist_moss"],
	"crystal":["shale_flake","slag","mica_flake","glow_mycelium","shell_lime"],
	"aether":["copper_filings","gel_bead","glow_mycelium","mist_moss","wind_crystal"]
}
# Each family has five two-ingredient formulas, each with three groups of three outcomes.
const POTIONS := {"shape":"形体药剂", "mechanism":"机制药剂", "trigger":"触发药剂"}
const POTION_RECIPES := {
	"shape":["husk_gold","twine_vine"],
	"mechanism":["twine_vine","chime_seed"],
	"trigger":["chime_seed","husk_gold"],
}
const POTION_HINT := {"shape":"改变大小、数量或速度", "mechanism":"改变技能的运作方式", "trigger":"改变出手条件或攻击时机"}
const SEED_SKILL := "sk_soul_needle"
const TEACH_SKILL := "sk_fireball"
const FAMILY_NAMES := {"star":"星火", "tide":"潮汐", "crystal":"晶核", "aether":"以太"}
enum Buff { NONE, SWIRL, TWINS, PROTECT }

static var _by_material: Dictionary = _index_recipes()

static func _index_recipes() -> Dictionary:
	var index := {}
	for id: String in SKILLS.ids():
		if SKILLS.base_id(id) != id:
			continue
		var pair := recipe(id)
		if pair.is_empty():
			continue
		# Retain the first match in catalog order for either slot order.
		var direct: Dictionary = index.get_or_add(pair.main, {})
		var reverse: Dictionary = index.get_or_add(pair.aux, {})
		direct.get_or_add(pair.aux, id)
		reverse.get_or_add(pair.main, id)
	return index

static func recipe(id: String) -> Dictionary:
	if not SKILLS.known(id):
		return {}
	var family: String = SKILLS.family(id)
	var i: int = SKILLS.recipe_index(id) - 1
	if not MAIN.has(family) or i < 0 or i >= AUX[family].size():
		return {}
	return {"main":MAIN[family], "aux":AUX[family][i], "main_units":1,
		"aux_units":1, "rate":90-5*i, "potion":SKILLS.potion(id)}

static func potion_stock(profile) -> Dictionary:
	var stored: Variant = profile.save.get_value("quality_skills", "potions", {})
	var stock := {}
	for kind: String in POTIONS:
		var units: Variant = stored.get(kind, 0) if stored is Dictionary else 0
		stock[kind] = maxi(0, units) if units is int else 0
	return stock

static func potion_preview(profile, kind: String) -> Dictionary:
	if not POTION_RECIPES.has(kind):
		return {}
	var pair: Array = POTION_RECIPES[kind]
	var unlocked: bool = profile.save.get_value("quality_skills","manor_formulas",false) == true
	var limit := maxi(0, mini(profile.material_count(pair[0]),profile.material_count(pair[1]))) if unlocked else 0
	return {"main":pair[0], "aux":pair[1], "main_units":1, "aux_units":1, "rate":100,
		"unlocked":unlocked, "stock":potion_stock(profile)[kind], "max_batch":limit,
		"ready":limit > 0, "sequence":int(profile.save.get_value("quality_skills","potion_sequence",1))}

# The still has its own receipt. Brewing a modifier never advances the skill RNG or pity.
static func brew_potion(profile, kind: String, expected_stock: int, sequence: int, count: int = 1) -> Dictionary:
	if not POTION_RECIPES.has(kind) or sequence < 1 or count < 1 or expected_stock < 0:
		return {"ok":false, "message":"请选择变剂配方和炼制数量。"}
	var latest: Dictionary = profile.save.get_value("quality_skills","potion_receipt",{})
	if latest.get("sequence") == sequence and latest.get("kind") == kind and latest.get("before") == expected_stock and latest.get("count") == count:
		return latest.duplicate()
	var p := potion_preview(profile,kind)
	if not p.unlocked:
		return {"ok":false, "message":"击败庄园主，取得变剂配方。"}
	if p.sequence != sequence or p.stock != expected_stock or count > p.max_batch or count > 9223372036854775807 - expected_stock:
		return {"ok":false, "message":"素材不足或库存已变化，请重新查看配方。"}
	var backup: Dictionary = profile.snapshot()
	var supply := potion_stock(profile)
	for id: String in POTION_RECIPES[kind]:
		profile.material_inventory[id] = profile.material_count(id) - count
	supply[kind] += count
	var receipt := {"ok":true, "sequence":sequence, "kind":kind, "before":expected_stock,
		"after":supply[kind], "count":count, "message":"炼成%s ×%d，可在「技能炼金」中使用。" % [POTIONS[kind],count]}
	profile.save.set_value("quality_skills","potions",supply)
	profile.save.set_value("quality_skills","potion_sequence",sequence + 1)
	profile.save.set_value("quality_skills","potion_receipt",receipt.duplicate())
	if not profile.save_profile():
		profile.restore(backup)
		return {"ok":false, "message":"保存失败，变剂素材已退回。"}
	return receipt

static func candidates(base: String, potion: String = "") -> Array:
	if not SKILLS.SKILLS.has(base) or SKILLS.base_id(base) != base:
		return []
	if potion == "":
		return [base]
	var group := POTIONS.keys().find(potion)
	if group < 0:
		return []
	var start := SKILLS.number(base) + 1 + group * 3
	return [SKILLS.from_number(start), SKILLS.from_number(start + 1), SKILLS.from_number(start + 2)]

static func match_materials(first: String, second: String) -> String:
	if first.is_empty() or second.is_empty() or first == second:
		return ""
	if not _by_material.has(first):
		return ""
	return _by_material[first].get(second, "")

static func _capacity(profile, p: Dictionary) -> int:
	# Reserve a full recipe per attempt. Savings never start an extra attempt.
	@warning_ignore("integer_division")
	var main := int(profile.material_count(p.main)) / int(p.main_units)
	@warning_ignore("integer_division")
	var aux := int(profile.material_count(p.aux)) / int(p.aux_units)
	var limit := maxi(0, mini(main, aux))
	return limit if p.potion == "" else mini(limit, potion_stock(profile)[p.potion])

static func max_batch(profile, id: String) -> int:
	var p := recipe(id)
	return 0 if p.is_empty() else _capacity(profile, p)

static func boosted_rate(p: Dictionary, buff: int) -> int:
	var rate := int(p.get("rate", 0))
	if buff == Buff.SWIRL and rate > 0 and rate < 95:
		return mini(95, rate + 10)
	return rate

static func preview(profile, id: String, potion: String = "") -> Dictionary:
	var p := recipe(id)
	if p.is_empty():
		return {}
	if p.potion != "" and not potion.is_empty() and p.potion != potion:
		return {}
	id = SKILLS.base_id(id)
	if potion != "":
		p.potion = potion
	p.options = candidates(id,p.potion)
	if p.options.is_empty():
		return {}
	p.stock = int(profile.quality_skill_stock().get(id, 0))
	var story: Dictionary = profile.save.get_value("story_workbench","progress",{})
	p.teaching = p.potion == "" and id == TEACH_SKILL and not profile.has_crafted_skill(id) and bool(story.get("facts",{}).get("c01_cleared",false))
	if p.potion == "" and id == "sk_mist_flask" and profile.save.get_value("trial","foraged",false) and not profile.has_crafted_skill(id):
		p.teaching = true
	var pity: Dictionary = profile.save.get_value("quality_skills", "pity", {})
	p.failures = clampi(int(pity.get(id, 0)), 0, 3)
	STAR_WORKSHOP.adjust_preview(profile,id,p)
	p.max_batch = _capacity(profile, p)
	p.ready = p.max_batch > 0
	p.sequence = int(profile.save.get_value("quality_skills", "next_sequence", 1))
	return p

static func brew(profile, id: String, expected_stock: int, sequence: int, potion: String = "") -> Dictionary:
	return brew_batch(profile, id, expected_stock, sequence, 1, Buff.NONE, potion)

static func brew_batch(profile, id: String, expected_stock: int, sequence: int, count: int, buff: int, potion: String = "") -> Dictionary:
	return _settle(profile,id,expected_stock,sequence,count,buff,potion,{})

# Project the same RNG and talent changes in an isolated copy. No materials,
# counters, gifts, ownership or UI state change while awaiting a provider.
static func forecast_prayer(profile, id: String, expected_stock: int, sequence: int, count: int, buff: int, potion: String) -> Dictionary:
	var checked := _check(profile,id,expected_stock,sequence,count,buff,potion)
	if not checked.has("forecast"):
		return checked
	var copy := ProfileStore.new()
	copy.save = ConfigFile.new()
	copy.restore(profile.snapshot(),false)
	var p: Dictionary = checked.forecast
	var projected := _roll_batch(copy,id,p.duplicate(true),count,buff)
	var relevant := [id,p,count,buff,projected.outputs,projected.gained,projected.pity,
		profile.material_count(p.main),profile.material_count(p.aux),potion_stock(profile),
		STAR_WORKSHOP.ranks(profile),STAR_WORKSHOP.state(profile)]
	return {"forecast":p,"actions":projected.outputs.keys(),"stamp":JSON.stringify(relevant,"",true,true).sha256_text()}

static func _check(profile, id: String, expected_stock: int, sequence: int, count: int, buff: int, potion: String) -> Dictionary:
	if candidates(id,potion).is_empty():
		return {"ok":false, "message":"请选择基础配方和有效的药剂。"}
	if count < 1 or buff < Buff.NONE or buff > Buff.PROTECT or sequence < 1 or expected_stock < 0:
		return {"ok":false, "message":"炉数或加成无效，请重新开炉。"}
	var latest: Dictionary = profile.save.get_value("quality_skills", "receipt", {})
	if (latest.get("sequence", -1) == sequence and latest.get("base", "") == id
			and latest.get("potion","") == potion
			and latest.get("input_stock",latest.get("before",-1)) == expected_stock and latest.get("count", 1) == count
			and latest.get("buff", Buff.NONE) == buff):
		return latest.duplicate(true)
	var p := preview(profile, id, potion)
	if p.is_empty() or p.sequence != sequence or p.stock != expected_stock or count > p.max_batch:
		return {"ok":false, "message":"库存或炉次已经变化，请重新查看配方。"}
	return {"forecast":p}

static func _settle(profile, id: String, expected_stock: int, sequence: int, count: int, buff: int, potion: String, bundle: Dictionary) -> Dictionary:
	var checked := _check(profile,id,expected_stock,sequence,count,buff,potion) if bundle.is_empty() else forecast_prayer(profile,id,expected_stock,sequence,count,buff,potion)
	if not checked.has("forecast"):
		return checked
	var p: Dictionary = checked.forecast
	var backup: Dictionary = profile.snapshot()
	var aliases := {}
	var first := false
	if not bundle.is_empty():
		if bundle.get("stamp") != checked.stamp or checked.actions.is_empty():
			return {"ok":false,"message":"炉次已变，请重新查看配方。"}
		var first_id: String = bundle.get("aliases",{}).get(checked.actions[0],"")
		first = not profile.has_crafted_skill(first_id)
		if not load("res://scripts/ai/prayer/archive.gd").install(profile,bundle,checked.actions):
			profile.restore(backup)
			return {"ok":false,"message":"成品资源未能归档，材料已保留。"}
		aliases = bundle.aliases
	var result := _roll_batch(profile,id,p,count,buff,aliases)
	if not aliases.is_empty():
		result.first = first
		# The input recipe is the replay key. The receipt shows the stock of the actual product.
		result.input_stock = p.stock
		result.before = int(profile.quality_skill_stock().get(result.skill,0))
		result.after = result.before + int(result.outputs[result.skill])
		result.prayer = bundle.refs[result.skill].operation
	profile.material_inventory[p.main] = profile.material_count(p.main) - result.spent_main
	profile.material_inventory[p.aux] = profile.material_count(p.aux) - result.spent_aux
	if result.learned:
		var stock: Dictionary = profile.quality_skill_stock()
		for output: String in result.outputs:
			stock[output] = int(stock.get(output,0)) + int(result.outputs[output])
			profile.record_crafted_skill(output)
		profile.write_quality_stock(stock)
		if potion != "":
			var supply := potion_stock(profile)
			supply[potion] -= result.successes
			profile.save.set_value("quality_skills", "potions", supply)
	var pity: Dictionary = profile.save.get_value("quality_skills", "pity", {}).duplicate(true)
	if result.pity == 0:
		pity.erase(id)
	else:
		pity[id] = result.pity
	profile.save.set_value("quality_skills", "pity", pity)
	profile.save.set_value("quality_skills", "next_sequence", sequence + count)
	profile.save.set_value("quality_skills", "receipt", result.duplicate(true))
	if not profile.save_profile():
		profile.restore(backup)
		return {"ok":false, "message":"保存失败，材料已保留，可重试。"}
	return result

static func _roll_batch(profile, id: String, p: Dictionary, count: int, buff: int, aliases: Dictionary = {}) -> Dictionary:
	var talents := STAR_WORKSHOP.ranks(profile)
	var ledger := STAR_WORKSHOP.state(profile)
	var teaching := bool(p.teaching)
	var copies := 2 if buff == Buff.TWINS else 1
	var successes := 0
	var guaranteed := 0
	var rng := RandomNumberGenerator.new()
	var choice := RandomNumberGenerator.new()
	var outputs := {}
	for i in count:
		# Preserve the per-attempt sequence, even on failure or guaranteed success.
		if i > 0:
			p.teaching = false
			p.rate = p.base_rate
			STAR_WORKSHOP.adjust_preview(profile, id, p, talents)
		if p.failures >= 3 and not p.teaching:
			guaranteed += 1
		p.rate = boosted_rate(p, buff)
		rng.seed = ("%s:quality:%s:%s" % [profile.workshop.seed, id, p.sequence + i]).hash()
		var learned: bool = rng.randf() < float(p.rate) / 100.0 or p.rate == 100
		var output := id
		if learned:
			if p.potion != "":
				# Keep outcome RNG independent of talent rolls, batch size and replay.
				choice.seed = ("%s:formula:%s:%s:%s" % [profile.workshop.seed,id,p.potion,p.sequence+i]).hash()
				output = p.options[choice.randi_range(0,2)]
			output = aliases.get(output,output)
			outputs[output] = int(outputs.get(output,0)) + copies
		STAR_WORKSHOP.record_brew(profile, output, p, learned, rng, copies, talents)
		if learned:
			successes += 1
			p.failures = 0
		else:
			p.failures += 1

	var produced := successes * copies
	var failures := count - successes
	var refunded := guaranteed if buff == Buff.SWIRL or buff == Buff.PROTECT else 0
	var spent_main := successes * int(p.main_units) + (0 if buff == Buff.PROTECT else failures)
	var spent_aux := successes * int(p.aux_units) - refunded
	var talent_note := _talent_note(outputs, ledger, STAR_WORKSHOP.state(profile))
	var first_output: String = outputs.keys()[0] if successes > 0 else id
	var names := PackedStringArray()
	for output: String in outputs:
		names.append("%s ×%d" % [SKILLS.title(output), outputs[output]])
	var message := "炼成" + "、".join(names) + "。"
	if successes == 0:
		message = "本次失手，消耗 %d 份主料，辅料全数保留。" % spent_main if spent_main > 0 else "护料生效，材料全数保留。"
	if not talent_note.is_empty():
		message += "　" + talent_note
	return {
		"ok":true, "learned":successes > 0, "skill":first_output, "base":id, "potion":p.potion,
		"gained":{}, "outputs":outputs, "sequence":p.sequence, "count":count, "buff":buff,
		"before":p.stock, "after":p.stock + produced if p.potion == "" else p.stock, "first":successes > 0 and not profile.has_crafted_skill(first_output),
		"successes":successes, "failures":failures, "produced":produced, "extra":produced - successes,
		"spent_main":spent_main, "spent_aux":spent_aux, "pity":p.failures, "guaranteed":guaranteed,
		"refunded":refunded, "teaching":teaching, "talent_note":talent_note, "message":message,
	}

static func _talent_note(outputs: Dictionary, before: Dictionary, after: Dictionary) -> String:
	var notes := PackedStringArray()
	if after.get("hot_used", false) and not before.get("hot_used", false):
		notes.append("看火择方已用")
	var samples := 0
	for id: String in outputs:
		samples += int(after.get("samples", {}).get(id, 0)) - int(before.get("samples", {}).get(id, 0))
	if samples > 0:
		notes.append("试方签 ×%d" % samples)
	if after.get("charged", false) and not before.get("charged", false):
		notes.append("炉纹已点亮")
	return "　".join(notes)

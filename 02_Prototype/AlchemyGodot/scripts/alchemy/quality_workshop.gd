extends RefCounted

const STAR_WORKSHOP := preload("res://scripts/alchemy/workshop_talents.gd")

const SKILLS := preload("res://scripts/skills/quality_skill_catalog.gd")
const MAIN := {"star":"fire_powder", "tide":"dew", "crystal":"earth_core", "aether":"magic_shard"}
const AUX := {
	"star":["dew","nitrate_frost","slag","mist_moss","shale_flake","glow_mycelium","copper_filings","shell_lime","wind_crystal","gel_bead","mica_flake","ember_core"],
	"tide":["mist_moss","shale_flake","wind_crystal","nitrate_frost","gel_bead","shell_lime","poison_sac","copper_filings","mica_flake","glow_mycelium","slag","ember_core"],
	"crystal":["shale_flake","wind_crystal","nitrate_frost","mist_moss","slag","shell_lime","gel_bead","copper_filings","mica_flake","glow_mycelium","poison_sac","ember_core"],
	"aether":["wind_crystal","slag","nitrate_frost","mist_moss","gel_bead","poison_sac","shale_flake","copper_filings","shell_lime","glow_mycelium","mica_flake","ember_core"]
}
const MAIN_UNITS := [1,2,3,3,4,5,5,6,7,7,8,9]
const AUX_UNITS := [1,1,1,2,2,2,3,3,3,4,4,4]
const SEED_SKILL := "sk_soul_needle"
const TEACH_SKILL := "sk_thunder_salt"
const FAMILY_NAMES := {"star":"星火", "tide":"潮汐", "crystal":"晶核", "aether":"以太"}
const QUALITY_NAMES := {"common":"普通", "fine":"精良", "epic":"史诗"}
const QUALITY_COLORS := {"common":Color("#9dc9ec"), "fine":Color("#d5a9e7"), "epic":Color("#edcb7e")}
enum Buff { NONE, SWIRL, TWINS, PROTECT }

static var _by_material: Dictionary = _index_recipes()

static func _index_recipes() -> Dictionary:
	var index := {}
	for id: String in SKILLS.ids():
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
	var family: String = SKILLS.family(id)
	var i: int = SKILLS.recipe_index(id) - 1
	if not MAIN.has(family) or i < 0 or i >= 12:
		return {}
	return {"main":MAIN[family], "aux":AUX[family][i], "main_units":MAIN_UNITS[i],
		"aux_units":AUX_UNITS[i], "rate":90-5*i}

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
	return maxi(0, mini(main, aux))

static func max_batch(profile, id: String) -> int:
	var p := recipe(id)
	return 0 if p.is_empty() else _capacity(profile, p)

static func boosted_rate(p: Dictionary, buff: int) -> int:
	var rate := int(p.get("rate", 0))
	if buff == Buff.SWIRL and rate > 0 and rate < 95:
		return mini(95, rate + 10)
	return rate

static func preview(profile, id: String) -> Dictionary:
	var p := recipe(id)
	if p.is_empty():
		return {}
	p.stock = int(profile.quality_skill_stock().get(id, 0))
	var story: Dictionary = profile.save.get_value("story_workbench","progress",{})
	p.teaching = id == TEACH_SKILL and not profile.has_crafted_skill(id) and bool(story.get("facts",{}).get("c01_cleared",false))
	if id == "sk_mist_flask" and profile.save.get_value("trial","foraged",false) and not profile.has_crafted_skill(id):
		p.teaching = true
	var pity: Dictionary = profile.save.get_value("quality_skills", "pity", {})
	p.failures = clampi(int(pity.get(id, 0)), 0, 3)
	STAR_WORKSHOP.adjust_preview(profile,id,p)
	p.max_batch = _capacity(profile, p)
	p.ready = p.max_batch > 0
	p.sequence = int(profile.save.get_value("quality_skills", "next_sequence", 1))
	return p

static func brew(profile, id: String, expected_stock: int, sequence: int) -> Dictionary:
	return brew_batch(profile, id, expected_stock, sequence, 1, Buff.NONE)

static func brew_batch(profile, id: String, expected_stock: int, sequence: int, count: int, buff: int) -> Dictionary:
	if count < 1 or buff < Buff.NONE or buff > Buff.PROTECT or sequence < 1 or expected_stock < 0:
		return {"ok":false, "message":"炉数或加成无效，请重新开炉。"}
	var latest: Dictionary = profile.save.get_value("quality_skills", "receipt", {})
	if (latest.get("sequence", -1) == sequence and latest.get("skill", "") == id
			and latest.get("before", -1) == expected_stock and latest.get("count", 1) == count
			and latest.get("buff", Buff.NONE) == buff):
		return latest.duplicate(true)
	var p := preview(profile, id)
	if p.is_empty() or p.sequence != sequence or p.stock != expected_stock or count > p.max_batch:
		return {"ok":false, "message":"库存或炉次已经变化，请重新查看配方。"}
	var backup: Dictionary = profile.snapshot()
	var result := _roll_batch(profile, id, p, count, buff)
	profile.material_inventory[p.main] = profile.material_count(p.main) - result.spent_main
	profile.material_inventory[p.aux] = profile.material_count(p.aux) - result.spent_aux
	if result.learned:
		var stock: Dictionary = profile.quality_skill_stock()
		stock[id] = result.after
		profile.save.set_value("quality_skills", "stock", stock)
		profile.record_crafted_skill(id)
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

static func _roll_batch(profile, id: String, p: Dictionary, count: int, buff: int) -> Dictionary:
	var talents := STAR_WORKSHOP.ranks(profile)
	var ledger := STAR_WORKSHOP.state(profile)
	var teaching := bool(p.teaching)
	var copies := 2 if buff == Buff.TWINS else 1
	var successes := 0
	var guaranteed := 0
	var rng := RandomNumberGenerator.new()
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
		STAR_WORKSHOP.record_brew(profile, id, p, learned, rng, copies, talents)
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
	var talent_note := _talent_note(id, ledger, STAR_WORKSHOP.state(profile))
	var message := "炼成%s ×%d，现有 %d 份。" % [SKILLS.title(id), produced, p.stock + produced]
	if successes == 0:
		message = "本次失手，消耗 %d 份主料，辅料全数保留。" % spent_main if spent_main > 0 else "护料生效，材料全数保留。"
	if not talent_note.is_empty():
		message += "　" + talent_note
	return {
		"ok":true, "learned":successes > 0, "skill":id, "sequence":p.sequence, "count":count, "buff":buff,
		"before":p.stock, "after":p.stock + produced, "first":successes > 0 and not profile.has_crafted_skill(id),
		"successes":successes, "failures":failures, "produced":produced, "extra":produced - successes,
		"spent_main":spent_main, "spent_aux":spent_aux, "pity":p.failures, "guaranteed":guaranteed,
		"refunded":refunded, "teaching":teaching, "talent_note":talent_note, "message":message,
	}

static func _talent_note(id: String, before: Dictionary, after: Dictionary) -> String:
	var notes := PackedStringArray()
	if after.get("hot_used", false) and not before.get("hot_used", false):
		notes.append("看火择方已用")
	var samples := int(after.get("samples", {}).get(id, 0)) - int(before.get("samples", {}).get(id, 0))
	if samples > 0:
		notes.append("试方签 ×%d" % samples)
	if after.get("charged", false) and not before.get("charged", false):
		notes.append("炉纹已点亮")
	return "　".join(notes)

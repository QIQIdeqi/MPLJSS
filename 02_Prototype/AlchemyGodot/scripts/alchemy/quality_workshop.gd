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
	for id: String in SKILLS.ids():
		var pair := recipe(id)
		if (pair.main == first and pair.aux == second) or (pair.main == second and pair.aux == first):
			return id
	return ""

static func preview(profile, id: String) -> Dictionary:
	var p := recipe(id)
	if p.is_empty():
		return {}
	p.stock = int(profile.quality_skill_stock().get(id, 0))
	var story: Dictionary = profile.save.get_value("story_workbench","progress",{})
	p.teaching = id == TEACH_SKILL and not profile.has_crafted_skill(id) and bool(story.get("facts",{}).get("c01_cleared",false))
	var pity: Dictionary = profile.save.get_value("quality_skills", "pity", {})
	p.failures = clampi(int(pity.get(id, 0)), 0, 3)
	STAR_WORKSHOP.adjust_preview(profile,id,p)
	p.ready = profile.material_count(p.main) >= p.main_units and profile.material_count(p.aux) >= p.aux_units
	p.sequence = int(profile.save.get_value("quality_skills", "next_sequence", 1))
	return p

static func brew(profile, id: String, expected_stock: int, sequence: int) -> Dictionary:
	var p := preview(profile, id)
	var latest: Dictionary = profile.save.get_value("quality_skills", "receipt", {})
	if latest.get("sequence", -1) == sequence and latest.get("skill", "") == id and latest.get("before", -1) == expected_stock:
		return latest.duplicate(true)
	if p.is_empty() or p.sequence != sequence or p.stock != expected_stock or not p.ready:
		return {"ok":false, "message":"库存或炉次已经变化，请重新查看配方。"}
	var backup: Dictionary = profile.snapshot()
	var rng := RandomNumberGenerator.new()
	rng.seed = ("%s:quality:%s:%s" % [profile.workshop.seed, id, sequence]).hash()
	var learned: bool = rng.randf() < float(p.rate)/100.0 or p.rate == 100
	var pity: Dictionary = profile.save.get_value("quality_skills", "pity", {}).duplicate(true)
	profile.material_inventory[p.main] = profile.material_count(p.main) - (int(p.main_units) if learned else 1)
	if learned:
		profile.material_inventory[p.aux] = profile.material_count(p.aux) - int(p.aux_units)
		var stock: Dictionary = profile.quality_skill_stock()
		stock[id] = expected_stock + 1
		profile.save.set_value("quality_skills", "stock", stock)
		profile.record_crafted_skill(id)
		pity.erase(id)
	else:
		pity[id] = mini(3, int(p.failures) + 1)
	var message := "炼成%s ×1，现有 %d 份。出战时可携带 1 份供本局使用。" % [SKILLS.title(id), expected_stock + 1]
	if not learned:
		message = "本炉失手，消耗 1 份主料，辅料全数保留。"
	message += STAR_WORKSHOP.record_brew(profile,id,p,learned,rng)
	var result := {"ok":true,"learned":learned,"before":expected_stock,"sequence":sequence,"skill":id,"message":message}
	profile.save.set_value("quality_skills","pity",pity)
	profile.save.set_value("quality_skills","next_sequence",sequence+1)
	profile.save.set_value("quality_skills","receipt",result)
	if not profile.save_profile():
		profile.restore(backup)
		return {"ok":false, "message":"保存失败，材料已保留，可重试。"}
	return result

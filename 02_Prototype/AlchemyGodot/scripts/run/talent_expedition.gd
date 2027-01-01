extends RefCounted
## The village owns purchases. A departure locks these values for its entire run.
const RUNE_CATALOG := preload("res://scripts/skills/quality_rune_catalog.gd")
const CHART := preload("res://data/talents/star_chart.gd")

func stat_bonus(key: String) -> float:
	return float(CHART.TABLE.parameters.stat_steps[key]) * int(stats.get(key, 0))

func params(id: String) -> Dictionary:
	return CHART.TABLE.by_id[id].params

var ranks := {}
var stats := {}
var prep := {}
var experience_remainder := 0
var revived := false
var battle_clock := 0.0
var next_joint_bolt := 0.0
var elite_drops := 0
var qualifying_kills := 0
var boss_killed := false
var bounty_done := false
var completed_sites := {}
var compass_sites := {}
var compass_claim := ""

func capture() -> Dictionary:
	return {"ranks":ranks.duplicate(), "stats":stats.duplicate(), "prep":prep.duplicate(true),
		"xp_remainder":experience_remainder, "revived":revived, "clock":battle_clock,
		"next_joint_bolt":next_joint_bolt, "elite_drops":elite_drops, "kills":qualifying_kills,
		"boss":boss_killed, "bounty":bounty_done, "events":completed_sites.duplicate(),
		"compass_sites":compass_sites.duplicate(), "compass_claim":compass_claim}

func restore(data: Dictionary) -> void:
	ranks = data.get("ranks", {}).duplicate()
	stats = data.get("stats", {}).duplicate()
	prep = data.get("prep", {}).duplicate(true)
	experience_remainder = clampi(int(data.get("xp_remainder", 0)), 0, 99)
	revived = data.get("revived", false)
	battle_clock = data.get("clock", 0.0)
	next_joint_bolt = data.get("next_joint_bolt", 0.0)
	elite_drops = clampi(int(data.get("elite_drops", 0)), 0, int(params("w4").drops))
	qualifying_kills = int(data.get("kills", 0))
	boss_killed = data.get("boss", false)
	bounty_done = data.get("bounty", false)
	completed_sites = data.get("events", {}).duplicate()
	compass_sites = data.get("compass_sites", {}).duplicate()
	compass_claim = data.get("compass_claim", "")
	if not CHART.ENABLED:
		# Preserve ordinary settlement progress, but never revive perks on resume.
		ranks = {}
		stats = {}
		prep = {"ok":true} if not prep.is_empty() else {}
		compass_sites = {}
		compass_claim = ""
		experience_remainder = 0

func orb_experience() -> int:
	experience_remainder += 100 + int(stat_bonus("xp"))
	var gained := floori(experience_remainder / 100.0)
	experience_remainder %= 100
	return gained

func attack_scale() -> float:
	return 1.0 + stat_bonus("attack")

func extra_health() -> float:
	return stat_bonus("hp")

func strong_enemy(target: Dictionary) -> bool:
	return target.get("boss", false) or target.get("elite", false) or target.get("event_role", "") == "elite"

func joint_hit(target: Dictionary, skill: String, active: Array) -> bool:
	if not ranks.get("c4", 0) or skill not in active or not strong_enemy(target) or target.hp <= 0.0:
		return false
	var rules := params("c4")
	var hits: Dictionary = target.get("talent_skill_hits", {})
	for source in hits.keys():
		if battle_clock - float(hits[source]) > rules.window:
			hits.erase(source)
	hits[skill] = battle_clock
	target.talent_skill_hits = hits
	if hits.size() < rules.distinct or battle_clock < next_joint_bolt:
		return false
	next_joint_bolt = battle_clock + rules.delay
	hits.clear()
	return true

func record_defeat(entry: Dictionary, active: Array) -> String:
	if entry.get("summoned", false) or entry.get("training_dummy", false):
		return ""
	qualifying_kills += 1
	boss_killed = boss_killed or entry.get("boss", false)
	if strong_enemy(entry) and prep.get("bounty_skill", "") in active:
		bounty_done = true
	var material := String(prep.get("elite_material", ""))
	var natural: bool = entry.get("expedition_elite", false) or (entry.get("elite", false) and not entry.has("event_role"))
	if not material.is_empty() and elite_drops < params("w4").drops and natural and not entry.get("boss", false):
		elite_drops += 1
		return material
	return ""

func discover(site: String, run_id: String, runes) -> bool:
	if not prep.get("compass", false) or not compass_claim.is_empty() or site.is_empty() or compass_sites.has(site) or compass_sites.size() >= params("w8").sites:
		return false
	var options: Array = runes.compass_choices(compass_sites.values())
	if options.is_empty():
		return false
	compass_sites[site] = options[posmod(hash([run_id, site, "compass"]), options.size())]
	return true

func compass_name(site: String) -> String:
	if not compass_claim.is_empty() and compass_claim != site:
		return ""
	return String(RUNE_CATALOG.NAMES.get(compass_sites.get(site, ""), ""))

func complete(site: String, run_id: String, runes) -> bool:
	if site.is_empty() or completed_sites.has(site):
		return false
	completed_sites[site] = true
	if compass_claim.is_empty() and compass_sites.has(site) and runes.grant_bag(run_id + ":compass", compass_sites[site]):
		compass_claim = site
	return true

func settlement(safe: bool, unused_charge: bool) -> Dictionary:
	return {"kills":qualifying_kills, "boss":boss_killed, "events":completed_sites.size(),
		"safe":safe, "bounty_done":bounty_done, "unused_charge":unused_charge}

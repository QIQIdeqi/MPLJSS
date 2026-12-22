extends SceneTree

const RULES := preload("res://scripts/run/quality_reactions.gd")
const SKILLS := preload("res://scripts/skills/quality_skill_catalog.gd")
const STARS := preload("res://data/talents/star_chart.gd")
const BASE := preload("res://scripts/skills/combat_affix_table.gd")
const DATA := preload("res://data/skills/skill_data.gd")
const BREW := preload("res://scripts/brew.gd")
var count := 0
var failures := 0

func check(ok: bool, label: String) -> void:
	count += 1
	if not ok:
		failures += 1
		push_error(label)

func _initialize() -> void:
	var broken := BASE.new()
	broken.rows.append({"id":"x","effect":"", "trigger":["a","a"],"tag":[]})
	broken.rows.append({"id":"x","effect":"abc","trigger":[],"tag":["a"]})
	check(broken.validate().size() >= 5, "reject ambiguous events and keys")
	for table in [SKILLS.TABLE,RULES.TABLE,STARS.TABLE,DATA.TRAITS]:
		check(table.compile_index() and table.validate().is_empty() and table.by_id.size() == table.rows.size(), "indexed table")
		for row in table.rows:
			check(table.by_effect[row.effect].count(row.id) == 1 and table.by_tag[row.tag[0]].has(row.id), row.id)
	check(DATA.ON_HIT == {"星火":"mark","潮汐":"slow","以太":"heal"} and DATA.TRAITS.by_trigger.contact == ["crystal"], "family events")
	var brew := BREW.new()
	brew.support = 1
	brew.support_count = 2
	check(brew.trait_weights() == {0:20,1:75,2:20}, "old support weights and slot IDs")
	var pill := {"skill":1,"level":1,"quality":0,"trait":-1}
	var base := brew.skill_stats(pill)
	for slot in 3:
		pill.trait = slot
		var info := brew.skill_stats(pill)
		check(info.damage == roundf(base.damage * (1.1 if slot == 0 else 1.0)) and is_equal_approx(info.range,base.range * (1.15 if slot == 1 else 1.0)) and is_equal_approx(info.cd,base.cd * (0.9 if slot == 2 else 1.0)), "pill modifiers %d" % slot)
	brew.free()
	check(SKILLS.TABLE.by_trigger.cast.size() == 44, "all active skills")
	var seen := {}
	for id in SKILLS.ids():
		var record := SKILLS.definition(id)
		var row: Dictionary = SKILLS.TABLE.by_id[id]
		var key := "%s:%s" % [row.family, row.slot]
		check(not seen.has(key) and row.slot > 0 and row.slot <= 12, key)
		seen[key] = true
		check(RULES.FORM_LABELS.has(RULES.form(id)) and RULES.TABLE.parameters.budget.has(record.quality), id)
		check(record.cooldowns > 0.0 and not record.description.is_empty() and not record.name.is_empty(), id)
	check(RULES.TABLE.by_trigger.charged.size() == 24 and RULES.TABLE.by_trigger.blend_slot.size() == 12, "all recipes and accents")
	var routes := {"5":"screen","41":"boost","32":"relay","311":"domain","221":"joint","2111":"blend"}
	for family in SKILLS.FAMILY_NAMES:
		for shape in RULES.SHAPES:
			var id := "%s_%s" % [family,shape]
			check(RULES.effect_for({"kind":id}) == routes[shape], id)
		for accent in SKILLS.FAMILY_NAMES:
			if accent != family:
				check(not RULES.blend_title(family,accent).is_empty(), "blend")
	check(STARS.NODES.size() == 69 and STARS.TABLE.by_trigger.stats.size() == 48, "origin, 48 small and 20 major nodes")
	for key in STARS.TABLE.by_trigger.stats:
		check(STARS.TABLE.parameters.stat_steps.has(STARS.TABLE.by_id[key].effect), key)
	for link in STARS.LINKS:
		check(STARS.NODES.has(link[0]) and STARS.NODES.has(link[1]), "star chart endpoints")
	print("COMBAT_AFFIX_CATALOG checks=",count," failures=",failures)
	quit(int(failures > 0))

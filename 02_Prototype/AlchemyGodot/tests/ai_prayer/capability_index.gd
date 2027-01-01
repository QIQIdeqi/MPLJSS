extends SceneTree
## Rebuild the review index from the real resources and resolved rune whitelist.
## No profile, player slot, generator request or imported asset is needed.
const CATALOG := preload("res://scripts/skills/quality_skill_catalog.gd")
const RUNE := preload("res://scripts/skills/quality_rune_catalog.gd")
const WORKSHOP := preload("res://scripts/alchemy/quality_workshop.gd")
static var TRAIT := preload("res://data/skills/trait_affixes.tres")
static var RESONANCE := preload("res://data/skills/resonance_affixes.tres")
const STAR := preload("res://data/talents/star_chart.gd")
const RULE := preload("res://scripts/skills/ability_recipe.gd")

var failed := []
var checks := 0

func check(ok: bool, what: String) -> void:
	checks += 1
	if not ok:
		failed.append(what)

func _hosts(id: String) -> Array:
	var list := []
	for rune: String in RUNE.ALL_RUNES:
		if RUNE.supports(id, rune):
			list.append(rune)
	return list

func _initialize() -> void:
	var data := {"units":{"distance_px":64, "time":"s", "fraction":1.0},
		"recipes":{}, "actions":{}, "traits":{}, "runes":{}, "resonance":{}, "stars":{}}
	for table in [CATALOG.TABLE,TRAIT,RUNE.TABLE,RESONANCE,STAR.TABLE]:
		check(table.compile_index() and table.validate().is_empty(),table.resource_path)
	data.potions = {}
	for kind: String in WORKSHOP.POTIONS:
		var pair: Array = WORKSHOP.POTION_RECIPES[kind]
		check(pair.size()==2 and pair[0]!=pair[1] and WORKSHOP.match_materials(pair[0],pair[1]).is_empty(),"distinct still formula "+kind)
		data.potions[kind] = {"name":WORKSHOP.POTIONS[kind],"pair":pair,"per_input":1,"rate":100,
			"initial":0,"unlock":"manor_formulas","sequence":"potion_sequence"}
	check(data.potions.size()==3,"modifier formulas")
	data.balance = {"revision":RULE.RULES.REVISION,"unit":RULE.RULES.UNIT,"charge_ms":RULE.HOLD_MS,
		"base":RULE.RULES.DATA.BASE,"terms":RULE.RULES.DATA.TERMS,"prices":RULE.RULES.DATA.PRICES,
		"owner":"ability_balance.gd","stages":["recipe","native_action","quote","native_cast","actual_receipt"]}
	for id in CATALOG.base_ids():
		var p := WORKSHOP.recipe(id)
		check(p.main_units == 1 and p.aux_units == 1 and p.rate in [70,75,80,85,90],"recipe "+id)
		check(WORKSHOP.match_materials(p.main,p.aux)==id,"recipe order "+id)
		var options := {}
		for kind in ["","shape","mechanism","trigger"]:
			var items := WORKSHOP.candidates(id,kind)
			check(items.size() == (1 if kind=="" else 3),"potion "+id+kind)
			for source in items:
				check(CATALOG.base_id(source)==id and CATALOG.potion(source)==kind,"origin "+source)
			options["base" if kind=="" else kind] = items
		p.outcomes = options
		data.recipes[id] = p
	for row: Dictionary in CATALOG.TABLE.rows:
		var definition := CATALOG.definition(row.id)
		var values: Dictionary = row["values"]
		check(values.number == data.actions.size()+1 and CATALOG.from_number(values.number)==row.id,"dispatch "+row.id)
		check(row.trigger == ["cast"] and row.effect == definition.behavior,"behavior "+row.id)
		check(row.family == definition.family and TRAIT.by_id.has(row.family),"family "+row.id)
		check(row.cooldown>0 and definition.cooldowns == row.cooldown,"cooldown "+row.id)
		var hosts := _hosts(row.id)
		check(not hosts.is_empty(),"runes "+row.id)
		data.actions[row.id] = {"title":row.title, "recipe":CATALOG.base_id(row.id),
			"primary":row.primary,"family":row.family,"values":values,"clock":row.cooldown,
			"supports":hosts,"routes":RUNE.recommendations(row.id),"allowed":RULE.choices(definition),
			"exposure":RULE.RULES.exposure(definition)}
	data.bolt = {"supports":_hosts("magic_bolt"), "max_empty_slots":RUNE.TEN_BOLT_SOCKET_COUNT}
	data.traits = {"rules":TRAIT.parameters,"instances":TRAIT.by_id}
	data.rune_events = RUNE.TABLE.by_trigger
	for row: Dictionary in RUNE.TABLE.rows:
		data.runes[row.id] = {"title":row.name, "trigger":row.trigger, "effect":row.effect,
			"values":row["values"], "tier_notes":row.tiers, "slot":row.pool_slot}
		for param in row["values"]:
			var v: Variant = row["values"][param]
			check(v is Array and v.size()==3,"tiers "+row.id+"."+param)
		for event in row.trigger:
			check(row.id in data.rune_events[event], "bound "+row.id+"."+event)
	data.resonance = {"rules":RESONANCE.parameters,"instances":RESONANCE.by_id}
	data.star_steps = STAR.TABLE.parameters.stat_steps
	data.star_links = STAR.LINKS
	for row: Dictionary in STAR.TABLE.rows:
		var values: Dictionary = row["values"].duplicate(true)
		values.erase("point")
		values.erase("label")
		data.stars[row.id] = {"trigger":row.trigger,"effect":row.effect,"values":values,"params":row.get("params",{})}
		check(values.prices is Array and not values.prices.is_empty(),"prices "+row.id)
	var counts := [data.recipes.size(),data.actions.size(),TRAIT.rows.size(),data.runes.size(),
		data.rune_events.size(),RESONANCE.by_trigger.get("charged",[]).size(),RESONANCE.by_trigger.get("blend_slot",[]).size(),data.stars.size()]
	check(counts==[20,200,4,36,20,24,12,69],"counts")
	if OS.get_cmdline_user_args().has("--export-index") and failed.is_empty():
		var file := FileAccess.open("user://prayer-capabilities.json",FileAccess.WRITE)
		check(file!=null,"index open")
		if file:
			file.store_string(JSON.stringify(data,"\t",true)+"\n")
			file.flush()
			check(file.get_error()==OK,"index write")
			file.close()
	print("PRAYER CAPABILITIES checks=",checks," counts=",counts," failed=",failed.size()," ",failed.slice(0,5))
	quit(0 if failed.is_empty() else 1)

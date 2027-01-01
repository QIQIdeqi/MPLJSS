extends RefCounted
const ARCHIVE := preload("res://scripts/ai/prayer/archive.gd")
const PLAN := preload("res://scripts/ai/prayer/plan.gd")
const FORGE := preload("res://scripts/alchemy/quality_workshop.gd")
const CATALOG := preload("res://scripts/skills/quality_skill_catalog.gd")
const STORE := preload("res://scripts/run/profile_store.gd")
const RECORDS := preload("res://scripts/ai/records.gd")
const BASE := "sk_fireball"
const DESIGN := {"name":"凝霞","tone":"dawn","when":"still","aim":"native","focus":"heavy","charge":"instant","contact":"native"}

class TestProfile extends STORE:
	var reject := false
	var writes := 0
	func save_profile() -> bool:
		writes += 1
		return not reject and super.save_profile()

static func directory() -> String:
	var folder := "user://prayer_tests/" + Crypto.new().generate_random_bytes(10).hex_encode()
	RECORDS.make_folder(folder)
	return folder

static func stocked(path := "", id := BASE, seed_value := 119) -> TestProfile:
	var p := TestProfile.new()
	p.setup(ConfigFile.new(),path)
	p.workshop.seed = seed_value
	p.save.set_value("profile","workshop_seed",seed_value)
	var r := FORGE.recipe(id)
	p.material_inventory[r.main] = 20
	p.material_inventory[r.aux] = 20
	p.save.set_value("quality_skills","pity",{id:3})
	p.save.set_value("quality_skills","potions",{"shape":10,"mechanism":10,"trigger":10})
	return p

static func reload_profile(path: String) -> TestProfile:
	var cfg := ConfigFile.new()
	if STORE.load_save(cfg,path) != OK:
		return null
	var p := TestProfile.new()
	p.setup(cfg,path)
	return p

static func bundle(p, forecast: Dictionary) -> Dictionary:
	var d := {}
	for i in forecast.actions.size():
		var choice := DESIGN.duplicate()
		choice.name = ["凝霞","凝霜","垂露引星"][i]
		d[forecast.actions[i]] = choice
	var batch := ARCHIVE.prepare(ARCHIVE.scope(p),d,{"operation":PLAN.digest(forecast),"response":PLAN.digest(d)})
	batch.stamp = forecast.stamp
	return batch

# Produce another real, separately addressable version for slot tests.
static func bottle(p, title: String, tone: String, focus: String) -> String:
	var design := DESIGN.duplicate()
	design.name = title
	design.tone = tone
	design.focus = focus
	p.save.set_value("quality_skills","pity",{BASE:3})
	var preview := FORGE.preview(p,BASE)
	var order := FORGE.forecast_prayer(p,BASE,preview.stock,preview.sequence,1,0,"")
	var bundle := ARCHIVE.prepare(ARCHIVE.scope(p),{BASE:design},{"operation":PLAN.digest(order),"response":PLAN.digest(design)})
	bundle.stamp = order.stamp
	var result := FORGE._settle(p,BASE,preview.stock,preview.sequence,1,0,"",bundle)
	return result.get("skill","") if result.get("learned",false) else ""

# Reuse the official action and all of its stage assertions. This fixture
# changes only the host ID and the host-allocated native adjustment.
static func route_setup(stage, number: int, runes: Array, offsets: Array) -> String:
	var source := CATALOG.from_number(number)
	var recipe := DESIGN.duplicate()
	recipe.when = "ready"
	var host := "pr1_"+PLAN.digest(["route",source]).left(32)
	var row := PLAN.compile_row(source,PLAN.validate(source,recipe),CATALOG.definition(source))
	if row.is_empty():
		return ""
	row.id = host
	var p := stocked()
	stage.profile_store = p
	CATALOG.bind_rows(p,{host:row})
	var bindings := []
	for i in runes.size():
		bindings.append({"host":host,"rune":runes[i],"slot":i,"level":1})
	if not stage.configure_quality_test([host],bindings):
		return ""
	stage._build_panel.hide()
	stage.trace.clear()
	stage.rune_fx.clear()
	for i in offsets.size():
		var e: Dictionary = stage.enemies[i]
		e.body.position = stage.player.position + offsets[i]
		e.hp = 200.0
		e.max_hp = e.hp
		e.elite = false
		e.boss = false
		e.anchored = false
	return host

extends SceneTree
## Covers transactions crossing the skill stock, star chart and run checkpoint.
const STAR := preload("res://scripts/alchemy/workshop_talents.gd")
const FORGE := preload("res://scripts/alchemy/quality_workshop.gd")
const CHART := preload("res://data/talents/star_chart.gd")
var failures: Array[String] = []

func check(condition: bool, name: String) -> void:
	if not condition:
		failures.append(name)
		push_error(name)

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var p := ProfileStore.new()
	p.setup(ConfigFile.new(),"")
	for id in STAR.MATERIALS.ids():
		p.material_inventory[id] = 50
	var skill := "sk_soul_needle"
	var stock := p.quality_skill_stock()
	stock[skill] = 2
	p.save.set_value("quality_skills","stock",stock)
	var node_ranks := {}
	for id in CHART.NODES:
		node_ranks[id] = 1
	node_ranks.w1 = 3
	p.save.set_value("talents","star_version",1)
	p.save.set_value("talents","ranks",node_ranks)
	var rec := FORGE.recipe(skill)
	var rare_skill := ""
	for id in STAR.SKILLS.ids():
		if FORGE.recipe(id).rate == 70:
			rare_skill = id
			break
	p.record_crafted_skill(rare_skill)
	var data := STAR.state(p)
	data.cycle = "prior_run"
	STAR.put(p,data)
	STAR.ensure_offers(p)
	var offered := FORGE.preview(p,rare_skill)
	check(offered.rate == mini(100,CHART.TABLE.by_id.w1.params.limit) and offered.fire_bonus == 15,"70 + 15 + 15 capped")
	p.save.set_value("quality_skills","pity",{rare_skill:3})
	check(FORGE.preview(p,rare_skill).rate == 100,"pity wins")
	p.save.set_value("quality_skills","pity",{})
	var before_units := p.material_count(rec.main)
	STAR.village_action(p,"salvage",skill)
	check(int(p.quality_skill_stock()[skill]) == 2 and p.material_count(rec.main) == before_units,"old stock cannot salvage")
	var brew_roll := RandomNumberGenerator.new()
	var f := FORGE.preview(p,rare_skill)
	data = STAR.state(p)
	data.misses = 3
	STAR.put(p,data)
	STAR.record_brew(p,rare_skill,f,true,brew_roll)
	var minted := p.quality_skill_stock()
	minted[rare_skill] = 1
	p.save.set_value("quality_skills","stock",minted)
	check(STAR.state(p).charged and STAR.state(p).hot_used and STAR.state(p).samples[rare_skill] == 1,"qualified brew")
	check(FORGE.preview(p,rare_skill).rate == 85,"coupon used once")
	var exchange_before := p.material_count("wind_crystal")
	STAR.village_action(p,"exchange","wind_crystal","dew")
	check(p.material_count("wind_crystal") == exchange_before-3,"3 to 1")
	p.record_crafted_skill(skill)
	STAR.village_action(p,"incubate",skill)
	check(STAR.state(p).incubator.skill == skill,"reserve")
	var draft := {"elite_material":"dew","fixed_host":"magic_bolt","fixed_rune":"split","compass":true}
	check(not STAR.prepare_entry(p,"greyford_wilds",[rare_skill],draft).ok,"basic attack cannot be bound when a skill is equipped")
	check(STAR.prepare_entry(p,"greyford_wilds",[],draft).ok,"empty roster allows a bolt choice")
	draft.fixed_host = rare_skill
	draft.fixed_rune = "crit_chance"
	var crew := ["sk_fireball","sk_fire_hammer","sk_soul_needle","sk_soul_orb","sk_mist_flask"]
	var fifth := {"fixed_host":crew[4],"fixed_rune":"follow"}
	check(STAR.prepare_entry(p,"greyford_wilds",crew,fifth).ok,"a rune selected for the fifth skill is legal at departure")
	check(not STAR.prepare_entry(p,"greyford_wilds",crew.slice(0,4),fifth).ok,"a removed host still blocks payment")
	p.save.set_value(STAR.SECTION,"draft",draft)
	var prep := STAR.prepare_entry(p,"greyford_wilds",[rare_skill])
	check(prep.ok and prep.compass and prep.charged and prep.bounty_skill == rare_skill and prep.fixed_rune == "crit_chance" and prep.costs == {"fire_powder":8},"paid setup options and signed sample")
	var checkpoint := {"run_id":"test","entry_level":"greyford_wilds","scene_level":"greyford_wilds",
		"state":{"run_id":"test","talent_run":{"prep":prep},"quality_battle":{"planned":[rare_skill]}}}
	var initial := p.material_count("fire_powder")
	check(p.commit_entry_items([],"greyford_wilds","test",checkpoint),"entry transaction")
	check(p.commit_entry_items([],"greyford_wilds","test",checkpoint) and p.material_count("fire_powder") == initial-8,"entry replay")
	var report := {"kills":29,"safe":true,"boss":false,"events":1,"bounty_done":true,"unused_charge":true}
	STAR.settle(p,"test",report)
	STAR.settle(p,"test",report)
	check(STAR.state(p).charged and STAR.state(p).incubator.kills == 29 and p.save.get_value("village","coins",0) == 6,"settle once")
	var later := STAR.prepare_entry(p,"greyford_wilds",[])
	STAR.accept_entry(p,"next",[],later)
	STAR.settle(p,"next",{"kills":1})
	STAR.village_action(p,"collect",skill)
	STAR.village_action(p,"collect",skill)
	check(int(p.quality_skill_stock()[skill]) == 3 and STAR.state(p).get("incubator",{}).is_empty(),"one matured skill across two expeditions")
	STAR.village_action(p,"salvage",skill)
	check(int(p.quality_skill_stock()[skill]) == 3,"incubator is not a personally brewed source")
	p.material_inventory["dew"] = 0
	p.material_inventory["earth_core"] = 0
	p.material_inventory["magic_shard"] = 0
	p.material_inventory["fire_powder"] = 7
	check(not STAR.prepare_entry(p,"greyford_wilds",[],draft).ok,"insufficient calibration")
	var bench = load("res://scenes/workbench_ui.tscn").instantiate()
	root.add_child(bench)
	bench.setup(null,p)
	bench.open()
	check(bench.talent_button.is_visible_in_tree(),"star workshop control reachable in formal furnace")
	bench.talent_button.pressed.emit()
	check(bench.talent_panel.is_visible_in_tree() and not bench.get_node("Panel/Page").visible,"workshop modal visibility")
	bench.talent_panel.back.pressed.emit()
	check(bench.get_node("Panel/Page").visible,"return to furnace")
	bench.queue_free()
	var entry = load("res://scenes/entry_select_ui.tscn").instantiate()
	root.add_child(entry)
	entry.setup(null,p)
	entry.open()
	entry.select_level(&"greyford_wilds")
	var before_entry := p.snapshot()
	check(not entry.skill_page.visible and not entry.confirm_button.disabled, "stale talent choices cannot prevent destination selection")
	entry.confirm_button.pressed.emit()
	check(entry.skill_page.visible and not entry.confirm_button.disabled, "loadout stays usable with an unaffordable old talent draft")
	for button in entry.find_children("*", "Button", true, false):
		check("天赋备战" not in button.text, "departure no longer provides talent setup controls")
	check("罗盘" not in entry.feedback.text and "定纹" not in entry.feedback.text and p.snapshot() == before_entry, "no active talent draft or preparation charge when inspecting skills")
	entry.queue_free()
	var before_repeat := int(p.material_count("wind_crystal"))
	var revision := int(STAR.state(p).get("revision",0))
	STAR.village_action(p,"exchange","wind_crystal","dew",revision)
	STAR.village_action(p,"exchange","wind_crystal","dew",revision)
	check(p.material_count("wind_crystal") == before_repeat - 3,"same exchange request charged once")
	check(not STAR.can_compass("greyford_01_boss"),"isolated boss arena has no compass charge")
	print("WORKSHOP STAR TRANSACTIONS: ", "PASS" if failures.is_empty() else failures)
	quit(0 if failures.is_empty() else 1)

extends SceneTree
## Isolated profiles. Optional --capture=absolute-directory saves the two workbench tabs.
const VIEW := preload("res://scenes/workbench_ui.tscn")
const FORGE := preload("res://scripts/alchemy/quality_workshop.gd")
const MATS := preload("res://data/materials/material_data.gd")
const ART := preload("res://scripts/hd2d/alchemy_art.gd")
const VICTORY := preload("res://scripts/run/boss_victory.gd")
var checks := 0
var errors := 0
var captures := ""

func _initialize() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--capture="):
			captures = arg.trim_prefix("--capture=")
	_run.call_deferred()

func check(value: bool, label: String) -> void:
	checks += 1
	if not value:
		errors += 1
		push_error(label)

func _run() -> void:
	var ingredients := {}
	for id: String in FORGE.SKILLS.ids():
		var recipe := FORGE.recipe(id)
		ingredients[recipe.main] = true
		ingredients[recipe.aux] = true
	check(ingredients.size() == MATS.ids().size() and MATS.ids().all(func(id): return ingredients.has(id)),"All ordinary materials in use")
	var ranges := {}
	var valid := true
	for run in 1200:
		var loot := VICTORY.manor_harvest(run)
		var count := 0
		for id: String in MATS.MANOR:
			valid = valid and int(loot.get(id,0)) > 0
			count += int(loot.get(id,0))
		valid = valid and count >= 5 and count <= 12 and loot.size() == 3 and VICTORY.manor_harvest(run) == loot
		ranges[count] = true
	check(valid and ranges.size() == 8,"Each manor victory grants three kinds and 5-12 items, stable on a retry")
	var p := ProfileStore.new()
	var legacy := ConfigFile.new()
	legacy.set_value("quality_skills","formula_version",1)
	p.setup(legacy)
	check(FORGE.potion_stock(p) == {"shape":1,"mechanism":1,"trigger":1},"Previously implicit inventory")
	legacy.set_value("quality_skills","potions",{"shape":3,"mechanism":0,"trigger":2})
	p.load_profile()
	check(FORGE.potion_stock(p).shape == 3 and FORGE.potion_stock(p).mechanism == 0,"Preserve old balances")
	p.setup(ConfigFile.new())
	p.load_profile()
	check(FORGE.potion_stock(p) == {"shape":0,"mechanism":0,"trigger":0},"New save cannot mint potions on reload")
	for id: String in MATS.MANOR:
		check(not p.set_tracked_quality_material(id),"cannot track " + id)
		p.material_inventory[id] = 4
	var before := p.snapshot()
	check(not FORGE.brew_potion(p,"shape",0,1).ok and p.snapshot()==before,"materials alone never unlock a formula")
	p.save.set_value("quality_skills","manor_formulas",true)
	p.save.set_value("quality_skills","pity",{"sk_fireball":3})
	p.save_path = "res://project.godot/invalid.cfg"
	before = p.snapshot()
	check(not FORGE.brew_potion(p,"shape",0,1).ok and p.snapshot()==before,"write failure rolls back potions, stock and receipt")
	p.save_path = ""
	check(not FORGE.brew_potion(p,"shape",0,1,5).ok and not FORGE.brew_potion(p,"other",0,1).ok and p.snapshot()==before,"invalid quantity or kind")
	var pairs := {}
	var silhouettes := {}
	for kind: String in FORGE.POTIONS:
		var mask := BitMap.new()
		mask.create_from_image_alpha(ART.modifier_vial(kind).get_image())
		var outline := mask.convert_to_image().get_data()
		check(mask.get_true_bit_count() > 0 and not silhouettes.has(outline),kind + " has a distinct bottle shape")
		silhouettes[outline] = true
		var preview := FORGE.potion_preview(p,kind)
		var pair := [preview.main,preview.aux]
		pair.sort()
		check(pair[0] != pair[1] and MATS.MANOR.has(pair[0]) and MATS.MANOR.has(pair[1]),"two boss-only materials")
		pairs[pair] = true
		var receipt := FORGE.brew_potion(p,kind,0,preview.sequence,2)
		check(receipt.ok and FORGE.potion_stock(p)[kind]==2,kind + " batch brewing")
		p.load_profile()
		var after := p.snapshot()
		check(FORGE.brew_potion(p,kind,0,preview.sequence,2)==receipt and p.snapshot()==after,kind + " idempotent retry")
		check(not FORGE.brew_potion(p,kind,0,preview.sequence,1).ok and p.snapshot()==after,"stale order blocked")
	check(pairs.size()==3 and FORGE.POTION_RECIPES.size()==3 and MATS.MANOR.keys().all(func(id): return p.material_count(id)==0),"three unique equal-cost recipes")
	check(FORGE.preview(p,"sk_fireball").failures==3 and FORGE.preview(p,"sk_fireball").sequence==1,"independent skill pity and sequence")
	await _tabs()
	print("WORKSHOP_POTIONS_V03 checks=",checks," failures=",errors)
	quit(1 if errors else 0)

func _click(control: Control) -> void:
	var at: Vector2 = control.get_global_transform_with_canvas() * (control.size * 0.5)
	var hover := InputEventMouseMotion.new()
	hover.position = at
	hover.global_position = at
	root.push_input(hover,true)
	for down in [true,false]:
		var event := InputEventMouseButton.new()
		event.position = at
		event.global_position = at
		event.button_index = MOUSE_BUTTON_LEFT
		event.button_mask = MOUSE_BUTTON_MASK_LEFT if down else 0
		event.pressed = down
		root.push_input(event,true)

func _shot(key: String) -> void:
	await process_frame
	if not captures.is_empty():
		await RenderingServer.frame_post_draw
		check(root.get_texture().get_image().save_png(captures.path_join(key+".png")) == OK,"capture " + key)

func _tabs() -> void:
	var p := ProfileStore.new()
	p.setup(ConfigFile.new())
	var ui = VIEW.instantiate()
	root.add_child(ui)
	ui.setup(null,p)
	ui.open()
	ui.set_process(false)
	await process_frame
	await process_frame
	check(ui.material_rows.values().all(func(row): return not row.button.visible),"empty bag")
	check(ui.skill_tab.get_global_rect().end.x <= ui.potion_tab.get_global_rect().position.x and ui.skill_tab.get_index() < ui.potion_tab.get_index(),"skill tab comes first on screen and in focus order")
	check(not ui.potion_mode and ui.skill_tab.button_pressed and not ui.potion_tab.button_pressed,"open on skill alchemy")
	_click(ui.potion_tab)
	check(ui.potion_mode and ui.get_node("%Brew").disabled and not ui.forecast.unlocked,"locked recipes")
	await _shot("locked")
	var manager := RunManager.new()
	manager.setup(p)
	manager.start_run("ui-only")
	manager.ledger.manor_formulas = true
	for id: String in MATS.MANOR:
		manager.collect_material(id,3)
	manager.collect_material("fire_powder",1)
	manager.collect_material("dew",1)
	manager.collect_material("glow_mycelium",2)
	manager.collect_material("magic_shard",6)
	check(manager.settle_run_materials("exit"),"reward settlement")
	p.save.set_value("quality_skills","pity",{"sk_fireball":3})
	_click(ui.skill_tab)
	await process_frame
	check(ui.material_rows.values().filter(func(row): return row.button.visible).size()==4,"only positive ordinary stock")
	_click(ui.material_rows.fire_powder.button)
	_click(ui.material_rows.dew.button)
	_click(ui.potion_tab)
	await process_frame
	_click(ui.formula_buttons.trigger)
	_click(ui.get_node("%Plus"))
	check(ui.batch_count==2 and ui.forecast.unlocked and ui.formula_kind=="trigger","choose any of the unlocked formulas")
	await _shot("potions")
	_click(ui.get_node("%Brew"))
	_click(ui.get_node("%Brew"))
	check(FORGE.potion_stock(p).trigger==2 and p.material_count("chime_seed")==1 and p.material_count("husk_gold")==1,"double click only brews once")
	ui._process(0.46)
	await _shot("brewed")
	ui._process(0.59)
	_click(ui.use_potion)
	await process_frame
	check(not ui.potion_mode and ui.brew_potion=="trigger" and ui.forecast.ready and ui.selected_skill=="sk_fireball","transfer modifier, both ingredients preserved")
	await _shot("skills")
	_click(ui.get_node("%Brew"))
	ui._process(1.0)
	ui._skip()
	ui._process(2.4)
	ui._process(1.8)
	check(ui.receipt.get("skill","") in FORGE.candidates("sk_fireball","trigger") and FORGE.potion_stock(p).trigger==1,"actual skill brewing consumes a single modifier")
	ui._return_to_recipe()
	await process_frame
	check(not ui.material_rows.dew.button.visible and not ui.material_rows.fire_powder.button.visible,"exhausted ingredients hidden immediately")
	_click(ui.potion_tab)
	check(ui.potion_mode and ui.potion_tab.button_pressed,"leave from potion alchemy")
	ui.close()
	ui.open()
	await process_frame
	check(not ui.potion_mode and ui.skill_tab.button_pressed and not ui.potion_tab.button_pressed and ui.material_rows.magic_shard.button.visible,"reopen on skill alchemy with the bag restored")
	ui.audio.stop()
	# The dummy audio thread runs in real time even when fixed FPS skips waits.
	for _tick in 8:
		OS.delay_msec(20)
		await process_frame
	ui.free()
	await process_frame

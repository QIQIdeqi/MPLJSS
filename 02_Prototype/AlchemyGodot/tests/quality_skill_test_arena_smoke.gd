extends SceneTree

const GATHER := preload("res://scripts/alchemy/quality_gathering.gd")
const STORE := preload("res://scripts/run/profile_store.gd")
var checks := 0
var bad: Array[String] = []

func _initialize() -> void:
	_run.call_deferred()

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		push_error(label)
		bad.append(label)

func _run() -> void:
	var stage = load("res://scenes/skill_test_stage.tscn").instantiate()
	root.add_child(stage)
	await physics_frame
	stage.set_physics_process(false)
	check(stage.quality_battle != null and stage._build_panel.visible and not stage._panel.visible,"open from actual map")
	var console = stage._build_panel
	console.find_child("PresetTenBolt",true,false).pressed.emit()
	check(stage.quality_battle.runes.ten_bolt_slots and stage.test_basic_attack and console.slot_menu.item_count==10,"ten-bolt practice preset uses the real socket policy")
	console.slot_menu.select(9)
	console._refresh_runes()
	console._select(console.rune_menu,"pierce")
	console._bind()
	check(stage.quality_battle.runes.rank("magic_bolt","pierce")==1 and stage.quality_battle.runes.slots.magic_bolt[9]!="" and console.stock_label.text.contains("10 穿透Ⅰ"),"equip special in tenth socket with two-row summary")
	var hud = load("res://scenes/combat_hud.tscn").instantiate()
	hud.field = stage
	root.add_child(hud)
	hud.open_panel("bag")
	var grid = hud.actions.find_children("*","GridContainer",true,false)[0]
	check(grid.columns==5 and grid.get_child_count()==10 and grid.get_child(9).text.contains("穿透Ⅰ"),"normal combat bag shows all ten cells in two rows")
	hud.close_panel()
	hud.free()
	console.slot_menu.select(0)
	console._refresh_runes()
	var menu_types := []
	for i in console.rune_menu.item_count:
		menu_types.append(console.rune_menu.get_item_metadata(i))
	check("pierce" not in menu_types and "follow" not in menu_types and "gild" in menu_types,"ten-slot list filters duplicates and incompatible runes")
	for key in stage.BUILD_PRESETS:
		stage._build_panel._preset(key)
		check(not stage.quality_battle.runes.ten_bolt_slots and console.slot_menu.item_count==2,"ordinary preset restores two sockets")
		for frame in 380:
			stage._physics_process(1.0/60.0)
		check(stage.quality_battle.last.kind == key,"actual clock triggers "+key)
		check(stage.build_hits > 0,"actual skill hits on "+key)
	var picked: Array = ["sk_soul_needle","sk_dual_chamber_needle","sk_pulse_bandage","sk_siphon_tube","sk_calcite_anvil"]
	check(stage.configure_quality_test(picked,[{"host":"sk_soul_needle","rune":"pierce","level":3,"slot":1}]),"accept new skill and correct special")
	check(stage.quality_battle.runes.rank("sk_soul_needle","pierce")==3,"actual scoped rune III")
	check(not stage.configure_quality_test(picked,[{"host":"sk_soul_needle","rune":"follow","level":1,"slot":1}]),"reject incompatible rune")
	check(stage.configure_quality_test(picked,[],1) and stage.quality_battle.active.size()==2,"Lv.1 opening two")
	check(stage.configure_quality_test(picked,[],4) and stage.quality_battle.active.size()==5,"Lv.4 opens all")
	var d: Dictionary = stage.enemies[0]
	d.hp = 5
	check(stage.damage_enemy(d,1000) == 5 and d.hp == 0 and stage.build_dummy_kills == 1,"overkill sees actual five HP")
	stage._physics_process(.6)
	check(stage.enemies.has(d) and d.hp > 0 and stage.build_dummy_kills == 1,"revive keeps totals")
	stage.practice_hurt()
	check(stage.hp < stage.MAX_HP,"player takes test damage")
	stage.close_quality_test()
	check(stage.quality_battle == null and not stage.test_skills().quality_mode and stage._panel.visible,"legacy mode restored")
	stage.apply_family_preset(stage.SKILLS.ATTRIBUTE_STARFIRE)
	check(stage.family_preset == stage.SKILLS.ATTRIBUTE_STARFIRE,"legacy trait demonstration")
	# Use the same stage machinery but an isolated profile/ledger to verify real pickups.
	stage.profile_store = STORE.new()
	stage.profile_store.setup(ConfigFile.new())
	check(stage.profile_store.set_tracked_quality_material("slag"), "retired slag exchange is covered by targeted gathering")
	stage.level_id = "greyford_01"
	stage.combat = true
	var g := GATHER.new()
	stage.add_child(g)
	g.setup(stage)
	g._physics_process(.016)
	check(g.sites[0].has("position"),"reachable first landmark")
	stage.player.position = g.sites[0].position
	var press := InputEventAction.new()
	press.action = "interact"
	press.pressed = true
	var before_drops: int = stage.material_drops.size()
	g._input(press)
	g._input(press)
	check(stage.material_drops.size() == before_drops+1 and g.sites[0].harvested,"landmark generates exactly one physical pickup")
	for i in 31:
		g.defeated({"boss":false},stage.player.position)
	g.defeated({"boss":false,"summoned":true},stage.player.position)
	check(g.eligible_kills == 30 and g.paid == 2 and stage.material_drops.size() == before_drops+3,"two tracked pickups only")
	check(stage.material_drops.filter(func(drop): return drop.material_id == "slag" and str(drop.get("quality_source", "")).begins_with("kill_")).size() == 2, "kills 12 and 30 provide two real slag pickups")
	var state := g.snapshot()
	g.free()
	g = GATHER.new()
	stage.add_child(g)
	g.setup(stage,state)
	check(g.paid == 2 and g.sites[0].harvested and g.target == "slag","tracking and sites survive restore")
	stage.free()
	print("QUALITY_TEST_ARENA checks=%d failures=%d" % [checks,bad.size()])
	quit(0 if bad.is_empty() else 1)

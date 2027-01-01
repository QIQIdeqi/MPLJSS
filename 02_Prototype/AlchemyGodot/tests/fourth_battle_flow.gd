extends "res://tests/apothecary_hud_flow.gd"
## Pair with rune_draft_flow.gd's first actual three-card offer. This fixture
## uses the same campaign entry and inventory receipts, with one linked socket.
const RUNES := preload("res://scripts/skills/quality_rune_catalog.gd")
const TEXT := preload("res://ui/combat/rune_text.gd")
const RACK := preload("res://ui/combat/apothecary_rack.gd")

func _initialize() -> void:
	if "--migration-test" not in OS.get_cmdline_user_args():
		printerr("Run after -- with --migration-test to isolate the expedition save")
		quit(2)
		return
	super()

func equip_runes(loadout: Array = LOADOUT) -> bool:
	var linked := loadout.duplicate(true)
	linked[4][2] = "kill_chain"
	return super(linked)

func still(tag: String) -> void:
	if tag in ["flame","quick","edit","link","charging","active"]:
		await process_frame
		tick(0.0)
		await super(tag)

func _press(key: Key) -> void:
	for down in [true,false]:
		var event := InputEventKey.new()
		event.keycode = key
		event.pressed = down
		root.push_input(event,true)

func inspect_hover() -> void:
	mouse(Vector2(220,460))
	battle.advance(18.2-battle.elapsed,true)
	tick()
	var saved: Dictionary = battle.runes.snapshot()
	for pair in [["BottleHit0","flame"],["RuneHit0_0","quick"],["RuneHit4_2","link"],["OrbHit","charging"]]:
		if pair[1]=="link":
			point_at("BottleHit4")
			tick(.32)
		point_at(pair[0])
		tick(.35)
		await still(pair[1])
		check(rack.tip.visible and rack.tip.get_rect().end.y<rack.bottle_rect(0).position.y,"visible tooltip leaves the rack clear: "+pair[1])
		match pair[1]:
			"flame":
				check(rack._is_hot(0) and rack.tip_body.text=="直线射出一颗火球，\n重创首个敌人后消失。","balanced skill copy")
			"quick":
				check(rack._is_hot(0,0) and not rack._is_hot(0) and rack._value.text=="−20%" and not rack._link.visible,"only the quick socket is lit")
			"link":
				check(rack._is_hot(4,2) and rack._link.is_visible_in_tree() and rack._first_name.text=="追击" and rack._second_name.text=="爆裂","actual pair names and position")
				check(rack._first_mark.texture==RACK.LIGHT.STONE_ART.texture("kill_chain") and rack._second_mark.texture==RACK.LIGHT.STONE_ART.texture("burst"),"actual pair glyphs")
				check(rack._link_result.text.contains("触发追击") and rack._value.text=="含首次最多 4 次","linked result and live tier")
			"charging":
				check(rack._is_hot(rack.ORB) and rack._status.text=="蓄能 1.8 秒" and not rack._link.visible,"countdown restores the blend, clearing rune state")
	battle.advance(2.3,true)
	tick()
	await still("active")
	check(rack._status.text=="强化 7.5 秒" and rack._status.get_theme_color("font_color")==rack.AQUA,"active mixed window is mint")
	check(battle.runes.snapshot()==saved,"inspection leaves the rune inventory untouched")
	mouse(Vector2(220,460))
	tick()
	point_at("BottleHit0")
	tick(.3)
	await click(rack.get_node("RuneHit0_0"))
	var panel = stage.quality_rune_panel
	if check(paused and stage.skill_alchemy_open() and panel.mode=="build" and panel.preferred==STOCK[0],"socket opens the actual host in the editor"):
		var slot: Button = panel.column.get_node("RuneSlot_sk_fireball_1")
		over(slot)
		await still("edit")
		check(panel.hover.get("uid")==battle.runes.slots[STOCK[0]][0] and not panel.hover.disabled,"hovered instance is operable")
		await click(slot)
		check(panel.moving==battle.runes.slots[STOCK[0]][0],"select the same instance directly")
		panel.close()
		await process_frame
		tick()
	await _keyboard_route()
	_read_only()
	await _long_link()
	_check_copy()
	print("FOURTH_BATTLE checks=",checks," failures=",failures)

func _keyboard_route() -> void:
	mouse(Vector2(220,460))
	var bottle: Control = rack.get_node("BottleHit0")
	root.gui_release_focus()
	_press(KEY_TAB)
	await process_frame
	check(bottle.has_focus() and rack._is_hot(0),"first Tab enters the rack from the battlefield")
	_press(KEY_TAB)
	await process_frame
	check(rack.get_node("RuneHit0_0").has_focus() and rack._is_hot(0,0),"keyboard follows the visible socket")
	_press(KEY_ENTER)
	await process_frame
	var panel = stage.quality_rune_panel
	if not check(panel.visible and panel.mode=="build" and panel.preferred==STOCK[0],"keyboard opens the same editor"):
		return
	var uid: String = battle.runes.slots[STOCK[0]][0]
	for i in panel.column.zones.size():
		_press(KEY_TAB)
		if panel.hover.get("uid")==uid:
			break
	_press(KEY_ENTER)
	check(panel.moving==uid,"keyboard picks the highlighted socket")
	_press(KEY_ESCAPE)
	_press(KEY_ESCAPE)
	await process_frame
	tick()
	check(not paused and not panel.visible and battle.runes.slots[STOCK[0]][0]==uid,"cancel retains the original instance")

func _read_only() -> void:
	stage.stage_active = false
	tick()
	check(not rack._can_activate(0) and not rack._can_activate(RACK.ORB),"unavailable field actions disable both targets without a roster change")
	stage.stage_active = true
	tick()
	check(rack._can_activate(0) and rack._can_activate(RACK.ORB),"field availability restores both targets")
	var inspect := RACK.new()
	root.add_child(inspect)
	inspect.refresh(stage,battle,.35)
	inspect._point(0,0)
	check(inspect.tip.visible and not inspect._is_hot(0,0) and inspect.get_node("RuneHit0_0").focus_mode==Control.FOCUS_NONE,"unconnected practice rack inspects without click affordance")
	check(inspect._partner_icon(STOCK[1],CATALOG.title(STOCK[0]))==RACK.SPELLS.texture(STOCK[0]),"a named skill partner resolves to the live skill glyph")
	var pure := BATTLE.new()
	pure.setup(stage,["sk_fireball","sk_blast_flask","sk_fire_hammer","sk_firewall","sk_furnace_lens"])
	inspect.refresh(stage,pure,.35)
	inspect._point(RACK.ORB,-1)
	check(inspect._recipe.get("shape")=="5" and inspect.tip_body.text.contains("蓄能 20 秒") and not inspect.tip_body.text.contains("强化 8 秒"),"a screen burst has no mixed window")
	inspect.free()

func _long_link() -> void:
	var preview := BATTLE.new()
	preview.setup(stage,STOCK)
	var kit = preview.runes
	for key in ["orbit","pierce"]:
		var slot := 0 if key=="orbit" else 1
		if not check(kit.grant_bag(key,key) and kit.relocate(kit.receipts[key].uid,STOCK[0],slot),"seed long paired description "+key):
			return
	meter.refresh(hud,preview,.3)
	rack._point(0,0)
	await process_frame
	meter.refresh(hud,preview,.3)
	check(rack._stats.vertical and rack._link.visible and rack.tip.get_rect().end.y<rack.bottle_rect(0).position.y,"wrapped paired effect grows away from the other skill targets")
	tick()

func _check_copy() -> void:
	for id: String in CATALOG.ids():
		check(not CAPTION.description(id).is_empty(),"live skill copy "+id)
	var font: Font = rack.get_theme_default_font()
	for key: String in RUNES.ALL_RUNES:
		for tier in [1,2,3]:
			var lines := TEXT.card(key,tier)
			var readable := true
			for line: String in lines:
				if line.is_empty() or font.get_string_size(line,HORIZONTAL_ALIGNMENT_LEFT,-1,12).x>302:
					readable = false
			check(readable,"both lines fit the reward card "+key+str(tier))
			var host_text: Dictionary = RUNES.TABLE.by_id[key].get("host_text",{})
			for host: String in host_text:
				var specific := TEXT.card(key,tier,host)
				check(specific[0]==host_text[host][0] and specific[1].replace(" ","")==host_text[host][tier],"host-specific copy "+host+key+str(tier))

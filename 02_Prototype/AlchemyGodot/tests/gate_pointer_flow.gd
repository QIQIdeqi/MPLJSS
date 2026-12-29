extends SceneTree
## Feed actual pointer events through the village viewport. All progress is in memory.
const VILLAGE := "res://scenes/levels/village_greyford.tscn"
const SKILLS := preload("res://scripts/skills/quality_skill_catalog.gd")
const FIVE := ["sk_fireball","sk_soul_needle","sk_fire_hammer","sk_soul_orb","sk_mist_flask"]
const EXTRAS := ["sk_furnace_lens","sk_wave","sk_corrosive_flask","sk_ground_spike","sk_quartz_reed","sk_mica_armor","sk_renewal_flask"]
var fails := 0
var checks := 0
var shots := ""
var pointer := Vector2.ZERO
var town
var ui
var rack


func _initialize() -> void:
	if not "--migration-test" in OS.get_cmdline_user_args():
		quit(2)
		return
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--capture-dir=") and DisplayServer.get_name() != "headless":
			shots = arg.trim_prefix("--capture-dir=")
	_run.call_deferred()


func _check(ok: bool, what: String) -> void:
	checks += 1
	if not ok:
		fails += 1
		push_error("POINTER " + what)


func _point(b: Control) -> Vector2:
	return b.get_global_transform_with_canvas() * (b.size*0.5)


func _move(pos: Vector2, held := false) -> void:
	var event := InputEventMouseMotion.new()
	event.relative = pos - pointer
	event.position = pos
	event.global_position = pos
	if held: event.button_mask = MOUSE_BUTTON_MASK_LEFT
	pointer = pos
	root.push_input(event,true)


func _press(down: bool, side := MOUSE_BUTTON_LEFT, twice := false) -> void:
	var e := InputEventMouseButton.new()
	e.position = pointer
	e.global_position = pointer
	e.button_index = side
	e.pressed = down
	e.double_click = twice
	root.push_input(e,true)


func _click(b: Control, side := MOUSE_BUTTON_LEFT, twice := false) -> void:
	_move(_point(b))
	_press(true,side,twice)
	_press(false,side)


func _esc() -> void:
	var event := InputEventAction.new()
	event.action = "ui_cancel"
	event.pressed = true
	root.push_input(event,true)


func _shot(label: String) -> void:
	if shots.is_empty(): return
	await process_frame
	await RenderingServer.frame_post_draw
	_check(root.get_texture().get_image().save_png(shots.path_join(label+".png")) == OK,label)


func _run() -> void:
	root.notify_mouse_entered()
	town = load(VILLAGE).instantiate()
	root.add_child(town)
	current_scene = town
	await process_frame
	var stock := {}
	for id in FIVE + EXTRAS:
		_check(id in SKILLS.ids(),id)
		stock[id] = 1 + stock.size()%4
	town.save.set_value("quality_skills","stock",stock)
	town.save.set_value("quality_skills","loadout",[])
	ui = town.entry_select_ui
	ui.open()
	rack = ui.skill_page
	await process_frame
	await process_frame
	await _shot("gate")
	_click(ui.confirm_button)
	_check(rack.visible and ui.visible,"first click opens the loadout")
	_click(ui.confirm_button,MOUSE_BUTTON_LEFT,true)
	_check(not ui.busy and current_scene == town,"fast double click does not depart")
	await process_frame
	await process_frame
	for id in FIVE:
		_click(rack.cards[id])
	_check(rack.draft == FIVE and rack.recipe.get("kind") == "star_221","five clicks equip in order")
	_move(_point(rack.slots[1]))
	await create_timer(.42).timeout
	await _shot("rack")
	_press(true)
	_move(_point(rack.slots[0]),true)
	_check(rack.editing() and rack.draft == FIVE and rack.recipe.get("kind") == "aether_221" and ui.confirm_button.disabled,"provisional reaction")
	await _shot("swap")
	_press(false)
	_check(rack.draft[0] == FIVE[1] and rack.draft[1] == FIVE[0] and not rack.editing(), "release swaps only the pair")
	var swapped: Array = rack.draft.duplicate()
	_move(_point(rack.cards["sk_renewal_flask"]))
	_press(true)
	_move(_point(rack.slots[4]),true)
	_check(rack.draft == swapped and rack.recipe.get("kind") == "aether_32","preview replacement")
	_esc()
	_press(false)
	_check(rack.visible and rack.draft == swapped and not rack.editing(),"escape cancels drag without leaving")
	_move(_point(rack.slots[1]))
	_press(true)
	_move(_point(ui.confirm_button),true)
	_press(false)
	_check(rack.draft == swapped and not ui.busy and not rack.editing(),"release outside cancels without click-through")
	_click(rack.cards["sk_renewal_flask"])
	_check(rack.editing() and ui.confirm_button.disabled and rack.draft == swapped,"replacement requires a target")
	_click(rack.slots[4])
	_check(rack.draft[4] == "sk_renewal_flask" and rack.recipe.get("kind") == "aether_32", "named target replaces")
	_click(rack._undo)
	_check(rack.draft == swapped,"undo")
	_click(rack.slots[0])
	_click(rack.slots[1])
	_check(rack.draft == FIVE,"click two to swap")
	_click(rack.slots[2],MOUSE_BUTTON_RIGHT)
	_check(rack.draft.size()==4 and rack.draft[2]==FIVE[3] and rack.recipe.is_empty(),"right click compacts")
	_move(_point(rack.cards[FIVE[2]]))
	_press(true)
	_move(_point(rack.slots[4]),true)
	_press(false)
	_check(rack.draft.size()==5 and rack.draft[4]==FIVE[2],"drag into empty")
	_click(rack.cards[FIVE[1]])
	_check(rack.draft.size()==5 and not rack.editing(),"no duplicate")
	var before: Array = rack.draft.duplicate()
	_esc()
	_check(ui.visible and not rack.visible, "esc to gate")
	_click(ui.level_buttons[&"greyford_wilds"])
	_click(ui.level_buttons[&"greyford_wilds"],MOUSE_BUTTON_LEFT,true)
	_check(rack.visible and rack.draft == before and ui.selected_level==&"greyford_wilds","double click after changing destination keeps draft")
	_check(town.profile_store.quality_loadout().is_empty() and town.profile_store.quality_skill_stock()==stock,"no profile change")
	_esc()
	_esc()
	_check(not ui.visible, "esc to village")
	ui.open()
	ui._confirm()
	_check(rack.draft.is_empty() and rack.visible and not ui.confirm_button.disabled,"reopen discards draft and offers ordinary screen")
	ui.set_busy(true)
	ui.close()
	town.save.set_value("quality_skills","stock",{FIVE[0]:1,FIVE[1]:1,FIVE[2]:1})
	town.save.set_value("quality_skills","loadout",FIVE.slice(0,4))
	ui.open()
	ui._confirm()
	await process_frame
	await process_frame
	_check(rack.draft == FIVE.slice(0,3) and SKILLS.title(FIVE[3]) in ui.feedback.text,"missing item named without autofill")
	_check(not rack.slots[2].disabled and not rack.slots[3].visible and not rack._info.visible and not rack._filters[0].visible,"short shelf without hidden targets or filters after reopening")
	_move(_point(rack.slots[1]))
	await process_frame
	_check(rack._unload[1].is_visible_in_tree(),"hover to expose unload")
	await _shot("short")
	_click(rack._unload[1])
	_check(rack.draft == [FIVE[0],FIVE[2]],"left click unload compacts short shelf")
	_move(_point(rack.slots[0]))
	_press(true)
	_move(_point(rack.slots[1]),true)
	_press(false)
	_check(rack.draft == [FIVE[2],FIVE[0]],"dragging on the shortened shelf uses the centered hit area")
	ui.close()
	for id in SKILLS.ids():
		stock[id] = 1000
	town.save.set_value("quality_skills","stock",stock)
	town.save.set_value("quality_skills","loadout",FIVE)
	ui.open()
	ui._confirm()
	await process_frame
	await process_frame
	_check(rack.cards.size() == 200 and rack._scroll.get_v_scroll_bar().visible,"full inventory scrolls under the fixed shelf")
	_check("1000" in rack.cards[FIVE[0]].tooltip_text and SKILLS.definition(FIVE[0]).description in rack.cards[FIVE[0]].tooltip_text,"tooltip keeps exact count and skill description")
	_click(rack._filters[4])
	await process_frame
	await process_frame
	_check(rack.cards.values().filter(func(card): return card.visible).size() == 50 and not rack.cards[FIVE[0]].visible,"family filter shows fifty aether skills")
	_check(rack.draft == FIVE and rack._scroll.scroll_vertical == 0,"filter keeps equipped bottles")
	_click(rack._filters[0])
	await process_frame
	await process_frame
	rack._scroll.scroll_vertical = 10000
	await process_frame
	await process_frame
	var last := String(SKILLS.ids().back())
	_click(rack.cards[last])
	_click(rack.slots[4])
	_check(rack.draft[4] == last, "last of all 200 inventory cards works after scrolling")
	await _shot("inventory")
	print("GATE_POINTER checks=%d failures=%d" % [checks,fails])
	quit(int(fails>0))

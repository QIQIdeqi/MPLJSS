extends SceneTree

## --script res://tests/rune_draft_flow.gd -- --migration-test [--capture-dir=...]
## Real expedition, inventory and viewport events. Only the candidate draw and
## elapsed time are fixed so the pointer lands on the same stones every run.
const FLASK := "sk_blast_flask"
const NEEDLE := "sk_soul_needle"
const ORB := "sk_soul_orb"
const LAST := preload("res://scripts/skills/quality_rune_catalog.gd").SOCKET_COUNT-1
const STOCK := [FLASK, ORB, "sk_mist_flask", NEEDLE, "sk_fire_hammer"]
const STONE_LEFT := Vector2(304,243)
const STONE_MIDDLE := Vector2(640,243)
const STONE_RIGHT := Vector2(976,243)
const BELOW_SOCKETS := Vector2(640,671)

var stage
var panel
var kit
var folder := ""
var failures := 0
var checks := 0

func _initialize() -> void:
	_run.call_deferred()

func _check(ok: bool, label: String) -> bool:
	checks += 1
	if not ok:
		failures += 1
		printerr("RUNE_DRAFT_FLOW_FAIL ", label)
	return ok

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if "--migration-test" not in args:
		printerr("Run after -- with --migration-test to isolate the expedition save")
		quit(2)
		return
	for arg in args:
		if arg.begins_with("--capture-dir="):
			folder = arg.trim_prefix("--capture-dir=").replace("\\","/")
	if not folder.is_empty() and not _check(DisplayServer.get_name() != "headless" and DirAccess.make_dir_recursive_absolute(folder) == OK, "capture needs a display and writable directory"):
		quit(1)
		return
	if await _enter_field():
		if await _first_choice() and await _backlog() and await _edit():
			await _full_skill()
	print("RUNE_DRAFT_FLOW ", "PASS" if failures == 0 else "FAIL", " checks=", checks, " failures=", failures)
	quit(0 if failures == 0 else 1)

func _enter_field() -> bool:
	var cfg := ConfigFile.new()
	var save_path := "user://rune-draft-%d.cfg" % Time.get_ticks_usec()
	var profile := ProfileStore.new()
	profile.setup(cfg,save_path)
	var stock := {}
	for host in STOCK:
		stock[host] = 1
	cfg.set_value("quality_skills","stock",stock)
	cfg.set_value("tutorial","brew_introduced",true)
	if not _check(profile.set_quality_loadout(STOCK) and profile.save_profile(), "prepare five carried skills"):
		return false
	stage = load("res://scenes/levels/greyford_01.tscn").instantiate()
	stage.save_path = save_path
	stage.save = cfg
	stage.field_seed = 813598
	stage.stage_active = false
	change_scene_to_node(stage)
	await scene_changed
	if not _check(stage.startup_complete and stage._commit_skill_departure(&"greyford_01",STOCK), "commit formal expedition"):
		return false
	stage.activate_stage()
	stage.set_physics_process(false)
	stage.player.set_physics_process(false)
	await physics_frame
	await process_frame
	if not _check(stage.quality_battle != null and stage.quality_battle.active == STOCK, "field owns all five skills"):
		return false
	panel = stage.quality_rune_panel
	kit = stage.quality_battle.runes
	if DisplayServer.get_name() == "headless":
		root.notify_mouse_entered()
	if not folder.is_empty():
		var row = stage.enemy_config.row_for_kind(stage.FIELD_ENEMY.Kind.SLIME)
		for offset in [Vector2(-92,36), Vector2(118,-16), Vector2(158,36)]:
			stage.add_enemy_at(row,stage.player.position+offset,90.0)
		if is_instance_valid(stage.hd_view):
			stage.hd_view.world_view.update_view(0)
	return _check(not paused and not panel.visible and not kit.has_pending(), "no modal on ordinary departure")

func _offer(groups: Array) -> bool:
	var previous: int = stage.level
	stage.xp = stage.xp_needed()
	stage._physics_process(0.016)
	if not _check(stage.level == previous + 1 and kit.pending_count() == 1 and not panel.visible, "level-up starts one pending reward"):
		return false
	if groups.size() > 1:
		# Same pending queue as a resumed run which has levelled several times.
		stage.level += groups.size()-1
		stage._sync_quality_skills(stage.level)
	if not _check(kit.pending_count() == groups.size(), "one reward per level"):
		return false
	for i in groups.size():
		kit.queue[i].offers = groups[i].duplicate()
	stage._physics_process(stage.LEVEL_ALCHEMY_AUTO_DELAY+0.01)
	await process_frame
	if not _check(paused and stage.skill_alchemy_open() and panel.mode == "reward" and panel.runes == kit, "reward panel auto-opens and pauses combat"):
		return false
	_settle()
	return _check(panel.offer_id == kit.queue[0].id and panel.cards == groups[0], "reward panel displays current queue head")

func _bottle(host: String) -> Vector2:
	var zone := panel.column.get_node("Vial_"+host) as Button
	return zone.get_rect().get_center()

func _socket(host: String, index: int) -> Vector2:
	var zone := panel.column.get_node("RuneSlot_%s_%d"%[host,index+1]) as Button
	return zone.get_rect().get_center()

func _check_tip(host: String, index: int) -> void:
	var tip: Dictionary = panel.column.equipped_tip()
	var uid: String = kit.slots[host][index]
	if not _check(tip.get("uid")==uid and tip.get("host")==host and tip.get("slot")==index, "hover identifies the exact equipped instance"):
		return
	var item: Dictionary = kit.instances[uid]
	var title: String = kit.NAMES[item.rune]+" "+["","Ⅰ","Ⅱ","Ⅲ"][item.level]
	_check(tip.title==title and tip.body==panel.column.value_text(item.rune,item.level), "tooltip uses current name, rank and effect")
	_check(tip.detail.contains("符文位 %d / %d"%[index+1,kit.slots[host].size()]), "tooltip uses actual socket count")
	var rect: Rect2 = tip.rect
	_check(Rect2(0,0,1280,720).encloses(rect) and not rect.has_point(_bottle(host)) and not rect.has_point(_socket(host,index)), "tooltip stays on screen and off its target")

func _move(point: Vector2, held := false) -> void:
	var event := InputEventMouseMotion.new()
	event.position = panel.column.get_global_transform_with_canvas() * point
	event.global_position = event.position
	event.relative = event.position - root.get_mouse_position()
	if held:
		event.button_mask = MOUSE_BUTTON_MASK_LEFT
	root.push_input(event,true)

func _button(point: Vector2, down: bool, button := MOUSE_BUTTON_LEFT) -> void:
	var event := InputEventMouseButton.new()
	event.position = panel.column.get_global_transform_with_canvas() * point
	event.global_position = event.position
	event.button_index = button
	event.pressed = down
	if down:
		event.button_mask = MOUSE_BUTTON_MASK_LEFT if button == MOUSE_BUTTON_LEFT else MOUSE_BUTTON_MASK_RIGHT
	root.push_input(event,true)

func _click(point: Vector2, button := MOUSE_BUTTON_LEFT) -> void:
	_move(point)
	_button(point,true,button)
	_button(point,false,button)

func _drag_to(start: Vector2, destination: Vector2) -> void:
	_move(start)
	_button(start,true)
	for step in range(1,9):
		_move(start.lerp(destination,step/8.0),true)

func _settle() -> void:
	if panel.visible:
		panel._process(1.35)

func _capture(tag: String) -> void:
	if folder.is_empty():
		return
	await process_frame
	await RenderingServer.frame_post_draw
	_check(root.get_texture().get_image().save_png(folder.path_join(tag+".png")) == OK, "capture "+tag)

func _first_choice() -> bool:
	if not await _offer([["pierce","kill_chain","damage_up"]]):
		return false
	_check(kit.hosts == STOCK and not panel.column.has_node("Vial_magic_bolt"), "only carried skills appear as rune targets")
	var before: Dictionary = kit.snapshot()
	var key: String = kit.queue[0].id
	_move(STONE_MIDDLE)
	panel._process(0.34)
	await _capture("01-升级三选一")
	_drag_to(STONE_LEFT, _bottle(FLASK))
	_check(panel.dragging and panel.selected == "pierce" and panel.hover.get("host") == FLASK and panel.target_for(FLASK).is_empty(), "drag reaches incompatible flask target")
	await _capture("02-穿透与爆裂药瓶不适配")
	_button(_bottle(FLASK),false)
	_check(not panel.dragging and panel.notice_time > 0, "incompatible drop shows feedback")
	_settle()
	if not _check(paused and panel.visible and kit.snapshot() == before, "invalid drop leaves the whole reward unspent"):
		return false
	var destination := _socket(NEEDLE,LAST)
	_drag_to(STONE_LEFT,destination)
	_check(panel.dragging and panel.hover.get("host") == NEEDLE and panel.hover.get("slot") == LAST, "pointer reaches the third needle socket")
	await _capture("03-拖至魂针第三孔")
	_button(destination,false)
	_check(paused and panel.finishing and panel.hit.get("rune") == "pierce" and panel.hit.get("slot") == LAST, "socket animation plays before combat resumes")
	if panel.visible:
		panel._process(0.16)
		await _capture("04-穿透镶嵌动效")
	_settle()
	await process_frame
	_check(not paused and not stage.skill_alchemy_open(), "last reward restores combat")
	_check(not kit.has_pending() and kit.receipts.has(key) and kit.instances.size() == 1, "one level produces one instance")
	return _check(kit.rank(NEEDLE,"pierce") == 1 and kit.slots[NEEDLE][LAST] != "" and kit.slots[NEEDLE][0] == "" and kit.rank(FLASK,"pierce") == 0, "pierce lands on the chosen third socket only")

func _backlog() -> bool:
	if not await _offer([["split","enlarge","follow"], ["link","shrink","pierce"]]):
		return false
	var size_key: String = kit.queue[0].id
	var upgrade_key: String = kit.queue[1].id
	var needle_uid: String = kit.slots[NEEDLE][LAST]
	_move(_socket(NEEDLE,LAST))
	_check_tip(NEEDLE,LAST)
	_move(_socket(NEEDLE,LAST-1))
	_check(panel.column.equipped_tip().is_empty(), "empty socket clears the previous tooltip")
	_click(STONE_MIDDLE)
	await _capture("05-连升选择变大")
	_drag_to(STONE_MIDDLE,_socket(NEEDLE,LAST))
	_check_tip(NEEDLE,LAST)
	_move(BELOW_SOCKETS,true)
	_check(panel.dragging and panel.column.equipped_tip().is_empty(), "dragging away hides the equipped tip without cancelling the drag")
	_button(BELOW_SOCKETS,false)
	_check(panel.column.hit_at(BELOW_SOCKETS).is_empty() and kit.pending_count() == 2 and not kit.receipts.has(size_key), "dragging below the rack cannot consume or store the reward")
	_click(STONE_MIDDLE)
	_click(_bottle(NEEDLE))
	_settle()
	await process_frame
	if not _check(kit.pending_count() == 1 and kit.queue[0].id == upgrade_key and paused and panel.visible, "equipping one stone advances to the next paused draft"):
		return false
	_check(kit.reserve_ids().is_empty() and kit.rank(NEEDLE,"enlarge") == 1 and kit.receipts.has(size_key), "enlarge equips directly without creating spare copies")
	_settle()
	_click(STONE_RIGHT)
	_check(panel.selected == "pierce" and panel.target_for(NEEDLE).get("kind") == "upgrade", "current selection previews an upgrade")
	await _capture("06-穿透同名升级")
	_move(_socket(NEEDLE,LAST))
	_check_tip(NEEDLE,LAST)
	await _capture("12-同名升级前查看穿透Ⅰ")
	_click(_bottle(NEEDLE))
	_check(panel.finishing and panel.hit.get("upgrade",false), "upgrading plays the upgrade effect")
	_settle()
	await process_frame
	_check(not kit.has_pending() and kit.receipts.has(upgrade_key) and not paused and not panel.visible, "last queued reward resumes combat exactly once")
	return _check(kit.rank(NEEDLE,"pierce") == 2 and kit.slots[NEEDLE][LAST] == needle_uid and kit.instances.size() == 2, "upgrade keeps the existing third socket and UID")

func _edit() -> bool:
	if not _check(stage.open_rune_editor(NEEDLE) and paused and panel.mode == "build" and panel.preferred == NEEDLE, "enter the field editor with soul needle selected"):
		return false
	await process_frame
	_settle()
	_click(_socket(NEEDLE,0),MOUSE_BUTTON_RIGHT)
	_check(kit.rank(NEEDLE,"enlarge") == 0 and kit.reserve_ids().size() == 1, "an equipped stone can still be removed in the editor")
	await _capture("07-改配与备用")
	var uid: String = kit.slots[NEEDLE][LAST]
	var dest := _socket(ORB,0)
	_drag_to(_socket(NEEDLE,LAST),dest)
	await _capture("08-移装至灵胶")
	_button(dest,false)
	_settle()
	if not _check(kit.rank(NEEDLE,"pierce") == 0 and kit.slots[ORB][0] == uid and kit.rank(ORB,"pierce") == 2, "dragging an existing rune preserves its identity and rank"):
		return false
	_click(_socket(ORB,0),MOUSE_BUTTON_RIGHT)
	_settle()
	_check(kit.rank(ORB,"pierce") == 0 and uid in kit.reserve_ids() and kit.instances[uid].level == 2 and kit.reserve_ids().size() == 2, "right-click unequips once with no lost ranks")
	_check(paused and not kit.has_pending() and panel.visible, "editor stays paused without creating new choices")
	await _capture("09-卸下保留等级")
	_click(panel.column.get_node("close").get_rect().get_center())
	_settle()
	await process_frame
	return _check(not paused and not panel.visible, "continue button resumes combat")

func _full_skill() -> void:
	var fillers := ["quick","burst","enlarge"]
	for i in fillers.size():
		var key := "fixture:%d" % i
		if not _check(kit.grant_bag(key,fillers[i]) and kit.relocate(kit.receipts[key].uid,FLASK,i), "prepare a full skill"):
			return
	if not await _offer([["split","damage_up","follow"]]):
		return
	var old: String = kit.slots[FLASK][2]
	var before: Dictionary = kit.snapshot()
	_click(STONE_LEFT)
	_click(_bottle(FLASK))
	_settle()
	_check(paused and panel.visible and panel.replace_host == FLASK and kit.snapshot() == before, "full skill waits for an explicit replacement socket")
	await _capture("10-爆裂药瓶满孔替换")
	_move(_socket(FLASK,1))
	_check_tip(FLASK,1)
	_move(_socket(FLASK,2))
	_check_tip(FLASK,2)
	await _capture("13-爆裂药瓶替换前查看变大")
	_check(panel.selected=="split" and panel.replace_host==FLASK and kit.snapshot()==before, "inspecting adjacent sockets leaves selection and inventory untouched")
	_click(_socket(FLASK,2))
	_check(panel.column.equipped_tip().is_empty(), "replacing a rune dismisses the old tooltip immediately")
	_settle()
	await process_frame
	_check(kit.rank(FLASK,"split") == 1 and kit.slots[FLASK][2] == kit._uid(FLASK,"split") and old in kit.reserve_ids(), "selected old stone returns to reserve")
	_check(kit.reserve_ids().size() == 3 and kit.instances.size() == fillers.size()+3 and not kit.has_pending(), "three equipped and three in reserve")
	_check(not paused and not panel.visible and not stage.world_controls_blocked(), "no residual pause or modal after replacement")
	await _capture("11-战斗恢复")

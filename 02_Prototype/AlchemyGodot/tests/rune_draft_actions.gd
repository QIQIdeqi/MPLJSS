extends SceneTree

## Boundary cases for the actual painted hit areas, without loading a field.
## Run with --headless --script res://tests/rune_draft_actions.gd -- --migration-test
const PANEL := preload("res://scripts/upgrade/quality_rune_panel.gd")
const RUNES := preload("res://scripts/skills/quality_runes.gd")
const BOLT := "magic_bolt"
const SOCKET := "RuneSlot_magic_bolt_"
const DRAFT := "test:level:2"
var panel := PANEL.new()
var failures := 0
var checks := 0

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	root.add_child(panel)
	if DisplayServer.get_name() == "headless":
		root.notify_mouse_entered()
	await process_frame
	_ten_sockets()
	_cross_page_reforge()
	_expired_selection()
	_exhausted_rewards()
	_talent_confirmations()
	_portraits_and_aim()
	panel.free()
	print("RUNE_DRAFT_ACTIONS ", "PASS" if failures == 0 else "FAIL", " checks=", checks, " failures=", failures)
	quit(0 if failures == 0 else 1)

func _check(ok: bool, label: String) -> bool:
	checks += 1
	if not ok:
		failures += 1
		printerr("RUNE_DRAFT_ACTIONS_FAIL ", label)
	return ok

func _show(kit: RUNES, level := 2) -> void:
	_check(panel.open_for(kit,kit.hosts[0],level), "open actual panel")
	panel._process(1.35)

func _key(code: Key) -> void:
	var event := InputEventKey.new()
	event.pressed = true
	event.keycode = code
	event.physical_keycode = code
	root.push_input(event,true)

func _portraits_and_aim() -> void:
	var kit := RUNES.new()
	for rune in kit.GENERAL+kit.SPECIAL:
		for tier in range(1,4):
			var lines: Array = panel.column._lines(rune,tier)
			var desc := str(lines[0])+str(lines[1])
			_check(lines.size()==2 and not desc.is_empty() and "／" not in desc, "one tier per stone: "+rune+str(tier))
	_check(panel.column._lines("split",1)[1].contains("35%") and panel.column._lines("quick",2)[1].contains("35%"), "printed levels use combat magnitudes")
	var hosts := ["sk_blast_flask","sk_soul_needle","sk_ground_spike","sk_mist_flask","sk_fire_hammer"]
	for i in range(6):
		kit.set_hosts(hosts.slice(0,i))
		_show(kit)
		_check(kit.hosts==([BOLT] if i==0 else hosts.slice(0,i)), "only the current roster receives runes")
		_check(panel.column.has_node("Vial_"+BOLT)==(i==0), "only an empty roster displays the bolt vial")
		for host in kit.hosts:
			_point("Vial_"+host)
			_check_socket_row(host)
		panel.close()
	kit.set_hosts([])
	var uid := _reserve(kit,"quick")
	_check(kit.relocate(uid,BOLT,0), "seed occupied first socket")
	kit.enqueue(DRAFT)
	kit.queue[0].offers = ["enlarge","shrink","quick"]
	_show(kit)
	_check_socket_row(BOLT)
	_click("Offer_enlarge")
	_click(SOCKET+"1")
	_check(kit.pending_count()==1 and kit.instances.size()==1 and kit.slots[BOLT][0]==uid, "aiming at occupied socket never diverts to an empty one")
	_key(KEY_ESCAPE)
	_check(panel.visible and panel.selected=="" and kit.pending_count()==1, "escape only clears current selection")
	_key(KEY_3)
	_key(KEY_RIGHT)
	_check(panel.selected=="quick" and panel.select_host.get("slot",-1)==0, "keys highlight upgrade target")
	_key(KEY_ENTER)
	_check(panel.finishing and kit.rank(BOLT,"quick")==2 and kit.slots[BOLT][0]==uid, "keyboard upgrade uses original instance")
	_check(panel.column.zones.is_empty() and panel.column._boosts.quick[BOLT]==2, "landing blocks second input and retains previous tier preview")
	panel._process(1.35)
	kit.enqueue("test:level:3")
	_show(kit,3)
	_point(SOCKET+"1")
	var tip := panel.column.equipped_tip()
	_check(tip.get("title")=="速炼 Ⅱ" and tip.get("body","").contains("35%"), "hover uses the equipped tier after a previous upgrade")
	panel.notification(Node.NOTIFICATION_WM_MOUSE_EXIT)
	_check(panel.column.equipped_tip().is_empty(), "leaving the game window hides the old socket")
	_point(SOCKET+"1")
	panel.close()
	_check(panel.column.equipped_tip().is_empty(), "closing the panel clears the popover")

func _check_socket_row(host: String) -> void:
	var prefix := "RuneSlot_"+host+"_"
	var vial := panel.column.get_node("Vial_"+host) as Button
	var last := Rect2()
	var middle := Vector2.ZERO
	var count := 10 if host==BOLT else 3
	_check(panel.runes.slots[host].size()==count, "socket count for "+host)
	for j in count:
		var key := prefix+str(j+1)
		_point(key)
		var zone := panel.column.get_node_or_null(key) as Button
		if zone==null:
			return
		var box := zone.get_rect()
		_check(box.size.x>=36 and box.size.y>=36 and not vial.get_rect().intersects(box) and not last.intersects(box), "roomy distinct hit area "+key)
		_check(panel.column.hit_at(box.position+Vector2.ONE).get("slot")==j and panel.column.hit_at(box.end-Vector2.ONE).get("slot")==j, "both edges target this socket "+key)
		middle += box.get_center()
		last = box
	_check(is_equal_approx(middle.x/count,vial.get_rect().get_center().x), "center the row on the vial "+host)
	_check(not panel.column.has_node(prefix+str(count+1)) and not panel.column.has_node(prefix+str(count+2)), "no extra hit targets "+host)

func _point(id: String) -> Vector2:
	var zone := panel.column.get_node_or_null(id) as Button
	if not _check(is_instance_valid(zone), "visible hit area "+id):
		return Vector2(-1,-1)
	var center := zone.get_rect().get_center()
	_check(panel.column.hit_at(center) == zone.get_meta(&"zone"), "no overlapping control steals "+id)
	var point := panel.column.get_global_transform_with_canvas() * center
	var motion := InputEventMouseMotion.new()
	motion.position = point
	motion.global_position = point
	root.push_input(motion,true)
	return point

func _button(point: Vector2, down: bool, index := MOUSE_BUTTON_LEFT) -> void:
	var event := InputEventMouseButton.new()
	event.position = point
	event.global_position = point
	event.button_index = index
	event.pressed = down
	if down and index == MOUSE_BUTTON_LEFT:
		event.button_mask = MOUSE_BUTTON_MASK_LEFT
	root.push_input(event,true)

func _click(id: String, index := MOUSE_BUTTON_LEFT) -> void:
	var at := _point(id)
	_button(at,true,index)
	_button(at,false,index)

func _reserve(kit: RUNES, rune: String) -> String:
	var key := "spare:%d" % kit.next_item
	_check(kit.grant_bag(key,rune), "seed reserve "+rune)
	return kit.receipts[key].uid

func _ten_sockets() -> void:
	var kit := RUNES.new()
	kit.configure_talents({},true,"",false)
	var ids := []
	for rune in kit.GENERAL + ["burst","bounce","enlarge","shrink"]:
		ids.append(_reserve(kit,rune))
	var extra := _reserve(kit,"pierce")
	_show(kit)
	_click("prev")
	_check(panel.page == 0 and not panel.column.has_node("Stored_"+extra), "cannot scroll before page one")
	_click("next")
	_click("next")
	_check(panel.page == 1 and panel.column.has_node("Stored_"+extra), "last page holds the eleventh item")
	_click("Stored_"+extra,MOUSE_BUTTON_WHEEL_UP)
	_check(panel.page == 0, "wheel up returns to first page")
	_click("Stored_"+ids[0],MOUSE_BUTTON_WHEEL_DOWN)
	_click("Stored_"+extra)
	_click(SOCKET+"10")
	_check(panel.page == 0 and not panel.column.has_node("next") and kit.slots[BOLT][9] == extra, "equipping on the last page collapses the empty page")
	for i in 9:
		_click("Stored_"+ids[i])
		_click(SOCKET+str(i+1))
		_check(kit.slots[BOLT][i] == ids[i], "each of the ten equal sockets can be targeted")
	_click("Stored_"+ids[9])
	_click("Vial_"+BOLT)
	_check(panel.replace_host == BOLT and kit.slots[BOLT][9] == extra, "a full vial waits for a socket before displacing anything")
	_click(SOCKET+"10")
	_check(kit.slots[BOLT] == ids and kit.reserve_ids() == [extra], "all ten equipped and exactly the displaced rune in reserve")
	_click("close")
	kit.enqueue(DRAFT)
	_show(kit)
	_check(not panel.column.has_node("Reserve") and not panel.column.has_node("Stored_"+extra), "editing inventory never appears on the reward screen")
	_point(SOCKET+"10")
	var last := panel.column.equipped_tip()
	_check(last.get("uid")==ids[9] and last.get("detail","").contains("10 / 10"), "inspect the tenth socket on a ten-rune magic bolt")
	panel.close()

func _cross_page_reforge() -> void:
	var kit := RUNES.new()
	kit.random.seed = 813598
	kit.configure_talents({"c10":1},true,"",false)
	var a := _reserve(kit,"split")
	for i in 9:
		_reserve(kit,"quick")
	var b := _reserve(kit,"pierce")
	_show(kit)
	_click("materials")
	_click("Stored_"+a)
	_click("preview")
	_check(panel.talent_action == "materials" and kit.reforge_inputs.is_empty(), "one stone does not unlock preview")
	_click("next")
	_click("Stored_"+b)
	_click("preview")
	if not _check(panel.talent_action == "forge" and panel.cards.size() == 3 and a in kit.reforge_inputs and b in kit.reforge_inputs, "two pages feed one locked preview"):
		return
	var previous := panel.cards.duplicate()
	_click("forge")
	_check(not kit.reforged and kit.instances.size() == 11, "preview requires an explicit result")
	_click("cancel")
	_check(kit.reforge_inputs.is_empty() and kit.instances.size() == 11, "cancel returns both inputs")
	_click("materials")
	if panel.page == 0:
		_click("next")
	_click("Stored_"+b)
	_click("prev")
	_click("Stored_"+a)
	_click("preview")
	_check(panel.cards == previous and "pierce" not in panel.cards and "split" not in panel.cards, "reverse selection reopens the same offers")
	_click("Offer_"+previous[1])
	_click("forge")
	var result: String = kit.receipts.get("talent:reforge",{}).get("uid","")
	_check(kit.reforged and not kit.instances.has(a) and not kit.instances.has(b) and kit.reserve_ids().size() == 10, "confirmation consumes exactly two and awards one")
	_check(kit.instances.get(result,{}).get("rune") == previous[1] and panel.page == 0 and not panel.column.has_node("materials"), "new stone is visible and reforge cannot repeat")
	_click("close")

func _expired_selection() -> void:
	var kit := RUNES.new()
	kit.configure_talents({"c8":1,"w5":1},true,"",true)
	var key := "test:level:3"
	kit.enqueue(key)
	kit.enqueue("test:level:4")
	_show(kit,4)
	var heated: String = kit.queue[0].furnace
	var other: String = panel.cards[0] if panel.cards[0] != heated else panel.cards[1]
	_click("Offer_"+heated)
	var at := _point("Vial_"+BOLT)
	_button(at,true)
	# Invalidate the revision, but leave the selected card in the new hand.
	_check(kit.seal(key,other,panel.revision), "fixture changes offers between press and release")
	var after_seal := kit.snapshot()
	_button(at,false)
	_check(kit.snapshot() == after_seal and panel.selected.is_empty() and panel.revision == kit.offer_revision(), "stale release resyncs without spending either reward")
	_click("Offer_"+heated)
	_click("Vial_"+BOLT)
	_button(at,true)
	_button(at,false)
	_check(panel.finishing and kit.pending_count() == 1 and kit.instances.size() == 1, "double-click during animation cannot spend next reward")
	_check(kit.rank(BOLT, heated) == 2 and kit.reserve_ids().is_empty(), "heated stone goes directly to the socket at rank II")
	panel._process(1.35)
	_check(panel.visible and panel.offer_id == "test:level:4" and other not in panel.cards, "next reward respects the seal")
	panel.close()

func _exhausted_rewards() -> void:
	var kit := RUNES.new()
	kit.set_hosts(["sk_mist_flask"])
	var host: String = kit.hosts[0]
	for rune in kit.compass_choices():
		if rune != "split":
			kit._create_item(rune,3)
	var uid := kit._create_item("split",2)
	_check(kit.relocate(uid,host,0), "prepare final upgrade")
	for level in range(2,5):
		kit.enqueue("empty:level:%d"%level)
	_show(kit,4)
	_check(panel.cards == ["split"] and not panel.column.has_node("next") and not panel.column.has_node("Reserve"), "last upgrade remains selectable without bag controls")
	var before := kit.snapshot()
	panel.activate({"kind":"reserve"})
	panel.activate({"kind":"decline"})
	_check(kit.snapshot() == before, "obsolete and invalid shortcuts cannot bypass a choice")
	_click("Offer_split")
	_click("Vial_"+host)
	_check(panel.finishing and kit.rank(host,"split") == 3 and panel.notice.contains("满级"), "rank III is explained at the moment of the upgrade")
	panel._process(1.35)
	_check(panel.cards.is_empty() and panel.column.has_node("decline") and not panel.column.has_node("refresh"), "all capped, continue is available instead of a stalled empty draw")
	_check(panel.column.get_node("decline").get_script() == preload("res://scripts/ui/skip_button.gd"), "empty rewards use the shared skip button")
	_check(panel.column.get_node("decline").get_rect().get_center().x > 1150, "empty-reward Skip is in the upper right")
	_click("decline")
	_check(kit.pending_count() == 1 and panel.visible, "empty mouse skip only consumes the current reward")
	_key(KEY_ENTER)
	_check(not kit.has_pending() and not panel.visible and kit.rank(host,"split") == 3, "empty keyboard skip resumes battle with equipped rune intact")

func _talent_confirmations() -> void:
	var kit := RUNES.new()
	kit.configure_talents({"c1":1,"c2":1,"c6":1,"c8":1,"w7":1},true,"pierce",false)
	var uid := _reserve(kit,"quick")
	_check(kit.relocate(uid,BOLT,RUNES.TEN_BOLT_SOCKET_COUNT-1), "equip last empty-roster bolt socket")
	kit.enqueue(DRAFT)
	_show(kit,1)
	var first := kit.snapshot()
	_click("close")
	_check(not panel.visible and first == kit.snapshot(), "Lv.1 postponement preserves the paid offer")
	_show(kit,2)
	_check(not panel.column.has_node("close") and "pierce" in panel.cards, "Lv.2 presents the original hand")
	_click("refresh")
	_check(panel.talent_action == "refresh" and kit.refresh_left == 1, "refreshing the pinned hand needs confirmation")
	_click("cancel")
	_check(first == kit.snapshot(), "cancel does not consume a refresh or reroll")
	_click("refresh")
	_click("confirm")
	_check(kit.refresh_left == 0 and kit.queue[0].fixed == "", "one confirmed refresh spends one charge")
	var removed: String = panel.cards[1]
	_click("Offer_"+removed)
	_click("seal")
	_check(kit.sealed_type.is_empty(), "opening seal dialog is reversible")
	_click("confirm")
	_check(kit.sealed_type == removed and removed not in panel.cards and panel.cards.size() == 3, "confirmed seal replaces the selected option")
	_click("refine")
	_click(SOCKET+"1")
	_click("confirm")
	_check(kit.has_pending() and not kit.refined, "empty socket cannot be refined")
	_click(SOCKET+str(RUNES.TEN_BOLT_SOCKET_COUNT))
	_click("confirm")
	panel._process(1.35)
	_check(not panel.visible and kit.refined and kit.rank(BOLT,"quick") == 2 and not kit.has_pending() and kit.instances.size() == 1, "refinement replaces one choice and upgrades in place")

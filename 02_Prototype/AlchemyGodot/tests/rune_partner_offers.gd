extends SceneTree

const KIT := preload("res://scripts/skills/quality_rune_inventory.gd")
const TEXT := preload("res://ui/combat/rune_text.gd")
const ICONS := preload("res://scripts/hd2d/rune_icons.gd")
const HOST := "sk_soul_needle"
const BOLT := "magic_bolt"
const MIST := "sk_mist_flask"
var checks := 0
var failures := PackedStringArray()

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	_monochrome_icons()
	for rune in KIT.GENERAL + KIT.SPECIAL:
		check(TEXT.ACTION.has(rune) and rune in ICONS.ORDER and ICONS.CUTS.has(rune),"card and mark "+rune)
		for tier in [1,2,3]:
			check(not KIT.tier_hint(rune,tier).is_empty() and "／" not in TEXT.effect(rune,tier),"one tier for "+rune)
	for hint in KIT.PAIR_HINTS.values():
		check(TEXT.short_link(hint).length()<=22,"compact reminder for "+hint)
	_first_choices()
	_legal_pairs()
	_guarantees()
	_reload_and_refresh()
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--capture-dir="):
			await _capture_cards(arg.trim_prefix("--capture-dir="))
	print("RUNE_PARTNER_OFFERS checks=", checks, " failed=", failures.size())
	quit(0 if failures.is_empty() else 1)

func _monochrome_icons() -> void:
	var ids: Array = KIT.GENERAL+KIT.SPECIAL
	check(ids.size()==41 and ICONS.CUTS.size()==41 and ICONS.ORDER.size()==41,"41 rune glyphs")
	check(ids.slice(0,30)==ICONS.ORDER.slice(0,30),"original 30 indices")
	check(ICONS.texture("trail")==null and "trail" not in ids,"retired mark removed")
	var silhouettes := {}
	for rune in ids:
		var glyph := ICONS.texture(rune)
		var image := ICONS.raster(rune)
		check(glyph!=null and image!=null and glyph==ICONS.texture(rune),"shared mark "+rune)
		if not image:
			continue
		var pixels := image.get_data()
		var single_ink := true
		for i in range(0,pixels.size(),4):
			if pixels[i+3] > 0 and (pixels[i]!=ICONS.INK.r8 or pixels[i+1]!=ICONS.INK.g8 or pixels[i+2]!=ICONS.INK.b8):
				single_ink = false
				break
		check(single_ink,"one ink on every visible pixel "+rune)
		# Compare silhouettes at the size of a real socket, including low-alpha edge pixels.
		image.resize(18,18,Image.INTERPOLATE_LANCZOS)
		var shape := PackedByteArray()
		for y in 18:
			for x in 18:
				shape.append(1 if image.get_pixel(x,y).a > .36 else 0)
		var signature := shape.hex_encode()
		check(shape.count(1)>=24 and shape.count(1)<220 and not silhouettes.has(signature),"legible unique socket "+rune)
		silhouettes[signature] = rune
	check(silhouettes.size()==41,"all 41 silhouettes differ at 18px")

func _capture_cards(folder: String) -> void:
	if DisplayServer.get_name()=="headless" or DirAccess.make_dir_recursive_absolute(folder)!=OK:
		check(false,"capture needs renderer and writable directory")
		return
	var stage = load("res://scenes/skill_test_stage.tscn").instantiate()
	root.add_child(stage)
	await physics_frame
	stage.set_physics_process(false)
	stage.player.set_physics_process(false)
	stage._build_panel.hide()
	var panel = load("res://scripts/upgrade/quality_rune_panel.gd").new()
	root.add_child(panel)
	var groups := [["rapid","volley","spread"],["orbit","pull","shatter"],["retort","imbue","crit_chance"],
		["crit_chance","crit_damage","damage_up"],["split","pierce","bounce"]]
	var armor := "sk_mica_armor"
	var salt := "sk_thunder_salt"
	for i in groups.size():
		var kit = panel.RUNES.new()
		kit.set_hosts([HOST,MIST,armor,salt])
		_equip(kit,HOST,["quick","shot_speed","concentrate","crit_chance","focus"][i])
		if i==0:
			_equip(kit,HOST,"cast_range")
		if i==4:
			_equip(kit,HOST,"bounce")
		_equip(kit,MIST,"shatter" if i==0 else "spread")
		_equip(kit,armor,"film")
		_equip(kit,salt,"damage_up" if i==1 else "burst")
		kit.enqueue("review:level:4")
		kit.queue[0].offers = groups[i].duplicate()
		check(panel.open_for(kit,HOST,4) and panel.cards==groups[i],"render three stones "+str(i+1))
		panel._process(1.45)
		panel._select(groups[i][1])
		panel._process(.4)
		await process_frame
		await RenderingServer.frame_post_draw
		var path := folder.path_join("rune-partners-%d.png" % (i+1))
		check(root.get_texture().get_image().save_png(path)==OK,"capture "+path)
		panel.close()
	panel.free()
	await _capture_sheet(folder)
	stage.free()

func _capture_sheet(folder: String) -> void:
	var layer := CanvasLayer.new()
	layer.layer = 130
	root.add_child(layer)
	var board := Control.new()
	layer.add_child(board)
	board.size = Vector2(1280,720)
	board.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	board.draw.connect(func():
		var font := board.get_theme_default_font()
		board.draw_rect(Rect2(0,0,1280,720),Color("#241810"))
		board.draw_string(font,Vector2(45,52),"符文刻印  ·  41 枚",HORIZONTAL_ALIGNMENT_LEFT,720,26,ICONS.INK)
		board.draw_string(font,Vector2(810,50),"原图 48 px    /    槽位 18 px",HORIZONTAL_ALIGNMENT_RIGHT,418,17,Color("#d7af79"))
		for index in ICONS.ORDER.size():
			var rune: String = ICONS.ORDER[index]
			var p := Vector2(42+(index%7)*171,78+floori(index/7.0)*101)
			board.draw_rect(Rect2(p,Vector2(163,92)),Color("#35251a"))
			board.draw_texture_rect(ICONS.texture(rune),Rect2(p+Vector2(11,22),Vector2(48,48)),false)
			board.draw_string(font,p+Vector2(63,39),KIT.NAMES[rune],HORIZONTAL_ALIGNMENT_CENTER,96,15,ICONS.INK)
			board.draw_circle(p+Vector2(111,63),14,Color("#190f09"))
			board.draw_texture_rect(ICONS.texture(rune),Rect2(p+Vector2(102,54),Vector2(18,18)),false)
	)
	await process_frame
	await RenderingServer.frame_post_draw
	check(root.get_texture().get_image().save_png(folder.path_join("rune-icons-41.png"))==OK,"capture 41 glyphs")
	layer.free()

func check(ok: bool, title: String) -> void:
	checks += 1
	if not ok:
		failures.append(title)
		push_error(title)

func _new_kit(hosts: Array = [HOST]):
	var kit := KIT.new()
	kit.random.seed = 78391
	kit.set_hosts(hosts)
	return kit

func _equip(kit, host: String, rune: String) -> String:
	var uid: String = kit._create_item(rune,1)
	check(kit.relocate(uid,host,kit.slots[host].find("")),"place "+rune)
	return uid

func _first_choices() -> void:
	var kit = _new_kit()
	kit.enqueue("run:level:2")
	var first: Array = kit.current_offers()
	check(first.size()==3 and first[0] in KIT.SHAPE_RUNES and first[1] in KIT.GENERAL,"ordinary first shape and general")
	var before: Dictionary = kit.snapshot()
	check(kit.current_offers()==first and kit.snapshot()==before,"no reroll on reopen")
	var guided = _new_kit([MIST])
	guided.introductory = true
	guided.enqueue("tutorial:level:2")
	check(guided.current_offers()==["area_up","pierce","quick"],"tutorial keeps fixed sequence")
	var fixed = _new_kit()
	fixed.configure_talents({"w7":1},false,"damage_up",false)
	fixed.enqueue("talent:level:2")
	check("damage_up" in fixed.current_offers() and fixed.queue[0].fixed=="damage_up","talent first pick wins")

func _legal_pairs() -> void:
	var kit = _new_kit()
	var spare: String = kit._create_item("pierce",1)
	check(kit.partner_for("bounce").is_empty(),"reserve isn't a partner")
	check(kit.relocate(spare,HOST,0),"equip reserved partner")
	check(kit.partner_for("bounce",HOST).mate=="穿透" and kit.partner_for("bounce",BOLT).is_empty(),"same host only")
	kit.set_borrowed_host(HOST,"sk_thunder_salt")
	check(kit.partner_for("bounce").is_empty(),"borrowed host suspends incompatible mate")
	kit.set_borrowed_host("","")
	for rune in ["damage_up","quick"]:
		_equip(kit,HOST,rune)
	check(kit.slots[HOST].size()==KIT.SOCKET_COUNT and "" not in kit.slots[HOST],"all standard sockets full")
	check(kit.partner_for("bounce",HOST,spare).is_empty(),"cannot remove the very mate")
	check(not kit.partner_for("bounce",HOST,kit.slots[HOST][1]).is_empty(),"another socket preserves link")
	var other = _new_kit([MIST,HOST])
	check(other.partner_for("imbue",HOST).mate=="迷雾瓶","active zone pairs with imbue")
	check(other.partner_for("shatter",MIST).mate=="魂针","active attack pairs with shatter")
	_equip(other,MIST,"gather")
	check(other.partner_for("extract",HOST).mate=="摄取","cross-host collection works")
	var weights := {}
	_equip(kit,BOLT,"link")
	kit._deal([],"",false,weights)
	check(weights.get("overflow")==2 and weights.get("bounce")==1,"most recently socketed host has double weight")
	kit.relocate(spare,HOST,1)
	check(kit.latest_host==BOLT,"same-host move does not change priority")

func _guarantees() -> void:
	var kit = _new_kit()
	for level in range(2,5):
		var key := "sample:level:%d" % level
		kit.enqueue(key)
		kit.current_offers()
		kit.decline(key)
	check(not kit.partner_seen and kit.partner_misses==0,"no eligible partner consumes no pity")
	_equip(kit,HOST,"pierce")
	var consecutive := 0
	var forced := 0
	for level in range(5,105):
		var key := "sample:level:%d" % level
		kit.enqueue(key)
		var offers: Array = kit.current_offers()
		var shown := offers.any(func(r): return not kit.partner_for(r).is_empty())
		if consecutive==2:
			forced += 1
		if level==5 or consecutive==2:
			check(shown,"first eligible or third round guaranteed")
		consecutive = 0 if shown else consecutive+1
		check(kit.partner_misses==consecutive and kit.partner_seen,"counts on reveal even when declined")
		check(offers.size()==3 and offers[0]!=offers[1] and offers[1]!=offers[2] and offers[2]!=offers[0],"three unique choices")
		kit.decline(key)
	check(forced>0,"seed covers actual pity")
	kit.partner_misses = 0
	var guided := 0
	for i in 4000:
		if kit._want_partner():
			guided += 1
	check(guided>=2200 and guided<=2600,"60 percent second slot, independent of incidental full-pool links")

func _reload_and_refresh() -> void:
	var kit = _new_kit()
	kit.configure_talents({"c1":3,"c8":1},false,"",false)
	kit.enqueue("save:level:2")
	kit.current_offers()
	kit.decline("save:level:2")
	_equip(kit,HOST,"pierce")
	kit.enqueue("save:level:3")
	var shown: Array = kit.current_offers()
	var snapshot: Dictionary = kit.snapshot()
	var loaded = _new_kit()
	loaded.restore(snapshot)
	check(loaded.current_offers()==shown and loaded.snapshot()==snapshot,"revealed hand and partner state survive reload")
	for side in [kit,loaded]:
		var misses: int = side.partner_misses
		check(side.refresh("save:level:3",0),"refresh permitted")
		var next: Array = side.current_offers()
		check(next.all(func(r): return r not in shown),"refresh avoids all three")
		check(side.draft_count==2 and side.partner_misses<=misses,"refresh does not advance pity twice")
		check(side.seal("save:level:3",next[0],1) and next[0] not in side.current_offers(),"sealed choice replaced")
		side.decline("save:level:3")
		side.enqueue("save:level:4")
		check(next[0] not in side.current_offers(),"future draws respect seal")
	check(kit.snapshot()==loaded.snapshot(),"RNG and inventory stay deterministic after load")
	for key in ["draft_count","partner_misses","partner_seen","latest_host"]:
		snapshot.erase(key)
	loaded.restore(snapshot)
	check(loaded.current_offers()==shown and loaded.rank(HOST,"pierce")==1,"legacy revealed cards and binding stay intact")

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
	_priority_edges()
	_maxed_draws()
	_priority_distribution(30000 if "--distribution" in OS.get_cmdline_user_args() else 3000)
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--capture-dir="):
			await _capture_cards(arg.trim_prefix("--capture-dir="))
	print("RUNE_PARTNER_OFFERS checks=", checks, " failed=", failures.size())
	quit(0 if failures.is_empty() else 1)

func _monochrome_icons() -> void:
	var ids: Array = KIT.GENERAL+KIT.SPECIAL
	check(ids.size()==36 and ICONS.CUTS.size()==36 and ICONS.ORDER.size()==36,"36 rune glyphs")
	check(ids==ICONS.ORDER,"catalog and socket order")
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
	check(silhouettes.size()==36,"all 36 silhouettes differ at 18px")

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
	var groups := [["rapid","volley","spread"],["orbit","pull","shatter"],["retort","tracking","crit_chance"],
		["crit_chance","crit_damage","damage_up"],["split","pierce","bounce"]]
	var armor := "sk_mica_armor"
	var salt := "sk_blast_flask"
	for i in groups.size():
		var kit = panel.RUNES.new()
		kit.set_hosts([HOST,MIST,armor,salt,"sk_fireball"])
		_equip(kit,HOST,["quick","shot_speed","concentrate","crit_chance","orbit"][i])
		if i==0:
			_equip(kit,HOST,"cast_range")
		if i==4:
			_equip(kit,HOST,"bounce")
		_equip(kit,MIST,"shatter" if i==0 else "spread")
		_equip(kit,armor,"stride")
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
		board.draw_string(font,Vector2(45,52),"符文刻印  ·  36 枚",HORIZONTAL_ALIGNMENT_LEFT,720,26,ICONS.INK)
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
	check(root.get_texture().get_image().save_png(folder.path_join("rune-icons-36.png"))==OK,"capture 36 glyphs")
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
	var tutorial: Array = guided.current_offers()
	check(tutorial.size()==3 and tutorial[0]=="area_up" and "pierce" not in tutorial and tutorial.filter(func(r): return r in KIT.PRIORITY_RUNES).size()<=1,"tutorial keeps a simple card without favoring a priority rune")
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
	kit.set_borrowed_host(HOST,"sk_blast_flask")
	check(kit.partner_for("bounce").is_empty(),"borrowed host suspends incompatible mate")
	kit.set_borrowed_host("","")
	for rune in ["damage_up","quick"]:
		_equip(kit,HOST,rune)
	check(kit.slots[HOST].size()==KIT.SOCKET_COUNT and "" not in kit.slots[HOST],"all standard sockets full")
	check(kit.partner_for("bounce",HOST,spare).is_empty(),"cannot remove the very mate")
	check(not kit.partner_for("bounce",HOST,kit.slots[HOST][1]).is_empty(),"another socket preserves link")
	var fire = _new_kit(["sk_fireball","sk_fireball_v1"])
	_equip(fire,"sk_fireball","shot_speed")
	_equip(fire,"sk_fireball_v1","cast_range")
	check(fire.partner_for("tracking","sk_fireball").mate=="投射物速度","fireball tracking partner")
	check(fire.partner_for("collision","sk_fireball_v1").mate=="施放距离","sun wheel collision partner")
	var other = _new_kit([MIST,HOST])
	check(other.partner_for("shatter",MIST).mate=="魂针","active attack pairs with shatter")
	_equip(other,MIST,"stride")
	check(other.partner_for("extract",HOST).is_empty() and other.partner_for("extract",MIST).mate=="步炼","move and collect shorten the same cooldown")
	var weights := {}
	var critical := _equip(other,HOST,"crit_chance")
	_equip(other,MIST,"follow")
	other._deal([],"",false,weights)
	check(weights.get("zone_time")==2 and weights.get("crit_damage")==1 and not weights.has("extract"),"latest host bonus only applies to ordinary partners")
	other.relocate(critical,HOST,1)
	check(other.latest_host==MIST,"same-host move does not change priority")

func _guarantees() -> void:
	var kit = _new_kit()
	for level in range(2,5):
		var key := "sample:level:%d" % level
		kit.enqueue(key)
		kit.current_offers()
		kit.decline(key)
	check(not kit.partner_seen and kit.partner_misses==0,"no eligible partner consumes no pity")
	_equip(kit,HOST,"link")
	var consecutive := 0
	var forced := 0
	for level in range(5,105):
		var key := "sample:level:%d" % level
		kit.enqueue(key)
		var offers: Array = kit.current_offers()
		var shown := offers.any(func(r): return r not in KIT.PRIORITY_RUNES and not kit.partner_for(r).is_empty())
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
		var before: int = side.priority_misses
		check(side.refresh("save:level:3",0),"refresh permitted")
		var next: Array = side.current_offers()
		check(next.all(func(r): return r not in shown),"refresh avoids all three")
		check(side.priority_misses==(0 if side._has_priority(next) else before),"refresh can clear but cannot add a miss")
		check(side.draft_count==2 and side.partner_misses<=misses,"refresh does not advance pity twice")
		check(side.seal("save:level:3",next[0],1) and next[0] not in side.current_offers(),"sealed choice replaced")
		side.decline("save:level:3")
		side.enqueue("save:level:4")
		check(next[0] not in side.current_offers(),"future draws respect seal")
	check(kit.snapshot()==loaded.snapshot(),"RNG and inventory stay deterministic after load")
	for key in ["draft_count","partner_misses","partner_seen","latest_host","priority_misses"]:
		snapshot.erase(key)
	loaded.restore(snapshot)
	check(loaded.current_offers()==shown and loaded.rank(HOST,"pierce")==1,"legacy revealed cards and binding stay intact")
	check(loaded.priority_misses==0,"no retroactive misses on legacy saves")

func _priority_edges() -> void:
	var heal := "sk_renewal_flask"
	for roster in [[heal],[MIST],[],[HOST]]:
		var kit = _new_kit(roster)
		var valid: Array = kit.compass_choices()
		var count: int = valid.filter(func(r): return r in KIT.PRIORITY_RUNES).size()
		check(count==(9 if roster.is_empty() or HOST in roster else (5 if heal in roster else 4)),"eligible priority count for "+str(roster))
		check(("pierce" in valid)==(HOST in roster or roster.is_empty()),"ordinary attack never expands the pool")
		for level in range(2,42):
			var key := "solo:level:%d"%level
			kit.enqueue(key)
			var cards: Array = kit.current_offers()
			check(cards.size()==3 and cards.all(func(r): return r in valid),"no off-build offers")
			kit.decline(key)

	var kit = _new_kit([MIST])
	kit.configure_talents({"c1":3,"c8":1},false,"",false)
	for rune in ["quick","extract","stride"]:
		kit.instances[_equip(kit,MIST,rune)].level = 3
	kit.priority_misses = 2
	kit.enqueue("run:event:1")
	kit.enqueue("run:level:7")
	kit.enqueue("run:level:8")
	kit.current_offers()
	kit.decline("run:event:1")
	check(kit.priority_misses==2,"event cannot spend an upgrade guarantee")
	var loaded = _new_kit([MIST])
	loaded.restore(kit.snapshot())
	var forced: Array = loaded.current_offers()
	check("split" in forced and loaded.priority_misses==0 and loaded.targets("split").all(func(a): return a.kind=="swap"),"only valid priority swap survives reload")
	check(loaded.seal("run:level:7","split",0) and not loaded._has_priority(loaded.current_offers()),"seal last remaining priority")
	loaded.decline("run:level:7")
	check(loaded.current_offers().size()==3 and loaded.priority_misses==0,"no eligible priority does not build debt")
	check(loaded.refresh("run:level:8",0) and loaded.priority_misses==0,"no fallback to illegal cards on refresh")
	kit = _new_kit([HOST])
	kit.configure_talents({"c1":3,"c8":1},false,"",false)
	kit.priority_misses = 2
	kit.enqueue("run:level:7")
	var first: Array = kit.current_offers()
	check(kit.refresh("run:level:7",0) and kit._has_priority(kit.current_offers()) and kit.current_offers().all(func(r): return r not in first),"guaranteed refresh keeps tier without repeating")
	kit.set_borrowed_host(HOST,MIST)
	check(kit.current_offers().all(func(r): return KIT.supports(MIST,r) and KIT.supports(HOST,r)),"borrowed slot checks both forms")
	kit.set_hosts([heal])
	check(kit.current_offers().all(func(r): return KIT.supports(heal,r)),"changing roster repairs pending cards")
	var forge = _new_kit([HOST])
	forge.configure_talents({"c10":1},false,"",false)
	forge.priority_misses = 2
	var one: String = forge._create_item("concentrate",1)
	var two: String = forge._create_item("link",1)
	forge.reforge_cache[one+"/"+two] = ["pierce","bounce","extract"]
	forge.set_hosts([heal])
	var preview: Array = forge.preview_reforge(one,two)
	check(preview.size()==3 and preview.all(func(r): return KIT.supports(heal,r) and r not in ["concentrate","link"]),"reforge filters a cached incompatible draw")
	check(forge.priority_misses==2 and preview==forge.preview_reforge(two,one),"reforge preserves the next level guarantee and does not reroll")

func _maxed_draws() -> void:
	var kit: KIT = _new_kit([HOST, MIST])
	kit.introductory = true
	kit.configure_talents({"w7":1,"c8":1,"c1":3}, false, "pierce", false)
	var uid := kit._create_item("pierce",3)
	check(kit.relocate(uid, HOST, 0), "Maxed priority rune equipped")
	kit._create_item("area_up",3)
	kit._create_item("concentrate",3)
	kit.priority_misses = 2
	var key := "max:level:2"
	kit.enqueue(key)
	var first := kit.current_offers()
	check(first.size() == 3 and first[0] == "damage_up" and kit.queue[0].fixed == "", "Maxed fixed and introductory cards fall back to legal options")
	check(kit._has_priority(first) and not first.any(kit.is_maxed), "Guaranteed priority excludes held rank III")
	check(kit.seal(key,first[0],kit.offer_revision()) and not kit.current_offers().any(kit.is_maxed), "Seal cannot reinsert a maxed type")
	for i in 3:
		check(kit.refresh(key,kit.offer_revision()) and not kit.current_offers().any(kit.is_maxed), "Refresh excludes every held rank III")
	for level in range(3, 42):
		kit.decline(key)
		key = "max:level:%d" % level
		kit.enqueue(key)
		var hand := kit.current_offers()
		check(hand.size() == 3 and not hand.any(kit.is_maxed), "Partner rolls and pity exclude capped entries")

	# There may be only one remaining valid priority type, including when
	# every other legal rune is a rank III item in an old save's reserve.
	var small: KIT = _new_kit([MIST])
	small.configure_talents({"c1":1,"c8":1}, false, "", false)
	for id in small.compass_choices():
		if id != "split":
			small._create_item(id,3)
	for level in range(2, 12):
		key = "last:level:%d" % level
		small.enqueue(key)
		check(small.current_offers() == ["split"] and not small.can_refresh() and not small.can_seal(key,"split"), "Last legal priority appears even without pity")
		small.decline(key)
	small._create_item("split",3)
	small.enqueue("none:level:12")
	var rng_before := small.random.state
	check(small.current_offers().is_empty() and small.random.state == rng_before, "Exhausted pool does not spin or consume random rolls")
	check(not small.refresh() and small.refresh_left == 1 and small.priority_misses == 0, "No false pity, no charge spent on an empty hand")
	check(small.decline("none:level:12") and not small.has_pending(), "Exhausted hand can finish normally")

func _priority_distribution(samples: int) -> void:
	var heal := "sk_renewal_flask"
	var kit = _new_kit([HOST,heal,"sk_soul_orb"])
	_equip(kit,HOST,"pierce")
	_equip(kit,heal,"extract")
	var hits := [0,0,0]
	var totals := [0,0,0]
	var histogram := {}
	for rune in KIT.PRIORITY_RUNES:
		histogram[rune] = 0
	check(histogram.size()==10 and kit.compass_choices().filter(func(r): return r in histogram).size()==10,"all ten available despite different target counts")
	var misses := 0
	for index in samples:
		var key := "odds:level:%d"%(index+2)
		kit.enqueue(key)
		var cards: Array = kit.current_offers()
		var shown := cards.filter(func(r): return r in histogram)
		if cards.size()!=3 or cards[0]==cards[1] or cards[1]==cards[2] or cards[0]==cards[2] or shown.size()>1 or (misses==2 and shown.is_empty()):
			check(false,"bad hand or missed guarantee "+str(cards))
			return
		totals[misses] += 1
		if shown.is_empty():
			misses += 1
		else:
			histogram[shown[0]] += 1
			hits[misses] += 1
			misses = 0
		if index%101==0:
			check(kit.current_offers()==cards and kit.priority_misses==misses,"reopening never advances the counter")
		kit.decline(key)
	var average: float = (hits[0]+hits[1]+hits[2])/10.0
	for step in 3:
		check(totals[step]>0 and absf(100.0*hits[step]/totals[step]-KIT.PRIORITY_PERCENT[step])<4.0,"tier frequency "+str(step))
	for rune in histogram:
		check(absf(histogram[rune]-average)<4.0*sqrt(average),"equal priority chance "+rune)
	print("RUNE_ODDS samples=",samples," totals=",totals," hits=",hits," per_rune=",histogram.values())

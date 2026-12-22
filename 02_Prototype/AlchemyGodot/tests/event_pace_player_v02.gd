extends SceneTree
## Player-input pacing rig. Only setup selects the site/build and starts the player at its marker.
## During an attempt only ordinary movement actions and the advertised interact action are issued.
## No event.tick(), damage API, speed multiplier, HP writes or milestone writes during the attempt.
const C := preload("res://scripts/world_events/catalog.gd")
const V := preload("res://scripts/expedition_rebuild/terrain_chunk_v5.gd")
const CURVE := preload("res://scripts/expedition_rebuild/pressure_v5.gd")
const QUALITY := preload("res://scripts/run/quality_battle.gd")
var f
var w
var region := "greyford_wilds"
var seed_no := 26
var role := 0
var major := false
var loadout:Array = ["sk_soul_needle"]
var start_walking := 0.0
var walked := 0.0
var last_pos := Vector2.ZERO
var faults := []
var notes := []
var last_elapsed:=0.0
var last_kills:=0
var issued_dodge:=false
var route_failure := 0
const INPUTS := ["move_right","move_left","move_down","move_up"]
func _initialize(): run.call_deferred()
func run():
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--kind="): role=int(arg.trim_prefix("--kind="))
		if arg.begins_with("--seed="): seed_no=int(arg.trim_prefix("--seed="))
		if arg.begins_with("--region="): region=arg.trim_prefix("--region=")
		if arg.begins_with("--skills="): loadout=Array(arg.trim_prefix("--skills=").split(",",false))
		if arg=="--major": major=true
	if not "--migration-test" in OS.get_cmdline_user_args():
		push_error("requires isolated QA profile")
		quit(2);return
	var path:String=preload("res://levels/catalog.tres").find_level(StringName(region)).scene_path
	f=(load(path) as PackedScene).instantiate()
	f.field_seed=seed_no
	f.stage_active=false
	f.save_path="user://event_pace_%d.cfg"%OS.get_process_id()
	var add_level:=1
	if major:
		var macro:=Vector2i.ZERO if (posmod(seed_no,2)==0)==(role==C.Kind.SECTORS) else Vector2i(1,0)
		add_level=CURVE.terrain_level(V.major_key(seed_no,macro))

	root.add_child(f);current_scene=f
	print("PACE_SETUP scene=",region," seed=",seed_no)
	if not f.startup_complete: finish("startup failed");return
	# Model a selected, legal gate loadout; no reward/GM invulnerability is injected.
	f.quality_battle.planned.assign(loadout)
	f.quality_battle._activate_roster()
	f.level=add_level
	f._sync_quality_skills(add_level)
	f.hp=f.max_health()
	f.rng.seed=seed_no
	w=f.world_events
	var before:int=Time.get_ticks_msec()
	var key:=Vector2i.ZERO
	var spec:Dictionary={}
	if major:
		var macro:=Vector2i.ZERO if (posmod(seed_no,2)==0)==(role==C.Kind.SECTORS) else Vector2i(1,0)
		key=V.major_key(seed_no,macro)
		var ch:Dictionary=f._load_chunk(key)
		spec=ch.sites[0].duplicate(true)
	else:
		# Deterministically request each variant on a real opening chunk socket;
		# its real terrain/profile solver must accept it before timings count.
		var candidates:Array=f.chunks[key].sites.duplicate(true)
		candidates.sort_custom(func(a,b):return a.radius>b.radius)
		for chosen:Dictionary in candidates:
			chosen.kind=role
			w.retire_chunk(key);w._known.clear();w.set_chunk_sites(key,[chosen])
			f.player.position=chosen.position
			w.tick(0)
			if w.kind==role and w.state==w.State.OFFERED:
				spec=chosen;break
	if spec.is_empty(): finish("no eligible socket");return
	f.player.position=spec.position
	f._refresh_location();w.tick(0.0)
	if w.state!=w.State.OFFERED or w.kind!=role: finish("wrong offer");return
	print("PACE_SETUP socket=",spec.position," kind=",role," major=",major," skills=",f.quality_battle.active)
	f.stage_active=true;f.player.locked=false
	press_f()
	if w.state!=w.State.ACTIVE: finish("F did not start");return
	var mastery:float=w.mastery_limit()
	var limit:float=w.active_limit()
	last_pos=f.player.position
	for frame in 13500:
		if issued_dodge:
			Input.action_release("dodge");issued_dodge=false
		if paused:
			if f.quality_rune_panel and f.quality_rune_panel.visible:
				var panel=f.quality_rune_panel
				if not panel.finishing:
					if panel.mode!="reward":panel.close()
					elif panel.cards.is_empty():panel.activate({"kind":"decline"})
					elif not preload("res://tests/support/rune_draft_fixture.gd").equip(panel):
						finish("cannot equip reward");return
			elif f.skill_alchemy_panel and f.skill_alchemy_panel.visible:f.skill_alchemy_panel.close_immediately()
			else: finish("unhandled modal");return
		if w.state!=w.State.ACTIVE or f.ended: break
		last_elapsed=w.elapsed;last_kills=w.kill_count
		walked+=last_pos.distance_to(f.player.position);last_pos=f.player.position
		if frame%8==0:
			pilot(frame)
		if frame%300==0:
			print("PACE_PROGRESS ",frame," ",w.elapsed," ",w.objective()," mobs=",w.mobs().size()," hp=",f.hp," p=",f.player.position)
			notes.append({"s":snappedf(w.elapsed,.1),"kills":w.kill_count,"mobs":w.mobs().size(),"hp":snappedf(f.hp,.1),"objective":w.objective(),"walk":roundi(walked)})
		await physics_frame
	drive(Vector2.ZERO)
	var success:bool=w.result.begins_with("精通达成") or w.result.begins_with("事件完成")
	var why:String="success" if success else ("dead" if f.ended else ("failed" if w.state==w.State.RESULT else "stalled"))
	print("PACE ",JSON.stringify({"kind":role,"major":major,"region":region,"seed":seed_no,"skills":loadout,"start_level":add_level,"level":f.level,"hp":f.hp,"s":snappedf(w.elapsed if success else last_elapsed+1.0/60.0,.01),"mastery_limit_s":mastery,"deadline_s":limit,"result":w.result,"state":why,"kills":w.kill_count if success else last_kills,"walk_px":roundi(walked),"engine_wall_ms":Time.get_ticks_msec()-before,"trace":notes}))
	f.queue_free();await process_frame;quit()
func finish(why:String):
	print("PACE ",JSON.stringify({"kind":role,"major":major,"seed":seed_no,"state":why,"errors":faults}))
	quit(1)
func press_f():
	var e:=InputEventAction.new();e.action=&"interact";e.pressed=true;f._unhandled_input(e)
func drive(d:Vector2):
	for i in INPUTS.size():
		var n:float=[d.x,-d.x,d.y,-d.y][i]
		if n>.06: Input.action_press(INPUTS[i],minf(n,1.0))
		else: Input.action_release(INPUTS[i])
func pilot(frame:int):
	var p:Vector2=f.player.position
	var dst:=Vector2.INF
	if w.interaction.size()>0:drive(Vector2.ZERO);return
	if w.get("_awaiting_deposit")==true:
		if p.distance_to(w.center)<=w.USE_RADIUS:
			drive(Vector2.ZERO);return
		dst=w.center
	var offer:Dictionary=w.interaction_offer()
	if not offer.is_empty():
		drive(Vector2.ZERO)
		if not f.player.ordinary_motion:press_f()
		return
	if role in [C.Kind.INTERACT,C.Kind.ALTARS,C.Kind.SECTORS]:
		var idx:int=w.closest_pending(p,w.targets,true,INF)
		if idx>=0:
			dst=w.targets[idx]
			if role==C.Kind.SECTORS and w.armed[idx]:dst=Vector2.INF
	if role==C.Kind.RECOVER and not w.tokens.is_empty():
		dst=w.tokens[w.closest_pending(p,w.tokens,false,INF)]
	if not dst.is_finite():
		var closest:=INF
		for e:Dictionary in w.mobs():
			if role==C.Kind.RECOVER and e.event_role!="carrier":continue
			if role==C.Kind.ALTARS and e.event_role!="elite":continue
			if role==C.Kind.EMPOWERED and ((w.elite_live and e.event_role!="elite") or (not w.elite_live and e.event_role!="support")):continue
			var pos:Vector2=e.body.position
			var d:=p.distance_to(pos) if role!=C.Kind.DEFEND else Vector2(w.center).distance_to(pos)
			if d<closest:closest=d;dst=pos
		if dst.is_finite():
			var delta:=p-dst;var n:=delta.normalized()
			closest=delta.length()
			# Close on isolated targets, keep them in the real attack range while circling.
			if closest<75.0:dst=p+(n*.48+n.orthogonal()*.86).normalized()*100.0
			elif closest<108.0:dst=p+n.orthogonal()*94.0
		else: dst=w.center
	if role==C.Kind.DEFEND:dst=Vector2(w.center)+(dst-Vector2(w.center)).limit_length(105.0)
	if major and p.distance_to(w.center)>245.0 and dst.distance_to(w.center)>245:
		# The posted central court connects the three reserved approaches; do not cut a corner through a peripheral site.
		var segmented:=false
		for i in range(1,ceili(p.distance_to(dst)/48.0)):
			var sample:=p.move_toward(dst,48.0*i)
			if w.BIG_SPACE.clearance(w._current,sample)>w.MAJOR_ACTIVITY_MARGIN-96 or w._at_peripheral_event(sample):segmented=true;break
		if segmented:dst=w.center
	var dir:Vector2=p.direction_to(dst)
	if not w._is_major() and p.distance_to(w.center)>w.activity_range()-95 and (p+dir*45).distance_to(w.center)>p.distance_to(w.center):
		dir=p.direction_to(w.center)
	for enemy:Dictionary in w.mobs("elite"):
		var body=enemy.body
		var attack:Dictionary=body.windup_snapshot()
		if not attack.is_empty() and attack.remaining<=0.33 and p.distance_to(body.position)<190 and f.player.dodge<=0.0:
			var side:Vector2=p.direction_to(body.position).orthogonal()
			if not f.lab_can_walk(p+side*92.0,11):side=-side
			if f.lab_can_walk(p+side*92.0,11):
				drive(side);Input.action_press("dodge");issued_dodge=true;return
	var key:Vector2i=f.chunk_at(p)
	if dst.distance_to(p)>160 and f.chunk_at(dst)==key and f._chunk_nav.has(key) and not f._clip_line(p,dst,9.0).is_equal_approx(dst):
		var nav:Dictionary=f._chunk_nav[key]
		if nav.has(8.0):
			var point:Vector2=f._route_detour(nav[8.0],f._chunk_space[key],p,dst,8.0)
			if p.distance_to(point)>3:dir=p.direction_to(point)
	for angle:float in [0.0,.45,-.45,.95,-.95,1.48,-1.48,2.4]:
		var hd:=dir.rotated(angle)
		if f.lab_can_walk(p+hd*32,11):
			drive(hd);return
	drive(Vector2.ZERO)

extends "res://tests/retort_221.gd"
## Isolated geometry and ledger checks. Not counted as live play.
const Ground = preload("res://scripts/world_events/root_ground.gd")
const Events = preload("res://scripts/expedition_rebuild/events_v5.gd")

class Investigation:
	enum State {ACTIVE}
	var state:=State.ACTIVE
	var distance_due:=0.0
	var walked:=0.0
	func has_navigation_marker()->bool: return false

class LampSite extends Node2D:
	var level_id:=&"pilgrimage_04"

class Meadow:
	var terrain_seed:=0
	var quality_battle:={"field_mix":["picked"],"active":["picked"],"spring":""}
	var save:=ConfigFile.new()
	var portal_ready:=false
	var level:=2
	var boss_gate_progress:={"completed":[]}
	var world_events
	func _rune_reward_due()->bool: return false
	var blocked:=false
	func _gate_walk_clear(_here:Vector2,at:Vector2)->bool:
		return not blocked or at.is_equal_approx(Vector2(1540,0))
	func _queue_quality_checkpoint(): pass

func dew_paths():
	var g:=preload("res://scripts/alchemy/quality_gathering.gd").new()
	g.field=Meadow.new()
	g.trace=2
	var old_turns:=0
	var new_turns:=0
	var prior:=[Vector2(-900,800), Vector2(1540,0)]
	for n in 512:
		g.field.terrain_seed=n
		g.sites=[{"harvested":true},{"harvested":true},{"visited_dew":prior}]
		var angle:=float((str(n)+"/herb/2/2").hash()%360)*PI/180.0
		if not g.fresh_dew_path(Vector2.ZERO,Vector2.RIGHT.rotated(angle)*1540,prior): old_turns+=1
		g._update_route(Vector2.ZERO)
		if not g.fresh_dew_path(Vector2.ZERO,g.sites[2].position,prior): new_turns+=1
	print("DEW_PATH clear plain 512 seeds, returns before=",old_turns," after=",new_turns)
	check(old_turns>0 and new_turns==0,"avoid immediate U turns")
	g.field.blocked=true
	g.sites[2].erase("position")
	g.field.terrain_seed=0
	g._update_route(Vector2.ZERO)
	check(not g.sites[2].has("position"),"no walkable candidates: no fake marker")
	g.field.terrain_seed=197 # initial bearing = east
	g._update_route(Vector2.ZERO)
	check(g.sites[2].get("position",Vector2.INF).is_equal_approx(Vector2(1540,0)),"blocked: allow a necessary return")
	g.sites=[{},{}]
	g.errand=true
	g.sites[0].position=Vector2(480,0)
	g.route.text="白根取样架在左方"
	g._spring_hint(Vector2.ZERO)
	check(g.route.text.begins_with("白根取样架") and "雾泉在" not in g.route.text,"distant spring never hides the main bearing")
	g._spring_hint(g.sites[0].position)
	check("查验雾泉" in g.route.text and "验完再查白根" in g.route.text,"spring first is a valid choice")
	g.field.boss_gate_progress.completed.append(Vector2i.ZERO)
	g._spring_hint(Vector2.ZERO)
	check("雾泉在" in g.route.text and "白根已查" in g.route.text,"point to spring after rack")
	g.field.boss_gate_progress.completed.clear()
	g.hunt_seconds=91
	g._hunt_route()
	check("升到 3 级" in g.route.text,"unexamined spring and low level: no premature gate promise")
	g.field.level=3
	g._hunt_route()
	check("再探索 59 秒" in g.route.text and g._gate_reason()=="","optional search countdown")
	g.field.world_events=Investigation.new()
	g.hunt_seconds=g.HUNT_LIMIT
	g._hunt_route()
	check("探索完成" not in g.route.text and g._gate_reason()=="","active study has priority")
	g.field.world_events=null
	check(g._gate_reason()=="trail","alternative route opens after investigation")
	g.field.level=2
	check(g._gate_reason()=="","low level still requires spring")
	g.field.quality_battle.spring="clear"
	check(g._gate_reason()=="trail","examined spring allows optional hunt")
	g.field.save.set_value("trial","retry",true)
	g._hunt_route()
	check("探索完成" not in g.route.text and g._gate_reason()=="retry","rematch keeps quick trail")
	g.status.free()
	g.route.free()
	g.layer.free()
	g.free()

func nearby_sites():
	const Q=preload("res://scripts/story_workbench/quest_runtime.gd")
	var f=load("res://scenes/levels/greyford_01.tscn").instantiate()
	f.stage_active=false
	f.field_seed=113888276
	f.save.set_value("trial","starter","sk_soul_needle")
	f.save.set_value("trial","foraged",true)
	f.save.set_value(Q.SAVE_SECTION,Q.STATE_KEY,{"version":Q.SAVE_VERSION,"facts":{"c01_cleared":true}})
	root.add_child(f)
	current_scene=f
	var ev=f.world_events
	ev._resolve_chunk_profiles(ev._chunks.get(Vector2i.ZERO,[]))
	var rack:Vector2=ev.return_sample()
	f.stage_active=true
	f.player.locked=false
	f.quality_gathering._physics_process(0.0)
	var spring:Vector2=f.quality_gathering.sites[0].get("position",Vector2.INF)
	print("NEARBY_SITES terrain=",f.terrain_seed," rack=",rack," spring=",spring," gap=",rack.distance_to(spring))
	check(rack.is_finite() and spring.is_finite() and rack.distance_to(spring)>=240,"visible separate rack and spring")
	current_scene=null
	f.free()
	await process_frame

func invitation():
	const Entry=preload("res://scripts/alchemy/entry_select_ui.gd")
	var profile:=ConfigFile.new()
	check("任选" in Entry.rack_invitation(profile),"no assumption after bypass")
	profile.set_value("field_assays","seep0",true)
	check("试热滴" in Entry.rack_invitation(profile),"offer other root")
	profile.set_value("field_assays","seep1",true)
	check("方向" in Entry.rack_invitation(profile),"both studied: try direction")
	profile.erase_section_key("field_assays","seep0")
	check("试冷滴" in Entry.rack_invitation(profile),"offer cold")

func hot_loans():
	const Replay=preload("res://scripts/run/road_rematch.gd")
	const P=preload("res://scripts/trial_battle.gd")
	var kit={"root_tone":"haste","planned":[],"field_mix":[]}
	check(Replay.trial_mix(kit)==[P.OIL,P.MIST],"hot sample: steam")
	kit.planned=[P.NEEDLE]
	check(Replay.trial_mix(kit)==[P.OIL],"hot sample: ignite")
	kit.field_mix=[P.OIL]
	check(Replay.trial_mix(kit).is_empty(),"active pair needs no loan")
	kit.planned=[]
	kit.field_mix=[P.SALT]
	check(Replay.trial_mix(kit)==[P.MIST],"one slot: working pair before matching")
	check(kit.field_mix==[P.SALT],"loan preview does not mutate loadout")

func gap_reaction(tone:String, frames_before:int):
	field=load(OUTSKIRTS).instantiate()
	field.stage_active=false
	field.field_seed=77
	field.save.set_value("trial","starter","mist")
	field.incoming_run=departure.duplicate(true)
	field.incoming_run.quality_battle={"version":2,"planned":FULL,"root_tone":tone}
	root.add_child(field)
	current_scene=field
	start()
	tick(frames_before) # After rent or during the next summoning tell.
	var kit=field.quality_battle
	check(room.members.is_empty() and kit.root_waves==1,"real gap after rent")
	kit.reacted.emit()
	check(room.root_repeat==(tone=="trace") and room.stained==0 and room.opening_seeds==0,"gap primes matching sample only")
	room.restore(room.snapshot())
	tick(1184-frames_before)
	check(kit.root_waves==(2 if tone=="trace" else 1) and room.stained==0,"next batch inherits no phantom green rent")
	field.queue_free()
	await process_frame

func pause_layers() -> void:
	var hd:=preload("res://scripts/hd_battle_view.gd").new()
	root.add_child(hd)
	hd.set_process(false)
	var scene:=SubViewport.new()
	hd.add_child(scene)
	hd.world_view=hd.WORLD.new()
	# This fixture does not run WORLD.setup(), which normally parents these.
	hd.world_view.add_child(hd.world_view.attack_effects)
	hd.world_view.add_child(hd.world_view.combo_effects)
	scene.add_child(hd.world_view)
	hd.effects_capture=SubViewport.new()
	hd.event_ground_capture=SubViewport.new()
	hd.add_child(hd.effects_capture)
	hd.add_child(hd.event_ground_capture)
	hd.event_ground_capture.render_target_update_mode=SubViewport.UPDATE_DISABLED
	scene.size_changed.connect(hd._refresh_paused_frame)
	for active in [false,true]:
		hd.world_view.event_ground_active=active
		paused=true
		check(scene.render_target_update_mode==SubViewport.UPDATE_ONCE and hd.effects_capture.render_target_update_mode==SubViewport.UPDATE_ONCE,"hold the rendered background during pause")
		scene.render_target_update_mode=SubViewport.UPDATE_DISABLED
		scene.size+=Vector2i(16,16)
		check(scene.render_target_update_mode==SubViewport.UPDATE_ONCE,"refresh on paused resize")
		paused=false
		check(scene.render_target_update_mode==SubViewport.UPDATE_ALWAYS and hd.effects_capture.render_target_update_mode==SubViewport.UPDATE_ALWAYS,"resume combat rendering")
		check(hd.event_ground_capture.render_target_update_mode==(SubViewport.UPDATE_ALWAYS if active else SubViewport.UPDATE_DISABLED),"preserve ground visibility")
	hd.free()

func run():
	if not "--migration-test" in OS.get_cmdline_user_args():
		quit(2)
		return
	dew_paths()
	pause_layers()
	hot_loans()
	invitation()
	await nearby_sites()
	var a:=Vector2(500,400)
	var b:=a+Vector2(240,0)
	check(Ground.direction(Vector2.ZERO)=="" and Ground.direction(Vector2.UP)=="北","direction zero and north")
	check(Ground.direction(Vector2(1,1))=="东南" and Ground.direction(Vector2(-1,-1))=="西北","compass")
	for cold in [false,true]:
		var r:=Ground.ICE_RADIUS if cold else Ground.FIRE_HALF
		check(Ground.touches(cold,a,b,b+Vector2(0,r)),"exact edge")
		check(not Ground.touches(cold,a,b,b+Vector2(0,r+1)),"outside")
		check(not Ground.touches(cold,a,b,a-Vector2(90,0)),"no infinite beam")
		for flag in ["boss","elite","spawn_grace_left"]:
			var excluded={"hp":100.0}
			excluded[flag]=true
			check(not Ground.touch(excluded,cold,true),"immune "+flag)
		var foe={"hp":12.0}
		check(Ground.touch(foe,cold,false) and not Ground.touch(foe,cold,false),"one terrain effect per enemy")
		check(foe.get("freeze_left",0.0)==2.0 if cold else foe.get("root_ember",0.0)==12.0,"base strength")
	var opening=stage("res://scenes/levels/greyford_01.tscn")
	departure=opening.capture_run()
	var ev=Events.new()
	ev.kind=ev.C.Kind.INTERACT
	ev.field=LampSite.new()
	check(ev._probe_verb()+ev._probe_name()=="点亮灯龛","lamp objective is one verb and one target")
	ev.field.free()
	ev.field=opening
	ev.state=ev.State.ACTIVE
	ev.center=a
	ev.targets.assign([b,a+Vector2(0,260),a-Vector2(280,0)])
	ev.done.assign([true,false,true])
	ev.assay=ev.Assay.option("seep",0,[])
	ev._probe_feedback(0)
	check(ev.assay.axis==Vector2.RIGHT,"first hand-picked sample, not the sealed one")
	var foe={"hp":60.0}
	ev.root_contact(foe,b)
	check(not foe.has("root_touched"),"spent frost circle gone")
	ev.root_contact(foe,ev.targets[1])
	check(foe.has("freeze_left"),"pending frost active")
	ev.done[1]=true
	ev._probe_feedback(1)
	check(ev.assay.axis==Vector2.RIGHT,"second sample doesn't overwrite first")
	var returning={"hp":34.0}
	ev.root_contact(returning,a)
	check(returning.has("freeze_left"),"rack defends return")
	ev.assay=ev.Assay.option("seep",1,[])
	var trail={"hp":24.0}
	ev.root_contact(trail,a.lerp(b,0.5))
	check(trail.has("root_ember") and trail.hp==24.0,"walking onto a line marks without damage")
	ev.field=null
	opening.queue_free()
	await process_frame
	for tone in ["trace","haste"]:
		field=load(OUTSKIRTS).instantiate()
		field.stage_active=false
		field.field_seed=77
		field.save.set_value("trial","starter","mist")
		field.incoming_run=departure.duplicate(true)
		field.incoming_run.quality_battle={"version":2,"planned":PAIR,"root_tone":tone,"root_axis":Vector2.RIGHT}
		root.add_child(field)
		current_scene=field
		start()
		var kit=field.quality_battle
		check(kit.root_area().begins_with("东侧"),"room inherits orientation")
		tick(5)
		for id in PAIR: field.trial_battle.react(field,boss.entry,id)
		check(room.root_repeat and room.opening_seeds==2 and room.stained==0,"pre-summon pairing queued")
		room.restore(room.snapshot())
		tick(165)
		check(room.stained==2 and room.opening_seeds==0 and room.members.size()==6,"real hands absorb both shares once")
		var hand:Dictionary=room.members[0]
		var cold:bool=tone=="trace"
		check(Ground.touch(hand,cold,true) if not cold else not Ground.touch(hand,cold,true),"opening ice does not double freeze")
		if cold:
			tick(110)
			if not hand.has("root_touched"): check(Ground.touch(hand,true,true),"frost after opening")
			check(hand.freeze_left>0 and hand.freeze_left<=3.0,"matched frost")
		room.restore(room.snapshot())
		hand=room.members[0]
		check(hand.has("root_touched") and not Ground.touch(hand,cold,true),"load does not retrigger")
		if not cold:
			check(hand.root_ember==18.0,"matched ember saved")
			var damage:float=field.damage_enemy(hand,1.0)
			check(is_equal_approx(damage,19.0) and kit.root_fire_damage==18.0,"actual extra damage")
			check(not hand.has("root_ember") and field.damage_enemy(hand,1.0)==1.0,"no repeat")
			var other:Dictionary=room.members[1]
			Ground.touch(other,false,true)
			field.damage_enemy(other,other.hp-2.0)
			check(is_equal_approx(kit.root_fire_damage,20.0),"overkill excluded")
		var state:Dictionary=kit.snapshot()
		check(("引稻草人" if cold else "过线后") in kit.ground_result(state),"exclude previous field gains")
		if cold: state.ice_hits=kit.root_ice_hits-2
		else: state.fire_damage=7.5
		check(("冻住 2 只" if cold else "+12.5") in kit.ground_result(state),"attempt delta")
		kit.restore(state,1)
		check(kit.root_axis==Vector2.RIGHT,"save orientation")
		kit.restore({"root_tone":tone,"root_axis":Vector2.INF},1)
		check(kit.root_axis==Vector2.ZERO,"bad axis fallback")
		# The results overlay may still query the arena after despawn.
		var body=field.boss.body
		field.boss.body=null
		check(not room.exposed() and field.boss.attack_hint().is_empty(),"no attack hint after despawn")
		field.boss.body=body
		field.queue_free()
		await process_frame
	for t in [949,1072]: # 15.82 and 17.87 seconds observed during normal play.
		for tone in ["trace","haste"]: await gap_reaction(tone,t)
	print("GROUND_223 checks=",checks," failures=",failures)
	quit(int(failures>0))

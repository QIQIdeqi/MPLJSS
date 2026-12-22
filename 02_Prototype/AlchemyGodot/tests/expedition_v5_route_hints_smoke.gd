extends SceneTree
## A hesitation on real terrain, independently of auto-walk pacing simulations.
const STAGE := "res://scenes/levels/greyford_01.tscn"
var checks := 0
var failed := 0
var f
var ev

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failed += 1
		push_error("ROADSIDE " + label)

func locate() -> Dictionary:
	for value in range(26,36):
		f = load(STAGE).instantiate()
		f.field_seed = value
		f.save_path = "user://roadside_%d.cfg" % value
		root.add_child(f)
		current_scene = f
		f.set_physics_process(false)
		f.player.set_physics_process(false)
		f.player.locked = false
		f.level = 10
		f.stage_active = true
		ev = f.world_events
		var sites: Array = ev._chunks[Vector2i.ZERO]
		ev._resolve_chunk_profiles(sites)
		for site: Dictionary in sites:
			if not site.has("route_exit") or site.kind < 0:
				continue
			for i in 8:
				var p: Vector2 = site.position + Vector2.LEFT.rotated(TAU * i / 8.0) * 180.0
				if f._clip_line(site.position, p, 12.0).is_equal_approx(p):
					f.player.position = p
					if is_instance_valid(f.hd_view):
						f.hd_view.world_view.update_view(0)
						if not f.route_hints._clear(f,p,site.position,.44):
							ev.tick(0)
							check(f.route_hints._choose(f,p).get("kind",-1) < 0,"obstructed event stays still")
							continue
					print("ROADSIDE seed ",value," ",site.id," position ",site.position)
					return site
		current_scene = null
		f.free()
	return {}

func step_lull() -> bool:
	var seen := false
	for i in 13:
		f.encounter.flow.phase = 15.8 + i * .1
		f.route_cue = f.route_hints.tick(f,.1)
		seen = seen or not f.route_cue.is_empty()
		ev.view._process(.1)
	return seen

func sync_camera() -> void:
	f.update_camera(0)
	if is_instance_valid(f.camera):
		f.camera.force_update_scroll()
	if is_instance_valid(f.hd_view):
		f.hd_view.world_view.update_view(0)
	for i in (40 if is_instance_valid(f.hd_view) else 4):
		f._stream()
		await process_frame
	ev.tick(0)
	ev.view._process(.02)

func rune_guard() -> void:
	var h = f.route_hints
	var q = f.quality_battle.runes
	var host: String = q.hosts[0]
	var uid: String = q._create_item("burst",1)
	q.slots[host][0] = uid
	q.changed.emit()
	var old: int = q.start_serial(host)
	q.instances[uid].level = 2
	q.changed.emit()
	check(q.observe_equipment and h._waiting.has(uid),"upgrade begins a fresh observation")
	q.trigger(host, "burst", old)
	check(h._waiting.has(uid),"older projectile cannot release the new rune")
	f.encounter.flow.cycle += 1
	check(not step_lull(),"no hint during first effect")
	var serial: int = q.start_serial(host)
	q.trigger(host,"burst",serial)
	check(not q.observe_equipment and h._waiting.is_empty(),"new burst observed")
	h._advance_clock(1.1)
	check(not h._available(),"first effect has time to finish")
	h._advance_clock(.2)
	check(h._available(),"observation ends after the effect")
	q.instances[uid].level = 3
	q.changed.emit()
	h._advance_clock(5.9)
	check(not h._available(),"unfired rune reserved")
	h._advance_clock(.11)
	check(h._available() and not q.observe_equipment,"six second upper bound")
	q._create_item("burst",1)
	q.changed.emit()
	check(h._available(),"reserve-only edit does not claim the next lull")

func run() -> void:
	if not OS.get_cmdline_user_args().has("--migration-test"):
		quit(2)
		return
	var site := locate()
	check(not site.is_empty(),"reachable roadside event")
	if site.is_empty():
		quit(1)
		return
	await sync_camera()
	var h = f.route_hints
	var flow = f.encounter.flow
	check(ev.quiet_offer() and ev._current.id == site.id,"real off-shoulder offer")
	check(not ev.view._offer_badge().is_finite() and not ev.view._has_world_ink(),"no remote badge or circle")
	check(not ev.view.guide.button.visible and not ev.view.guide.focus.is_finite(),"no distant interaction or arrow")
	var props = ev.view._route_landmarks
	check(props != null and props._sites.has(site.id),"physical prop")
	check(h._choose(f,f.player.position).get("id","") == site.id,"visible valid target")
	if f._chunk_nav.has(Vector2i.ZERO):
		var turn: Dictionary = h._bend(f,site.position,Vector2i.ZERO,site.route_exit-Vector2(site.route_dir)*60.0,site.id)
		if not turn.is_empty():
			check(turn.kind == -1 and h._still_visible(f,turn,site.position),"visible path uses ground debris")
			turn.progress = .35
			turn.strength = .9
			f.route_cue = turn
			ev.view._process(.1)
			check(is_instance_valid(props._drift) and props._drift.visible,"debris animated")
			f.route_cue = {}
			ev.view._process(.1)
			check(not props._drift.visible,"debris removed")
	f.spore_patches.append({"position":f.actors.to_global(f.player.position)})
	check(not step_lull(),"danger veto")
	f.spore_patches.clear()
	flow.cycle += 1
	h._advance_clock(.7)
	check(step_lull() and f.route_cue.get("id","") == site.id,"one gesture at a hesitation")
	if props and props._sites.has(site.id):
		check(props._sites[site.id].wind.length() > 0,"material actually moves")
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--capture=") and DisplayServer.get_name() != "headless":
			await RenderingServer.frame_post_draw
			check(root.get_texture().get_image().save_png(arg.trim_prefix("--capture=")+"/route-offer.png")==OK,"capture")
	h.hold(.6)
	check(f.route_cue.is_empty(),"combat cancels an active cue")
	h._advance_clock(23)
	check(not h._available(),"minimum separation")
	h._advance_clock(1)
	check(h._available() and h._choose(f,f.player.position).get("id","") != site.id,"same target stays silent")
	h._times.append(h._clock)
	h._advance_clock(24.2)
	check(not h._available(),"two per rolling minute")
	var saved: Dictionary = f.capture_run().outdoor_flow
	check(saved.hints.shown.has(site.id) and saved.hints.times.size()==2,"save keeps seen list and rate limit")
	h._advance_clock(12)
	check(h._available(),"rolling window expires")
	rune_guard()
	f.player.position = site.position
	await sync_camera()
	check(ev.view.guide.button.visible,"F on actual approach")
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--capture=") and DisplayServer.get_name() != "headless":
			await RenderingServer.frame_post_draw
			check(root.get_texture().get_image().save_png(arg.trim_prefix("--capture=")+"/route-near.png")==OK,"capture near")
	ev.start()
	check(ev.state == ev.State.ACTIVE and flow.in_event,"F hands control to the event")
	check(not step_lull(),"active events have priority")
	ev.finish(false,"test")
	check(not flow.in_event and flow.recovery_left == 0,"failure has no farmable recovery")
	ev.tick(5)
	ev.start()
	check(flow.in_event,"event can be retried")
	ev.finish(true)
	check(not flow.in_event and flow.recovery_left == 4,"successful resolution has a four-second break")
	current_scene = null
	f.queue_free()
	await process_frame
	await process_frame
	print("V5 ROADSIDE ",checks-failed,"/",checks)
	quit(1 if failed else 0)

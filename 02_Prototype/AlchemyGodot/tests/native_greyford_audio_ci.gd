extends "res://tests/five_wilds_acceptance.gd"
## Native display/audio only. Fixture teleports, directly activates quest/menu controls,
## completes real events with elapsed test ticks/test damage, and maintains player HP
## during two natural real-time loops. This is not uninterrupted or human play/listening.
const BUS_NAMES := ["Music", "SFX", "Master"]
const CANDIDATE_PATH := "res://audio/greyford_boss/full-staccato-r01.ogg"
const CANDIDATE_SHA := "e8de1b72da212ce41c7848fd127f5cb9449f290ba669df74bb7f7505e18d461b"
const BASE_BOSS := preload("res://audio/Music_Boss.wav")
const BASE_FIELD := preload("res://audio/Music_Field.wav")
const BASE_VILLAGE := preload("res://audio/Music_Village.wav")
const LOCK_CUE := "res://audio/BossLock.wav"
const ATTACK_CUE := "res://audio/S_BossAttack.wav"
const SILENCE_FLOOR := 0.00005

var _taps: Dictionary = {}
var _stats: Dictionary = {}
var _mix_rate: float
var _candidate := true
var _selected: Dictionary = {}

func run() -> void:
	Engine.max_fps = 60
	root.size = Vector2i(640, 360)
	_candidate = OS.get_environment("MPL_AUDIO_MODE") != "baseline"
	_mix_rate = AudioServer.get_mix_rate()
	var display := DisplayServer.get_name().to_lower()
	var driver := AudioServer.get_driver_name()
	if check(display in ["x11", "wayland"], "real X11/Wayland display required") and check(driver == "PulseAudio" and _mix_rate >= 44100, "real PulseAudio backend required"):
		if _candidate:
			check(FileAccess.get_sha256(CANDIDATE_PATH) == CANDIDATE_SHA, "credited candidate file content match")
		# Install read-only capture taps. Do not change route, bus volume, startup, or use play() from this script.
		for title in BUS_NAMES:
			var bus := AudioServer.get_bus_index(title)
			if not check(bus >= 0, title + " production bus present"):
				continue
			var effect := AudioEffectCapture.new()
			effect.buffer_length = 3.0
			AudioServer.add_bus_effect(bus, effect)
			_taps[title] = effect
		if failed.is_empty():
			await entry("greyford_01")
	# Single privacy-safe line. No samples, user data, paths, devices or screenshots are saved.
	print("NATIVE_AUDIO_QA ", JSON.stringify({"mode": "candidate" if _candidate else "baseline",
		"pass": n_ok, "failures": failed, "selected": _selected, "driver": driver,
		"display": display, "mix_rate": _mix_rate,
		"scope": "scripted native engine; mixer metering; not a human listen or device test"}))
	quit(0 if failed.is_empty() else 1)

func _reset_meter() -> void:
	_stats.clear()
	for title in BUS_NAMES:
		var tap: AudioEffectCapture = _taps[title]
		tap.clear_buffer()
		_stats[title] = {"frames": 0, "sum": 0.0, "peak": 0.0, "clipped": 0, "lost0": tap.get_discarded_frames()}

func _collect_meter() -> void:
	for title in BUS_NAMES:
		var tap: AudioEffectCapture = _taps[title]
		var available := tap.get_frames_available()
		if available == 0:
			continue
		var frames := tap.get_buffer(available)
		var s: Dictionary = _stats[title]
		for f in frames:
			var power: float = (f.x * f.x + f.y * f.y) * 0.5
			var peak := maxf(absf(f.x), absf(f.y))
			s.sum += power
			s.peak = maxf(s.peak, peak)
			if peak >= 1.0:
				s.clipped += 1
		s.frames += frames.size()

func _finish_meter() -> Dictionary:
	var out := {}
	for title in BUS_NAMES:
		var s: Dictionary = _stats[title]
		var tap: AudioEffectCapture = _taps[title]
		out[title] = {"frames": s.frames, "rms": sqrt(s.sum / maxf(s.frames, 1)),
			"peak": s.peak, "clipped": s.clipped, "lost": tap.get_discarded_frames() - s.lost0}
	return out

func _track_matches(music: AudioStreamPlayer, base: AudioStreamWAV) -> bool:
	return music.playing and music.stream is AudioStreamWAV and music.stream.data == base.data

func score_probe(stage, title: String, city: bool) -> bool:
	if not is_instance_valid(stage) or not is_instance_valid(stage.music):
		return false
	var base := BASE_VILLAGE if city or title == "returned_village" else BASE_FIELD
	_reset_meter()
	var until := Time.get_ticks_msec() + 1300
	while Time.get_ticks_msec() < until:
		await process_frame
		_collect_meter()
	var measurements := _finish_meter()
	_selected[title] = measurements
	if city:
		var view: Node = stage.village_view.world_view if is_instance_valid(stage.village_view) else null
		var weather = view.get("weather") if is_instance_valid(view) else null
		if check(is_instance_valid(weather), "native village weather node"):
			weather.upcoming.assign([weather.Kind.RAIN])
			weather.next_weather()
			check(weather.rain.emitting and _track_matches(stage.music, base), "actual rain activates while original village track remains")
			weather.upcoming.assign([weather.Kind.CLEAR])
			weather.next_weather()
			check(not weather.rain.emitting and _track_matches(stage.music, base), "return to clear does not replace village track")
	return _track_matches(stage.music, base) and measurements.Music.rms > SILENCE_FLOOR and measurements.Master.rms > SILENCE_FLOOR

func entry(id: String) -> void:
	# Observe the normal initial village, including actual weather transition, before
	# inheriting the original isolated quest/menu/loadout/stage entry fixture.
	var savepath := "user://qa_native_audio_town.cfg"
	var fixture := ConfigFile.new()
	var quest := QUEST.new()
	quest.setup(load("res://stories/town_quest_plan.tres"), fixture)
	quest.refresh()
	if not check(quest.complete_avg_step("V01") and quest.complete_avg_step("V02") and PROFILE.write_save(fixture, savepath) == OK, "isolated village monitor profile"):
		return
	var village := (load(VILLAGE) as PackedScene).instantiate()
	village.save_path = savepath
	root.add_child(village)
	current_scene = village
	await process_frame
	check(await score_probe(village, "initial_village", true), "initial real village music in both Music and Master")
	await release_current()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(savepath))
	if failed.is_empty():
		await super.entry(id)

func _boss_track_matches(music: AudioStreamPlayer) -> bool:
	if _candidate:
		return music.playing and music.stream is AudioStreamOggVorbis and music.stream.resource_path == CANDIDATE_PATH and music.stream.loop and is_zero_approx(music.stream.loop_offset)
	return _track_matches(music, BASE_BOSS)

func monitor_boss(stage) -> bool:
	if not check(_boss_track_matches(stage.music), "expected production Boss stream actively playing"):
		return false
	if not check(is_instance_valid(stage.boss.manor) and is_instance_valid(stage.hd_view), "actual Manor Boss and rendered battle"):
		return false
	await RenderingServer.frame_post_draw
	var frame := root.get_texture().get_image()
	if not check(frame != null and not frame.is_empty(), "real viewport frame rendered"):
		return false
	var start := Time.get_ticks_msec()
	var deadline := start + roundi((stage.music.stream.get_length() * 2.0 + 35.0) * 1000.0)
	var previous: float = stage.music.get_playback_position()
	var wraps := 0
	var windows := {}
	var warning_paths := {LOCK_CUE: "lock", ATTACK_CUE: "attack"}
	var observing := ""
	var until := 0
	var summoned := false
	var elapsed := 0.0
	var final_meter: Dictionary = {}
	_reset_meter()
	while Time.get_ticks_msec() < deadline and is_instance_valid(stage.boss) and not stage.ended and not stage.boss_death:
		await process_frame
		# Prevent fixture loss during long captures, but preserve live Boss AI, attacks,
		# settings, native music loop, sfx play call, sound routing and renderer.
		stage.hp = maxf(70.0, stage.hp)
		var now := Time.get_ticks_msec()
		elapsed = (now - start) / 1000.0
		_collect_meter()
		if not _boss_track_matches(stage.music):
			check(false, "Boss track changes or stops during unattended combat")
			break
		var position: float = stage.music.get_playback_position()
		if previous > stage.music.stream.get_length() * 0.8 and position < stage.music.stream.get_length() * 0.2:
			wraps += 1
		previous = position
		summoned = summoned or not stage.boss.manor.members.is_empty()
		var cue: AudioStreamPlayer = stage.boss.sound
		if not observing.is_empty() and now >= until:
			var meter := _finish_meter()
			if meter.SFX.rms > SILENCE_FLOOR and meter.Master.rms > SILENCE_FLOOR:
				windows[observing] = meter
			observing = ""
		if observing.is_empty() and cue.playing and cue.stream:
			var kind: String = warning_paths.get(cue.stream.resource_path, "")
			if not kind.is_empty() and not windows.has(kind) and cue.get_playback_position() < 0.058:
				observing = kind
				until = now + 160
				_reset_meter()
		if wraps >= 2 and position > 0.65 and summoned and windows.size() == 2 and observing.is_empty():
			final_meter = _finish_meter()
			break
	_selected["boss"] = {"wraps": wraps, "elapsed": elapsed, "track_seconds": stage.music.stream.get_length(),
		"summons_observed": summoned, "cue_windows": windows, "tail": final_meter,
		"viewport": [frame.get_width(), frame.get_height()]}
	check(wraps >= 2 and elapsed >= 1.85 * stage.music.stream.get_length(), "two natural real-time loops (not seek or speedup)")
	check(summoned, "live Boss summoned attendants")
	for kind in ["lock", "attack"]:
		check(windows.has(kind), "production " + kind + " cue observed while SFX and Master are non-silent")
	check(not final_meter.is_empty() and final_meter.Music.rms > SILENCE_FLOOR and final_meter.Master.rms > SILENCE_FLOOR and final_meter.Master.clipped == 0, "loop tail real mix is not silent or clipped")
	for m in windows.values():
		check(m.Master.clipped == 0 and m.Master.lost == 0, "cue Master capture has neither clipped samples nor lost buffer frames")
		m["broadband_sfx_to_music_peak_db"] = linear_to_db(maxf(m.SFX.peak, 0.0000001) / maxf(m.Music.peak, 0.0000001))
	return failed.is_empty()

func boss_chain(stage,id:String,savepath:String) -> void:
	if not check(await score_probe(stage, "field", false), "field has audible original music"):
		return
	stage.set_physics_process(false)
	stage.player.set_physics_process(false)
	var e=stage.world_events
	var played:Array=[]
	var tested_retry:=false
	check(not stage.portal_ready and stage.boss_gate_progress.completed.is_empty(),id+" no gate or event-progress ledger at departure")
	for ci in 60:
		if stage.portal_ready:break
		var k:=Vector2i(ci%10,ci/10)
		var ck:Dictionary=stage._load_chunk(k)
		for site:Dictionary in ck.sites:
			if site.get("major",false): continue
			stage.player.position=site.position
			e.tick(0.)
			if e.state!=e.State.OFFERED or e.center!=site.position:continue
			var before:int=stage.boss_gate_progress.completed.size()
			if not await begin_event(stage,e):continue
			if not tested_retry:
				tested_retry=true
				var before_fail_drops:int=stage.material_drops.size()
				var previous_kind:int=e.kind
				stage.player.position=site.position+Vector2(e.activity_range()+120.0,0.0)
				e.tick(1.0/60.0)
				if not check(e.state==e.State.RESULT and stage.boss_gate_progress.completed.size()==before and stage.material_drops.size()==before_fail_drops,id+" failed attempt adds neither progression nor payout"):return
				stage.player.position=site.position
				e.tick(5.0)
				e.tick(0.0)
				if not check(e.state==e.State.OFFERED and e.center==site.position and e.kind==previous_kind,id+" retry retains same socket and kind"):return
				if not check(await begin_event(stage,e),id+" explicit restart starts that same socket"):return
			await clear_event(stage,e)
			if e.state!=e.State.RESULT or not str(e.result).begins_with("精通达成") and not str(e.result).begins_with("事件完成"):
				e.finish(false,"test-reset")
				e.tick(5.)
				continue
			played.append([k.x,k.y,e.kind,e.result])
			if not check(stage.boss_gate_progress.completed.size()==before+1,id+" real successful event records one progression at "+str(k)):
				return
			var committed:int=stage.boss_gate_progress.completed.size()
			var drops_before:int=stage.material_drops.size()
			e.finish(true)
			if not check(stage.boss_gate_progress.completed.size()==committed and stage.material_drops.size()==drops_before,id+" replayed success cannot duplicate progression or payout"):return
			e.tick(5.)
			break
		if not stage.portal_ready and k!=Vector2i.ZERO:stage._retire_chunk(k)
	timings.append({"stage":id,"actual_successful_objectives":played})
	if not check(stage.portal_ready,id+" a finite number of valid generated completions opens Boss gate"):return
	await process_frame
	var committed_gate:=ConfigFile.new()
	if check(committed_gate.load(savepath)==OK,id+" reads durable open-gate checkpoint"):
		var persisted:Dictionary=committed_gate.get_value("quality_run","active",{}).get("state",{}).get("event_gate",{})
		check(persisted.get("position",Vector2.INF)==stage.portal_position,id+" exact opened gate location is persisted")
	var f:=InputEventAction.new()
	f.action=&"interact"
	f.pressed=true
	stage.player.position=stage.portal_position+Vector2(240.0,0.0)
	stage._unhandled_input(f)
	check(not stage.portal_dialog.visible and stage.portal_ready,id+" F at a distance never spends or enters the Boss gate")
	stage.player.position=stage.portal_position
	stage._unhandled_input(f)
	if not check(stage.portal_dialog.visible,id+" F at opened gate requests Boss confirmation"):return
	stage.portal_dialog.confirmed.emit()
	for i in 16:
		await physics_frame
		if current_scene!=stage:break
	var bossfield=current_scene
	if not check(bossfield!=stage and str(bossfield.level_id)==id+"_boss" and is_instance_valid(bossfield.boss),id+" action enters its own region Boss"):return
	check(bossfield.save_path==savepath,id+" Boss uses same profile")
	if not await monitor_boss(bossfield):
		return
	var runid:String=bossfield.run_manager.run_id
	bossfield.damage_enemy(bossfield.boss.entry,100000)
	for i in 800:
		await physics_frame
		if bossfield.victory_return_gate:break
	if not check(bossfield.victory_return_gate,id+" standard victory portal exists"):return
	bossfield.player.position=bossfield.portal_position
	bossfield._unhandled_input(f)
	if not check(bossfield.victory_summary_open(),id+" F shows return confirmation"):return
	var pressed:=false
	for btn:Button in bossfield.battle_summary.find_children("*","Button",true,false):
		if btn.text=="返回村庄":
			btn.pressed.emit()
			pressed=true
			break
	if not check(pressed,id+" return control exists"):return
	for i in 60:await physics_frame
	var town=current_scene
	if check(town!=bossfield and town.scene_file_path==VILLAGE,id+" return lands in real village"):
		check(town.save_path==savepath and town.profile_store.has_settled(runid),id+" exact original profile marked settled")
		check(await score_probe(town, "returned_village", false), "real return resumes the original audible village music")

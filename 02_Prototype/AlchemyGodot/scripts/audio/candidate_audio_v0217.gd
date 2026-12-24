extends Node
## Runtime-branch sound bank. Never participates in gameplay state.
## Fallback files, stock QA opt-out, runtime trace and the existing player's sounds are independent.
const CONTENT := preload("res://scripts/audio/candidate_routes_v0217.gd")
const STOCK_QA := "--mpljss-stock-audio"
const TRACE := "--mpljss-audio-trace"
const WEATHER := ["clear", "rain", "thunder", "storm", "snow"]
const MUSIC_DB := -6.0
## Whole-file EBU readback: replace source gain only, net ambience starts
## 1 LU below old Boss setup. User settings still apply on the original bus.
const OLD_BOSS_I := -14.2
const BOSS_MASTER_I := {
	&"greyford_01": -23.4, &"trade_road_02": -24.6, &"manor_03": -23.8,
	&"pilgrimage_04": -24.8, &"capital_05": -24.9,
}
const SILENT := 0.00032
const RELEASE := 0.27
const MUSIC_FADE := 0.90
const WARMUP := 0.68
const BED_UNDER_EVENT := 0.376
const KNOWN_FIELDS := [&"greyford_01",&"trade_road_02",&"manor_03",&"pilgrimage_04",&"capital_05"]
const VILLAGE := &"village_greyford"
const WEATHER_RAIN := 1
const WEATHER_STORM := 3

var _id: StringName
var _region: StringName
var _kind := ""
var _catalog: Dictionary
var _legacy: AudioStreamPlayer
var _legacy_db := 0.0
var _sky: Node
var _hero: Node2D
var _a: AudioStreamPlayer
var _b: AudioStreamPlayer
var _manage_legacy := false
var _fading := false
var _fade := 0.0
var _old_amp := 0.0
var _wait_audio := false
var _wait_start_msec := 0
var _cue_start := 0.0
var _previous_state := ""
var _banned: Dictionary = {}
var _progress_at := 0.0
var _progress_msec := 0
var _bed_duck := 1.0
var _night := false
var _want := ""
var _state := ""
var _for_secs := 0.0
var _pressure := 0.0
var _combat: AudioStreamPlayer
var _combat_amp := SILENT
var _event: AudioStreamPlayer
var _event_amp := SILENT
var _event_stop := false
var _event_open := false
var _attempt := 0
var _sting: AudioStreamPlayer
var _amb: Dictionary = {}
var _river_segments: Array[Vector2] = []
var _wheel_pos := Vector2.INF
var _last_sfx: AudioStreamPlayer
var _ready_samples := {}

static func enabled() -> bool:
	return not OS.get_cmdline_user_args().has(STOCK_QA)

static func parent_region(stage_id: StringName, is_boss: bool) -> StringName:
	if not is_boss:
		return stage_id if stage_id in KNOWN_FIELDS or stage_id==VILLAGE else &""
	for id in KNOWN_FIELDS:
		if stage_id==StringName(str(id)+"_boss"):
			return id
	return &""

static func next_night(previous: bool, illumination: float) -> bool:
	return illumination>=(0.44 if previous else 0.56)

static func weather_key(night: bool, weather_kind: int) -> String:
	if weather_kind<0 or weather_kind>=WEATHER.size(): return ""
	return ("night_" if night else "day_")+WEATHER[weather_kind]

func attach(stage_id: StringName, is_boss: bool, legacy: AudioStreamPlayer, sky: Node=null, hero: Node2D=null) -> bool:
	var region := parent_region(stage_id,is_boss)
	if region==&"" or not is_instance_valid(legacy) or legacy.stream==null or is_instance_valid(_legacy):
		return false
	# Without a real sky, a campaign or village is unchanged. Explicit Boss
	# identity is enough for its single asset; no visual clock is inferred.
	if not is_boss and (not is_instance_valid(sky) or not is_instance_valid(sky.get("weather"))):
		return false
	var catalog: Dictionary = CONTENT.BANK.get(str(region),{})
	if catalog.is_empty(): return false
	_id=stage_id
	_region=region
	_kind="boss" if is_boss else "village" if region==VILLAGE else "field"
	_catalog=catalog
	_sky=sky
	_hero=hero
	_legacy=legacy
	_legacy_db=legacy.volume_db
	if _kind=="boss":
		if not _select_music("boss",_asset("boss")):
			_emit_trace("legacy_retained",{"reason":"missing_boss_clip; independent stingers remain eligible"})
	else:
		_night=next_night(false,float(_sky.get("night_amount")))
		if _kind=="village":
			_install_village_geometry()
	_emit_trace("attached", {"candidate_scope":_kind})
	return true

func _audio_player(bus: StringName) -> AudioStreamPlayer:
	var a := AudioStreamPlayer.new()
	a.bus=bus
	a.volume_db=linear_to_db(SILENT)
	add_child(a)
	return a

func _asset(role: String) -> AudioStream:
	var src := String(_catalog.get(role,""))
	if role in _catalog.get("music",{}):
		src = String(_catalog["music"][role])
	return _resource(src)

func _resource(src: String) -> AudioStream:
	if src.is_empty(): return null
	if _ready_samples.has(src):
		return _ready_samples[src] as AudioStream
	if ResourceLoader.exists(src):
		var clip := load(src) as AudioStream
		if clip and clip.get_length()>0.15:
			_ready_samples[src]=clip
			return clip
	return null

func _loop(asset: AudioStream) -> AudioStream:
	var copy := asset.duplicate() as AudioStream
	if copy is AudioStreamOggVorbis:
		copy.loop=true
		copy.loop_offset=0.0
	elif copy is AudioStreamWAV:
		copy.loop_mode=AudioStreamWAV.LOOP_FORWARD
		copy.loop_begin=0
		copy.loop_end=roundi(copy.get_length()*copy.mix_rate)
	return copy

func _mix(p: AudioStreamPlayer, amp: float) -> void:
	if is_instance_valid(p): p.volume_db=linear_to_db(maxf(SILENT,amp))

func _select_music(role: String, clip: AudioStream) -> bool:
	if clip==null or not is_instance_valid(_legacy) or _banned.has(clip.resource_path): return false
	var g := float(_catalog.get("phase_seconds",0.0))
	if _kind=="field" and absf(clip.get_length()-g)>0.024: return false
	if _kind=="village" and (clip.get_length()<65.0 or clip.get_length()>78.0): return false
	if _kind=="boss" and (clip.get_length()<30.0 or clip.get_length()>65.0): return false
	var historic := _a if is_instance_valid(_a) else _legacy
	var phase_pos := historic.get_playback_position() if is_instance_valid(_a) else 0.0
	# The old 32-bar village sunny day and reconstructed 30-bar beds are
	# intentionally not treated as synchronized: use a crossfade, not a fake seek.
	var same_grid := is_instance_valid(_a) and absf(historic.stream.get_length()-clip.get_length())<0.018
	_b=historic
	_old_amp=db_to_linear(historic.volume_db)
	_a=_audio_player(_legacy.bus)
	_a.stream=_loop(clip)
	_previous_state=_state
	_state=role
	_fading=true
	_wait_audio=true
	_wait_start_msec=Time.get_ticks_msec()
	_progress_msec=Time.get_ticks_msec()
	_fade=0.0
	_cue_start=fposmod(phase_pos,clip.get_length()) if same_grid else 0.0
	_progress_at=_cue_start
	_a.play(_cue_start)
	_manage_legacy=true
	if _kind=="field" and not is_instance_valid(_combat):
		var layer := _asset("combat")
		if layer and absf(layer.get_length()-g)<=0.024:
			_combat=_audio_player(_legacy.bus)
			_combat.stream=_loop(layer)
			_combat.play(0.0)
	_emit_trace("music_request",{"role":role,"source":clip.resource_path,"phase_reused":same_grid})
	return true

func _process(dt: float) -> void:
	if not is_instance_valid(_legacy): return
	var weather_idx := -1
	if is_instance_valid(_sky):
		var weather: Variant = _sky.get("weather")
		if is_instance_valid(weather): weather_idx=int(weather.get("current"))
	if _kind!="boss" and weather_idx>=0 and weather_idx<WEATHER.size():
		_night=next_night(_night,float(_sky.get("night_amount")))
		var wanted := weather_key(_night,weather_idx)
		if wanted!=_want:
			_want=wanted
			_for_secs=0.0
		else:
			_for_secs+=dt
		if not _fading and _for_secs>=WARMUP and _state!=_want:
			# Missing/corrupt media never stop or replace a known-good bed.
			# Throttled retry permits a dev install refresh without repeated load calls.
			var clip := _asset(_want)
			if not _select_music(_want,clip): _for_secs=0.0
	_apply_music(dt)
	_apply_ambient(dt,weather_idx)

func _base_db() -> float:
	return _legacy_db + OLD_BOSS_I - float(BOSS_MASTER_I.get(_region,OLD_BOSS_I)) - 1.0 if _kind=="boss" else MUSIC_DB

func _recover_old() -> void:
	var fail_at := _state
	if is_instance_valid(_a):
		if _a.stream:
			# The AudioStream duplicate can have no resource_path; opt back to
			# the one audited source path from the original catalog.
			var source := _asset(fail_at)
			if source:
				_banned[source.resource_path]=true
		_a.stop()
		_a.queue_free()
	_a=null
	if is_instance_valid(_b) and _b!=_legacy and _b.playing:
		_a=_b
		_mix(_a,_old_amp)
		_state=_previous_state
		_progress_at=_a.get_playback_position()
	else:
		_legacy.volume_db=_legacy_db
		if not _legacy.playing: _legacy.play()
		_state=""
		if is_instance_valid(_combat):
			_combat.stop()
			_combat.queue_free()
			_combat=null
			_combat_amp=SILENT
	_b=null
	_fading=false
	_wait_audio=false
	_progress_msec=Time.get_ticks_msec()
	_emit_trace("legacy_or_last_good_recovery",{"failed_role":fail_at,"remaining_role":_state})

func _apply_music(dt: float) -> void:
	if is_instance_valid(_a) and not _a.stream_paused:
		var pos := _a.get_playback_position()
		if _wait_audio:
			if _a.playing and absf(pos-_cue_start)>0.006:
				_wait_audio=false
				_progress_at=pos
				_progress_msec=Time.get_ticks_msec()
				_emit_trace("music_playhead_verified",{"role":_state,"advance_s":absf(pos-_cue_start)})
			elif Time.get_ticks_msec()-_wait_start_msec>1550:
				_recover_old()
		elif not _a.playing:
			_recover_old()
		elif absf(pos-_progress_at)>0.004:
			_progress_at=pos
			_progress_msec=Time.get_ticks_msec()
		elif Time.get_ticks_msec()-_progress_msec>=1600:
			_recover_old()
	_pressure=maxf(0.0,_pressure-dt)
	var contender := _event_open and is_instance_valid(_event) and _event.playing and not _event_stop
	var left := _event.stream.get_length()-_event.get_playback_position() if contender else 0.0
	var depth := clampf(left/3.0,0.0,1.0) if contender else 0.0
	_bed_duck=move_toward(_bed_duck,lerpf(1.0,BED_UNDER_EVENT,depth),dt/RELEASE)
	if _fading and not _wait_audio:
		_fade=minf(1.0,_fade+dt/MUSIC_FADE)
		var incoming_amp := db_to_linear(_base_db())*_bed_duck
		_mix(_a,lerpf(SILENT,incoming_amp,_fade))
		if is_instance_valid(_b):
			_mix(_b,lerpf(_old_amp,SILENT,_fade))
		if _fade>=1.0:
			_fading=false
			if is_instance_valid(_b):
				_b.stop()
				if _b==_legacy:
					_b.volume_db=_legacy_db
				else:
					_b.queue_free()
			_b=null
	elif not _wait_audio and is_instance_valid(_a):
		_mix(_a,db_to_linear(_base_db())*_bed_duck)
	if is_instance_valid(_combat):
		var target := db_to_linear(-8.0) if _pressure>0.0 and not contender else SILENT
		_combat_amp=move_toward(_combat_amp,target,dt/(0.58 if target==SILENT else 0.35))
		_mix(_combat,_combat_amp)
	if is_instance_valid(_event):
		if _event_stop:
			_event_amp=move_toward(_event_amp,SILENT,dt/RELEASE)
			_mix(_event,_event_amp)
			if _event_amp<=0.00035:
				_event.stop()
				_event_stop=false
		elif contender:
			_event_amp=move_toward(_event_amp,db_to_linear(-7.5),dt/0.3)
			_mix(_event,_event_amp)

func rundown() -> void:
	_pressure=0.0
	_event_open=false
	_event_stop=is_instance_valid(_event) and _event.playing

func contact() -> void:
	if _kind=="field": _pressure=maxf(_pressure,2.1)

func event_changed(active: bool, success: bool) -> void:
	if _kind!="field" or not is_instance_valid(_legacy): return
	if active:
		if _event_open: return
		_event_open=true
		_attempt+=1
		var clip := _asset("event")
		if clip and clip.get_length()>=22.0 and clip.get_length()<30.0:
			if not is_instance_valid(_event): _event=_audio_player(_legacy.bus)
			_event_amp=SILENT
			_event_stop=false
			_event.stream=clip
			_mix(_event,_event_amp)
			_event.play()
		if _region==&"greyford_01": _sfx("greyford_enter")
		_emit_trace("event_start",{"attempt":_attempt})
		return
	if not _event_open: return
	_event_open=false
	_event_stop=is_instance_valid(_event) and _event.playing
	if _region==&"greyford_01":
		_sfx("greyford_ok" if success else "greyford_fail")
	elif success:
		transition(_region,"end")
	_emit_trace("event_finish",{"attempt":_attempt,"success":success})

func transition(region: StringName, role: String) -> bool:
	if region not in KNOWN_FIELDS or not is_instance_valid(_legacy): return false
	match role:
		"departure","end":
			if _kind!="field" or region!=_region: return false
		"entry","win":
			if _kind!="boss" or region!=_region: return false
		"returning":
			if _kind!="village": return false
		_: return false
	var item: Dictionary=CONTENT.BANK.get(str(region),{})
	var clip:=_resource(str(item.get(role,"")))
	if not clip or clip.get_length()>1.6: return false
	if not is_instance_valid(_sting): _sting=_audio_player(_legacy.bus)
	if _sting.playing:
		# A correct result/return signal may pre-empt a shorter opening cue.
		_sting.stop()
	_sting.stream=clip
	_sting.volume_db=-7.5
	_sting.play()
	_emit_trace("stinger",{"role":role,"source_region":region,"source":clip.resource_path})
	return true

func _sfx(role: String) -> void:
	var asset:=_resource(str(CONTENT.BANK.shared.get(role,"")))
	if asset==null: return
	if not is_instance_valid(_last_sfx): _last_sfx=_audio_player(&"SFX")
	_last_sfx.stream=asset
	_last_sfx.volume_db=-20.0
	_last_sfx.play()

func _install_village_geometry() -> void:
	_river_segments.clear()
	_wheel_pos=Vector2.INF
	var map: Variant=_sky.get("mapping")
	if not is_instance_valid(map): return
	if map.anchors.has("Watermill"): _wheel_pos=map.to_pixel(map.anchors["Watermill"])
	# The registered art origin is the mill building; the sound originates at
	# the actual wheel axle in the water below its west wall in high-gate Greyford.
	var scenery:Variant=_sky.get("scenery")
	if is_instance_valid(scenery) and is_instance_valid(scenery.full_layout):
		var wheel:Node3D=scenery.full_layout.get_node_or_null("Watermill/WatermillFacets")
		if wheel!=null and "wheel_bearing_center" in wheel:
			_wheel_pos=map.to_pixel(wheel.to_global(wheel.wheel_bearing_center))
	# Existing authored bank samples do not introduce new world POIs. Bridge
	# crossings preserve real distance to the river, irrespective of safe path.
	var paths: Dictionary=map.layout.get("paths",{})
	for k in ["north_bank","south_bank"]:
		var row: Array=paths.get(k,[])
		for i in range(1,row.size()):
			var a: Array=row[i-1]
			var b: Array=row[i]
			if a.size()<3 or b.size()<3: continue
			_river_segments.append(map.to_pixel(Vector3(float(a[0]),float(a[1]),float(a[2]))))
			_river_segments.append(map.to_pixel(Vector3(float(b[0]),float(b[1]),float(b[2]))))

func _apply_ambient(dt: float, weather_idx: int) -> void:
	if _kind=="boss": return # preserve arena warning and existing thunder exactly
	if not is_instance_valid(_sky): return
	var indoor := 0.0
	if _kind=="village":
		var cottage: Variant=_sky.get("cottage_state")
		if is_instance_valid(cottage): indoor=clampf(float(cottage.get("interior_t")),0.0,1.0)
	var rain_enabled := weather_idx==WEATHER_RAIN or weather_idx==WEATHER_STORM
	_spatial("rain",db_to_linear(lerpf(-25.0,-42.0,indoor)) if rain_enabled else 0.0,dt)
	if _kind!="village" or not is_instance_valid(_hero): return
	var pos := _hero.position
	var nearest_river := INF
	for i in range(0,_river_segments.size(),2):
		var near := Geometry2D.get_closest_point_to_segment(pos,_river_segments[i],_river_segments[i+1])
		nearest_river=minf(nearest_river,near.distance_to(pos))
	var w := 1.0-smoothstep(25.0,195.0,pos.distance_to(_wheel_pos)) if _wheel_pos.is_finite() else 0.0
	var river := 1.0-smoothstep(20.0,148.0,nearest_river)
	river*=1.0-w*0.48
	_spatial("river",river*db_to_linear(-23.0)*(1.0-indoor),dt)
	_spatial("wheel",w*db_to_linear(-23.0)*(1.0-indoor),dt)

func _spatial(key: String, act: float, dt: float) -> void:
	if not _amb.has(key):
		if act<0.001: return
		var clip := _resource(str(CONTENT.BANK.shared.get(key,"")))
		if not clip: return
		var p := _audio_player(&"SFX")
		p.stream=_loop(clip)
		p.play()
		_amb[key]=p
	var a: AudioStreamPlayer=_amb[key]
	var ver := move_toward(db_to_linear(a.volume_db),maxf(SILENT,act),dt*0.105)
	_mix(a,ver)
	if act<0.001 and ver<0.00034:
		a.stop()
		a.queue_free()
		_amb.erase(key)

func _emit_trace(what: String, facts: Dictionary) -> void:
	if OS.get_cmdline_user_args().has(TRACE):
		print("CANDIDATE_AUDIO_V0217 ",_id," ",what," ",JSON.stringify(facts))

func _exit_tree() -> void:
	for p: Node in get_children():
		if p is AudioStreamPlayer: p.stop()
	if _manage_legacy and is_instance_valid(_legacy) and not _legacy.is_queued_for_deletion():
		_legacy.volume_db=_legacy_db

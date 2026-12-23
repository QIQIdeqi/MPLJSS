extends SceneTree
## 只取游戏内部施法和命中的混音，不打开输入设备、不写音频。两条临时分轨仍发往原 SFX 总线。
const EXAMPLES := preload("res://scripts/ai_alchemy/book/samples.gd").PAGES
const TRIAL := "res://scenes/ai_alchemy/trial.tscn"
var failures := 0
var taps := []

func _initialize() -> void:
	if "--migration-test" not in OS.get_cmdline_user_args():
		quit(2)
		return
	run.call_deferred()

func expect(ok: bool, label: String) -> void:
	if not ok:
		failures += 1
		printerr("AI_AUDIO_FAIL ",label)

func monitor(source: AudioStreamPlayer, label: String) -> void:
	expect(source.bus==&"SFX" and source.stream.get_length()>0.04,"connected "+label)
	var i := AudioServer.bus_count
	AudioServer.add_bus(i)
	AudioServer.set_bus_name(i,label)
	AudioServer.set_bus_send(i,&"SFX")
	var tap := AudioEffectCapture.new()
	tap.buffer_length = 2.0
	AudioServer.add_bus_effect(i,tap)
	source.bus=label
	taps.append(tap)

func collect(index: int) -> Dictionary:
	var tap: AudioEffectCapture = taps[index]
	var count := tap.get_frames_available()
	var buffer := tap.get_buffer(count) if count else PackedVector2Array()
	var peak := 0.0
	var rms := 0.0
	for sample: Vector2 in buffer:
		peak = maxf(peak,maxf(absf(sample.x),absf(sample.y)))
		rms += sample.length_squared()
	return {"frames":count,"peak":peak,"rms":sqrt(rms/maxi(count*2,1))}

func settle(seconds: float) -> void:
	var until := Time.get_ticks_msec()+roundi(seconds*1000)
	while Time.get_ticks_msec()<until:
		await process_frame

func run() -> void:
	expect(AudioServer.get_bus_index(&"SFX")>0,"SFX present")
	var before := AudioServer.bus_count
	var stage = load(TRIAL).instantiate()
	expect(stage.prepare_ink([EXAMPLES[1].raw],{}),"archived chain")
	root.add_child(stage)
	current_scene = stage
	stage.set_physics_process(false)
	stage.player.set_physics_process(false)
	monitor(stage.ink._cast_sound,"AIQualityCast")
	monitor(stage.ink._hit_sound,"AIQualityHit")
	await settle(0.12)
	for tap: AudioEffectCapture in taps:
		tap.clear_buffer()
	stage.advance_combat_skills(1.0/60.0,false)
	await settle(0.66)
	var cast := collect(0)
	var quiet := collect(1)
	expect(cast.peak>0.001 and cast.rms>0.0001 and cast.peak<1.0,"non-silent start")
	expect(quiet.peak==0.0,"no early hit")
	for i in 180:
		stage.advance_combat_skills(1.0/60.0,false)
	await settle(0.34)
	var hit := collect(1)
	expect(stage.ink.stats.hits>0 and hit.peak>0.001 and hit.rms>0.0001 and hit.peak<1.0,"audible impact")
	stage.clear_combat_effects()
	expect(not stage.ink._cast_sound.playing and not stage.ink._hit_sound.playing,"stop players")
	print("AI_MIX driver=",AudioServer.get_driver_name()," rate=",AudioServer.get_mix_rate()," cast=",cast," before_hit=",quiet," hit=",hit)
	unload_current_scene()
	await process_frame
	await process_frame
	for i in range(AudioServer.bus_count-1,before-1,-1):
		AudioServer.remove_bus(i)
	taps.clear()
	expect(AudioServer.bus_count==before,"restore bus count")
	print("AI_AUDIO failures=",failures)
	quit(1 if failures else 0)

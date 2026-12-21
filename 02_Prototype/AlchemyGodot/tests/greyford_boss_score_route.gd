extends SceneTree
## Exercises the real level resources with an isolated profile. It does not count headless as playback.
const BASE := "res://scenes/levels/"
const SCORE := "res://audio/greyford_boss/full-staccato-r01.ogg"
var fails: Array[String] = []
var count := 0

func _initialize() -> void:
	run.call_deferred()

func check(passed: bool, description: String) -> void:
	count += 1
	if not passed:
		fails.append(description)
		push_error(description)

func run() -> void:
	if not OS.get_cmdline_user_args().has("--migration-test"):
		push_error("Isolated test only.")
		quit(2)
		return
	var credits := FileAccess.get_file_as_string("res://audio/greyford_boss/CREDITS.txt")
	check(credits.contains("Philharmonia") and credits.contains("Karoryfer") and credits.contains("Versilian"), "credit notice included")
	var wilds = (load(BASE + "greyford_wilds.tscn") as PackedScene).instantiate()
	check(wilds.boss_score_path.is_empty(), "free wilds: no override")
	wilds.free()
	for id in ["greyford_01_boss","trade_road_02_boss","manor_03_boss","pilgrimage_04_boss","capital_05_boss","greyford_01","village_greyford"]:
		root.get_node("RunConfig").reset()
		var stage = (load(BASE + id + ".tscn") as PackedScene).instantiate()
		stage.save_path = "user://qa_audio_greyford_%s_%s.cfg" % [OS.get_process_id(),id]
		root.add_child(stage)
		current_scene = stage
		await process_frame
		check(stage.startup_complete,"%s starts" % id)
		var stream: AudioStream = stage.music.stream
		check(stream != null and stage.music.bus == &"Music","%s routes to Music" % id)
		if id == "greyford_01_boss":
			check(stage.boss_score_path == SCORE and stream is AudioStreamOggVorbis and stream.resource_path == SCORE,"only real Greyford arena selects the new track")
			if stream is AudioStreamOggVorbis:
				check(stream.loop and is_zero_approx(stream.loop_offset) and abs(stream.get_length()-41.739125)<0.001,"whole-track looping and duration")
			stage.boss_score_path = "res://audio/greyford_boss/nonexistent.ogg"
			stage._play_stage_score()
			check((stage.music.stream is AudioStreamWAV) and stage.music.stream.data == (load("res://audio/Music_Boss.wav") as AudioStreamWAV).data,"missing asset restores existing Boss music")
		else:
			check(stage.boss_score_path.is_empty(),"%s no local override" % id)
			var ref := "Music_Boss" if String(id).ends_with("_boss") else ("Music_Field" if id=="greyford_01" else "Music_Village")
			check(stream is AudioStreamWAV and (stream as AudioStreamWAV).data == (load("res://audio/%s.wav" % ref) as AudioStreamWAV).data,"%s unchanged score bytes" % id)
		if DisplayServer.get_name() == "headless":
			check(not stage.music.playing,"%s production headless mute preserved" % id)
		current_scene = null
		stage.free()
		await process_frame
	print("GREYFORD_SCORE_ROUTE ", JSON.stringify({"checks":count,"failures":fails,"display":DisplayServer.get_name(),"audio_driver":AudioServer.get_driver_name(),"physical_listening":false}))
	quit(0 if fails.is_empty() else 1)

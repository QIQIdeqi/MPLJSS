extends "res://tests/resonance_ultimate_visual_review.gd"

## --script res://tests/resonance_mixed_capture.gd -- --migration-test --out=G:/... [--only=star_32]
## With no --out the same battle and rendering events are exercised headlessly.
const SAMPLES := {
	"5":[3,9,17], "41":[5,12], "32":[9,21,26,31],
	"311":[5,30,65], "221":[7,11,15,19], "2111":[52,59,67]
}
const EVENTS := {
	"41":["boost"], "32":["relay_set","relay_hit"], "311":["domain_open","domain_hit"],
	"221":["joint_set","joint_hit"], "2111":["blend"]
}

var only := ""
var runs := 0
var saved := 0

func run() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			output_dir = arg.trim_prefix("--out=").replace("\\","/")
		if arg.begins_with("--only="):
			only = arg.trim_prefix("--only=")
	if not output_dir.is_empty():
		if not check(DisplayServer.get_name() != "headless" and DirAccess.make_dir_recursive_absolute(output_dir) == OK,"capture directory and rendering device"):
			quit(1)
			return
	change_scene_to_file("res://scenes/menu.tscn")
	await scene_changed
	current_scene.get_node("Actions/SkillTest").pressed.emit()
	await scene_changed
	stage = current_scene
	stage.set_physics_process(false)
	stage.player.set_physics_process(false)
	stage.get_node("Interface").hide()
	await physics_frame
	await process_frame
	for family: String in FAMILIES:
		for shape: String in SAMPLES:
			var key := family+"_"+shape
			if only != "" and only != key:
				continue
			if shape == "2111":
				for secondary: String in FAMILIES:
					if secondary != family:
						await _sample(key, false, secondary)
				await _sample(key, true)
			else:
				await _sample(key, false)
				await _sample(key, true)
	check(runs > 0, "at least one match")
	print("MIXED_CAPTURE cases=%d checks=%d failures=%d frames=%d hd=%s" % [runs,checks,failures,saved,is_instance_valid(stage.hd_view)])
	quit(0 if failures == 0 else 1)

func _sample(key: String, strong: bool, accent := "") -> void:
	if not prepare(key):
		return
	runs += 1
	var shape := key.get_slice("_",1)
	var label := key+("-strong" if strong else "-base")
	if not accent.is_empty():
		label += "-"+accent
	var battle = stage.quality_battle
	# Keep the borrowed secondary reproducible across display backends.
	battle.cycle.reset("mixed-capture-"+key)
	if not check(battle.charge_practice(int(strong),accent),label+" launched"):
		return
	var seen := {}
	var samples: Array = SAMPLES[shape].duplicate()
	if strong and shape == "32":
		samples.append(219)
	if strong and shape == "221":
		samples.append(146)
	if strong and shape == "2111":
		samples.append(72)
	var pair := key.get_slice("_",0)+"_"+accent
	if pair in ["crystal_aether","aether_crystal"]:
		samples.append(75)
	var id := PURE if shape == "5" else MIXED
	var dt := 1.0/30.0
	var last := int(samples.back())
	for frame in range(1,last+1):
		battle.advance(dt,true)
		tick_art(id,dt)
		for fx in effects_for(id):
			var event: String = fx.art.event_name
			if not event.begins_with("reaction_") and not event.begins_with("ultimate_"):
				continue
			if seen.has(event) or (not textured(fx) and fx.art.surfaces_used == 0 and not fx.art.field_animation):
				continue
			seen[event] = frame
			if event != "reaction_arrival":
				check(fx.art.state.get("strong",false) == strong,label+" strength sent to "+event)
			else:
				check(fx.art.aim.is_finite(),label+" delayed hit resolves at a valid point")
			if event == "reaction_blend" and not accent.is_empty():
				check(fx.art.state.accent == accent,label+" selected secondary")
			if shape == "5":
				var screen := check_animation(fx,label,false)
				if screen:
					check(is_equal_approx(float(screen.material.get_shader_parameter("potency")),float(int(strong))),label+" potency")
			else:
				check(not fx.has_node("FieldAnimation"),label+" no fullscreen overlay")
		if frame in samples and not output_dir.is_empty():
			await _photo(label,frame)
	if shape == "5":
		check(seen.has("ultimate_"+key.get_slice("_",0)),label+" full-screen release")
	else:
		for event: String in EVENTS[shape]:
			check(seen.has("reaction_"+event),label+" renders "+event)
		if shape == "2111" and pair in ["tide_star","tide_crystal","crystal_aether","aether_crystal"]:
			check(seen.has("reaction_arrival"),label+" arrival follows the actual delayed hit")
	battle.advance(8.11-last*dt,true)
	tick_art(MIXED,1.7)
	tick_art(PURE,1.7)
	check(effects_for(id).is_empty(),label+" cleanup")
	await process_frame

func _photo(label: String, frame: int) -> void:
	if is_instance_valid(stage.hd_view):
		stage.hd_view.world_view.update_view(0)
	await process_frame
	await RenderingServer.frame_post_draw
	var pic := root.get_texture().get_image()
	var path := output_dir.path_join("%s-%03d.jpg" % [label,frame])
	check(pic.save_jpg(path,0.94) == OK,"save "+path)
	saved += 1

extends SceneTree
const QUALITY := preload("res://scripts/settings/quality_profile.gd")
const GRASS := preload("res://scripts/interactive_grass_field.gd")
const PUDDLES := preload("res://scripts/rain_puddles.gd")
const FOUNTAIN := preload("res://scripts/world_events/loot_fountain.gd")
const RIG := preload("res://scripts/hd_outdoor_rig.gd")
var tests := 0
var failed := 0

func _initialize() -> void:
	run.call_deferred()
func check(ok:bool, label:String) -> void:
	tests += 1
	if not ok:
		failed += 1
		printerr("QUALITY_VISUAL_FAIL ",label)
func ground(_at:Vector2) -> float:
	return 0.0
func run() -> void:
	var g:=GRASS.new()
	root.add_child(g)
	g.configure(Rect2(-45,-45,90,90),ground,751,12.0)
	var rig := RIG.new()
	root.add_child(rig)
	rig.environment_setup()
	rig.setup_puddles(ground,751)
	for i in 12:
		var lamp := OmniLight3D.new()
		lamp.position = Vector3(i,0,3)
		lamp.set_meta("quality_ambient_lamp",true)
		rig.local_lights.append(lamp)
		rig.add_child(lamp)
	var avatar_lamp := OmniLight3D.new()
	rig.local_lights.append(avatar_lamp)
	rig.add_child(avatar_lamp)
	var fountain := FOUNTAIN.new()
	root.add_child(fountain)
	var plan: Array[Dictionary] = FOUNTAIN.plan_rewards(Vector2.ZERO,["dew","ember_core"],1711)
	var high_count := 0
	var high_flecks := 0
	for preset_index in [2,0,1,2]:
		QUALITY.set_profile(QUALITY.PRESETS.values()[preset_index])
		rig.puddles.reflection_quality = QUALITY.current().puddle_scale
		rig._update_dressing_budget(1.0)
		await process_frame
		for i in 28:
			g.update_actor(Vector3.ZERO,0.016)
		var patch := g.get_node("Grass_0_0") as MultiMeshInstance3D
		var count := patch.multimesh.instance_count
		if high_count == 0:
			high_count = count
		check(absf(float(count)/float(high_count)-QUALITY.current().ambient_density) < .033,
			"real grass geometry instance count matches budget")
		check(avatar_lamp.visible and rig.local_lights.filter(func(lamp:OmniLight3D)->bool:return lamp.visible).size() == 1+ceili(12.0*QUALITY.current().light_density),
			"only decorative lamps are reduced")
		fountain.play(Vector2.ZERO,plan,1711)
		if high_flecks == 0:
			high_flecks = fountain.flecks.size()
		check(fountain.units == plan and fountain.flecks.size() <= high_flecks,
			"real original payout, tier and timing survive visual budget")
		if preset_index == 0:
			check(fountain.flecks.size() < high_flecks, "low mode generates fewer decorative particles")
			if is_instance_valid(rig.puddles._mirror_view):
				rig.puddles.update_weather(Vector3.ZERO,1.0,1.0)
				check(rig.puddles._mirror_view.render_target_update_mode == SubViewport.UPDATE_DISABLED
					and rig.puddles.wetness > 0.0, "reflection pass disabled while puddles still get wet")
	rig.queue_free()
	g.queue_free()
	fountain.queue_free()
	await process_frame
	print("QUALITY VISUAL %d/%d" % [tests-failed,tests])
	quit(0 if failed==0 else 1)

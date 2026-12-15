extends SceneTree
## Offline supplemental stress sample. Execute with --main-pack, --fixed-fps 60,
## HD_FRAMES set to an absolute new location, -- --migration-test with --hd2d-art or --classic-art.
## HP replenishment, XP suppression and extra first-level spawns are test-only.
const LEVELS := ["greyford_01","trade_road_02","manor_03","pilgrimage_04","capital_05","greyford_wilds"]
const ACTIONS := ["move_right","move_up","move_left","move_down"]
const QUALITY := preload("res://scripts/settings/quality_profile.gd")
const ATLAS := preload("res://scripts/hd2d/combat/atlas.gd")
const WEATHER := preload("res://scripts/hd_village_weather.gd")
var failures := 0
var checks := 0
var field
var world
var folder := ""
var held := ""
var actor_samples := 0
var names := {}
var snapshots := 0
var wrong := {}


func _initialize() -> void:
	call_deferred("run")


func _check(yes: bool, message: String) -> void:
	checks += 1
	if not yes:
		if not wrong.has(message):
			push_error("CROWD " + message)
			wrong[message] = true
		failures += 1


func run() -> void:
	folder = OS.get_environment("HD_FRAMES").replace("\\","/")
	if not folder.is_absolute_path() or "--migration-test" not in OS.get_cmdline_user_args() or DisplayServer.get_name()=="headless":
		quit(2)
		return
	if DirAccess.make_dir_recursive_absolute(folder)!=OK:
		quit(3)
		return
	var config := root.get_node("GameSettings")
	config.write_value("graphics","vsync",0)
	config.write_value("graphics","quality",QUALITY.encode(QUALITY.PRESETS.values()[2]))
	Engine.max_fps = 0
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	root.size = Vector2i(1920,1080)
	await process_frame
	print("CROWD_DEVICE ",RenderingServer.get_video_adapter_name()," ",root.size)
	for id in LEVELS:
		if OS.get_environment("HD_LEVEL")!="" and id!=OS.get_environment("HD_LEVEL"):
			continue
		await _play(id)
		if failures>0:
			break
	print("CROWD_RESULT hd=",ATLAS.ART.enabled()," checks=",checks," sampled_cards=",actor_samples," shots=",snapshots," failures=",failures)
	for i in 5:
		await process_frame
	quit(int(failures>0 or snapshots==0))


func _walk(action: String) -> void:
	if held!="":
		Input.action_release(held)
	held=action
	if held!="":
		Input.action_press(action)


func _boost(id: String, j: int) -> void:
	for k in maxi(0,28-field.enemies.size()):
		var row = field.enemy_config.pick_row(1,fposmod(float(k*19 + j*17)/31.0,1.0))
		if id!="greyford_wilds":
			field.add_enemy(row,true)
			continue
		for attempt in 24:
			var p: Vector2 = field.player.position + Vector2.from_angle(TAU*(k*0.38197+attempt*0.27))*float(245+((k*13+attempt*21)%155))
			if field.lab_can_walk(p,16.0):
				field.add_enemy_at(row,p,1.0,true)
				break


func _play(id: String) -> void:
	seed(804305)
	root.get_node("RunConfig").entry_id = "crowd-index-" + id
	var before_orphans := Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)
	var expected := "res://art/hd2d/characters/" if ATLAS.ART.enabled() else "res://art/enemies/"
	field=load("res://scenes/levels/"+id+".tscn").instantiate()
	field.field_seed=26 if id=="greyford_wilds" else 4096
	root.add_child(field)
	current_scene=field
	await process_frame
	_check(field.startup_complete and field.stage_active and is_instance_valid(field.hd_view),id+" startup")
	if failures: return
	world=field.hd_view.world_view
	var initial: Vector2=field.player.position
	var prev := initial
	var moved := 0.0
	var peak := 0
	var peak_cards := 0
	var peak_web := 0
	var peak_windup := 0
	var actor0:=actor_samples
	var on_screen := 0
	var peak_draw := 0
	var lived := 0
	names.clear()
	var sky:int = LEVELS.find(id)
	if sky in [1,2,4]:
		world.weather.upcoming.clear()
		world.weather.upcoming.append(WEATHER.Kind.SNOW if sky==2 else WEATHER.Kind.RAIN)
		world.preview_next_weather()
		world.weather.advance(1.5,world.surface_at(field.player.position))
		world.weather.elapsed=0.0
	if sky in [1,4]:
		world.cycle_time=world.NIGHT_AT_SECONDS
		world.update_time_of_day(0.0)
	# Walk a repeating square with real directional input. Every 10 s the
	# test adds first-level enemies on top of the area's own encounters.
	for i in 1800:
		field.hp=field.max_health()
		field.xp=0
		if i%600==0:
			_boost(id,i/600)
		if i%75==0:
			_walk(ACTIONS[(i/75)%4])
		if i%300==171:
			Input.action_press("dodge")
		elif i%300==172:
			Input.action_release("dodge")
		await process_frame
		lived+=1
		if not field or field.ended or field.level!=1 or field.world_controls_blocked() or paused:
			_check(false,id+" interrupted frame "+str(i))
			break
		var pos: Vector2 = field.player.position
		moved+=prev.distance_to(pos)
		prev=pos
		peak=maxi(peak,field.enemies.size())
		peak_cards=maxi(peak_cards,world.actor_cards.size())
		peak_web=maxi(peak_web,field.web_shots.size()+field.spore_patches.size())
		peak_draw=maxi(peak_draw,int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)))
		if i%10==5:
			await RenderingServer.frame_post_draw
			for effect in field.alchemy_system.skills.runtimes:
				_check(effect.level==1,id+" level")
			_check(world.actor_cards.has(field.player.art.get_instance_id()),id+" hero card")
			if ATLAS.ART.enabled():
				var hero := Rect2(field.project_dash_stamina_anchor()-Vector2(42,66),Vector2(84,96))
				for label: Label in field.quality_gathering.labels:
					if label.is_visible_in_tree():
						_check(not hero.intersects(label.get_rect()),id+" name covers player or foot bar")
			var count:=0
			var threats:=0
			for enemy in field.enemies:
				if not is_instance_valid(enemy.body) or enemy.body.is_queued_for_deletion(): continue
				var sprite: Sprite2D=enemy.body.art
				var c: Sprite3D=world.actor_cards.get(sprite.get_instance_id())
				if not is_instance_valid(c):
					_check(false,id+" missing enemy card")
					continue
				actor_samples+=1
				_check(c.texture!=null and c.texture.resource_path.begins_with(expected), id+" pixel atlas")
				_check(c.is_inside_tree() and c.position.is_finite() and c.texture_filter==BaseMaterial3D.TEXTURE_FILTER_NEAREST,id+" sampling")
				names[enemy.body.kind]=true
				if world.camera.is_position_in_frustum(c.global_position):
					count+=1
				if not enemy.get("windup",{}).is_empty():
					threats+=1
			on_screen=maxi(count,on_screen)
			peak_windup=maxi(threats,peak_windup)
		if i in [378,889,1573]:
			await RenderingServer.frame_post_draw
			var frame := root.get_texture().get_image()
			var ok:=frame.save_png(folder.path_join(id+"-"+str(i)+".png"))==OK
			_check(ok and frame.get_size()==Vector2i(1920,1080),id+" png")
			snapshots+=1
	_walk("")
	Input.action_release("dodge")
	_check(moved>750.0 and field.run_time>29.0 and lived==1800,id+" motion")
	_check(on_screen>5 and peak>12 and actor_samples-actor0>100,id+" density")
	var data := {"id":id, "ticks":lived, "cumulative_snapshots":snapshots,
			"time":snappedf(field.run_time,0.01), "level":field.level, "distance":int(moved),
			"peak_enemies":peak, "camera_peak":on_screen, "species":names.size(),
			"sampled_cards":actor_samples-actor0, "peak_cards":peak_cards, "windups_peak":peak_windup,
			"hazards_peak":peak_web, "kills":field.kills, "draws_peak":peak_draw,
			"weather":world.weather.current, "cycle_time":snappedf(world.cycle_time,0.01)}
	world=null
	field=null
	unload_current_scene()
	var stop := Time.get_ticks_msec()+320
	while Time.get_ticks_msec()<stop:
		OS.delay_msec(4)
		await process_frame
	_check(ATLAS._keys.is_empty() and ATLAS._bank.is_empty(),id+" release")
	data.orphans = Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)
	_check(data.orphans <= before_orphans,id+" orphan nodes")
	data.after_nodes = get_node_count()
	print("CROWD_LEVEL ",JSON.stringify(data))

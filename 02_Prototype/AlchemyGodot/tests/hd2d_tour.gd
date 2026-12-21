extends SceneTree
## A scripted, in-engine tour for art review. See Docs/HD2D美术制作.md.
## No save is opened. Gameplay clocks advance at 60 Hz. Only capture the
## requested takes, never the time spent loading, warming up or writing JPEGs.
const HERO := preload("res://scripts/lilita.gd")
const BATTLE := preload("res://scripts/hd_battle_world.gd")
const SIGHT := preload("res://scripts/hd_battle_view.gd")
const WEATHER := preload("res://scripts/hd_village_weather.gd")
const SCENERY := preload("res://scripts/expedition_rebuild/scenery_v5.gd")
const STORE := preload("res://scripts/run/profile_store.gd")
const MATERIALS := preload("res://data/materials/material_data.gd")
const DELTA := 1.0 / 60.0
const LEVELS := ["greyford_01","trade_road_02","manor_03","pilgrimage_04","capital_05"]
const ARENAS := ["废弃粮仓","旧商路","贵族庄园","朝圣路","王都下城"]

var out: String
var proof := false
var n := 0
var errors := 0
var game
var rig
var cue := Cue.new()
var shutter := ColorRect.new()


class Cue extends Control:
	const F := preload("res://scripts/hd2d/folio.gd")
	var location := ""
	var subtitle := ""

	func _draw() -> void:
		if location == "script":
			var tag := Rect2(973,35,265,37)
			draw_rect(tag,Color(F.DEEP,.86))
			F.diamond(self,tag.position+Vector2(0,18.5),5,F.GOLD)
			draw_string(ThemeDB.fallback_font,tag.position+Vector2(14,24),
					"HD-2D  实机画面    ·    脚本导览",HORIZONTAL_ALIGNMENT_CENTER,237,16,F.PAPER)
			return
		if location.is_empty():
			return
		var font := F.display_font()
		var w := maxf(246.,font.get_string_size(location,HORIZONTAL_ALIGNMENT_LEFT,-1,25).x + 96.)
		var pos := Vector2(42,590)
		for i in ceili(w):
			var bead := 1.0 - smoothstep(.4,1.,i/w)
			draw_rect(Rect2(pos+Vector2(i,0),Vector2(1,79)), Color(F.DEEP,.85*bead))
		var origin := pos + Vector2(0,39)
		draw_line(origin-Vector2(0,38),origin+Vector2(0,38),F.BRASS,1.4)
		F.diamond(self,origin,6,F.GOLD)
		F.diamond(self,origin,2.5,F.DEEP)
		draw_string(font,pos+Vector2(20,32),location,HORIZONTAL_ALIGNMENT_LEFT,-1,25,F.PAPER)
		draw_string(ThemeDB.fallback_font,pos+Vector2(21,59),subtitle,HORIZONTAL_ALIGNMENT_LEFT,-1,15,F.GOLD)


func _initialize() -> void:
	run.call_deferred()


func check(value: bool, what: String) -> void:
	if not value:
		errors += 1
		push_error("TOUR " + what)


func idle(count: int) -> void:
	for i in count:
		await process_frame


func cut(place := "", title := "") -> void:
	cue.location = place
	cue.subtitle = title
	cue.queue_redraw()
	print("TAKE ",n," ",place," ",title)


func record(count: int, tick := Callable(), enter := 0, leave := 0) -> void:
	for i in count:
		var t := float(i) / maxf(1.0,count - 1.0)
		if tick.is_valid():
			tick.call(i,t)
		var start := smoothstep(0.,float(enter),float(i)) if enter > 0 else 1.
		var end := smoothstep(0.,float(leave),float(count-1-i)) if leave > 0 else 1.
		shutter.color.a = 1.0 - start * end
		await process_frame
		if not proof or n % 30 == 15:
			await RenderingServer.frame_post_draw
			var image := root.get_texture().get_image()
			var file := out.path_join("%05d.jpg" % n)
			if image == null or image.get_size() != root.size or image.save_jpg(file,.975) != OK:
				push_error("Could not record " + file)
				quit(1)
				return
		n += 1
	shutter.color.a = 0.0


func release_stage() -> void:
	unload_current_scene()
	game = null
	rig = null
	await idle(3)


func run() -> void:
	var args := OS.get_cmdline_user_args()
	proof = "--tour-proof" in args
	out = OS.get_environment("HD_FILM").replace("\\","/")
	if not ("--migration-test" in args and "--hd2d-art" in args and out.is_absolute_path()) \
			or DisplayServer.get_name() == "headless" or DirAccess.dir_exists_absolute(out) \
			or DirAccess.make_dir_recursive_absolute(out) != OK:
		push_error("Tour requires a renderer, an unused absolute HD_FILM folder and -- --migration-test --hd2d-art")
		quit(2)
		return
	seed(8831)
	root.size = Vector2i(1280,720) if proof else Vector2i(1920,1080)
	var overlay := CanvasLayer.new()
	overlay.layer = 110
	root.add_child(overlay)
	overlay.add_child(cue)
	overlay.add_child(shutter)
	for node: Control in [cue, shutter]:
		node.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		node.mouse_filter = Control.MOUSE_FILTER_IGNORE
	shutter.color = Color("#07141e00")
	await title_to_village()
	await village()
	await bench()
	await journey()
	await skills()
	await wilds()
	await courts()
	var wait_until := Time.get_ticks_msec() + 360
	while Time.get_ticks_msec() < wait_until:
		OS.delay_msec(4)
		await process_frame
	check(n == 4140,"69 seconds")
	print("HD2D_TOUR frames=", n, " proof=", proof, " failures=", errors)
	quit(int(errors != 0))


func title_to_village() -> void:
	var menu = load("res://scenes/menu.tscn").instantiate()
	root.add_child(menu)
	current_scene = menu
	await idle(12)
	menu.get_node("Actions/Start").grab_focus()
	cut("script")
	await record(240,Callable(),18,15)
	menu.get_node("Actions/Start").pressed.emit()
	await idle(65)
	menu.prologue.get_node("Controls/Skip").pressed.emit()
	await idle(12)
	menu.prologue.get_node("Modal/Confirm/Accept").pressed.emit()
	var limit := Time.get_ticks_msec()+15000
	while is_instance_valid(menu) and current_scene == menu and Time.get_ticks_msec() < limit:
		OS.delay_msec(6)
		await process_frame
	game = current_scene
	check(game != null and game.scene_file_path.ends_with("village_greyford.tscn"),"production village")
	await idle(75)
	rig = game.village_view.world_view
	rig.weather.rng.seed = 135
	check(not game.has_node("EditorGM"),"run from inside the exported pack directory")
	game.player.set_physics_process(false)
	game.get_node("Interface").hide()


func pose(at: Vector2, facing: HERO.Facing, moving: bool) -> void:
	game.player.position = at
	game.player.facing = facing
	game.player.update_pose(HERO.Pose.WALK if moving else HERO.Pose.IDLE,DELTA)


func town(at: Vector2, facing := HERO.Facing.DOWN, walking := false) -> void:
	pose(game.village_layout.to_pixel(Vector3(at.x,0,at.y)),facing,walking)


func place(at: Vector2, hour: float, zoom := 0.0) -> void:
	rig.cycle_time = hour
	rig.world_zoom.target = zoom
	rig.world_zoom.amount = zoom
	town(at)
	game.update_town(.1)
	rig.update_view(0.0)


func weather(kind: WEATHER.Kind) -> void:
	rig.weather.upcoming.clear()
	rig.weather.upcoming.append(kind)
	rig.preview_next_weather()
	rig.weather.advance(1.9, rig.walker_card.position)
	rig.weather.elapsed = 0.0
	rig.weather.flash = 0.0
	rig.weather.flash_timer = 8.
	rig.weather.snow_cover = 1.0 if kind == WEATHER.Kind.SNOW else 0.0


func travel(next: Vector2, walking: bool) -> void:
	var at: Vector2 = game.village_layout.to_pixel(Vector3(next.x,0,next.y))
	var step: Vector2 = at - game.player.position
	if walking and game.player.test_move(game.player.global_transform,step):
		check(false,"collision at frame %d %s" % [n,next])
	var face := HERO.Facing.UP if step.y < 0. else HERO.Facing.DOWN
	if absf(step.x) > absf(step.y):
		face = HERO.Facing.RIGHT if step.x > 0. else HERO.Facing.LEFT
	pose(at,face if walking else game.player.facing,walking)


func village() -> void:
	weather(WEATHER.Kind.CLEAR)
	var mill := Vector2(-4.98,3.74)
	place(mill,1.,.08)
	await idle(32)
	cut("格雷弗德", "水磨与南桥")
	var route := Curve2D.new()
	for p in [mill, Vector2(-4.19,4.45),Vector2(-2.57,4.81),Vector2(-1.3521,5.1998),
			Vector2(.1882,3.6173), Vector2(1.645,3.335)]:
		route.add_point(p)
	var walk := func(i: int, t: float):
		var distance := clampf((i-59.)/254.,0.,1.) * route.get_baked_length()
		travel(route.sample_baked(distance), i >= 60 and i < 314)
		rig.world_zoom.target = .08 - .44*smoothstep(.13,.95,t)
	await record(420,walk,16,13)
	place(mill,4.,-.18)
	rig.weather.elapsed = 0.0
	await idle(25)
	cut("河畔暮色", "昼夜与窗灯")
	var sunset := func(i:int, t:float):
		rig.cycle_time = lerpf(5.,36.,smoothstep(.04,.75,t))
		rig.world_zoom.target = lerpf(-.18,.26,smoothstep(.0,1.,t))
		if i == 213:
			weather(WEATHER.Kind.RAIN)
	await record(360,sunset,14,16)
	place(Vector2(2.14,3.4),1.,0.)
	weather(WEATHER.Kind.SNOW)
	await idle(92)
	cut("冬日广场", "初雪")
	var snow := func(_i:int,t:float):
		rig.world_zoom.target = .42*smoothstep(0.,1.,t)
	await record(180,snow,16,14)
	weather(WEATHER.Kind.CLEAR)
	var stair := rig.scenery.full_layout.get_node("AlchemyWestStair") as MeshInstance3D
	var line: PackedVector2Array = stair.get_meta(&"stair_centerline_xz")
	var climb := Curve2D.new()
	for point in line:
		climb.add_point(point)
	var sill := rig.cottage_art.exterior.get_node("DoorSill") as MeshInstance3D
	var middle := sill.to_global(sill.get_aabb().get_center())
	var threshold := Vector2(middle.x,middle.z)
	climb.add_point(Vector2(line[-1].x+.09,threshold.y+.32))
	climb.add_point(threshold+Vector2.DOWN*.32)
	climb.add_point(threshold+Vector2.UP*.24)
	place(line[0],2.)
	await idle(46)
	cut("山坡上的药房", "沿西阶入室")
	var door := func(i:int, _t:float):
		travel(climb.sample_baked(clampf((i-14.)/116.,0.,1.)*climb.get_baked_length()),i>14 and i<=130)
	await record(240,door,13,11)
	check(game.cottage.interior_t > .96, "entered apothecary")
	var npc = game.town_dialogue_at(&"V01")
	pose(npc.location-Vector2(50,-19),HERO.Facing.DOWN,false)
	game.update_town(.12)
	rig.update_view(0.)
	await idle(5)
	game.get_node("Interface").show()
	game._talk_to_town_npc(npc)
	check(game.active_dialogue != null,"V01 conversation")
	cut()
	await record(180,Callable(),10,14)
	if game.active_dialogue:
		game.finish_town_dialogue(false)
	await idle(12)


func bench() -> void:
	var profile := STORE.new()
	var memory := ConfigFile.new()
	memory.set_value("story_workbench","progress",{"facts":{"c01_cleared":true}})
	profile.setup(memory)
	for id in MATERIALS.ids():
		profile.material_inventory[id] = 10
	var ui = load("res://scenes/workbench_ui.tscn").instantiate()
	game.get_node("Interface").add_child(ui)
	ui.setup(null,profile)
	ui.open()
	ui.set_process(false)
	cut()
	var brew := func(i:int, _t:float):
		match i:
			26: ui._select_material("fire_powder")
			71: ui._drop_on_tray(1,"dew")
			128: ui._brew()
		# Fit the interactive furnace sequence into the existing four-second shot.
		ui._process(1.0 / 20.0 if i >= 128 else 1.0 / 60.0)
		if ui.stage == "play" and i >= 155:
			ui._skip()
	await record(240,brew,16,12)
	check(ui.stage == "receipt" and ui.receipt.learned, "first brew revealed")
	ui._return_to_recipe()
	check(profile.material_count("fire_powder")==9 and profile.material_count("dew")==9,"one brew")
	ui.close()
	ui.free()
	place(Vector2(-10.4,-1.98),1.)
	await idle(96)
	game.player.position = game.GATE
	if not game.town_done(&"V01"):
		game.story_quest.complete_avg_step("V01")
	game.story_quest.complete_avg_step("V02")
	game.update_town(.12)
	rig.update_view(0.)
	var interact := InputEventAction.new()
	interact.action = &"interact"
	interact.pressed = true
	game._unhandled_input(interact)
	await idle(6)
	check(game.entry_select_ui.visible,"gate")
	game.entry_select_ui.select_level(&"greyford_01")
	cut()
	await record(180,Callable(),11,12)
	await release_stage()


func stage(level: String, fixed_seed := 120, legacy_practice := false) -> void:
	var path := "res://scenes/levels/%s.tscn" % level
	if level == "skill_test":
		path = "res://scenes/skill_test_stage.tscn"
	seed(fixed_seed)
	game = (load(path) as PackedScene).instantiate()
	game.field_seed = fixed_seed
	if level == "skill_test":
		game.start_in_legacy_demo = legacy_practice
	root.add_child(game)
	current_scene = game
	if not is_instance_valid(game.hd_view):
		game.hd_view = SIGHT.new()
		game.add_child(game.hd_view)
		game.hd_view.attach(game)
	check(not game.has_node("EditorGM"),"editor tools absent")
	rig = game.hd_view.world_view
	rig.weather.rng.seed = 135
	rig.cycle_time = 1.0
	rig.update_time_of_day(0.0)
	game.update_camera(0.)
	rig.update_view(0.)


func journey() -> void:
	stage("greyford_01", 8831)
	await idle(15)
	cut()
	var run_field := func(i: int, _t: float):
		match i:
			40: Input.action_press("move_up")
			120: Input.action_release("move_up")
			151: Input.action_press("move_right")
			191: Input.action_release("move_right")
	await record(300,run_field,14,12)
	await release_stage()


func skills() -> void:
	var list := ["sk_magnesium_ribbon","sk_wash_bottle","sk_crystal_spring","sk_wraith_whale"]
	var names := ["热熔带","水流鞭","晶簧片","沸腾馏液"]
	var groups := ["星火","潮汐","晶核","以太"]
	for i in list.size():
		stage("skill_test")
		game._build_panel.hide()
		game._panel.hide()
		game.test_basic_attack = false
		game.get_node("Interface").hide()
		rig.view_angle = BATTLE.ViewAngle.LOW
		rig.world_zoom.target = 1.
		rig.world_zoom.amount = 1.
		rig.update_view(0.)
		var id: String = list[i]
		check(game.configure_quality_test([id],[]),"equip " + id)
		check(game.test_skills().runtime_for(StringName(id)).level == 1, "level one " + id)
		cut(names[i],groups[i] + "  ·  试验场")
		await record(65,Callable(),5 if i == 0 else 0,6 if i == 3 else 0)
		check(int(game.build_casts.get(id,0)) > 0, "cast " + id)
		await release_stage()
	stage("skill_test",120,true)
	game._build_panel.hide()
	game._panel.hide()
	game.test_basic_attack = false
	game.get_node("Interface").hide()
	rig.view_angle = BATTLE.ViewAngle.LOW
	rig.world_zoom.target = .98
	rig.world_zoom.amount = .98
	game.set_test_dummy_count(3)
	game.set_test_split(false)
	game.equip_test_combo(&"combo_crystal_wall")
	var parents: Array = game.test_skills().runtimes
	check(parents.size() == 2,"two parents")
	for parent in parents:
		check(parent.level == 1, "combo parent level")
		parent.cooldown_left = 100.0
	rig.update_view(0.)
	cut("寒晶墙","组合技  ·  试验场")
	await record(100, Callable(),5,12)
	await release_stage()


func visit(key: Vector2i) -> void:
	var chunk: Dictionary = game._load_chunk(key,{})
	if not game._chunk_art.has(key):
		game._chunk_art[key] = SCENERY.build_chunk(rig,chunk,rig.UNITS_PER_PIXEL)


func wild_view(delta: float) -> void:
	game.update_camera(delta)
	game.hd_view._process(delta)
	for child in rig.get_children():
		if child is SCENERY.PaintRoot:
			child._process(delta)


func landscape(at: Vector2, angle: BATTLE.ViewAngle) -> void:
	visit(game.chunk_at(at))
	pose(at,HERO.Facing.DOWN,false)
	rig.view_angle = angle
	wild_view(0.)
	var floor_area: PackedVector2Array = game._camera_residency_view()
	var needed: Array = game._resident_keys(at, floor_area)
	for key: Vector2i in needed:
		visit(key)
	for key: Vector2i in game.chunks.keys():
		if not needed.has(key):
			game._retire_chunk(key)
	for i in 26:
		wild_view(DELTA)
	await idle(4)


func wilds() -> void:
	stage("greyford_wilds",26)
	game.process_mode = Node.PROCESS_MODE_DISABLED
	game.get_node("Interface").hide()
	var bridge := Vector2(-3420,-3924)
	await landscape(bridge,BATTLE.ViewAngle.MID)
	cut("无垠边野", "跨越峡谷")
	var cross_bridge := func(i: int, _t: float):
		var spot := bridge + Vector2.DOWN * lerpf(-320.,320.,clampf((i-28.)/222.,0.,1.))
		check(game.lab_can_walk(spot,14.),"blocked " + str(spot))
		pose(spot,HERO.Facing.DOWN,i >= 28 and i < 250)
		wild_view(DELTA)
		if i == 0:
			wild_view(0.)
	await record(300,cross_bridge,15,15)
	rig.world_zoom.amount = -.32
	await landscape(Vector2(1620,1404),BATTLE.ViewAngle.LOW)
	cut("无垠边野", "林间古树")
	var oak := func(_i: int, t: float):
		rig.world_zoom.target = lerpf(-.32,.27,smoothstep(0.,1.,t))
		wild_view(DELTA)
	await record(180,oak,13,10)
	await release_stage()


func courts() -> void:
	stage("manor_03")
	game.get_node("Interface").hide()
	rig.view_angle = BATTLE.ViewAngle.LOW
	rig.update_view(0.)
	cut("贵族庄园","花园")
	var garden := func(i: int, _t: float):
		match i:
			20: Input.action_press("move_right")
			98: Input.action_release("move_right")
	await record(180,garden,11,10)
	await release_stage()
	for i in LEVELS.size():
		stage(LEVELS[i]+"_boss",1112494877)
		game.get_node("Interface").hide()
		rig.view_angle = BATTLE.ViewAngle.LOW if i % 2 == 0 else BATTLE.ViewAngle.MID
		rig.cycle_time = [1.,14.,2.,37.,15.][i]
		rig.world_zoom.target = .43
		rig.world_zoom.amount = .43
		game.boss.preparation = .21
		if i == 0:
			check(game.boss.manor != null and game.boss.display_name == "庄园主", "granary boss active")
		else:
			game.boss.next_dash = false
			game.boss.start_attack()
		rig.update_time_of_day(0.)
		rig.update_view(0.)
		cut(ARENAS[i],"首领战  ·  %02d" % (i+1))
		var dodge := func(frame: int, _t: float):
			match frame:
				62: Input.action_press("move_right")
				108: Input.action_release("move_right")
		await record(138,dodge,8,9)
		check(game.boss.preparation <= 0., "boss active")
		await release_stage()
	game = load("res://scenes/menu.tscn").instantiate()
	root.add_child(game)
	current_scene = game
	await idle(20)
	cut()
	await record(90,Callable(),14,33)
	await release_stage()

extends Node3D
## 仅接管现有村庄的取景和立绘投影。室内回忆不跨越真实门槛，不改变 NPC 所在区域。

const WORLD := preload("res://scripts/hd_village.gd")
const HERO := preload("res://scripts/lilita.gd")
const MAP := preload("res://scripts/village_v2_gameplay_runtime.gd")
const SKY_SHADER := preload("res://shaders/hd2d/greyford_opening_sky.gdshader")
const JOINERY := preload("res://scripts/hd2d/timber.gd")

var people: Dictionary[String, Sprite3D] = {}
var _world: WORLD
var _house: Vector3
var _vial: MeshInstance3D
var _sky := ShaderMaterial.new()
var _original_sky: Material
var _original_clock: float
var _original_day: float
var _hidden: Array[Node3D] = []
var _ridges: Dictionary[Node3D, Transform3D] = {}
var _inside := false


func mount(world: WORLD) -> void:
	_world = world
	_house = world.mapping.anchors.Alchemy
	world.add_child(self)
	_original_clock = world.clock
	_original_day = world.cycle_time
	_original_sky = world.atmosphere.sky.sky_material
	_sky.shader = SKY_SHADER
	world.atmosphere.sky.sky_material = _sky
	# 远景原先为俯视镜头搭建，仰视时用现有山脊遮住地图外沿。
	for child in world.get_node("AlpineRange").get_children():
		var ridge := child as MeshInstance3D
		if ridge:
			_ridges[ridge] = ridge.transform
			ridge.scale.y *= 1.68
			ridge.position.y += 2.0
	_conceal(world.walker_card)
	_conceal(world.town_gate_marker)
	for card in world.town_npc_cards.values():
		_conceal(card)
	# 门前两盏灯会遮住近景，按布景整组隐藏，保留原世界坐标和碰撞。
	for group in world.scenery.riverside.pieces:
		if group.get_meta(&"design") == "common/lantern":
			var offset := group.global_position - _house
			if absf(offset.x) < 1.15 and absf(offset.z - 1.37) < 0.12:
				_conceal(group)
	_actor("c", preload("res://art/village_hd/npcs/hd2d/npc_captain_down_idle.png"), 0.82)
	_actor("s", preload("res://art/village_hd/npcs/hd2d/npc_guard_stay.png"), 0.765)
	_actor("l", HERO.SHEET, 0.676)
	_vial = JOINERY.piece(self, &"MorningElixir", _bottle)
	_vial.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


# 与药架小瓶共用体素材质。底部为手部原锚点，弧肩与窄颈沿 Y 轴分层。
static func _bottle(st: SurfaceTool) -> void:
	var y := .004
	for course: Array in [
		[.010, .046, "#784238"], [.012, .067, "#db642a"], [.023, .081, "#fc9b24"],
		[.015, .081, "#e57422"], [.007, .072, "#ffbf55"], [.009, .063, "#ad7758"],
		[.007, .044, "#d29358"], [.019, .024, "#8d5442"], [.008, .036, "#e6a55c"],
		[.014, .025, "#87462e"], [.006, .028, "#cb8043"],
	]:
		var rise: float = course[0]
		var width: float = course[1]
		var tone := Color(course[2])
		var base := Vector3(0, y + rise * .5, 0)
		JOINERY.box(st, base, Vector3(width, rise, width * .6), tone)
		for side: float in [-1.0, 1.0]:
			JOINERY.box(st, base + Vector3(0, 0, side * width * .4),
					Vector3(width * .6, rise, width * .2), tone)
		y += rise
	JOINERY.box(st, Vector3(-.018, .056, .041), Vector3(.009, .018, .004), Color("#ffe0a4"))
	JOINERY.box(st, Vector3(-.013, .068, .037), Vector3(.008, .006, .003), Color("#fff6d2"))
	JOINERY.box(st, Vector3(.009, .031, .041), Vector3(.014, .006, .004), Color("#ffcb4c"))
	JOINERY.box(st, Vector3(0, .102, 0), Vector3(.034, .005, .034), Color("#efba69"), 0, Vector3.UP, true)


func _conceal(item: Node3D) -> void:
	if item.visible:
		_hidden.append(item)
		item.hide()


func restore() -> void:
	hide()
	for group in _hidden:
		group.show()
	for ridge in _ridges:
		ridge.transform = _ridges[ridge]
	_world.atmosphere.sky.sky_material = _original_sky
	_world.clock = _original_clock
	_world.cycle_time = _original_day
	# 立即按玩家实际站位重算门、镜头、景深和标记，不能沿用回忆镜头的插值。
	_world.update_view(0.0)
	queue_free()


func _actor(key: String, texture: Texture2D, height: float) -> void:
	var card := _world.make_card(texture, height)
	add_child(card)
	card.rotation.x = 0.0
	card.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	card.region_enabled = true
	card.offset.y = HERO.FEET_OFFSET if key == "l" else 47
	card.pixel_size = height / HERO.STANDING_HEIGHT
	_world.lighting.dress_actor(card, 0.44)
	people[key] = card


func _pose(key: String, x: float, z: float, row: int, frame: int) -> void:
	var card := people[key]
	var pixel := MAP.COTTAGE_ART_ANCHOR + Vector2(x, z) * MAP.PIXELS_PER_METER
	card.position = _world.mapping.world_at(pixel) + Vector3.UP * 0.015
	card.region_rect = Rect2(frame * 160, row * 112, 160, 112)


func _blink(t: float) -> int:
	var phase := fposmod(t, 3.59)
	if phase < 0.139:
		return 2
	return 1 if phase < 0.33 or phase > 3.43 else 0


func _lilita(t: float, x: float, z: float, direction: int, walking: bool) -> void:
	var card := people["l"]
	_pose("l", x, z, direction, _blink(t + 0.4))
	card.rotation.z = 0.0
	card.texture = HERO.RUN_SHEET if walking else HERO.SHEET
	if walking:
		var frame := floori(t * 15.0) % HERO.RUN_FRAMES
		card.region_rect = Rect2(frame * HERO.FRAME_WIDTH, direction * HERO.RUN_HEIGHT,
				HERO.FRAME_WIDTH, HERO.RUN_HEIGHT)


func _shot(eye: Vector3, target: Vector3, fov: float) -> void:
	_world.camera.fov = fov
	_world.camera.position = eye
	_world.camera.look_at(target)
	var depth := eye.distance_to(target)
	_world.focus_play_area(depth, depth, 0.75, 1.55)


func _street_camera(t: float) -> void:
	var descend := smoothstep(6.86, 11.60, t)
	var eye := Vector3(-7.4, 6, 9).lerp(_house + Vector3(0.12, 2.04, 4.52), descend)
	eye += Vector3(-1.1, 1.7, 0.25) * sin(descend * PI)
	eye += Vector3(-0.31, -0.105, -0.34) * smoothstep(2.75, 8.0, t) * (1.0 - descend)
	var target := Vector3(-7, 10.15, -9).lerp(_house + Vector3(0.035, 0.82, 0.65), smoothstep(6.86, 11.32, t))
	var approach := smoothstep(13.0, 18.0, t)
	var close_up := smoothstep(17.5, 30.0, t)
	var recall := smoothstep(29.0, 32.95, t) * (1.0 - smoothstep(56.4, 59.6, t))
	eye += Vector3(-0.43, -0.23, -0.62) * approach + Vector3(0.61, -0.14, -0.32) * close_up
	target += Vector3(-0.058, -0.106, 0) * approach + Vector3(-0.063, -0.04, -0.012) * close_up
	_shot(eye + Vector3(-0.54, -0.11, -0.41) * recall,
			target + Vector3(-0.318, -0.04, 0.13) * recall, 48.0 - 11.0 * descend + recall * 1.3)


func _gesture(t: float, start: float, peak: float, release: float, stop: float) -> float:
	return smoothstep(start, peak, t) * (1.0 - smoothstep(release, stop, t))


func _street(t: float) -> void:
	_street_camera(t)
	var inspect := _gesture(t, 18.15, 18.79, 19.15, 19.69)
	var lean := _gesture(t, 18.52, 18.93, 19.06, 19.52)
	_pose("c", 0.125 - 0.069 * inspect, 0.45 + 0.068 * inspect, 0, 1 if lean > 0.6 else _blink(t - 0.04))
	_pose("s", 0.78 + 0.04 * smoothstep(14.9, 15.6, t), 0.506, 0, _blink(t + 0.89))
	people["c"].rotation.z = inspect * 0.069
	people["c"].position.y -= lean * 0.036
	people["s"].rotation.z = _gesture(t, 13.1, 13.46, 14.52, 14.83) * 0.039
	var walk := smoothstep(14.9, 16.19, t)
	var facing := HERO.Facing.UP if walk < 0.68 else HERO.Facing.RIGHT
	var shake := sin((t - 28.82) * 16.0) * _gesture(t, 28.73, 28.9, 29.47, 29.61)
	if shake < 0.0:
		facing = HERO.Facing.DOWN
	_lilita(t, -0.81 + 0.185 * walk, 1.53 - 0.65 * walk, facing, walk > 0.0 and walk < 1.0)
	people["l"].rotation.z = shake * 0.051
	people["l"].position.x += shake * 0.022


func _next_morning(t: float) -> void:
	var walk := smoothstep(50.0, 51.22, t)
	var facing := HERO.Facing.UP
	if t >= 51.22 and t < 52.93:
		facing = HERO.Facing.RIGHT
	elif t >= 54.1:
		facing = HERO.Facing.DOWN
	elif t >= 53.47:
		facing = HERO.Facing.LEFT
	_lilita(t, -0.33 + 0.27 * walk, 0.18 - 0.45 * walk, facing, walk > 0.0 and walk < 1.0)
	people["l"].rotation.z = _gesture(t, 53.93, 54.74, 55.3, 55.96) * 0.064
	_vial.visible = (t >= 51.15 and t < 52.96) or t >= 54.1
	if _vial.visible:
		var lift := _gesture(t, 51.15, 51.73, 52.76, 53.12)
		var front := smoothstep(53.96, 54.14, t)
		_vial.position = people["l"].position + Vector3(0.144 + 0.018 * lift - 0.058 * front,
				0.14 + 0.139 * lift + 0.052 * front, 0.09)
		_vial.rotation.z = 0.1 * sin(PI * lift)
		_vial.scale = Vector3.ONE * (0.81 + 0.22 * lift)
	var dolly := smoothstep(49.65, 56.45, t)
	_shot(_house + Vector3(0.03 + 0.15 * dolly, 1.35 + 0.22 * dolly, 1.76 + 0.45 * dolly),
			_house + Vector3(0.09, 0.55, -0.305), 37.0)


func show_frame(t: float) -> void:
	var memory := t >= 32.5 and t < 56.5
	var evening := memory and t < 49.52
	if _inside != memory:
		_inside = memory
		_world.cottage_art.apply(1.0 if memory else 0.0)
		_world.cottage_art.exit_beacon.hide()
	if t < 12.0:
		_sky.set_shader_parameter("wind", t * 0.036)
	_world.update_lens(1.4 if evening else 0.29)
	people["c"].visible = not memory
	people["s"].visible = not memory
	people["l"].visible = not evening
	_vial.hide()
	if evening:
		var pan := smoothstep(32.0, 49.0, t)
		_shot(_house + Vector3(0.18 - 0.22 * pan, 1.26, 1.60 - 0.29 * pan),
				_house + Vector3(0.06, 0.61, -0.42), 41.0)
		_world.focus_play_area(0.65, 0.8, 0.3, 0.1)
	elif memory:
		_next_morning(t)
	else:
		_street(t)
	_world.cycle_time = 19.9 if evening else 0.0
	_world.clock = t
	_world.update_time_of_day(0.0)

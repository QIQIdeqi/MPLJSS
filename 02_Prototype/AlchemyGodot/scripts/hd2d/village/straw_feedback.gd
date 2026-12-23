extends Node3D
## The straw rocks only when the test stage reports a hit. The collision and
## aim point stay fixed. No independent flight timer, extra roll or fake damage.
const FLOAT_TEXT := preload("res://scripts/fx/combat_float_text.gd")
const FX := preload("res://scripts/battle_fx.gd")
const GLOW := preload("res://scenes/fx/glow.tres")
const MAP := preload("res://scripts/village_v2_gameplay_runtime.gd")
var frames: Array[Node3D]
var marks: Array[Vector3] = []
var recoil: Array[float] = []
var path: Array[Sprite3D] = []
var flashes: Array[Sprite3D] = []
var numbers: Array[Label3D] = []
var impact := Sprite3D.new()
var hit_age := 1.0
var camera: Camera3D
var sound := AudioStreamPlayer.new()


func setup(targets: Array[Node3D], view: Camera3D) -> void:
	frames = targets
	camera = view
	sound.stream = preload("res://audio/S_EnemyHit.wav")
	sound.bus = &"SFX"
	sound.volume_db = -15
	add_child(sound)
	# The same 15-frame PixelFX sheet, registration and playback as FX.hit.
	impact.texture = FX.HIT[0]
	impact.hframes = 4
	impact.vframes = 4
	impact.centered = false
	# Sprite3D offsets use +Y up. Project the atlas origin (44, 64)
	# from its top left, so the flash lands on the bullseye at every pitch.
	impact.offset = Vector2(-44, 64 - impact.texture.get_height() / float(impact.vframes))
	impact.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	impact.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	impact.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	impact.pixel_size = 0.0065
	impact.hide()
	add_child(impact)
	for target in targets:
		var straw := target.get_node(NodePath(target.get_meta(&"design"))) as MeshInstance3D
		marks.append(straw.to_global(straw.mesh.get_meta("bullseye")))
		recoil.append(0.0)
		flashes.append(_spark(Color("#ffd286"), 0.48))
		var label := Label3D.new()
		label.font = FLOAT_TEXT.PIXEL_FONT.face()
		label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		label.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
		label.outline_size = 0
		label.no_depth_test = true
		label.pixel_size = 0.008
		label.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		label.hide()
		add_child(label)
		numbers.append(label)
	for j in 5:
		path.append(_spark(Color("#ffeaff") if j == 0 else Color("#cc80ff"), 0.22-j*0.029))


func _spark(tint: Color, width: float) -> Sprite3D:
	var core := Sprite3D.new()
	core.texture = GLOW
	core.modulate = tint
	core.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	core.pixel_size = width / GLOW.get_width()
	core.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	core.hide()
	add_child(core)
	return core


func hit(index: int, damage: float, basic: float, critical: bool) -> void:
	var look := FLOAT_TEXT.classify(damage, basic, critical)
	var label := numbers[index]
	label.modulate = look.ink
	label.font_size = roundi(28.0 * float(look.size))
	label.text = look.text
	recoil[index] = look.lifetime
	label.set_meta(&"lifetime", look.lifetime)
	hit_age = 0.0
	impact.global_position = marks[index] + camera.global_basis.z * 0.15
	if DisplayServer.get_name() != "headless":
		sound.play()


func advance(delta: float, shots: Array[Dictionary], mapping: MAP) -> void:
	impact.visible = hit_age < 15.0 / FX.FPS
	if impact.visible:
		impact.frame = floori(hit_age * FX.FPS)
		hit_age += delta
	for i in frames.size():
		if recoil[i] <= 0:
			continue
		recoil[i] = maxf(0.0, recoil[i] - delta)
		var t := 1.0 - recoil[i] / float(numbers[i].get_meta(&"lifetime"))
		frames[i].rotation.x = -0.28 * sin(t*TAU*1.4) * (1.0-t) * (1.0-t)
		var up := camera.global_basis.y
		numbers[i].global_position = marks[i] + up * (0.78 + t * 0.41)
		numbers[i].modulate.a = 1.0 - smoothstep(0.65, 1.0, t)
		numbers[i].visible = recoil[i] > 0
		flashes[i].global_position = marks[i] + camera.global_basis.z * 0.10
		flashes[i].modulate.a = 1.0 - smoothstep(0,0.40,t)
		flashes[i].visible = t < 0.40
	for spark in path:
		spark.visible = not shots.is_empty()
	if shots.is_empty():
		return
	# The starter bolt's flight at maximum reach is shorter than its cooldown.
	var shot := shots[0]
	var pos: Vector2 = shot.pos
	var target: Vector2 = shot.target.body.position
	var direction := pos.direction_to(target)
	for j in path.size():
		path[j].global_position = mapping.world_at(pos - direction * j * 3.8) + Vector3.UP * 0.52


func reset() -> void:
	hide()
	sound.stop()
	for frame in frames:
		if is_instance_valid(frame):
			frame.rotation.x = 0.0

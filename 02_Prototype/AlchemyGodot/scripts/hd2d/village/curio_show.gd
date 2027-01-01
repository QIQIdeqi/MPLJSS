extends Node3D
## Tiny block silhouettes face the current lens. Each shape is one instanced
## draw; only the moments with a splash need an additional batch of droplets.
const DUCK := [
	"....yy.....", "...ywwy....", "...ykyy....", ".ooyyyy....",
	"..oyyyy..yy", "....yyyyyyy", "...yywyyyyo", "...ywwyyyo.", "....ooooo.."]
const FISH := [
	".....oo........", "...rryoo.......", "..ooywwyy....oo",
	".oyyywwoyyo.oyy", "oykyywwoyyyooyy", "wyyyywwoooyyorr",
	".owwwwoooyo.or.", "..rwwwryo....rr", "....rrry.......", "......or......."]
const APPLE := [
	"....kg...", "...kggg..", ".rrrkrrr.", "rwwrrrrrr", "rwrrrrrrr",
	"rrrrrrrrd", "drrrrrrdd", ".ddrrrdd.", "..dd.dd.."]
const PIGMENT := {"w":Color("#fff6d1"), "y":Color("#ffd049"), "o":Color("#ff8127"),
		"r":Color("#fb4334"), "d":Color("#97243d"), "k":Color("#361934"), "g":Color("#99d13c")}
const SPLASH := preload("res://audio/footsteps/water_b.wav")
const TAP := preload("res://audio/footsteps/wood_a.wav")
var _block := BoxMesh.new()
var _beat: Tween


func begin(kind: String, model: MeshInstance3D) -> void:
	var material := StandardMaterial3D.new()
	material.vertex_color_use_as_albedo = true
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_block.material = material
	_beat = create_tween().set_parallel()
	match kind:
		"fruit_cart":
			# Nudge the wood, not the owner's immovable footprint.
			_beat.tween_method(_rock.bind(model, model.transform), 0.0, 1.0, 1.62)
			for i in 3:
				var side := float(i - 1)
				var fruit := _shape(APPLE, 0.023, i == 1)
				_beat.tween_method(_toss.bind(fruit, side), 0.0, 1.0, 0.94).set_delay(0.14 + 0.18 * i)
				_sound(TAP, 0.13 + 0.18 * i, 1.15 + 0.22 * i)
		"village/trough":
			_spray(Vector3.ZERO, 0.0, 0.65)
			_beat.tween_method(_bob.bind(_shape(DUCK, 0.039)), 0.0, 1.0, 1.34).set_delay(0.10)
			_spray(Vector3.ZERO, 1.33, 0.38)
		"fishing":
			for i in 2:
				var offset := 0.12 + i * 0.39
				var fish := _shape(FISH, 0.046 if i == 0 else 0.027)
				_spray(Vector3.RIGHT * 0.38, offset - 0.11, 0.38)
				_beat.tween_method(_leap.bind(fish, 1.28 if i == 0 else 0.81), 0.0, 1.0, 0.90).set_delay(offset)
				_spray(Vector3.LEFT * 0.45, offset + 0.81, 0.51)
	_beat.chain().tween_callback(queue_free)


func _batch(count: int) -> MultiMeshInstance3D:
	var node := MultiMeshInstance3D.new()
	var batch := MultiMesh.new()
	batch.transform_format = MultiMesh.TRANSFORM_3D
	batch.use_colors = true
	batch.mesh = _block
	batch.instance_count = count
	node.multimesh = batch
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.hide()
	add_child(node)
	return node


func _shape(rows: Array, unit: float, golden := false) -> MultiMeshInstance3D:
	var node := _batch("".join(rows).replace(".", "").length())
	var slot := 0
	for y in rows.size():
		var row: String = rows[y]
		for x in row.length():
			if row[x] == ".":
				continue
			var color: Color = PIGMENT[row[x]]
			if golden and row[x] in ["r", "d"]:
				color = PIGMENT.y if row[x] == "r" else PIGMENT.o
			var pixel := Vector3(x - (row.length() - 1) * 0.5, (rows.size() - 1) * 0.5 - y, 0)
			node.multimesh.set_instance_transform(slot, Transform3D(Basis.from_scale(Vector3.ONE * unit), pixel * unit))
			node.multimesh.set_instance_color(slot, color.srgb_to_linear())
			slot += 1
	return node


func _pose(piece: Node3D, at: Vector3, roll: float, amount: float) -> void:
	piece.visible = amount > 0.001
	if piece.visible:
		var camera := get_viewport().get_camera_3d()
		var face := camera.global_basis * Basis(Vector3.BACK, roll)
		piece.transform = Transform3D(face.scaled(Vector3.ONE * amount), at)


func _rock(t: float, model: MeshInstance3D, rest: Transform3D) -> void:
	var tilt := sin(TAU * 3.0 * t) * 0.16 * (1.0 - t)
	model.transform = Transform3D(Basis(Vector3.BACK, tilt), Vector3.UP * absf(tilt) * 0.35) * rest


func _toss(t: float, fruit: Node3D, side: float) -> void:
	var arc := 4.0 * t * (1.0 - t)
	var at := Vector3(side * (0.08 + arc * 0.40), arc * (1.06 - 0.28 * absf(side)), 0.0)
	_pose(fruit, at, (1.0 if side < 0 else -1.0) * TAU * t, minf(1.0, arc * 3.5))


func _bob(t: float, duck: Node3D) -> void:
	var lift := smoothstep(0.0, 0.22, t) - smoothstep(0.77, 1.0, t)
	var at := Vector3(0.13 * sin(t * TAU), (0.53 - 0.10 * cos(3.0 * TAU * t)) * lift, 0)
	_pose(duck, at, 0.24 * sin(2.0 * TAU * t), minf(1.0, lift * 2.0))


func _leap(t: float, fish: Node3D, height: float) -> void:
	var arc := 4.0 * t * (1.0 - t)
	var at := Vector3(lerpf(0.38, -0.45, t), arc * height, 0)
	_pose(fish, at, lerpf(-1.25, 1.25, t), minf(1.0, arc * 3.0))


func _spray(at: Vector3, delay: float, height: float) -> void:
	var drops := _batch(15)
	drops.position = at
	for i in drops.multimesh.instance_count:
		var color := Color("#bdffff") if i % 3 else Color("#3ccfe1")
		drops.multimesh.set_instance_color(i, color.srgb_to_linear())
	_beat.tween_method(_burst.bind(drops, height), 0.0, 1.0, 0.56).set_delay(delay)
	_sound(SPLASH, delay, 1.45 - height * 0.7)


func _burst(t: float, node: MultiMeshInstance3D, height: float) -> void:
	node.visible = t < 1.0
	var batch := node.multimesh
	for i in batch.instance_count:
		var dir := Vector2.from_angle(i * 2.4)
		var spread := (0.15 + 0.085 * (i % 5)) * t
		var rise := 4.0 * t * (1.0 - t) * height * (0.62 + 0.19 * (i % 4))
		var p := Vector3(spread * dir.x, rise, spread * dir.y * 0.44)
		var size := Vector3(0.04, 0.065, 0.04) * (1.0 - 0.84 * t)
		batch.set_instance_transform(i, Transform3D(Basis.from_scale(size), p))


func _sound(stream: AudioStream, delay: float, pitch: float) -> void:
	if DisplayServer.get_name() == "headless":
		return
	var sound := AudioStreamPlayer.new()
	sound.stream = stream
	sound.bus = &"SFX"
	sound.volume_db = -14
	sound.pitch_scale = pitch
	add_child(sound)
	_beat.tween_callback(sound.play).set_delay(delay)

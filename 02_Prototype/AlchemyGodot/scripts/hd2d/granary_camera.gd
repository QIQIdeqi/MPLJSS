extends RefCounted
## Shot anchors live in the granary's coordinate system. Only the actual 3D
## camera moves; no canvas transform, alternate scene or cached image.
const FOV := 40.0
const END := 14.5


static func frame(camera: Camera3D, t: float, center: Vector3, north: float,
		follow: Vector3, offset: Vector3, normal_fov: float) -> void:
	# Height of the subject plane in metres. Keep vertical framing at 21:9.
	var wide := Vector3(0.0, 0.21, -0.36)
	var aim := wide
	var height := 8.45 + maxf(0.0, -north - 3.1)
	var pitch := 41.0
	if t >= 1.24 and t < 3.25:
		# Cut to the crack in the door, dolly down to the ferrule.
		var u := smoothstep(1.64, 2.76, t)
		aim = Vector3(0.0, lerpf(0.87, 0.45, u), north - 0.05)
		height = lerpf(3.24, 1.73, u)
		pitch = lerpf(23.0, 18.0, u)
	elif t >= 3.25 and t < 4.48:
		# Track the wash of chaff from the facade towards the courtyard.
		var u := smoothstep(3.25, 4.48, t)
		aim = Vector3(0, 1.0, north).lerp(wide, u * u)
		height = lerpf(3.51, height, u)
		pitch = lerpf(21.0, pitch, u)
	elif t >= 6.06 and t < 8.65:
		var lead := smoothstep(6.06, 6.90, t)
		var return_to_line := smoothstep(7.0, 7.96, t)
		aim = aim.lerp(Vector3(0.76, 0.40, -0.11), lead).lerp(Vector3(0, 0.40, 0.44), return_to_line)
		height = lerpf(lerpf(height, 5.5, lead), 4.4, return_to_line)
	elif t >= 8.65 and t < 13.00:
		# The column parts to reveal the landlord. Hold the bow and the eye,
		# then let the camera pull back over the same six live opponents.
		var bow := smoothstep(8.74, 11.75, t)
		var pull := smoothstep(12.00, 13.00, t)
		aim = Vector3(0.22, 0.54, north + 0.43).lerp(wide, pull * pull)
		height = lerpf(lerpf(2.36, 1.88, bow), height, pull)
		pitch = lerpf(17.0, pitch, pull)
	var handoff := smoothstep(13.18, END, t)
	var distance := height / (2.0 * tan(deg_to_rad(FOV * 0.5)))
	var angle := deg_to_rad(pitch)
	var shot := Vector3(0.0, sin(angle), cos(angle)) * distance
	var focus := (center + aim).lerp(follow, handoff)
	camera.fov = lerpf(FOV, normal_fov, handoff)
	camera.position = focus + shot.lerp(offset, handoff)
	camera.look_at(focus)

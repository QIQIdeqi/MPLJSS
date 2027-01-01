extends RefCounted
## Use the combat sheet's own foot pin, including on recovery or checkpoint load.
const LOOK := preload("res://scripts/manor/manor_art.gd")

static func pose(art: Sprite2D, duel) -> void:
	var t: float = duel.elapsed
	var frame := 0
	var clip := "lord"
	var flip := false
	var glow := 1.0
	match duel.phase:
		"enter":
			glow = smoothstep(2.35, 2.57, t)
			if t < 1.0:
				clip = "walk"
				frame = floori(t * 19.0) % 12
			elif t < 1.4:
				frame = 4
			elif t < 1.57:
				frame = 7
			elif t < 2.48:
				frame = 24
			else:
				frame = mini(41, 28 + floori((t - 2.48) * 20.0))
		"track", "lock":
			# Open palm on the player, hold it open until the angle is final.
			clip = "rent"
			frame = mini(22, floori(t * 21)) if duel.phase == "track" else 24
		"rush":
			clip = "sweep"
			frame = mini(13, 6 + floori(t * 18))
			flip = duel.aim.x > 0
		"swap":
			# At the single impact the staff finishes its arc. Hold, then
			# raise the open palm towards the opposite side for the next cast.
			if t < 0.54:
				clip = "sweep"
				frame = mini(30, 14 + floori(t * 30.0))
				flip = duel.aim.x > 0.0
			else:
				clip = "rent"
				frame = mini(14, floori((t - 0.54) * 25))
		"frenzy":
			if duel.attack_time >= -duel.attack_warning and duel.attack_time <= 0.25:
				clip = "sweep"
				flip = duel.attack_aim.x > 0
				var swing: float = duel.attack_time
				frame = 14 + floori(swing * (14.0 / duel.attack_warning if swing < 0.0 else 60.0))
				frame = clampi(frame, 0, 30)
			else:
				clip = "walk"
				frame = floori(t * 26) % 12
				flip = duel.aim.x > 0
		"stun":
			glow = 0.0
			clip = "backlash"
			frame = mini(10, floori(t * 22))
			if t > 0.48:
				frame = 10 + floori(t * 5) % 4
			if duel.duration - t < 0.45:
				frame = clampi(23 - ceili((duel.duration - t) * 22), 13, 23)
	LOOK.pose(art, clip, (float(frame) + 0.1) / LOOK.FPS)
	art.flip_h = flip
	# Reserve overbright white for the real hit flash.
	if art.modulate.r <= 1.5:
		var tint := Color(1.45, 1.24, 0.62) if duel.color_id == 0 else Color(0.57, 1.12, 1.49)
		art.modulate = Color.WHITE.lerp(tint, glow)

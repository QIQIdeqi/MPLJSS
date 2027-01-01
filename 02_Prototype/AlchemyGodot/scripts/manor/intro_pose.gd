extends RefCounted
## Use the same sprite, foot pivot and directional cels as the real boss.
## The coat dust is attached to the yard rather than the combat damage pass.
const LOOK := preload("res://scripts/manor/manor_art.gd")

static func pose(art: Sprite2D, seconds: float) -> void:
	if seconds < 8.55 or seconds >= 12.0:
		LOOK.pose(art, "lord", 0.0)
		return
	if seconds < 10.57:
		var frame := 37
		var stroke := 0.0
		for beat: float in [9.58, 10.02]:
			var age := seconds - beat
			if age >= -0.19 and age < 0.24:
				# A small lift, an abrupt flick, then hold the glove at his chest.
				frame = 31 if age < -0.045 else 37
				stroke = smoothstep(-0.055, 0.01, age) * (1.0 - smoothstep(0.01, 0.22, age))
		LOOK.pose(art, "rent", (frame + 0.1) / LOOK.FPS)
		art.scale = Vector2(1.0 + stroke * 0.015, 1.0 - stroke * 0.033) * LOOK.LORD_SCALE
	else:
		var frame := 0
		if seconds < 10.68:
			frame = 4
		elif seconds < 10.82:
			frame = 7
		elif seconds < 11.27:
			frame = 24
		else:
			frame = mini(41, 28 + int((seconds - 11.27) * LOOK.FPS))
		LOOK.pose(art, "lord", (frame + 0.1) / LOOK.FPS)
		var bow := smoothstep(10.58, 10.97, seconds) * (1.0 - smoothstep(11.25, 11.68, seconds))
		art.scale = Vector2(1.0 + bow * 0.018, 1.0 - bow * 0.045) * LOOK.LORD_SCALE

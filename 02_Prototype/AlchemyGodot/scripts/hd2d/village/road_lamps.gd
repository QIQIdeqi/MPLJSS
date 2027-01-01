extends RefCounted
## Only free-standing wooden road posts participate. The geometry, occluder,
## socket and light all come from the same placement in the live village.
const REACH_PX := 72.0

class Post:
	var foot: Vector2
	var model: MeshInstance3D
	var light: OmniLight3D
	var lit := false
	var surface: ShaderMaterial
	var glass := -1.0

	func switch(on: bool, night: bool) -> void:
		lit = on
		glass = (0.0 if night else 1.0) if on else -1.0
		apply_glass()
		light.visible = on
		light.light_energy = 1.1 if on else 0.0

	func apply_glass() -> void:
		# Occlusion swaps in a cached translucent material. Refresh it on
		# every swap, even if this lamp was toggled while fully opaque.
		surface = model.material_override
		surface.set_shader_parameter(&"road_glass", glass)

var posts: Array[Post] = []
var _night := false


func register(model: MeshInstance3D, light: OmniLight3D, foot: Vector2) -> void:
	var post := Post.new()
	post.foot = foot
	post.model = model
	post.light = light
	post.switch(_night, _night)
	posts.append(post)


func sync(night_amount: float) -> void:
	# Same hysteresis as the village score. Leave manual switches alone
	# between transitions, even if the weather or graphics preset changes.
	var dark := night_amount > 0.44 if _night else night_amount >= 0.56
	var changed := dark != _night
	_night = dark
	for post in posts:
		if changed:
			post.switch(dark, dark)
		elif post.surface != post.model.material_override:
			post.apply_glass()
		# The rig periodically re-ranks nearby lights for the graphics budget.
		# Suppress an unlit bulb even if it was selected again this frame.
		if not post.lit and post.light.visible:
			post.light.visible = false
			post.light.light_energy = 0.0
		elif post.lit and not dark and post.light.visible:
			post.light.light_energy = maxf(1.1, post.light.light_energy)


func nearest_lamp(at: Vector2) -> Dictionary:
	var nearest := -1
	var best := REACH_PX * REACH_PX
	for i in posts.size():
		var post := posts[i]
		var distance := at.distance_squared_to(post.foot)
		if distance < best and post.model.is_visible_in_tree():
			nearest = i
			best = distance
	if nearest < 0:
		return {}
	var target := posts[nearest]
	return {"kind": "lamp", "id": nearest, "position": target.foot,
		"anchor": target.light.global_position, "distance": sqrt(best),
		"prompt": "关灯" if target.lit else "开灯"}


func toggle_lamp(id: int) -> void:
	if id >= 0 and id < posts.size():
		var post := posts[id]
		post.switch(not post.lit, _night)

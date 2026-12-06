extends RefCounted
## Reusable shallow-depth recipes. They only reshape visible ink; with an
## authored building, provide real roof/wall control points instead.

const SIZES := {
	&"canopy": Vector3(5, 4, 0.17),
	&"bush": Vector3(4, 3, 0.21),
	&"plant": Vector3(3, 3, 0.18),
	&"stone": Vector3(4, 3, 0.27),
	&"built_prop": Vector3(4, 4, 0.24),
	&"thin": Vector3(3, 2, 0.08),
	&"default": Vector3(4, 3, 0.18),
}


static func choose(role: String, texture: Texture2D) -> StringName:
	var name := (role + " " + texture.resource_path.get_file()).to_lower()
	if "pine" in name or "canopy" in name or "oak" in name or "tree" in name:
		return &"canopy"
	if "rock" in name or "stone" in name:
		return &"stone"
	if "bush" in name or "hedge" in name:
		return &"bush"
	if "flower" in name or "crop" in name or "tuft" in name or "plant" in name or "tomato" in name:
		return &"plant"
	if "fence" in name or "lamp" in name or "scarecrow" in name or "gate" in name:
		return &"thin"
	if "crate" in name or "trough" in name or "box" in name or "barrel" in name:
		return &"built_prop"
	return &"default"


static func depth(profile: StringName, point: Vector2) -> float:
	var side := absf(point.x * 2.0 - 1.0)
	var rise := sin(PI * clampf(1.0 - point.y, 0.0, 1.0) * (1.0 if profile in [&"stone", &"bush"] else 0.85))
	# Keep the world contact fixed and bound the projected sides to the source outline.
	match profile:
		&"canopy":
			return rise * (0.82 - side * side * 1.48)
		&"built_prop":
			return rise * (0.65 - 1.4 * maxf(0.0, side - 0.25))
		&"thin":
			return rise * (0.40 - side * 0.8)
		_:
			return rise * (0.75 - side * side * 1.35)

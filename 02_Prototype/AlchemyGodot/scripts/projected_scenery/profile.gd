extends RefCounted
## Choose by depicted structure, not by whether the input happens to be a PNG.
## One plane is the safe default for manufactured or unreviewed art; a meaningful
## front/side/top split is supplied by the authored facet path, never by bowing a rim.

const FLAT := &"flat"
const SIZES := {
	&"canopy": Vector3(5, 4, 0.17),
	&"bush": Vector3(4, 3, 0.16),
	&"plant": Vector3(3, 3, 0.12),
	&"stone": Vector3(4, 3, 0.12),
	FLAT: Vector3(1, 1, 0.0),
}
const KEEP_PLANAR := [
	"trough", "basin", "pond", "pool", "water", "bucket", "barrel",
	"crate", "box", "fence", "lamp", "scarecrow", "gate", "bench",
	"sign", "bridge", "roof", "wall", "platform",
]


static func choose(role: String, texture: Texture2D, authored := &"") -> StringName:
	if SIZES.has(authored):
		return authored
	var name := (role + " " + texture.resource_path.get_file()).to_lower()
	for word: String in KEEP_PLANAR:
		if word in name:
			return FLAT
	if "pine" in name or "canopy" in name or "oak" in name or "tree" in name:
		return &"canopy"
	if "rock" in name or "stone" in name:
		return &"stone"
	if "bush" in name or "hedge" in name:
		return &"bush"
	if "flower" in name or "crop" in name or "tuft" in name or "plant" in name or "tomato" in name:
		return &"plant"
	return FLAT


static func depth(profile: StringName, point: Vector2) -> float:
	if profile == FLAT:
		return 0.0
	var side := absf(point.x * 2.0 - 1.0)
	var rise := sin(PI * clampf(1.0 - point.y, 0.0, 1.0) * (1.0 if profile in [&"stone", &"bush"] else 0.85))
	# Keep the world contact fixed and bound the projected sides to the source outline.
	if profile == &"canopy":
		return rise * (0.82 - side * side * 1.48)
	return rise * (0.75 - side * side * 1.35)

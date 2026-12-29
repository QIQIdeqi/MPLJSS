extends RefCounted
## Mesh-local bolt positions, in metres, from village_arch.cottage and
## village_shops. +Z faces the lane. Never create a body or an input target.
const VOX := preload("res://scripts/hd2d/voxel.gd")
# [role, centre of the lintel, width]. Houses use their actual off-centre
# door posts, not the roof centre or the centre of the collision polygon.
const LINTELS := {
	# Bolt to the two gable fascias, above the captain's close-up.
	"apothecary": ["elixir", Vector3(.15, 1.405, .246), .605],
	"granary": ["wheat", Vector3(-.54, 1.147, 1.183), .581],
	"smithy": ["anvil", Vector3(.39, .976, .537), .571],
	"mill": ["wheel", Vector3(-.351, .824, .077), .387],
	"fishing": ["fish", Vector3(-.18, .798, .083), .426],
	"riverside": ["herbs", Vector3(.264, .813, .095), .348],
	"north": ["lamp", Vector3(-.224, .74, .060), .339],
	"east": ["spool", Vector3(-.288, .796, .092), .346],
	"se1": ["wheat", Vector3(.186, .657, .120), .319],
	"se2": ["lamp", Vector3(-.18, .682, .086), .308],
	"se3": ["herbs", Vector3(.135, .59, .050), .28],
	"bank": ["barrel", Vector3(-.224, .741, .092), .336],
	"corner": ["lamp", Vector3(.374, .877, .098), .387],
}

static func hang(house: MeshInstance3D, role := "") -> MeshInstance3D:
	var profile: Array = LINTELS[String(house.get_meta("voxel_id")).get_file()]
	var style := str(profile[0]) if role.is_empty() else role
	var crest := VOX.create("greyford/crest_" + style)
	crest.name = "LintelCrest"
	crest.set_meta("crest", style)
	var scale_factor := float(profile[2]) / crest.get_aabb().size.x
	var pin: Vector3 = crest.mesh.get_meta("lintel_pin")
	# Auxiliary houses are fitted to survey spans. Keep the silhouette in
	# proportion even where the parent mesh has a non-uniform scale.
	var local := house.transform
	var stretch := local.basis.get_scale()
	scale_factor *= minf(stretch.x, stretch.y)
	var frame := local.basis.orthonormalized().scaled(Vector3.ONE * scale_factor)
	crest.transform = Transform3D(frame, local * Vector3(profile[1]) - frame * pin)
	# The same direct-child mesh group drives the house, metalwork and shadow.
	house.get_parent().add_child(crest)
	return crest

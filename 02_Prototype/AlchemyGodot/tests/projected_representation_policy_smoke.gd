extends SceneTree

const REGISTRY := preload("res://scripts/projected_scenery/world_projection.gd")
const PROFILE := preload("res://scripts/projected_scenery/profile.gd")
const ART := preload("res://art/village_hd/BankRocks.png")
var failures := 0
var checks := 0

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error("FAIL " + label)

func run() -> void:
	var registry := REGISTRY.new()
	for kind: String in ["StoneTrough", "WaterBasin", "FarmPond", "WoodFence", "Lamp", "Crate", "Unknown"]:
		var source := Sprite3D.new()
		# The same bitmap can be embedded in a rock prop or a structural rim.
		# Specific structure names are reviewed before texture-name heuristics.
		var bitmap := Image.create(8, 8, false, Image.FORMAT_RGBA8)
		bitmap.fill(Color.WHITE)
		source.texture = ImageTexture.create_from_image(bitmap) if kind == "Unknown" else ART
		source.offset = Vector2(5, source.texture.get_height() * 0.5)
		source.rotation_degrees.x = -27.0
		root.add_child(source)
		var piece = registry.project(source, kind)
		check(piece.profile == PROFILE.FLAT and is_zero_approx(piece.art.mesh.get_aabb().size.z), kind + " stays a single rigid plane")
		check(piece.art.mesh.surface_get_arrays(0)[Mesh.ARRAY_INDEX].size() == 6, kind + " does not incur a subdivided mesh")
	var stone := Sprite3D.new()
	stone.texture = ART
	root.add_child(stone)
	var rock = registry.project(stone, "BankRocks")
	check(rock.profile == &"stone" and rock.art.mesh.get_aabb().size.z > 0.001, "recovered rounded natural rock has the restrained depth profile")
	var explicit := Sprite3D.new()
	explicit.texture = ART
	explicit.set_meta("projected_profile", &"flat")
	root.add_child(explicit)
	var override = registry.project(explicit, "BankRocks")
	check(override.profile == &"flat", "asset-reviewed override can opt out of inferred depth")
	print("REPRESENTATION POLICY %d/%d passed" % [checks - failures, checks])
	quit(1 if failures else 0)

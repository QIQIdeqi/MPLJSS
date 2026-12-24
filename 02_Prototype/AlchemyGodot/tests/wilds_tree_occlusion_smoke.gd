extends SceneTree
## Exercise the selection scene and the actual battle camera in headless CI.
const WORLD := preload("res://scripts/hd_battle_world.gd")
const OCCLUDER := preload("res://scripts/projected_scenery/mesh_occluder.gd")
const SCENERY := preload("res://scripts/expedition_rebuild/scenery_v5.gd")
var checks := 0
var failures := 0


func _initialize() -> void:
	run.call_deferred()


func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(label)


func run() -> void:
	if not OS.get_cmdline_user_args().has("--migration-test"):
		quit(2)
		return
	var field = load("res://scenes/levels/greyford_wilds.tscn").instantiate()
	field.field_seed = 26
	root.add_child(field)
	await process_frame
	var world: WORLD
	if is_instance_valid(field.hd_view):
		world = field.hd_view.world_view
	else:
		world = WORLD.new()
		root.add_child(world)
		world.setup(field, null)
	var chunk := field._chunk_art[Vector2i.ZERO] as SCENERY.PaintRoot
	var oak: OCCLUDER
	for group in chunk.projection.mesh_groups:
		if group.anchor.get_meta("source_kind", "") == "giant_tree":
			oak = group
			break
	check(oak != null and oak.has_voxels() and oak._parts.size() == 1, "giant tree uses a single voxel occluder")
	if not oak or oak._parts.is_empty():
		quit(1)
		return
	var center := Vector2(oak.anchor.global_position.x, oak.anchor.global_position.z) / WORLD.UNITS_PER_PIXEL
	var crown := oak._parts[0]
	var adjacent := SCENERY.PROPS.mount(chunk, chunk.projection, "regions/elder",
			oak.anchor.position + Vector3(8.0, 0.0, 0.0), oak._bounds.size.y)
	var neighbor := adjacent.get_child(0) as MeshInstance3D
	var original := crown.material_override
	check(original == neighbor.material_override and crown.mesh == neighbor.mesh, "shared source material and geometry")
	var high_samples: Array[Vector3] = [oak.anchor.global_position]
	check(oak.blocks(oak.anchor.global_position + Vector3.UP * 8.0, high_samples), "high view hits canopy")
	var clear_corner := oak.anchor.to_global(oak._bounds.position + Vector3.ONE * 0.001)
	high_samples = [clear_corner]
	check(not oak.blocks(clear_corner + Vector3.UP * 8.0, high_samples), "empty corner does not block")
	field.player.position = center - Vector2(0, 320)
	check(field.lab_can_walk(field.player.position, 16.0) and not field.lab_can_walk(center, 16.0),
			"real walkable point behind solid trunk")
	world.update_view(0.0)
	chunk._process(0.02)
	check(oak.group_fade.coverage > 0.45 and oak.group_fade.coverage < 1.0, "smooth entry")
	chunk._process(0.2)
	var faded := crown.material_override as ShaderMaterial
	check(faded != null and faded.shader == SCENERY.PROPS.VOX.FADE and
			is_equal_approx(faded.get_shader_parameter("card_opacity"), 0.45), "voxel canopy reaches target coverage")
	check(crown.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, "no duplicate shadow")
	var shadow := crown.get_node_or_null("StableShadow") as MeshInstance3D
	check(shadow != null and shadow.visible and shadow.mesh == crown.mesh and
			shadow.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY, "independent solid shadow")
	check(neighbor.material_override == original and crown.material_override != original,
			"adjacent tree with identical source material stays solid")
	check(not field.lab_can_walk(center, 16.0), "collision preserved")
	var corner: Vector3 = oak._bounds.end - Vector3.ONE * 0.001
	var samples: Array[Vector3] = [oak.anchor.to_global(corner - Vector3.UP * 0.1)]
	check(not oak.blocks(oak.anchor.to_global(corner + Vector3.UP), samples), "empty AABB corner does not obstruct")
	var sprite := Sprite3D.new()
	sprite.texture = SCENERY.OAK
	chunk.add_child(sprite)
	var card = chunk.projection.project(sprite, "canopy")
	var uv_corner: Vector3 = card.recipe.vertices[0].lerp(Vector3.ZERO, 0.01)
	samples = [card.to_global(uv_corner + Vector3.FORWARD)]
	check(not card.blocks(card.to_global(uv_corner + Vector3.BACK), samples), "transparent oak art corner is ignored")
	field.player.position = center + Vector2(0, 450)
	world.update_view(0.0)
	chunk._process(0.02)
	check(oak.group_fade.coverage > 0.45 and oak.group_fade.coverage < 1.0, "smooth recovery")
	chunk._process(0.5)
	check(crown.material_override == original and shadow != null and not shadow.visible and
			crown.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_ON, "original surface and shadow restored")
	# Multiple trunks in one occlusion group must switch together.
	var woods := Node3D.new()
	chunk.add_child(woods)
	woods.position = oak.anchor.position + Vector3(8.0, 0.0, 5.0)
	for offset in [-0.5, 0.5]:
		SCENERY.PROPS.part(woods, "common/pine", Vector3(offset, 0, 0), Vector3(0, 1.4, 0))
	chunk.projection.register_mesh_group(woods, SCENERY.PROPS.VOX.FADE)
	var grove := chunk.projection.mesh_groups.back() as OCCLUDER
	check(grove._parts.size() == 2 and grove.has_voxels(), "woodland has registered surfaces")
	grove.group_fade.update(true,0.2)
	for part in grove._parts:
		check(part.material_override.shader==SCENERY.PROPS.VOX.FADE and part.get_node("StableShadow").visible,
				"woodland keeps compatible fading and shadow")
	grove.group_fade.update(false,0.5)
	for part in grove._parts:
		check(not part.get_node("StableShadow").visible and part.cast_shadow==GeometryInstance3D.SHADOW_CASTING_SETTING_ON,
				"woodland restores original shadow")
	var state: WeakRef = weakref(chunk.projection)
	field._retire_chunk(Vector2i.ZERO)
	field.queue_free()
	if world.get_parent() == root:
		world.queue_free()
	await process_frame
	check(not is_instance_valid(chunk) and not state.get_ref(), "stream eviction releases group registry")
	print("WILDS TREE OCCLUSION %d/%d" % [checks - failures, checks])
	quit(1 if failures else 0)

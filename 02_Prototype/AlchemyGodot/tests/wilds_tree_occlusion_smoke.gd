extends SceneTree
## Exercise the selection scene and the actual battle camera in headless CI.
const WORLD := preload("res://scripts/hd_battle_world.gd")
const ART := preload("res://scripts/expedition_rebuild/obstacle_art_v5.gd")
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
	var world := WORLD.new()
	root.add_child(world)
	world.setup(field, null)
	var chunk = field._chunk_art[Vector2i.ZERO]
	var oak := chunk.projection.mesh_groups[0] as SCENERY.ELDER_OAK
	check(oak.anchor.get_meta("source_kind") == "giant_tree" and oak._parts.size() == 4,
			"giant tree includes root skirt, trunk and both crown views")
	var center := Vector2(oak.anchor.global_position.x, oak.anchor.global_position.z) / WORLD.UNITS_PER_PIXEL
	var adjacent := SCENERY.ELDER_OAK.new()
	adjacent.mount(chunk,chunk.projection,{"kind":"giant_oak", "center":center + Vector2(800,0)},WORLD.UNITS_PER_PIXEL)
	var neighbor := adjacent.pieces[3].art
	var crown := oak.pieces[3].art
	var original := crown.material_override
	check(original == neighbor.material_override and crown.mesh == neighbor.mesh,"shared source material and geometry")
	var high_samples: Array[Vector3] = [oak.anchor.global_position]
	check(oak.pieces[3].blocks(oak.anchor.global_position+Vector3.UP*8.0,high_samples), "high view hits canopy")
	var clear_corner: Vector3 = oak.anchor.to_global(Vector3(-2.81,0,-2.60))
	high_samples = [clear_corner]
	check(not oak.pieces[3].blocks(clear_corner + Vector3.UP*8.0,high_samples), "transparent top corner does not block")
	field.player.position = center - Vector2(0, 320)
	check(field.lab_can_walk(field.player.position, 16.0) and not field.lab_can_walk(center, 16.0),
			"real walkable point behind solid trunk")
	world.update_view(0.0)
	chunk._process(0.02)
	check(oak.group_fade.coverage > 0.45 and oak.group_fade.coverage < 1.0, "smooth entry")
	chunk._process(0.2)
	for piece in oak.pieces:
		var part := piece.art
		check(is_equal_approx(part.material_override.get_shader_parameter("material_card_opacity"), 0.45),
				"shared translucent coverage " + piece.name)
		check(part.material_override.get_shader_parameter("albedo_texture") == piece.source.texture,
				"preserve artwork " + piece.name)
		check(part.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, "no duplicate shadow " + piece.name)
		check(piece.shadow.visible and piece.shadow.cast_shadow ==
				GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY, "independent shadow " + piece.name)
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
	check(crown.material_override == original and oak.pieces[3].shadow.visible and
			crown.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, "original surface and shadow restored")
	# Keep the legacy registered mesh test for non-oak landforms.
	var woods := ART.build(chunk,{"kind":"woods","bounds":Rect2(center+Vector2(800,500),Vector2(380,380))},
			WORLD.UNITS_PER_PIXEL,17)
	chunk.projection.register_mesh_group(woods,SCENERY.FADE_SURFACE)
	var grove = chunk.projection.mesh_groups.back()
	check(not grove._parts.is_empty(),"woodland has registered surfaces")
	grove.group_fade.update(true,0.2)
	for part in grove._parts:
		check(part.material_override.shader==SCENERY.FADE_SURFACE and part.get_node("StableShadow").visible,
				"woodland keeps compatible fading and shadow")
	grove.group_fade.update(false,0.5)
	for part in grove._parts:
		check(not part.get_node("StableShadow").visible and part.cast_shadow==GeometryInstance3D.SHADOW_CASTING_SETTING_ON,
				"woodland restores original shadow")
	var state: WeakRef = weakref(chunk.projection)
	field._retire_chunk(Vector2i.ZERO)
	field.queue_free()
	world.queue_free()
	await process_frame
	check(not is_instance_valid(chunk) and not state.get_ref(), "stream eviction releases group registry")
	print("WILDS TREE OCCLUSION %d/%d" % [checks - failures, checks])
	quit(1 if failures else 0)

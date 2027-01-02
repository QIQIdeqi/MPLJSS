extends RefCounted
## Shared by the menu and battle return. Inspect the actual scene, never
## prefetch progress or the time spent under the curtain.
const ASSEMBLY_STALL_MS := 60000

# The 3D village builds V2Collision under WalkBoundaries during setup.
# Before _ready, only the player collider and the collision parent exist.
static func has_layout(village: Node) -> bool:
	return village.get_node_or_null("Actors/Lilita/Feet") is CollisionShape2D \
			and village.get_node_or_null("WalkBoundaries") is StaticBody2D

static func assemble(village: Variant, tree: SceneTree) -> bool:
	if not is_instance_valid(village) or village.is_queued_for_deletion():
		return false
	if village.slice_village and not village.startup_complete:
		var completed_steps: int = village.village_assembly_steps
		village.assemble_village()
		var deadline := Time.get_ticks_msec() + ASSEMBLY_STALL_MS
		while is_instance_valid(village) and village.is_inside_tree() and not village.is_queued_for_deletion() \
				and village.startup_error.is_empty() and not village.startup_complete:
			if not tree.root.has_node("LoadingCover") or village.process_mode != Node.PROCESS_MODE_DISABLED or village.stage_active:
				return false
			# A slow renderer can take longer than a minute to finish all slices.
			# Renew only when this candidate finished actual construction work.
			var now := Time.get_ticks_msec()
			if village.village_assembly_steps != completed_steps:
				completed_steps = village.village_assembly_steps
				deadline = now + ASSEMBLY_STALL_MS
			elif now >= deadline:
				return false
			await tree.process_frame
	return ready(village)


static func ready(village) -> bool:
	if not is_instance_valid(village) or not village.is_inside_tree() \
			or village.is_queued_for_deletion() or not village.is_node_ready() \
			or village.combat or village.level_id != &"village_greyford" \
			or not village.startup_complete or not village.startup_error.is_empty():
		return false
	if not village.level_catalog or not village.story_plan or not village.profile_store \
			or village.profile_store.save != village.save or not village.village_layout \
			or not is_instance_valid(village.entry_select_ui) or not is_instance_valid(village.workbench_ui) \
			or not is_instance_valid(village.workbench_ui.skill_page) or not village.workbench_ui.skill_page.is_inside_tree() \
			or village.workbench_ui.skill_page.is_queued_for_deletion():
		return false
	var actor := village.get_node_or_null("Actors/Lilita") as CharacterBody2D
	var feet := village.get_node_or_null("Actors/Lilita/Feet") as CollisionShape2D
	var walls := village.get_node_or_null("WalkBoundaries/V2Collision") as StaticBody2D
	if not actor or actor != village.player or not feet or not feet.shape or feet.disabled \
			or not walls or walls.get_shape_owners().is_empty() or not (walls.collision_layer & actor.collision_mask):
		return false
	if not actor.position.is_finite() or not actor.position.is_equal_approx(village.spawn_position) \
			or not village.village_layout.is_in_walk_area(actor.position):
		return false
	if not is_instance_valid(village.village_view):
		return false
	var world = village.village_view.world_view
	if not is_instance_valid(world) or not world.is_inside_tree() or world.walker != actor \
			or not is_instance_valid(world.scenery) or not is_instance_valid(world.scenery.full_layout) \
			or not is_instance_valid(world.walker_card) or not world.walker_card.texture \
			or not is_instance_valid(world.camera) or not world.camera.is_inside_tree():
		return false
	return world.get_viewport().get_camera_3d() == world.camera and world.camera.global_transform.is_finite()

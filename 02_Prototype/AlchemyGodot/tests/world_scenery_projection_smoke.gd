extends SceneTree

const WORLD := preload("res://scripts/hd_battle_world.gd")
const AREAS := ["greyford_01", "trade_road_02", "manor_03", "pilgrimage_04", "capital_05"]
var checks := 0
var fails := 0


func _initialize() -> void:
	run.call_deferred()


func check(ok: bool, words: String) -> void:
	checks += 1
	if not ok:
		fails += 1
		push_error("FAIL " + words)


func run() -> void:
	if not OS.get_cmdline_user_args().has("--migration-test"):
		quit(2)
		return
	var village = load("res://scenes/levels/village_greyford.tscn").instantiate()
	root.add_child(village)
	await process_frame
	var scenery = village.village_view.world_view.scenery
	check(scenery.projected_scenery.objects.size() >= 200, "playable village bulk scenery is projected")
	var kinds: Dictionary = {}
	for piece in scenery.projected_scenery.objects:
		kinds[piece.profile] = true
		check(not piece.source.visible and piece.art.visible and piece.transform == piece.source.transform,
			"single visible depth surface, with original anchor: %s" % piece.source.name)
	for profile: StringName in [&"canopy", &"bush", &"plant", &"stone", &"flat"]:
		check(kinds.has(profile), "village includes projected profile " + profile)
	for id in ["FishingHut", "RiversideHouse", "EastHouse", "BankHouse"]:
		check(scenery.full_layout.has_node(id + "/PaintedFacets"), "authored building projection " + id)
	print("VILLAGE_SCENERY projected=", scenery.projected_scenery.objects.size(), " profiles=", kinds.keys())
	village.queue_free()
	await process_frame
	for area in AREAS:
		for suffix in ["", "_boss"]:
			var id: String = area + suffix
			var field = load("res://scenes/levels/" + id + ".tscn").instantiate()
			field.field_seed = 77
			root.add_child(field)
			await process_frame
			var world := WORLD.new()
			root.add_child(world)
			world.setup(field, null)
			var pieces := world.landscape.projected_scenery.objects
			# Backdrop-only extras use the same pipeline but are not gameplay props.
			var playable := pieces.filter(func(piece): return piece.occludes)
			check(not playable.is_empty(), id + " populates the shared depth renderer")
			check(playable.size() == field.props.size(), id + " maps every authored/generated active prop once")
			check(playable.all(func(piece):
				return not piece.source.visible and (piece.recipe.depth == 0.0 if piece.profile == &"flat" else piece.recipe.depth > 0.0)),
					id + " draws one surface per prop with the intended representation")
			print("STAGE_SCENERY ", id, " layout=", field.props.size(), " projected=", playable.size(),
					" total=", pieces.size())
			world.queue_free()
			field.queue_free()
			await process_frame
	print("WORLD SCENERY %d/%d checks pass" % [checks - fails, checks])
	quit(1 if fails else 0)

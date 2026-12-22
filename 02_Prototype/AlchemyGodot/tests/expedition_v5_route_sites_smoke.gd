extends SceneTree
## V0.2.18 geometry sample, with the real detached event planner and final mask.
## Pass -- --extended for another 50 seeds, rotating through the six regions.
const GEN := preload("res://scripts/expedition_rebuild/terrain_chunk_v5.gd")
const SPACE := preload("res://scripts/expedition_rebuild/grid_space.gd")
const EVENTS := preload("res://scripts/expedition_rebuild/events_v5.gd")
const C := preload("res://scripts/world_events/catalog.gd")
const REGIONS := [&"greyford_01", &"", &"trade_road_02", &"manor_03", &"pilgrimage_04", &"capital_05"]
const W := GEN.W
var ordinary := 0
var total := 0
var covered := 0
var priority := 0
var relocated := 0
var accepted := 0
var errors := 0
var seams := {}
var checked_restore := false


func _initialize() -> void:
	for region: StringName in REGIONS:
		for seed_ in range(26, 31):
			_survey(seed_, region)
	_report()
	_check(total == 270 and ordinary == 240, "matched original geometry cohort")
	_check(covered * 10 >= ordinary * 7, "70 percent of ordinary chunks have an accessible event near an opening")
	_check(priority > 0 and relocated > 0 and checked_restore, "both preferred pads and a seed-stable relocation exercised")
	if OS.get_cmdline_user_args().has("--extended"):
		for seed_ in range(31, 81):
			_survey(seed_, REGIONS[(seed_ - 31) % REGIONS.size()])
		_report()
		_check(covered * 10 >= ordinary * 7, "extended event coverage")
	print("ROUTE SITES ", "PASS" if not errors else "FAIL", " errors=", errors)
	quit(int(errors > 0))


func _report() -> void:
	print("ROUTE SITES chunks=", total, " ordinary=", ordinary, " valid events=", accepted,
		" near=", covered, " priority=", priority, " relocated=", relocated)


func _check(value: bool, label: String) -> void:
	if not value:
		errors += 1
		if errors <= 10:
			push_error(label)


func _survey(seed_: int, region: StringName) -> void:
	seams.clear()
	for y in range(-1, 2):
		for x in range(-1, 2):
			var key := Vector2i(x, y)
			var chunk := GEN.generate(seed_, key, false, region)
			total += 1
			if chunk.major_event:
				for event: Dictionary in chunk.sites:
					_check(not event.has("route_dir"), "major layouts do not participate")
				continue
			ordinary += 1
			var label := "%s %s %s " % [region, seed_, key]
			_check(chunk.sites.size() in [2, 3], label + "ordinary budget")
			var space := SPACE.new()
			space.setup(chunk)
			var planner := EVENTS.new()
			var spaces := {}
			spaces[key] = space
			planner._profile_geometry = {"spaces":spaces, "bounds":chunk.bounds.grow(-18.0), "span":GEN.SPAN,
				"reserved":chunk.combat_sites, "seed":seed_}
			planner.set_chunk_sites(key, chunk.sites)
			var sites: Array = planner._chunks[key]
			if C.POOLS.has(region):
				for site: Dictionary in sites:
					site.allowed = C.POOLS[region]
			planner._resolve_chunk_profiles(sites)
			var distances := _walk_distances(chunk)
			var found := false
			var selected := 0
			for site: Dictionary in sites:
				if site.kind < 0:
					_check(not site.has("route_dir"), label + "invalid priority site")
					continue
				accepted += 1
				var cell := space.point_cell(site.position)
				var dist := (distances[cell.x + W * cell.y] - .5) * GEN.CELL
				found = found or dist >= 480.0 and dist <= 900.0
				if not site.has("route_dir"):
					continue
				selected += 1
				priority += 1
				_check(site.route_distance >= 480 and site.route_distance <= 900 and dist >= 0.0, label + "distance")
				_check(site.radius >= 192 and space.clear_at(site.position, 192), label + "bypass clearance")
				_check(not site.spawn_packs.is_empty(), label + "spawn pack")
				for p: Vector2 in site.mechanisms:
					_check(chunk.bounds.grow(-32.0).has_point(p) and space.clear_at(p, 16), label + "objective")
				var edge: Dictionary = chunk.seams[site.route_dir]
				var delta: Vector2 = site.route_exit - edge.position
				_check(is_zero_approx(delta.dot(Vector2(site.route_dir))) and delta.length() < edge.width_cells * 12.0,
					label + "exit is on the contracted segment")
				_check(not seams.has(edge.token), label + "one owner for a shared edge")
				seams[edge.token] = true
				for gate: Vector2 in chunk.boss_candidates:
					_check(gate.distance_to(site.position) >= maxf(420, site.radius + 110), label + "boss reserve")
				if site.has("route_original"):
					relocated += 1
					if not checked_restore:
						_check_reload(chunk, region)
			covered += int(found)
			_check(selected <= 1, label + "one priority event")


func _check_reload(chunk: Dictionary, region: StringName) -> void:
	var old := GEN.generate(chunk.seed, chunk.key, false, region, false)
	var again := GEN.generate(chunk.seed, chunk.key, false, region)
	_check(again.sites == chunk.sites, "deterministic sites")
	_check(old.grid.open == chunk.grid.open and old.combat_sites == chunk.combat_sites
		and old.boss_candidates == chunk.boss_candidates, "terrain, packs and boss positions retained")
	_check(old.sites.size() == chunk.sites.size(), "unchanged quota")
	for i in old.sites.size():
		var original: Dictionary = old.sites[i]
		var now: Dictionary = chunk.sites[i]
		_check(not original.has("route_dir") and original.id == now.id, "legacy id and order")
		_check(now.get("route_original", now).position == original.position, "retained fallback")
	checked_restore = true


# Independent reachability measurement for ALL events, not just preferred ones.
# Keep a 3x3 footprint for the hero and start one cell in from open seams.
func _walk_distances(chunk: Dictionary) -> PackedByteArray:
	var floor_mask: PackedByteArray = chunk.grid.open
	var lengths := PackedByteArray()
	lengths.resize(W * W)
	var todo := PackedInt32Array()
	for d: Vector2i in GEN.CARDINAL:
		var edge: Dictionary = chunk.seams[d]
		var half := (int(edge.width_cells) >> 1) - 1
		for offset in range(-half, half + 1):
			var p: Vector2i = edge.cell - d + Vector2i(-d.y, d.x) * offset
			lengths[p.y * W + p.x] = 2
			todo.append(p.y * W + p.x)
	var cursor := 0
	while cursor < todo.size():
		var i := todo[cursor]
		cursor += 1
		if lengths[i] >= 38:
			break
		for step: int in [-1, 1, -W, W]:
			var k := i + step
			if lengths[k] or k < W or k >= W * (W - 1) or k % W == 0 or k % W == W - 1:
				continue
			if floor_mask[k] and floor_mask[k - 1] and floor_mask[k + 1] and floor_mask[k - W] and floor_mask[k + W] \
				and floor_mask[k - W - 1] and floor_mask[k - W + 1] and floor_mask[k + W - 1] and floor_mask[k + W + 1]:
				lengths[k] = lengths[i] + 1
				todo.append(k)
	return lengths

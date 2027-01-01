extends RefCounted

const CHART := preload("res://data/talents/star_chart.gd")
const ENABLED := CHART.ENABLED
const ROOT_ID := &"root"
const SEALED_ID := &"sealed"
const COMBAT := &"combat"
const WORKSHOP := &"workshop"
const VERSION := 1
const STATUS_READY := &"ready"
const STATUS_LOCKED := &"locked"
const STATUS_MAXED := &"maxed"
const STATUS_NO_GOLD := &"no_gold"
const STATUS_INVALID := &"invalid"
const STATUS_STALE := &"stale"
const STATUS_SAVE_FAILED := &"save_failed"
const STATUS_PURCHASED := &"purchased"
const ATTRIBUTE_NAMES := {"":"自由", "starfire":"星火", "tide":"潮汐", "crystal_core":"晶核", "aether":"以太"}
# Old branches required each preceding purchase. Freeze their original incremental prices for refunds.
const LEGACY_ROUTES := [
	[
		["combat_hp_1", [5]],
		["combat_move_1", [5]],
		["combat_specialization", [10, 15]],
		["combat_attack_1", [8]],
		["combat_hp_2", [8]],
		["combat_opening_pick", [15]],
		["combat_move_2", [12]],
		["combat_attack_2", [12]],
		["combat_reroll", [25, 30, 40]],
		["combat_hp_3", [16]],
		["combat_attack_3", [16]],
		["combat_skill_form", [35]],
	],
	[
		["workshop_pickup_1", [5]],
		["workshop_xp_1", [5]],
		["workshop_material_drop", [10]],
		["workshop_dodge_1", [8]],
		["workshop_pickup_2", [8]],
		["workshop_success_rate", [15]],
		["workshop_xp_2", [12]],
		["workshop_dodge_2", [12]],
		["workshop_input_capacity", [25, 30]],
		["workshop_pickup_3", [16]],
		["workshop_xp_3", [16]],
		["workshop_exchange", [35]],
	],
]
var _profile: ProfileStore
var neighbors := {}
var migration_status := ""

func _init(profile: ProfileStore) -> void:
	_profile = profile
	for id in CHART.NODES:
		neighbors[id] = []
	for edge: Array in CHART.LINKS:
		neighbors[edge[0]].append(edge[1])
		neighbors[edge[1]].append(edge[0])

func gold() -> int:
	return maxi(0, int(_profile.save.get_value("village", "coins", 0)))

func ordered_ids(route: StringName) -> Array[StringName]:
	var result: Array[StringName] = []
	for id in CHART.NODES:
		if CHART.NODES[id].route == route:
			result.append(StringName(id))
	return result

func _version() -> int:
	var value: Variant = _profile.save.get_value("talents", "star_version", 0)
	return value if value is int else -1

func migrate_in_village() -> bool:
	if not ENABLED:
		return true
	var version := _version()
	if version == VERSION:
		return true
	if version != 0:
		migration_status = "存档天赋版本不兼容。"
		return false
	var old: Variant = _profile.save.get_value("talents", "ranks", {})
	if not old is Dictionary:
		migration_status = "旧天赋记录无法核对，已保留原档。"
		return false
	var refund := 0
	var recognized := {}
	for route: Array in LEGACY_ROUTES:
		var connected := true
		for entry: Array in route:
			var value: Variant = old.get(entry[0], 0)
			connected = connected and value is int and value > 0
			if connected:
				var level := mini(value, entry[1].size())
				recognized[entry[0]] = level
				for i in level:
					refund += int(entry[1][i])
	if not old.is_empty() and not _archive_legacy():
		migration_status = "原档备份失败，可重新打开天赋台重试。"
		return false
	# The village can change its tree while a resumable expedition keeps its own snapshot.
	var receipt := {"old_ranks":old.duplicate(true), "verified":recognized, "refund":refund}
	if not old.is_empty():
		var pending := _profile.pending_star_return()
		if not pending.is_empty():
			receipt["run_id"] = pending.run_id
	var before := _profile.snapshot()
	_profile.save.set_value("talents", "migration_receipt", receipt)
	_profile.save.set_value("talents", "ranks", {})
	_profile.save.set_value("talents", "star_version", VERSION)
	_profile.save.set_value("village", "coins", gold() + refund)
	if not _profile.save_profile():
		_profile.restore(before)
		migration_status = "存档未写入，可重新打开天赋台重试。"
		return false
	migration_status = "旧天赋已重置，返还 %d 金。" % refund if not old.is_empty() else ""
	return true

func _archive_legacy() -> bool:
	var path := _profile.save_path
	if path.is_empty() or not FileAccess.file_exists(path):
		return true
	var source := ProjectSettings.globalize_path(path)
	var digest := FileAccess.get_sha256(source)
	if digest.is_empty():
		return false
	var backup := source + ".before_star_chart." + digest.left(16) + ".bak"
	if FileAccess.file_exists(backup):
		return FileAccess.get_sha256(backup) == digest
	return DirAccess.copy_absolute(source, backup) == OK and FileAccess.get_sha256(backup) == digest

func rank_snapshot() -> Dictionary:
	if not ENABLED:
		return {}
	var valid := {}
	if _version() != VERSION:
		return valid
	var saved: Variant = _profile.save.get_value("talents", "ranks", {})
	if not saved is Dictionary:
		return valid
	var frontier: Array = [String(ROOT_ID)]
	while not frontier.is_empty():
		var id: String = frontier.pop_back()
		for next: String in neighbors[id]:
			if next == ROOT_ID or valid.has(next):
				continue
			var rank: Variant = saved.get(next, 0)
			if rank is int and rank > 0:
				valid[next] = mini(rank, CHART.NODES[next].prices.size())
				frontier.append(next)
	return valid

func stat_counts() -> Dictionary:
	var counts := {"hp":0, "move":0, "attack":0, "pickup":0, "xp":0, "dodge":0}
	var ranks := rank_snapshot()
	for id in CHART.TABLE.by_trigger["stats"]:
		if ranks.has(id):
			counts[CHART.TABLE.by_id[id].effect] += 1
	return counts

func node_info(id: StringName) -> Dictionary:
	return _state(String(id), rank_snapshot())

func all_states() -> Dictionary:
	var ranks := rank_snapshot()
	var states := {}
	for id in CHART.NODES:
		states[id] = _state(id, ranks)
	return states

func _state(id: String, ranks: Dictionary) -> Dictionary:
	if not CHART.NODES.has(id):
		return {"title":"已撤下", "description":"", "status":STATUS_INVALID, "rank":0, "max_rank":0, "price":0, "route":"", "large":false}
	var node: Dictionary = CHART.NODES[id].duplicate()
	var rank := 1 if id == ROOT_ID else int(ranks.get(id, 0))
	var price := int(node.prices[rank]) if rank < node.prices.size() else 0
	var adjacent: bool = rank > 0 or neighbors[id].any(func(other): return other == ROOT_ID or ranks.has(other))
	var status := STATUS_READY
	if rank == node.prices.size():
		status = STATUS_MAXED
	elif not adjacent:
		status = STATUS_LOCKED
	elif gold() < price:
		status = STATUS_NO_GOLD
	node.merge({"rank":rank, "max_rank":node.prices.size(), "price":price, "status":status, "large":node.kind != "small"})
	return node

func cheapest_route(target: StringName) -> Dictionary:
	var ranks := rank_snapshot()
	var goal := String(target)
	if not CHART.NODES.has(goal) or goal == ROOT_ID or ranks.has(goal):
		return {}
	# A directed transition pays only the destination's first rank; every owned star is a source.
	var costs := {String(ROOT_ID):0}
	var steps := {String(ROOT_ID):0}
	var previous := {}
	var visited := {}
	for id in ranks:
		costs[id] = 0
		steps[id] = 0
	while true:
		var current := ""
		for id: String in CHART.NODES:
			if visited.has(id) or not costs.has(id):
				continue
			if current.is_empty() or costs[id] < costs[current] or (costs[id] == costs[current] and steps[id] < steps[current]):
				current = id
		if current.is_empty():
			return {}
		if current == goal:
			break
		visited[current] = true
		for next: String in neighbors[current]:
			if visited.has(next) or next == ROOT_ID or ranks.has(next):
				continue
			var cost := int(costs[current]) + int(CHART.NODES[next].prices[0])
			var length := int(steps[current]) + 1
			if cost < int(costs.get(next, 2147483647)) or (cost == costs[next] and length < steps[next]):
				costs[next] = cost
				steps[next] = length
				previous[next] = current
	var path: Array[String] = []
	var at := goal
	while previous.has(at):
		path.push_front(at)
		at = previous[at]
	return {"start":at, "path":path, "cost":costs[goal], "revision":int(_profile.save.get_value("talents","revision",0))}

func purchase(id: StringName, expected_rank: int) -> StringName:
	if not ENABLED:
		return STATUS_INVALID
	if _version() != VERSION:
		return STATUS_INVALID
	var ranks := rank_snapshot()
	var state := _state(String(id), ranks)
	if state.rank != expected_rank:
		return STATUS_STALE
	if state.status != STATUS_READY:
		return state.status
	ranks[String(id)] = expected_rank + 1
	return _commit(ranks, state.price)

func purchase_route(target: StringName, quote: Dictionary) -> StringName:
	if not ENABLED:
		return STATUS_INVALID
	if _version() != VERSION or quote.is_empty() or cheapest_route(target) != quote:
		return STATUS_STALE
	if quote.cost > gold():
		return STATUS_NO_GOLD
	var ranks := rank_snapshot()
	for id in quote.path:
		ranks[id] = 1
	return _commit(ranks, quote.cost)

func _commit(ranks: Dictionary, amount: int) -> StringName:
	var before := _profile.snapshot()
	_profile.save.set_value("talents", "ranks", ranks)
	_profile.save.set_value("talents", "revision", int(_profile.save.get_value("talents","revision",0)) + 1)
	_profile.save.set_value("village", "coins", gold() - amount)
	if not _profile.save_profile():
		_profile.restore(before)
		return STATUS_SAVE_FAILED
	return STATUS_PURCHASED

# Frozen legacy processing is available only while an older expedition still owns the old tree.
func workshop_processing_tier() -> int:
	if not ENABLED:
		return 0
	var old: Variant
	if _version() == 0:
		old = _profile.save.get_value("talents","ranks",{})
	elif _version() == VERSION:
		var receipt: Dictionary = _profile.save.get_value("talents","migration_receipt",{})
		var run_id: String = receipt.get("run_id", "")
		if run_id.is_empty() or _profile.pending_star_return().get("run_id", "") != run_id:
			return 0
		old = receipt.get("verified", {})
	else:
		return 0
	if not old is Dictionary:
		return 0
	var tier := 0
	for entry: Array in LEGACY_ROUTES[1]:
		var value: Variant = old.get(entry[0], 0)
		if not value is int or value < 1:
			break
		if entry[0] in ["workshop_success_rate", "workshop_input_capacity"]:
			tier += mini(value, entry[1].size())
	return tier

static func specialization_weight(rank: int) -> float:
	return [1.0, 2.0, 2.3][clampi(rank, 0, 2)]

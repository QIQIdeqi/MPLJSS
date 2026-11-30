extends RefCounted

const ROOT_ID := &"root"
const SEALED_ID := &"sealed"
const COMBAT := &"combat"
const WORKSHOP := &"workshop"

const STATUS_READY := &"ready"
const STATUS_LOCKED := &"locked"
const STATUS_MAXED := &"maxed"
const STATUS_NO_GOLD := &"no_gold"
const STATUS_INVALID := &"invalid"
const STATUS_STALE := &"stale"
const STATUS_SAVE_FAILED := &"save_failed"
const STATUS_PURCHASED := &"purchased"

const COMBAT_ROUTE := [
	{&"id": &"combat_hp_1", &"title": "生命值", &"prices": [5], &"description": "提高最大生命。"},
	{&"id": &"combat_move_1", &"title": "移动速度", &"prices": [5], &"description": "提高步行移速。"},
	{&"id": &"combat_specialization", &"title": "属性专精", &"prices": [10, 15], &"description": "出战前选择一种技能属性，提高本局该属性的新技能出现权重。"},
	{&"id": &"combat_attack_1", &"title": "攻击", &"prices": [8], &"description": "提高攻击。"},
	{&"id": &"combat_hp_2", &"title": "生命值", &"prices": [8], &"description": "提高最大生命。"},
	{&"id": &"combat_opening_pick", &"title": "起手预选", &"prices": [15], &"description": "出战前指定一个基础技能，首次三选一会展示该技能。"},
	{&"id": &"combat_move_2", &"title": "移动速度", &"prices": [12], &"description": "提高步行移速。"},
	{&"id": &"combat_attack_2", &"title": "攻击", &"prices": [12], &"description": "提高攻击。"},
	{&"id": &"combat_reroll", &"title": "技能刷新", &"prices": [25, 30, 40], &"description": "本局可刷新三选一候选。Ⅰ、Ⅱ、Ⅲ级分别提供 1、2、3 次机会。"},
	{&"id": &"combat_hp_3", &"title": "生命值", &"prices": [16], &"description": "提高最大生命。"},
	{&"id": &"combat_attack_3", &"title": "攻击", &"prices": [16], &"description": "提高攻击。"},
	{&"id": &"combat_skill_form", &"title": "满级定型", &"prices": [35], &"description": "每局可为一个达到五级的基础技能选择改造方向。"},
]
const WORKSHOP_ROUTE := [
	{&"id": &"workshop_pickup_1", &"title": "拾取范围", &"prices": [5], &"description": "扩大地面掉落物的拾取距离。"},
	{&"id": &"workshop_xp_1", &"title": "经验获取", &"prices": [5], &"description": "提高拾取经验球时获得的经验。"},
	{&"id": &"workshop_material_drop", &"title": "材料掉落提升", &"prices": [10], &"description": "提高出战时获得炼金材料的机会。"},
	{&"id": &"workshop_dodge_1", &"title": "闪避冷却", &"prices": [8], &"description": "缩短普通闪避冷却。"},
	{&"id": &"workshop_pickup_2", &"title": "拾取范围", &"prices": [8], &"description": "扩大地面掉落物的拾取距离。"},
	{&"id": &"workshop_success_rate", &"title": "添渣稳火", &"prices": [15], &"description": "解锁稳火。拉风箱时在第一段亮弧松开，消耗 1 份炉渣，成功率提高 15 个百分点。专方首试免渣。"},
	{&"id": &"workshop_xp_2", &"title": "经验获取", &"prices": [12], &"description": "提高拾取经验球时获得的经验。"},
	{&"id": &"workshop_dodge_2", &"title": "闪避冷却", &"prices": [12], &"description": "缩短普通闪避冷却。"},
	{&"id": &"workshop_input_capacity", &"title": "过压与封瓶", &"prices": [25, 30], &"description": "Ⅰ级解锁过压淬炼，在高压窗口松手，以成功率换取淬火。Ⅱ级解锁邪门封瓶，可选一枚正负印章，消耗两份材料做成歪货。"},
	{&"id": &"workshop_pickup_3", &"title": "拾取范围", &"prices": [16], &"description": "扩大地面掉落物的拾取距离。"},
	{&"id": &"workshop_xp_3", &"title": "经验获取", &"prices": [16], &"description": "提高拾取经验球时获得的经验。"},
	{&"id": &"workshop_exchange", &"title": "材料置换", &"prices": [35], &"description": "在工房用富余材料换取所需的常用材料。"},
]

var _profile: ProfileStore
var _nodes: Dictionary[StringName, Dictionary] = {}


func _init(profile: ProfileStore) -> void:
	_profile = profile
	for route: StringName in [COMBAT, WORKSHOP]:
		var parent := ROOT_ID
		var nodes := COMBAT_ROUTE if route == COMBAT else WORKSHOP_ROUTE
		for index in nodes.size():
			var node: Dictionary = nodes[index].duplicate()
			node.route = route
			node.parent = parent
			node.large = index % 3 == 2
			_nodes[node.id] = node
			parent = node.id


func ordered_ids(route: StringName) -> Array[StringName]:
	var ids: Array[StringName] = []
	for id in _nodes:
		if _nodes[id].route == route:
			ids.append(id)
	return ids


func gold() -> int:
	return maxi(0, int(_profile.save.get_value("village", "coins", 0)))


func workshop_processing_tier() -> int:
	var ranks := _valid_ranks()
	return int(ranks.get("workshop_success_rate", 0)) + int(ranks.get("workshop_input_capacity", 0))


func node_info(id: StringName) -> Dictionary:
	if id == ROOT_ID:
		return {"title": "阵心", "route": &"", "large": true, "parent": &"",
			"description": "出战与工房的共同起点。", "rank": 1, "max_rank": 1,
			"price": 0, "status": STATUS_MAXED}
	if not _nodes.has(id):
		return {"title": "未开放路线", "route": &"", "large": true, "parent": &"",
			"description": "暂未开放。", "rank": 0, "max_rank": 0,
			"price": 0, "status": STATUS_INVALID}
	return _node_state(id, _valid_ranks())


func purchase(id: StringName, expected_rank: int) -> StringName:
	if not _nodes.has(id):
		return STATUS_INVALID
	var ranks := _valid_ranks()
	var state := _node_state(id, ranks)
	if state.rank != expected_rank:
		return STATUS_STALE
	if state.status != STATUS_READY:
		return state.status
	var before := _profile.snapshot()
	ranks[String(id)] = expected_rank + 1
	_profile.save.set_value("village", "coins", gold() - int(state.price))
	_profile.save.set_value("talents", "ranks", ranks)
	if not _profile.save_profile():
		_profile.restore(before)
		return STATUS_SAVE_FAILED
	return STATUS_PURCHASED


func _valid_ranks() -> Dictionary:
	var saved: Variant = _profile.save.get_value("talents", "ranks", {})
	var verified := {}
	if not saved is Dictionary:
		return verified
	# 按阵心向外的顺序核对，避免旧档或异常档跳过前置。
	for id in _nodes:
		var node := _nodes[id]
		if node.parent != ROOT_ID and not verified.has(String(node.parent)):
			continue
		var rank: Variant = saved.get(String(id), saved.get(id, 0))
		if rank is int and rank > 0:
			verified[String(id)] = mini(rank, node.prices.size())
	return verified


func _node_state(id: StringName, ranks: Dictionary) -> Dictionary:
	var node := _nodes[id]
	var prices: Array = node.prices
	var rank: int = ranks.get(String(id), 0)
	var price: int = prices[rank] if rank < prices.size() else 0
	var next_status := STATUS_READY
	if rank == prices.size():
		next_status = STATUS_MAXED
	elif node.parent != ROOT_ID and not ranks.has(String(node.parent)):
		next_status = STATUS_LOCKED
	elif gold() < price:
		next_status = STATUS_NO_GOLD
	return {"title": node.title, "route": node.route, "large": node.large, "parent": node.parent,
		"description": node.description, "rank": rank, "max_rank": prices.size(),
		"price": price, "status": next_status}

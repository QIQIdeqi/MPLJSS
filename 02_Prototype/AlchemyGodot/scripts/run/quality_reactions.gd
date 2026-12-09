extends RefCounted

const CATALOG := preload("res://scripts/skills/quality_skill_catalog.gd")
const DEFINITIONS := {
	"solo": ["独炼", 2],
	"pair": ["同质共鸣", 8],
	"ladder": ["三质递进", 20],
	"four": ["四系共鸣", 26],
	"family": ["同系反应", 32],
}

static func candidates(ids: Array) -> Array[Dictionary]:
	var valid: Array[String] = []
	for raw_id in ids:
		var id := String(raw_id)
		if not valid.has(id) and CATALOG.recipe_index(id) > 0:
			valid.append(id)
		if valid.size() == 5:
			break
	var groups: Array[Dictionary] = []
	for mask in range(1, 1 << valid.size()):
		var members: Array[String] = []
		var families := {}
		var qualities := {}
		var order := 0
		for index in valid.size():
			if mask & (1 << index):
				var id := valid[index]
				members.append(id)
				families[CATALOG.family(id)] = true
				qualities[CATALOG.quality(id)] = true
				order = order * 6 + index + 1
		var kind := _kind(members.size(), families.size(), qualities.size())
		if not kind.is_empty():
			groups.append({"kind":kind, "label":DEFINITIONS[kind][0], "members":members, "base":DEFINITIONS[kind][1], "order":order})
	groups.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return a.base > b.base if a.base != b.base else a.order < b.order)
	return groups

static func _kind(count: int, families: int, qualities: int) -> String:
	match count:
		1: return "solo"
		2 when families == 2 and qualities == 1: return "pair"
		3 when families == 1 and qualities == 3: return "ladder"
		4 when families == 4 and qualities == 1: return "four"
		5 when families == 1: return "family"
	return ""

# Candidates are already ordered by base and slot priority. Keep the first tie.
static func choose(groups: Array, contributions: Dictionary) -> Dictionary:
	var best := {}
	var highest := -1
	for group: Dictionary in groups:
		var power := int(group.base)
		for id in group.members:
			power += maxi(0, int(contributions.get(id, 0)))
		if power > highest:
			highest = power
			best = {"kind":group.kind, "label":group.label, "members":group.members.duplicate(), "power":power}
	return best

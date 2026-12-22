extends Resource
## Shared authoring format. Keep only values in the .tres; index once on load.
@export var parameters: Dictionary = {}
@export var rows: Array[Dictionary] = []

var by_id: Dictionary = {}
var by_trigger: Dictionary = {}
var by_effect: Dictionary = {}
var by_tag: Dictionary = {}
var _indexed := false


func validate() -> PackedStringArray:
	var issues := PackedStringArray()
	var seen := {}
	for i in rows.size():
		var row := rows[i]
		var id := str(row.get("id", ""))
		if id.is_empty() or seen.has(id):
			issues.append("row %d invalid or duplicate id %s" % [i, id])
		seen[id] = true
		if not row.get("effect") is String or row.effect.is_empty():
			issues.append("%s missing effect" % id)
		for key in ["trigger", "tag"]:
			if not row.get(key) is Array or row[key].is_empty():
				issues.append("%s missing %s" % [id, key])
				continue
			var used := {}
			for item in row[key]:
				if not item is String or item.is_empty() or used.has(item):
					issues.append("%s invalid %s" % [id, key])
				used[item] = true
		if row.has("values") and not row["values"] is Dictionary:
			issues.append("%s invalid values" % id)
	return issues


func compile_index() -> bool:
	if _indexed:
		return true
	var issues := validate()
	if not issues.is_empty():
		push_error("%s: %s" % [resource_path, ", ".join(issues)])
		return false
	for row in rows:
		by_id[row.id] = row
		by_effect.get_or_add(row.effect, []).append(row.id)
		for event in row.trigger:
			by_trigger.get_or_add(event, []).append(row.id)
		for tag in row.tag:
			by_tag.get_or_add(tag, []).append(row.id)
	_indexed = true
	return true


## Build the execution lists when a loadout changes, not on each hit.
## The table defines trigger order independently of socket order.
func bind_events(equipped: Dictionary) -> Dictionary:
	var bound := {}
	if equipped.is_empty() or not compile_index():
		return bound
	for event in by_trigger:
		for id in by_trigger[event]:
			if equipped.has(id):
				bound.get_or_add(event, []).append(id)
	return bound

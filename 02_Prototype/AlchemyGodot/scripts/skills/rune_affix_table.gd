extends "res://scripts/skills/combat_affix_table.gd"

@export var no_damage: Array = []
@export var priority_percent: Array = []
@export var pair_hints: Dictionary = {}
@export var host_pair_hints: Dictionary = {}
@export var routes: Dictionary = {}


func validate() -> PackedStringArray:
	var issues := super.validate()
	var order := {}
	var priority := {}
	var previous := 0
	for chance in priority_percent:
		if not chance is int or chance < previous or chance > 100:
			issues.append("invalid priority chance")
			continue
		previous = chance
	if priority_percent.size() != 3 or previous != 100:
		issues.append("third priority roll must be guaranteed")
	for row in rows:
		var id := str(row.get("id", ""))
		var index = row.get("pool_slot")
		if not index is int or index < 0 or order.has(index):
			issues.append("%s invalid pool slot" % id)
		else:
			order[index] = true
		if not row.get("weight") is int or row.weight <= 0:
			issues.append("%s invalid draft weight" % id)
		if row.get("tag") is Array:
			var tags: Array = row.tag
			if ("general" in tags) == ("special" in tags):
				issues.append("%s needs exactly one eligibility class" % id)
			if "special" in tags and "damage_only" not in tags and (not row.get("hosts") is Array or row.hosts.is_empty()):
				issues.append("%s missing skill whitelist" % id)
			if "priority" in tags:
				var place = row.get("priority_order")
				if not place is int or place < 0 or priority.has(place):
					issues.append("%s invalid priority order" % id)
				else:
					priority[place] = true
		if not row.get("name") is String or row.name.is_empty() or not row.get("description") is String or row.description.is_empty() \
				or not row.get("tiers") is Array or row.tiers.size() != 3:
			issues.append("%s invalid display fields" % id)
		for host in row.get("host_text",{}):
			var lines = row.host_text[host]
			if host not in row.get("hosts",[]) or not lines is Array or lines.size()!=4 or lines.any(func(v): return not v is String or v.is_empty()):
				issues.append("%s invalid host text for %s" % [id,host])
		if not row.get("values") is Dictionary or row["values"].is_empty():
			issues.append("%s missing parameters" % id)
			continue
		if row.get("effect") == "add_stat" and not row["values"].has("bonus"):
			issues.append("%s missing stat bonus" % id)
		if row.get("trigger") is Array and "solo" in row.trigger and not row["values"].has_all(["solo_ratio", "solo_every"]):
			issues.append("%s missing solo parameters" % id)
		for key in row["values"]:
			var ranks = row["values"][key]
			if not ranks is Array or ranks.size() != 3:
				issues.append("%s invalid level count for %s" % [id, key])
				continue
			for value in ranks:
				if (not value is int and not value is float) or not is_finite(float(value)):
					issues.append("%s invalid level value for %s" % [id, key])
	for place in priority.size():
		if not priority.has(place):
			issues.append("missing priority order %d" % place)
	return issues

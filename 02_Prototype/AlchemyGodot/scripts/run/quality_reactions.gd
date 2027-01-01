extends RefCounted

const CATALOG := preload("res://scripts/skills/quality_skill_catalog.gd")
const SHAPES := ["5","41","32","311","221","2111"]
const STYLES := {"5":"全屏爆发","41":"属性强化","32":"两段接力","311":"移动领域","221":"定向合击","2111":"随机融合"}
static var TABLE := preload("res://data/skills/resonance_affixes.tres")
static var BLENDS := {}

static func _static_init() -> void:
	if not TABLE.compile_index():
		return
	for id in TABLE.by_trigger["blend_slot"]:
		var row: Dictionary = TABLE.by_id[id]
		BLENDS.get_or_add(row.family, {})[row.accent] = [row["values"].title, row["values"].description]

const FORM_LABELS := {
	"point":"点压","area":"落区","line":"直线","sweep":"横扫",
	"chain":"连线","self":"护身","path":"沿移动方向",
}
static func effect_for(recipe: Dictionary) -> String:
	if recipe.is_empty():
		return ""
	var id: String = recipe.get("kind", "")
	if id.is_empty():
		id = str(recipe.get("family", "")) + "_" + str(recipe.get("shape", ""))
	return TABLE.by_id[id].effect if TABLE.by_id.has(id) else ""


static func form(host: String) -> String:
	if not CATALOG.known(host):
		return ""
	if CATALOG.base_id(host)=="sk_soul_thread": return "chain"
	var shape: String = CATALOG.TABLE.by_id[CATALOG.action_id(host)].effect
	match shape:
		"projectile": return "path" if CATALOG.base_id(host)=="sk_rolling_stone" else "point"
		"zone": return "area"
		"heal": return "self"
	return shape

static func blend_title(family: String, accent: String) -> String:
	return BLENDS[family][accent][0] if BLENDS.has(family) and BLENDS[family].has(accent) else ""

const STAT_LABELS := {
	"damage":"伤害","heal":"治疗量","control":"控制时间","push":"推拉距离","dash":"闪避距离",
	"absorb":"单层吸收量","speed":"移速加成","vulnerability":"易伤幅度",
	"area":"作用范围","range":"作用距离","duration":"有效时间",
}

static func stat_field(host: String, solid: bool) -> String:
	var row: Dictionary = CATALOG.TABLE.by_id.get(CATALOG.action_id(host), {})
	var key: String = row.get("solid" if solid else "primary", "")
	if solid and row.get("primary") in ["shield","movement","heal"]:
		return "duration" if CATALOG.number(host) != 181 else "heal"
	return {"shield":"absorb","movement":"speed"}.get(key,key)

static func preview(ids: Array) -> Dictionary:
	if ids.size() != 5:
		return {}
	var groups := {}
	var members: Array[String] = []
	var budget := float(TABLE.parameters.budget)
	for raw_id in ids:
		var id := str(raw_id)
		var family := CATALOG.family(id)
		if family.is_empty() or CATALOG.in_roster(members,id):
			return {}
		members.append(id)
		if not groups.has(family):
			groups[family] = []
		groups[family].append(id)
	var counts: Array[int] = []
	for group: Array in groups.values():
		counts.append(group.size())
	counts.sort()
	counts.reverse()
	var shape := ""
	for count in counts:
		shape += str(count)
	# Only tied majorities use slot order. A singleton in front cannot lead.
	var lead := ""
	for id in members:
		var family := CATALOG.family(id)
		if groups[family].size() == counts[0]:
			lead = family
			break
	var kind := "%s_%s" % [lead,shape]
	var rule: Dictionary = TABLE.by_id[kind]
	var result := {"shape":shape, "kind":kind, "family":lead, "members":members, "groups":groups,
		"budget":budget,"label":rule["values"].title,"description":rule["values"].description}
	result.details = details(result)
	return result

static func _names(ids: Array) -> String:
	var names := PackedStringArray()
	for id in ids:
		names.append(CATALOG.title(id))
	return "、".join(names)

static func _members_of_size(recipe: Dictionary, count: int) -> Array:
	var found := []
	for id in recipe.members:
		if recipe.groups[CATALOG.family(id)].size() == count:
			found.append(id)
	return found

static func ratio(recipe: Dictionary) -> String:
	var digits := PackedStringArray()
	for digit in String(recipe.shape):
		digits.append(digit)
	return "+".join(digits)

# Small enough for the bottle tooltip and the before/after catalyst comparison.
static func role(recipe: Dictionary) -> String:
	match recipe.shape:
		"5": return "命中屏内可受击的敌人"
		"41": return "重点强化 · "+_names(_members_of_size(recipe,1))
		"32": return _names(_members_of_size(recipe,2))+"接力收招"
		"311": return _names(_members_of_size(recipe,1))+"交替引导"
		"221":
			var leader: String = _members_of_size(recipe,1)[0]
			return "%s带队 · %s" % [CATALOG.title(leader), FORM_LABELS[form(leader)]]
		"2111":
			var accent := str(recipe.get("accent",""))
			var title := blend_title(recipe.family,accent)
			if title.is_empty():
				return "三种副剂随机轮换，每三轮各用一次"
			var line := "%s副剂 · %s" % [CATALOG.FAMILY_NAMES[accent],title]
			var extra := str(recipe.get("extra",""))
			if recipe.get("strong",false) and not blend_title(recipe.family,extra).is_empty():
				line += "\n借用%s · %s" % [CATALOG.FAMILY_NAMES[extra],blend_title(recipe.family,extra)]
			return line
	return ""

static func boost_text(recipe: Dictionary) -> String:
	match recipe.shape:
		"5": return "全屏主伤提高约 33%"
		"41":
			match recipe.family:
				"tide": return "同系四招冷却推进加快 37.5%"
				"aether": return "同系四招每次各回 3% 生命"
				_: return "同系四招增幅升至 30%"
		"32": return "追加一轮威力为原来 2/3 的接力"
		"311": return "领域扩到 3.75 格，反应更强"
		"221": return "最后追加一次 2/3 威力的合击"
		"2111": return "借下剂 1/3 效果，控制不叠加"
	return ""

static func summary(recipe: Dictionary) -> String:
	var lines := PackedStringArray([recipe.description,role(recipe)])
	var accent := str(recipe.get("accent",""))
	if recipe.shape == "2111" and not blend_title(recipe.family,accent).is_empty():
		lines.append(BLENDS[recipe.family][accent][1])
	if recipe.get("strong",false):
		lines.append("强效 · "+boost_text(recipe))
	return "\n".join(lines)

static func details(recipe: Dictionary) -> String:
	var lines := PackedStringArray()
	var same: Array = recipe.groups[recipe.family]
	match recipe.shape:
		"5": lines.append("全屏爆发 · "+_names(same))
		"41":
			var high := bool(recipe.get("strong",false))
			for family in recipe.groups:
				var members: Array = recipe.groups[family]
				var single := members.size() == 1
				var tag := "单招" if single else "四招"
				match recipe.family:
					"tide":
						var value := "50%" if single else ("37.5%" if high else "25%")
						lines.append(tag+"冷却推进 +"+value+"　"+_names(members))
					"aether":
						var value := "4%" if single else ("3%" if high else "2%")
						lines.append(tag+"每次回复 "+value+" 生命　"+_names(members))
					_:
						var stats := PackedStringArray()
						for id in members:
							stats.append("%s（%s）" % [CATALOG.title(id),STAT_LABELS[stat_field(id,recipe.family=="crystal")]])
						var value := "40%" if single else ("30%" if high else "20%")
						lines.append(tag+" +"+value+"　"+"、".join(stats))
		"32":
			lines.append("起手 · "+_names(same))
			lines.append("两轮接力，起手后 0.75 秒收招")
		"311":
			lines.append("领域 · "+_names(same))
			lines.append("药滴绕身，每 2 秒触发一次，共 4 次")
		"221":
			for family in recipe.groups:
				if recipe.groups[family].size()==2:
					lines.append(("主队" if family==recipe.family else "副队")+" · "+_names(recipe.groups[family]))
			lines.append("两队同时合击，每 4 秒一次，共 2 次")
		"2111":
			lines.append("主剂 · "+_names(same))
			var options := PackedStringArray()
			for key in BLENDS[recipe.family]:
				options.append(CATALOG.FAMILY_NAMES[key]+"·"+blend_title(recipe.family,key))
			lines.append("副剂轮换　"+"、".join(options))
	return "；".join(lines)

static func full_text(recipe: Dictionary) -> String:
	var text := summary(recipe)+"\n"+details(recipe).replace("；","\n")
	if not recipe.get("strong",false):
		text += "\n强效时 · "+boost_text(recipe)
	return text

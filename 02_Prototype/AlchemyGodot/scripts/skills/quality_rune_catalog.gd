extends RefCounted

const CHART := preload("res://scripts/skills/quality_skill_catalog.gd")
static var TABLE := preload("res://data/skills/rune_affixes.tres")
const SOCKET_COUNT := 3
const TEN_BOLT_SOCKET_COUNT := 10
const EMPTY_INDEX := {}
const EMPTY_LIST := []

# Retain the public UI and draft interfaces. Each is a projection of the
# same resource, never a second set of balancing data.
static var _host_text := {}
static var GENERAL := []
static var SPECIAL := []
static var ALL_RUNES := []
static var NAMES := {}
static var STAT_BONUSES := {}
static var DESCRIPTIONS := {}
static var WHITELIST := {}
static var TIERS := {}
static var PAIR_HINTS: Dictionary = TABLE.pair_hints
static var ROUTES := {}
static var NO_DAMAGE := []
static var PRIORITY_PERCENT: Array = TABLE.priority_percent
static var PRIORITY_RUNES := []
static var FREQUENT_RUNES := []
static var REGULAR_RUNES := []
static var SHAPE_RUNES := []
static var PLAY_RUNES := []
static var _compatible := {}
static var _parameters := {}
static var _weight := {}


static func _static_init() -> void:
	# Hosts in the data are recipe families. Explicit variants (e.g. the healing pool)
	# opt in separately. Compile once, before binding any casts or drafting offers.
	var hosts: Array = CHART.ids() + ["magic_bolt"]
	var groups := {}
	for host: String in hosts:
		var base := host if host == "magic_bolt" else CHART.base_id(host)
		groups.get_or_add(base, []).append(host)
		if base in TABLE.no_damage:
			NO_DAMAGE.append(host)
		ROUTES[host] = TABLE.routes.get(host, TABLE.routes.get(base, []))
	# Expand the damage class once as a real whitelist too. Practice tools
	# enumerating compatible owners must see the same list as the draft.
	var attacks := hosts.filter(func(host): return host not in NO_DAMAGE)
	for row in TABLE.rows:
		var damage_only: bool = "damage_only" in row.tag
		if not damage_only and not row.has("hosts"):
			continue
		var expanded := attacks.duplicate() if damage_only else []
		for recipe in row.get("hosts", []):
			if groups.has(recipe) and not row.get("exact_hosts",false):
				expanded.append_array(groups[recipe])
			elif recipe in hosts:
				expanded.append(recipe)
			else:
				push_error("Unknown rune host %s for %s" % [recipe, row.id])
		for host in row.get("except", []):
			expanded.erase(host)
		row.hosts = expanded
	if not TABLE.compile_index():
		return
	assert(TABLE.by_id.size() == TABLE.rows.size(), "rune index %d/%d" % [TABLE.by_id.size(), TABLE.rows.size()])
	# A retired slot stays vacant in the resource. Keep pool IDs compact for
	# iteration without renumbering any surviving affix.
	var draft_order := TABLE.rows.duplicate()
	draft_order.sort_custom(func(a,b): return a.pool_slot < b.pool_slot)
	for row: Dictionary in draft_order:
		ALL_RUNES.append(row.id)
	PRIORITY_RUNES.resize(TABLE.by_tag.get("priority", EMPTY_LIST).size())
	for row: Dictionary in TABLE.rows:
		var id: String = row.id
		NAMES[id] = row.name
		DESCRIPTIONS[id] = row.description
		TIERS[id] = row.tiers
		if row.has("host_text"): _host_text[id] = row.host_text
		_parameters[id] = row["values"]
		_weight[id] = row.weight
		if row.has("hosts"):
			WHITELIST[id] = row.hosts
		if row.effect == "add_stat":
			STAT_BONUSES[id] = row["values"].bonus
		if "priority" in row.tag:
			PRIORITY_RUNES[row.priority_order] = id
		elif row.weight == 125:
			FREQUENT_RUNES.append(id)
		elif row.weight == 110:
			REGULAR_RUNES.append(id)
	# Pool order is part of deterministic drafts, and differs from proc order.
	for id in ALL_RUNES:
		var tags: Array = TABLE.by_id[id].tag
		if "general" in tags:
			GENERAL.append(id)
		else:
			SPECIAL.append(id)
		if "shape" in tags:
			SHAPE_RUNES.append(id)
		if "play" in tags:
			PLAY_RUNES.append(id)
	for host in hosts:
		var allowed := {}
		for id in ALL_RUNES:
			var row: Dictionary = TABLE.by_id[id]
			# A native trait can also duplicate a general rune's effect.
			if host in row.get("except", EMPTY_LIST):
				continue
			var tags: Array = row.tag
			if "general" in tags or host in WHITELIST.get(id, EMPTY_LIST):
				allowed[id] = true
		_compatible[host] = allowed
	for index in [NAMES, DESCRIPTIONS, TIERS, WHITELIST, STAT_BONUSES, _weight, _parameters,
			GENERAL, SPECIAL, ALL_RUNES, PRIORITY_RUNES, FREQUENT_RUNES, REGULAR_RUNES,
			SHAPE_RUNES, PLAY_RUNES, PAIR_HINTS, ROUTES, NO_DAMAGE, PRIORITY_PERCENT]:
		index.make_read_only()


static func param(id: String, key: String, level: int, absent := 0.0) -> float:
	if level < 1 or level > 3:
		return absent
	return float(_parameters[id][key][level - 1])


static func chain_limit(level: int) -> int:
	return int(param("kill_chain", "count", mini(level, 3), 1.0))


static func stat_bonus(rune: String, level: int) -> float:
	if level < 1 or level > 3 or not STAT_BONUSES.has(rune):
		return 0.0
	return float(STAT_BONUSES[rune][level - 1])


static func supports(host: String, rune: String) -> bool:
	return _compatible.get(CHART.action_id(host), EMPTY_INDEX).has(rune)


static func host_name(host: String) -> String:
	if host == "magic_bolt":
		return "魔法弹"
	return CHART.title(host)

static func socket_count(host: String, ten_bolt_slots: bool) -> int:
	if host == "magic_bolt":
		return TEN_BOLT_SOCKET_COUNT if ten_bolt_slots else 0
	return SOCKET_COUNT

static func supported_slots(host: String, rune: String, ten_bolt_slots: bool) -> Array:
	if not supports(host,rune):
		return []
	return range(socket_count(host,ten_bolt_slots))

static func recommendations(host: String) -> Array:
	return ROUTES.get(CHART.action_id(host), []).duplicate(true)

static func pair_hint(a: String, b: String, host := "") -> String:
	var key := a + "+" + b if a < b else b + "+" + a
	host = CHART.action_id(host)
	if TABLE.host_pair_hints.has(host) and TABLE.host_pair_hints[host].has(key):
		return TABLE.host_pair_hints[host][key]
	return str(PAIR_HINTS.get(key,""))

static func description_for(rune: String, host := "") -> String:
	host = CHART.action_id(host)
	if _host_text.has(rune) and _host_text[rune].has(host):
		return _host_text[rune][host][0]
	return DESCRIPTIONS.get(rune,"")

static func tier_hint(rune: String, level: int, host := "") -> String:
	host = CHART.action_id(host)
	if _host_text.has(rune) and _host_text[rune].has(host):
		return _host_text[rune][host][clampi(level,1,3)]
	if not TIERS.has(rune):
		return ""
	return str(TIERS[rune][clampi(level-1,0,2)])

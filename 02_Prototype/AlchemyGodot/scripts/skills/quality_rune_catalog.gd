extends RefCounted

const CHART := preload("res://scripts/skills/quality_skill_catalog.gd")
static var TABLE := preload("res://data/skills/rune_affixes.tres")
const SOCKET_COUNT := 3
const TEN_BOLT_SOCKET_COUNT := 10
const NEW := CHART.NEW_IDS
const EMPTY_INDEX := {}
const EMPTY_LIST := []

# Retain the public UI and draft interfaces. Each is a projection of the
# same resource, never a second set of balancing data.
static var GENERAL := []
static var SPECIAL := []
static var ALL_RUNES := []
static var NAMES := {}
static var STAT_BONUSES := {}
static var DESCRIPTIONS := {}
static var WHITELIST := {}
static var TIERS := {}
static var PAIR_HINTS: Dictionary = TABLE.pair_hints
static var ROUTES: Dictionary = TABLE.routes
static var NO_DAMAGE: Array = TABLE.no_damage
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
	if not TABLE.compile_index():
		return
	assert(TABLE.by_id.size() == TABLE.rows.size(), "rune index %d/%d" % [TABLE.by_id.size(), TABLE.rows.size()])
	ALL_RUNES.resize(TABLE.rows.size())
	PRIORITY_RUNES.resize(TABLE.by_tag.get("priority", EMPTY_LIST).size())
	for row: Dictionary in TABLE.rows:
		var id: String = row.id
		ALL_RUNES[row.pool_slot] = id
		NAMES[id] = row.name
		DESCRIPTIONS[id] = row.description
		TIERS[id] = row.tiers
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
	for host in CHART.SKILLS.keys() + ["magic_bolt"]:
		var allowed := {}
		for id in ALL_RUNES:
			var tags: Array = TABLE.by_id[id].tag
			if "general" in tags or ("damage_only" in tags and host not in NO_DAMAGE) or host in WHITELIST.get(id, EMPTY_LIST):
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
	return _compatible.get(host, EMPTY_INDEX).has(rune)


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
	return ROUTES.get(host, []).duplicate(true)

static func pair_hint(a: String, b: String) -> String:
	return str(PAIR_HINTS.get(a + "+" + b if a < b else b + "+" + a, ""))

static func tier_hint(rune: String, level: int) -> String:
	if not TIERS.has(rune):
		return ""
	return str(TIERS[rune][clampi(level-1,0,2)])

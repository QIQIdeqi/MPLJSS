extends RefCounted

# Keep retired slots vacant. The other recipe costs, quality, icons and stat indices must not shift.
const RETIRED_LAMP := "sk_sulfur_wick_lamp"
const RETIRED_WEIR := "sk_drip_weir"
const RETIRED_BLADE := "sk_obsidian_blade"
const RETIRED_WAX := "sk_effigy_wax"
static var TABLE := preload("res://data/skills/skill_affixes.tres")
static var SKILLS := {}
static var TUNING := {}

static func _static_init() -> void:
	if not TABLE.compile_index():
		return
	for row: Dictionary in TABLE.rows:
		SKILLS[row.id] = [row.title, row.family, row.slot]
		TUNING[row.id] = row["values"]

const FAMILY_NAMES := {"star":"星火", "tide":"潮汐", "crystal":"晶核", "aether":"以太"}
const COLORS := {"star":Color("#ed884e"), "tide":Color("#56bbaa"), "crystal":Color("#90adce"), "aether":Color("#b494d4")}

static func ids() -> Array:
	return SKILLS.keys()

static func family(id: String) -> String:
	return SKILLS[id][1] if SKILLS.has(id) else ""

static func recipe_index(id: String) -> int:
	return SKILLS[id][2] if SKILLS.has(id) else 0

static func title(id: String) -> String:
	return SKILLS[id][0] if SKILLS.has(id) else ""

static func quality(id: String) -> String:
	return TABLE.by_id[id].quality if SKILLS.has(id) else ""

static func budget(id: String) -> float:
	return 18.0 + 2.0 * recipe_index(id) if SKILLS.has(id) else 0.0

const MAGIC_BOLT_DESCRIPTION := "自动攻击最近的敌人。不带技能时，魔法弹能装 %d 枚符文。"

const NEW_IDS := ["sk_roasting_sieve", "sk_siphon_tube", "sk_quartz_reed", "sk_calcite_anvil", "sk_pulse_bandage", "sk_dual_chamber_needle"]

static func definition(id: String, legacy: Dictionary = {}) -> Dictionary:
	if not SKILLS.has(id):
		return {}
	var row := legacy.duplicate(true)
	row.merge(TUNING[id], true)
	row.id = id
	row.name = title(id)
	row.quality = quality(id)
	row.attribute = FAMILY_NAMES[family(id)]
	row.color = COLORS[family(id)]
	row.cooldowns = TABLE.by_id[id].cooldown
	row.power = 1.0
	return row

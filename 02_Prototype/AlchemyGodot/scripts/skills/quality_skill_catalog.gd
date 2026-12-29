extends RefCounted

# Retired IDs are read only by settlement and save migration.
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
		assert(row["values"].number == SKILLS.size()+1 and row.slot in [1,2,3,4,5])
		SKILLS[row.id] = [row.title, row.family, row.slot]
		TUNING[row.id] = row["values"]

const FAMILY_NAMES := {"star":"星火", "tide":"潮汐", "crystal":"晶核", "aether":"以太"}
## 顺序对应新手选药的 1～4 键。选药、首次出战和符文页共用战术短句。
const STARTERS := {
	"sk_fireball": {"style":"直线重击", "tip":"火球沿直线飞出，\n重创最先碰到的敌人。"},
	"sk_condensing_tube": {"style":"定点落击", "tip":"水滴从敌人头顶砸下，\n对付停步的敌人更准。"},
	"sk_ground_spike": {"style":"沿线穿刺", "tip":"把敌人引成一排，\n地刺能一次刺中多个。"},
	"sk_soul_needle": {"style":"远程连射", "tip":"细针接连射出，\n拉开距离，边走边打。"},
}
const COLORS := {"star":Color("#ed884e"), "tide":Color("#56bbaa"), "crystal":Color("#90adce"), "aether":Color("#b494d4")}

static func ids() -> Array:
	return SKILLS.keys()

static func family(id: String) -> String:
	return SKILLS[id][1] if SKILLS.has(id) else ""

static func recipe_index(id: String) -> int:
	return SKILLS[id][2] if SKILLS.has(id) else 0

static func title(id: String) -> String:
	return SKILLS[id][0] if SKILLS.has(id) else ""

const MAGIC_BOLT_DESCRIPTION := "自动攻击最近的敌人。不带技能时，魔法弹能装 %d 枚符文。"

const LEGACY := {
	"sk_thunder_salt": "sk_fireball",
	"sk_fire_oil": "sk_firewall",
	"sk_magnesium_ribbon": "sk_furnace_lens",
	"sk_brittle_mark": "sk_blast_flask",
	"sk_cinder_moths": "sk_fireball",
	"sk_carbon_paper": "sk_furnace_lens",
	"sk_ember_flail": "sk_fire_hammer",
	"sk_copper_stamp": "sk_fire_hammer",
	"sk_roasting_sieve": "sk_fireball",
	"sk_flow_baffle": "sk_bubble",
	"sk_wind_flask": "sk_wave",
	"sk_return_wind_powder": "sk_wave",
	"sk_wash_bottle": "sk_wave",
	"sk_gravity_stone": "sk_bubble",
	"sk_mithril_drop": "sk_condensing_tube",
	"sk_siphon_tube": "sk_wave",
	"sk_mercury_ring": "sk_wave",
	"sk_crystal_spring": "sk_ground_spike",
	"sk_frost_powder": "sk_ground_spike",
	"sk_wind_boots": "sk_rolling_stone",
	"sk_rift_wedge": "sk_ground_spike",
	"sk_sandcrystal_die": "sk_rolling_stone",
	"sk_geode_jaws": "sk_quartz_reed",
	"sk_calcite_anvil": "sk_mica_armor",
	"sk_crystal_growth": "sk_ground_spike",
	"sk_spirit_gel": "sk_soul_orb",
	"sk_shadow_shuttle": "sk_soul_thread",
	"sk_dew_tonic": "sk_renewal_flask",
	"sk_wraith_whale": "sk_soul_orb",
	"sk_pulse_bandage": "sk_renewal_flask",
	"sk_tuning_fork": "sk_soul_thread",
	"sk_dual_chamber_needle": "sk_soul_needle",
	"sk_vital_scales": "sk_renewal_flask",
	"sk_sulfur_wick_lamp": "sk_fireball",
	"sk_drip_weir": "sk_condensing_tube",
	"sk_obsidian_blade": "sk_quartz_reed",
	"sk_effigy_wax": "sk_renewal_flask",
}
static func migrate_id(id: String) -> String:
	return LEGACY.get(id, id)

static func base_id(id: String) -> String:
	return TUNING.get(id, {}).get("base_id", "")

static func number(id: String) -> int:
	return TUNING.get(id, {}).get("number", 0)

static func from_number(n: int) -> String:
	if n < 1 or n > TABLE.rows.size():
		return ""
	return TABLE.rows[n - 1].id

static func potion(id: String) -> String:
	return TUNING.get(id, {}).get("potion", "")

static func base_ids() -> Array[String]:
	var result: Array[String] = []
	for i in range(1, TABLE.rows.size() + 1, 10):
		result.append(from_number(i))
	return result

static func definition(id: String, legacy: Dictionary = {}) -> Dictionary:
	if not SKILLS.has(id):
		return {}
	var row := legacy.duplicate(true)
	row.merge(TUNING[id], true)
	row.id = id
	row.name = title(id)
	row.erase("quality") # Old checkpoints may still carry a retired skill grade.
	row.attribute = FAMILY_NAMES[family(id)]
	row.color = COLORS[family(id)]
	row.cooldowns = TABLE.by_id[id].cooldown
	row.power = 1.0
	row.family = family(id)
	row.primary = TABLE.by_id[id].primary
	return row

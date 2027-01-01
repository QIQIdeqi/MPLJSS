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

# A dynamic row is an immutable projection of a validated profile resource.
# Never add it to the recipe list, rune draft tables or ordinary skill pool.
static var _bound := {}

static func bind_rows(owner: RefCounted, rows: Dictionary) -> void:
	var key := owner.get_instance_id()
	for id in _bound.keys():
		var handles: Dictionary = _bound[id].owners
		handles.erase(key)
		for prior in handles.keys():
			if handles[prior].get_ref() == null:
				handles.erase(prior)
		if handles.is_empty():
			_bound.erase(id)
	for id: String in rows:
		var row: Dictionary = rows[id]
		if not id.begins_with("pr1_") or not SKILLS.has(row.get("origin_action","")):
			continue
		if not _bound.has(id):
			row.make_read_only()
			# Keep the item and its art distinct in inventory. The five slots
			# count gameplay, not alternate labels or paint on the same bottle.
			var rules := row.duplicate()
			for field in ["id","name","fx_tint","trade","description","balance_revision"]:
				rules.erase(field)
			rules.make_read_only()
			_bound[id] = {"row":row,"rules":rules,"owners":{}}
		if _bound[id].row == row:
			_bound[id].owners[key] = weakref(owner)

# An exact reskin keeps its inventory ID, but it must still occupy the
# original rule in field formulas and the introductory pair table.
static func rule_id(id: String) -> String:
	return _extra(id).get("same_action",id) if id.begins_with("pr1_") else id

static func rule_ids(ids: Array) -> Array:
	var result := ids
	for i in ids.size():
		var key := rule_id(str(ids[i]))
		if key!=ids[i]:
			if is_same(result,ids): result=ids.duplicate()
			result[i]=key
	return result

static func in_roster(ids: Array, id: String) -> bool:
	if id in ids:
		return true
	# A neutral wish may change only the name and palette. A cosmetic
	# copy and the original count as one rule set in either slot order.
	var natural := rule_id(id)
	for other in ids:
		var key := str(other)
		if natural==rule_id(key):
			return true
		if _bound.has(id) and _bound.has(key) and _bound[key].rules==_bound[id].rules:
			return true
	return false

static func available(id: String, owner: Variant) -> bool:
	if SKILLS.has(id):
		return true
	if not owner is Object or not is_instance_valid(owner) or not _bound.has(id):
		return false
	var handles: Dictionary = _bound[id].owners
	var key: int = owner.get_instance_id()
	return handles.has(key) and handles[key].get_ref() == owner

static func available_at(id: String, field: Variant) -> bool:
	if SKILLS.has(id):
		return true
	if not id.begins_with("pr1_") or not is_instance_valid(field):
		return false
	var owner: Variant = field.practice_owner() if field.has_method("practice_owner") else field.get("profile_store")
	return available(id,owner)

static func known(id: String) -> bool:
	return SKILLS.has(id) or not _extra(id).is_empty()

static func _extra(id: String) -> Dictionary:
	if not _bound.has(id):
		return {}
	for ref in _bound[id].owners.values():
		if ref.get_ref() != null:
			return _bound[id].row
	_bound.erase(id)
	return {}

static func tuning(id: String) -> Dictionary:
	return TUNING[id] if TUNING.has(id) else _extra(id)

static func action_id(id: String) -> String:
	return _extra(id).get("origin_action",id) if id.begins_with("pr1_") else id

static func ids() -> Array:
	return SKILLS.keys()

static func family(id: String) -> String:
	return SKILLS[id][1] if SKILLS.has(id) else _extra(id).get("family", "")

static func recipe_index(id: String) -> int:
	var source := action_id(id)
	return SKILLS[source][2] if SKILLS.has(source) else 0

static func title(id: String) -> String:
	return SKILLS[id][0] if SKILLS.has(id) else _extra(id).get("name", "")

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
	return tuning(id).get("base_id", "")

static func number(id: String) -> int:
	return tuning(id).get("number", 0)

static func from_number(n: int) -> String:
	if n < 1 or n > TABLE.rows.size():
		return ""
	return TABLE.rows[n - 1].id

static func potion(id: String) -> String:
	return tuning(id).get("potion", "")

static func base_ids() -> Array[String]:
	var result: Array[String] = []
	for i in range(1, TABLE.rows.size() + 1, 10):
		result.append(from_number(i))
	return result

static func definition(id: String, legacy: Dictionary = {}) -> Dictionary:
	if not SKILLS.has(id):
		return _extra(id).duplicate(true)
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

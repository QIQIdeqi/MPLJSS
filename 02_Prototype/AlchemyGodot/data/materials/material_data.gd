extends RefCounted

const MATERIAL_FIRE_POWDER := "fire_powder"
const MATERIAL_DEW := "dew"
const MATERIAL_MAGIC_SHARD := "magic_shard"
const MATERIAL_WIND_CRYSTAL := "wind_crystal"
const MATERIAL_EARTH_CORE := "earth_core"

# UI quality follows the item catalog (00_Doc/系统/道具.md). The numeric
# tier on each material is separately used by legacy processing and event drops.
const QUALITY_NAMES := {"common":"普通", "fine":"精良", "epic":"史诗", "legendary":"传说"}
const QUALITY_COLORS := {
	"common":Color("#9dc9ec"), "fine":Color("#d5a9e7"),
	"epic":Color("#edcb7e"), "legendary":Color("#ff9856"),
}

const MATERIALS := [
	{"id": MATERIAL_FIRE_POWDER, "name": "火粉", "quality": "common", "tag": "fire", "tier": 0, "max_amount": 10},
	{"id": MATERIAL_DEW, "name": "露水", "quality": "common", "tag": "water", "tier": 0, "max_amount": 10},
	{"id": MATERIAL_MAGIC_SHARD, "name": "魔法碎片", "quality": "common", "tag": "spirit", "tier": 2, "max_amount": 10},
	{"id": MATERIAL_WIND_CRYSTAL, "name": "风晶", "quality": "common", "tag": "wind", "tier": 1, "max_amount": 10},
	{"id": MATERIAL_EARTH_CORE, "name": "土髓", "quality": "common", "tag": "earth", "tier": 1, "max_amount": 10},
	{"id": "poison_sac", "name": "腐囊", "quality": "fine", "tag": "poison", "tier": 1, "max_amount": 10},
	{"id": "ember_core", "name": "余烬芯", "quality": "epic", "tag": "fire", "tier": 2, "max_amount": 10},
	{"id": "slag", "name": "炉渣", "quality": "common", "tag": "slag", "tier": 0, "max_amount": 10},
	{"id": "nitrate_frost", "name": "硝霜", "quality": "fine", "tag": "reagent", "tier": 0, "max_amount": 10, "skill_only": true},
	{"id": "mist_moss", "name": "雾苔", "quality": "epic", "tag": "reagent", "tier": 0, "max_amount": 10, "skill_only": true},
	{"id": "shale_flake", "name": "片岩", "quality": "common", "tag": "reagent", "tier": 0, "max_amount": 10, "skill_only": true},
	{"id": "glow_mycelium", "name": "夜光菌丝", "quality": "common", "tag": "reagent", "tier": 1, "max_amount": 10, "skill_only": true},
	{"id": "copper_filings", "name": "赤铜屑", "quality": "fine", "tag": "reagent", "tier": 1, "max_amount": 10, "skill_only": true},
	{"id": "shell_lime", "name": "贝壳灰", "quality": "fine", "tag": "reagent", "tier": 0, "max_amount": 10, "skill_only": true},
	{"id": "mica_flake", "name": "云母片", "quality": "epic", "tag": "reagent", "tier": 1, "max_amount": 10, "skill_only": true},
	{"id": "gel_bead", "name": "凝胶珠", "quality": "epic", "tag": "reagent", "tier": 1, "max_amount": 10, "skill_only": true},
]
# Keep the manor harvest out of normal rolls, field alchemy, tracking and exchanges.
const MANOR := {
	"husk_gold": {"id":"husk_gold", "name":"金麦壳", "quality":"legendary", "tag":"manor", "tier":3},
	"twine_vine": {"id":"twine_vine", "name":"活络藤", "quality":"legendary", "tag":"manor", "tier":3},
	"chime_seed": {"id":"chime_seed", "name":"响铃籽", "quality":"legendary", "tag":"manor", "tier":3},
}
const TAG_NAMES := {"fire": "火", "water": "水", "spirit": "灵", "wind": "风", "earth": "土", "poison": "毒", "slag": "渣", "manor":"变剂素材"}

static func tag_name(tag: String) -> String:
	if tag == "reagent":
		return "技能辅料"
	return TAG_NAMES.get(tag, tag)

static func by_id(id: String) -> Dictionary:
	if MANOR.has(id):
		return MANOR[id]
	for m in MATERIALS:
		if m.id == id:
			return m
	return {}

static func ids() -> Array[String]:
	var result: Array[String] = []
	for m in MATERIALS:
		result.append(m.id)
	return result

static func inventory_ids() -> Array[String]:
	var all := ids()
	all.append_array(MANOR.keys())
	return all

static func quality_of(id: String) -> String:
	return by_id(id).get("quality", "")

static func name_of(id: String) -> String:
	return by_id(id).get("name", id)

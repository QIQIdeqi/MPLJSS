extends RefCounted

const MATERIAL_FIRE_POWDER := "fire_powder"
const MATERIAL_DEW := "dew"
const MATERIAL_MAGIC_SHARD := "magic_shard"
const MATERIAL_WIND_CRYSTAL := "wind_crystal"
const MATERIAL_EARTH_CORE := "earth_core"

const MATERIALS := [
	{"id": MATERIAL_FIRE_POWDER, "name": "火粉", "tag": "fire", "tier": 0, "max_amount": 10},
	{"id": MATERIAL_DEW, "name": "露水", "tag": "water", "tier": 0, "max_amount": 10},
	{"id": MATERIAL_MAGIC_SHARD, "name": "魔法碎片", "tag": "spirit", "tier": 2, "max_amount": 10},
	{"id": MATERIAL_WIND_CRYSTAL, "name": "风晶", "tag": "wind", "tier": 1, "max_amount": 10},
	{"id": MATERIAL_EARTH_CORE, "name": "土髓", "tag": "earth", "tier": 1, "max_amount": 10},
	{"id": "poison_sac", "name": "腐囊", "tag": "poison", "tier": 1, "max_amount": 10},
	{"id": "ember_core", "name": "余烬芯", "tag": "fire", "tier": 2, "max_amount": 10},
	{"id": "slag", "name": "炉渣", "tag": "slag", "tier": 0, "max_amount": 10},
]
const TAG_NAMES := {"fire": "火", "water": "水", "spirit": "灵", "wind": "风", "earth": "土", "poison": "毒", "slag": "渣"}

static func tag_name(tag: String) -> String:
	return TAG_NAMES.get(tag, tag)

static func by_id(id: String) -> Dictionary:
	for m in MATERIALS:
		if m.id == id:
			return m
	return {}

static func ids() -> Array[String]:
	var result: Array[String] = []
	for m in MATERIALS:
		result.append(m.id)
	return result

static func name_of(id: String) -> String:
	return by_id(id).get("name", id)

extends RefCounted
# V2.0 技能池。魔法弹是独立普通攻击，不在这里、也不进入升级卡池。
# range_units / radius_units 使用设计单位，速度使用世界像素/秒。1 设计单位 = 64 世界像素。

const ATTRIBUTE_STARFIRE := "星火"
const ATTRIBUTE_TIDE := "潮汐"
const ATTRIBUTE_CRYSTAL_CORE := "晶核"
const ATTRIBUTE_AETHER := "以太"

# 普攻无属性。基础技能和药剂变种使用同一份命中被动表。
static var TRAITS := preload("res://data/skills/trait_affixes.tres")
static var ON_HIT := {}
static var TRAIT_CHANCE: float
static var BURN_DAMAGE: float
static var BURN_SECONDS: float
static var BURN_INTERVAL: float
static var AETHER_HEAL_RATIO: float
static var TIDE_SPEED_FACTOR: float
static var TIDE_SLOW_SECONDS: float
static var FRACTURE_SECONDS: float
static var FRACTURE_FRACTION: float

static func _static_init() -> void:
	for id in CAT.ids():
		var data := CAT.definition(id)
		ROWS.append(data)
		INDEX[id] = data
	if not TRAITS.compile_index():
		return
	for id in TRAITS.by_trigger.hit:
		var row: Dictionary = TRAITS.by_id[id]
		ON_HIT[row.tag[1]] = row.effect
	TRAIT_CHANCE = TRAITS.parameters.chance
	BURN_DAMAGE = TRAITS.by_id.star["values"].damage
	BURN_SECONDS = TRAITS.by_id.star["values"].seconds
	BURN_INTERVAL = TRAITS.by_id.star["values"].interval
	AETHER_HEAL_RATIO = TRAITS.by_id.aether["values"].ratio
	TIDE_SPEED_FACTOR = TRAITS.by_id.tide["values"].speed
	TIDE_SLOW_SECONDS = TRAITS.by_id.tide["values"].seconds
	FRACTURE_SECONDS = TRAITS.by_id.crystal["values"].seconds
	FRACTURE_FRACTION = TRAITS.by_id.crystal["values"].fraction

const COLOR_STARFIRE := Color("#ed884e")
const COLOR_TIDE := Color("#56bbaa")
const COLOR_CRYSTAL_CORE := Color("#90adce")
const COLOR_AETHER := Color("#b494d4")

const ELEMENT_NONE := &"none"
const UNIT := 64.0

const CAT := preload("res://scripts/skills/quality_skill_catalog.gd")
static var ROWS: Array[Dictionary] = []
static var INDEX := {}

static func by_id(id: StringName) -> Dictionary:
	return INDEX[id] if INDEX.has(id) else CAT.definition(String(id))

static func ids() -> Array[String]:
	var result: Array[String] = []
	result.assign(CAT.ids())
	return result

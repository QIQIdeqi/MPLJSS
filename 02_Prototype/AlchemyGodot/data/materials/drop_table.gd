extends RefCounted
const MATERIAL_DATA := preload("res://data/materials/material_data.gd")
# 测试期所有怪物共用素材池；关闭后恢复各怪物掉落表和关卡节奏。
const TEST_ALL_MATERIALS := true

# 怪物掉落表（V1.1 第8.1节 DropTableData）
# 绑定 material_id，由数据表控制概率与数量，不硬编码在怪物脚本。
# 字段：enemy_id / entries（掉落条目）/ chance（概率）/ min_amount / max_amount

# 掉落条目：{"material_id": String, "chance": float(0~1), "min": int, "max": int}

# 普通怪物掉落：基础素材，稳定低量
const COMMON_DROPS := [
	{"material_id": "fire_powder",  "chance": 0.5, "min": 1, "max": 1},
	{"material_id": "dew",          "chance": 0.5, "min": 1, "max": 1},
	{"material_id": "magic_shard",  "chance": 0.2, "min": 1, "max": 1},
	{"material_id": "wind_crystal", "chance": 0.3, "min": 1, "max": 1},
	{"material_id": "earth_core",   "chance": 0.3, "min": 1, "max": 1},
]

# 精英怪物掉落：更高概率、更多数量（高于普通怪的额外素材收益）
const ELITE_DROPS := [
	{"material_id": "fire_powder",  "chance": 1.0, "min": 1, "max": 2},
	{"material_id": "dew",          "chance": 1.0, "min": 1, "max": 2},
	{"material_id": "magic_shard",  "chance": 0.6, "min": 1, "max": 2},
	{"material_id": "wind_crystal", "chance": 0.7, "min": 1, "max": 2},
	{"material_id": "earth_core",   "chance": 0.7, "min": 1, "max": 2},
]

# BOSS 掉落：固定、可预期的素材收益
const BOSS_DROPS := [
	{"material_id": "ember_core",   "chance": 1.0, "min": 1, "max": 1},
	{"material_id": "fire_powder",  "chance": 1.0, "min": 3, "max": 4},
	{"material_id": "dew",          "chance": 1.0, "min": 3, "max": 4},
	{"material_id": "magic_shard",  "chance": 1.0, "min": 2, "max": 3},
	{"material_id": "wind_crystal", "chance": 1.0, "min": 2, "max": 3},
	{"material_id": "earth_core",   "chance": 1.0, "min": 2, "max": 3},
]

const MUSHROOM_BONUS := [
	{"material_id": "poison_sac", "chance": 0.25, "min": 1, "max": 1},
]

# 按敌人类型取掉落表
static func for_enemy_type(enemy_type: String) -> Array:
	match enemy_type:
		"elite":
			return ELITE_DROPS
		"boss":
			return BOSS_DROPS
		_:
			return COMMON_DROPS

static func roll_enemy(rng: RandomNumberGenerator, enemy_type: String, mushroom := false) -> Dictionary:
	if TEST_ALL_MATERIALS:
		var material: Dictionary = MATERIAL_DATA.MATERIALS[rng.randi_range(0, MATERIAL_DATA.MATERIALS.size() - 1)]
		return {String(material.id): 1}
	return roll_configured(rng, enemy_type, mushroom)

static func roll_configured(rng: RandomNumberGenerator, enemy_type: String, mushroom := false) -> Dictionary:
	var drops := for_enemy_type(enemy_type)
	if mushroom:
		drops = drops + MUSHROOM_BONUS
	var amounts := {}
	for entry: Dictionary in drops:
		if rng.randf() > float(entry.chance):
			continue
		var amount := rng.randi_range(int(entry.min), int(entry.max))
		if amount > 0:
			var id := String(entry.material_id)
			amounts[id] = int(amounts.get(id, 0)) + amount
	return amounts

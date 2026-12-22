extends RefCounted
# V2.0 技能池。魔法弹是独立普通攻击，不在这里、也不进入升级卡池。
# range_units / radius_units 使用设计单位，速度使用世界像素/秒。1 设计单位 = 64 世界像素。

const ATTRIBUTE_STARFIRE := "星火"
const ATTRIBUTE_TIDE := "潮汐"
const ATTRIBUTE_CRYSTAL_CORE := "晶核"
const ATTRIBUTE_AETHER := "以太"

# Automatic traits on basic skills. Distances are world pixels.
static var TRAITS := preload("res://data/skills/trait_affixes.tres")
static var ON_HIT := {}
static var TRAIT_CHANCE: float
static var STARFIRE_MARK_DAMAGE: float
static var STARFIRE_MARK_RADIUS: float
static var AETHER_HEAL_RATIO: float
static var TIDE_SPEED_FACTOR: float
static var TIDE_SLOW_SECONDS: float
static var CRYSTAL_GUARD_SECONDS: float
static var CRYSTAL_CONTACT_RADIUS: float
static var CRYSTAL_BURST_RADIUS: float
static var CRYSTAL_PUSH_DISTANCE: float

static func _static_init() -> void:
	if not TRAITS.compile_index():
		return
	for id in TRAITS.by_trigger.hit:
		var row: Dictionary = TRAITS.by_id[id]
		ON_HIT[row.tag[1]] = row.effect
	TRAIT_CHANCE = TRAITS.parameters.chance
	STARFIRE_MARK_DAMAGE = TRAITS.by_id.star["values"].damage
	STARFIRE_MARK_RADIUS = TRAITS.by_id.star["values"].radius
	AETHER_HEAL_RATIO = TRAITS.by_id.aether["values"].ratio
	TIDE_SPEED_FACTOR = TRAITS.by_id.tide["values"].speed
	TIDE_SLOW_SECONDS = TRAITS.by_id.tide["values"].seconds
	var guard: Dictionary = TRAITS.by_id.crystal["values"]
	CRYSTAL_GUARD_SECONDS = guard.seconds
	CRYSTAL_CONTACT_RADIUS = guard.contact
	CRYSTAL_BURST_RADIUS = guard.radius
	CRYSTAL_PUSH_DISTANCE = guard.push

# 2026-12-08 无垠边野全流程 50 局：每属性基础技能按综合评分排名 1 / 2–4 / 5–10。
const QUALITY_EPIC := &"epic"
const QUALITY_FINE := &"fine"
const QUALITY_COMMON := &"common"

const COLOR_STARFIRE := Color("#ed884e")
const COLOR_TIDE := Color("#56bbaa")
const COLOR_CRYSTAL_CORE := Color("#90adce")
const COLOR_AETHER := Color("#b494d4")

const ELEMENT_NONE := &"none"
# 旧联动脚本尚由场景装配；V2 固定连锁不使用这些标签，保留常量以兼容旧存档与界面。
const ELEMENT_FIRE := &"fire"
const ELEMENT_ICE := &"ice"
const ELEMENT_THUNDER := &"thunder"
const ELEMENT_WIND := &"wind"
const ELEMENT_POISON := &"poison"
const BEHAVIOR_BOTTLE := &"bottle"
const BEHAVIOR_MARK := &"mark"
const BEHAVIOR_BOUNCE := &"bounce"
const BEHAVIOR_PULL := &"pull"
const BEHAVIOR_POOL := &"pool"
const BEHAVIOR_MIST := &"mist"
const BEHAVIOR_CRYSTAL := &"crystal"
const BEHAVIOR_GEL := &"gel"
const BEHAVIOR_NEEDLE := &"needle"
const BEHAVIOR_THUNDER_SALT := &"thunder_salt"
const BEHAVIOR_FIRE_OIL := &"fire_oil"
const BEHAVIOR_MERCURY_RING := &"mercury_ring"
const BEHAVIOR_FROST_POWDER := &"frost_powder"
const BEHAVIOR_WIND_FLASK := &"wind_flask"
const BEHAVIOR_FEATHER_DRAUGHT := &"feather_draught"
const BEHAVIOR_WIND_BOOTS := &"wind_boots"
const BEHAVIOR_RETURN_WIND_POWDER := &"return_wind_powder"
const BEHAVIOR_RENEWAL_FLASK := &"renewal_flask"
const BEHAVIOR_DEW_TONIC := &"dew_tonic"
# 旧 UI/兼容脚本的行为名，不进入 V2 数据池。
const BEHAVIOR_PROJECTILE := &"projectile"
const BEHAVIOR_BLAST := &"blast"
const BEHAVIOR_LINE := &"line"
const BEHAVIOR_INSTANT := &"instant"
const BEHAVIOR_BOOMERANG := &"boomerang"
const BEHAVIOR_ORBIT := &"orbit"
const BEHAVIOR_ZONE := &"zone"
const BEHAVIOR_AOE := &"aoe"
const BEHAVIOR_BEAM := &"beam"
const BEHAVIOR_SPIKE := &"spike"
const UNIT := 64.0

const ROWS := [
	{"id":"sk_blast_flask", "quality":QUALITY_EPIC, "name":"爆裂药瓶", "attribute":ATTRIBUTE_STARFIRE, "behavior":BEHAVIOR_BOTTLE, "color":COLOR_STARFIRE, "base_damage":28.0, "power":[1.0,1.2,1.2,1.5,1.75], "cooldowns":[2.8,2.8,2.8,2.8,2.5], "radius_units":[1.5,1.5,1.75,1.75,1.9], "range_units":[6.0,6.0,6.5,6.5,7.0], "speed":310.0},
	{"id":"sk_brittle_mark", "quality":QUALITY_COMMON, "name":"脆化瓶", "attribute":ATTRIBUTE_STARFIRE, "behavior":BEHAVIOR_MARK,
		"color":COLOR_STARFIRE, "cooldowns":[3.4,3.4,3.2,3.2,3.0], "range_units":[6.0,6.0,6.5,6.5,7.0],
		"radius_units":1.4, "speed":380.0, "duration":2.5, "vulnerability":[.20,.21,.22,.23,.24],
		"description":"向怪群抛出药瓶，使落点内的敌人进入脆弱状态，2.5 秒内受到的伤害提高 20%。"},
	{"id":"sk_mithril_drop", "quality":QUALITY_FINE, "name":"秘银液滴", "attribute":ATTRIBUTE_TIDE, "behavior":BEHAVIOR_BOUNCE, "color":COLOR_TIDE, "base_damage":24.0, "power":[.55,.64,.74,.84,.95], "cooldowns":[1.9,1.9,1.9,1.8,1.7], "targets":[3,3,4,4,5], "bounce_units":[3.2,3.2,3.5,3.5,3.8], "range_units":[6.0,6.0,6.5,6.5,7.0], "speed":470.0},
	{"id":"sk_gravity_stone", "quality":QUALITY_COMMON, "name":"引力石", "attribute":ATTRIBUTE_TIDE, "behavior":BEHAVIOR_PULL, "color":COLOR_TIDE, "base_damage":23.0, "power":[.30,.36,.42,.48,.55], "cooldowns":[5.0,5.0,5.0,5.0,4.6], "radius_units":[2.2,2.2,2.4,2.4,2.6], "duration":[2.4,2.4,2.6,2.6,2.8], "range_units":[6.0,6.0,6.4,6.4,6.8], "speed":360.0},
	{"id":"sk_corrosive_flask", "quality":QUALITY_FINE, "name":"蚀骨药剂", "attribute":ATTRIBUTE_TIDE, "behavior":BEHAVIOR_POOL, "color":COLOR_TIDE, "base_damage":20.0, "power":[.18,.21,.24,.28,.32], "cooldowns":[3.8,3.8,3.8,3.8,3.5], "radius_units":[1.6,1.6,1.8,1.8,2.0], "duration":[3.0,3.0,3.0,3.5,3.5], "ticks":[6,6,6,7,7], "range_units":[6.0,6.0,6.4,6.4,6.8], "speed":330.0},
	{"id":"sk_mist_flask", "quality":QUALITY_COMMON, "name":"迷雾瓶", "attribute":ATTRIBUTE_TIDE, "behavior":BEHAVIOR_MIST, "color":COLOR_TIDE, "category":"控制", "description":"雾中敌人首次入雾时减速 60%，持续 2 秒。", "base_damage":0.0, "power":[.10,.12,.14,.16,.18], "cooldowns":[5.0,5.0,5.0,5.0,4.8], "radius_units":[2.2,2.2,2.4,2.4,2.6], "duration":[4.0,4.0,4.0,4.5,4.5], "ticks":[8,8,8,9,9], "slow":[.60,.60,.60,.60,.60], "range_units":[6.0,6.0,6.5,6.5,7.0], "speed":310.0},
	{"id":"sk_crystal_growth", "quality":QUALITY_EPIC, "name":"晶簇", "attribute":ATTRIBUTE_CRYSTAL_CORE, "behavior":BEHAVIOR_CRYSTAL, "color":COLOR_CRYSTAL_CORE, "base_damage":25.0, "power":[.9,1.05,1.2,1.4,1.6], "cooldowns":[2.5,2.5,2.5,2.3,2.2], "count":[5,5,6,6,7], "range_units":[6.0,6.0,7.1,7.1,8.2], "step_delay":.06},
	{"id":"sk_spirit_gel", "quality":QUALITY_COMMON, "name":"灵胶", "attribute":ATTRIBUTE_AETHER, "behavior":BEHAVIOR_GEL, "color":COLOR_AETHER, "base_damage":24.0, "power":[.5,.6,.7,.8,.9], "cooldowns":[1.9,1.9,1.9,1.9,1.7], "slow":[.60,.60,.60,.60,.60], "slow_duration":[2.0,2.0,2.5,2.5,3.0], "range_units":[6.0,6.0,6.5,6.5,7.0], "speed":430.0},
	{"id":"sk_soul_needle", "quality":QUALITY_COMMON, "name":"魂针", "attribute":ATTRIBUTE_AETHER, "behavior":BEHAVIOR_NEEDLE, "color":COLOR_AETHER, "base_damage":22.0, "power":[.22,.26,.26,.31,.34], "cooldowns":[1.3,1.3,1.3,1.3,1.2], "count":[3,3,4,4,4], "interval":.12, "range_units":[7.0,7.0,7.5,7.5,8.2], "speed":1180.0},
	{
		"id": "sk_thunder_salt", "quality": QUALITY_COMMON, "name": "闪电瓶", "category": "进攻", "attribute": ATTRIBUTE_STARFIRE, "behavior": BEHAVIOR_THUNDER_SALT,
		"description": "闪电瓶碎裂时，引下一道闪电重击目标。优先攻击精英和首领。",
		"color": COLOR_STARFIRE, "base_damage": 1.0, "power": [42.0, 48.0, 55.0, 63.0, 72.0],
		"cooldowns": [4.0, 4.0, 3.8, 3.8, 3.5], "range_units": 6.0, "flight_time": .32, "flight_height": 42.0,
	},
	{
		"id": "sk_fire_oil", "quality": QUALITY_COMMON, "name": "火焰足迹", "category": "进攻", "attribute": ATTRIBUTE_STARFIRE, "behavior": BEHAVIOR_FIRE_OIL,
		"description": "附近有敌人时，移动会在身后留下一段燃烧的油迹。油迹持续灼烧踩入的敌人。",
		"color": COLOR_STARFIRE, "base_damage": 1.0, "power": [8.0, 9.0, 10.0, 11.0, 13.0],
		"cooldowns": [5.0, 5.0, 4.8, 4.8, 4.5], "range_units": 4.0, "radius_units": .75, "lay_time": 1.15,
		"spacing": 28.0, "duration": 1.8, "tick_interval": .45,
	},
	{
		"id": "sk_mercury_ring", "quality": QUALITY_EPIC, "name": "水银环", "category": "进攻", "attribute": ATTRIBUTE_TIDE, "behavior": BEHAVIOR_MERCURY_RING,
		"description": "敌人靠近时，从脚下扩散一道水银环，每道环对每个敌人造成一次伤害。",
		"color": COLOR_TIDE, "base_damage": 1.0, "power": [26.0, 30.0, 34.0, 39.0, 45.0],
		"cooldowns": [3.4, 3.4, 3.2, 3.2, 3.0], "range_units": 2.4, "radius_units": 2.4, "speed": 448.0,
	},
	{
		"id": "sk_frost_powder", "quality": QUALITY_COMMON, "name": "冰晶封印", "category": "控制", "attribute": ATTRIBUTE_CRYSTAL_CORE, "behavior": BEHAVIOR_FROST_POWDER,
		"description": "向最近的普通怪投出冰晶，短暂封住落点附近的普通怪。",
		"color": COLOR_CRYSTAL_CORE, "base_damage": 0.0, "power": [0.0, 0.0, 0.0, 0.0, 0.0],
		"cooldowns": [5.4, 5.4, 5.2, 5.2, 4.8], "range_units": 6.0, "radius_units": 1.4, "speed": 720.0,
		"duration": [.85, 1.0, 1.05, 1.15, 1.25], "flight_height": 24.0,
	},
	{
		"id": "sk_wind_flask", "quality": QUALITY_COMMON, "name": "风压瓶", "category": "控制", "attribute": ATTRIBUTE_TIDE, "behavior": BEHAVIOR_WIND_FLASK,
		"description": "朝近处敌人密集的方向放出压缩风，将扇形范围内的敌人推开。对首领无效。",
		"color": COLOR_TIDE, "base_damage": 0.0, "power": [0.0, 0.0, 0.0, 0.0, 0.0],
		"cooldowns": [5.8, 5.8, 5.6, 5.6, 5.2], "range_units": 2.8, "half_angle_degrees": 35.0, "push_units": [.9, 1.0, 1.05, 1.15, 1.25],
	},
	{
		"id": "sk_feather_draught", "quality": QUALITY_EPIC, "name": "轻羽药", "category": "机动", "attribute": ATTRIBUTE_AETHER, "behavior": BEHAVIOR_FEATHER_DRAUGHT,
		"description": "持续移动一段时间后自动生效，短时间提高跑速。",
		"color": COLOR_AETHER, "base_damage": 0.0, "power": [0.0, 0.0, 0.0, 0.0, 0.0],
		"cooldowns": [7.0, 7.0, 6.7, 6.7, 6.2], "charge_time": 1.0, "duration": 2.0, "speed_bonus": [.25, .28, .31, .34, .38],
	},
	{
		"id": "sk_wind_boots", "quality": QUALITY_COMMON, "name": "风纹靴", "category": "机动", "attribute": ATTRIBUTE_CRYSTAL_CORE, "behavior": BEHAVIOR_WIND_BOOTS,
		"description": "技能就绪时，下一次普通闪避会移动得更远。",
		"color": COLOR_CRYSTAL_CORE, "base_damage": 0.0, "power": [0.0, 0.0, 0.0, 0.0, 0.0],
		"cooldowns": [5.5, 5.5, 5.2, 5.2, 4.8], "dodge_bonus": [.30, .34, .38, .42, .48],
	},
	{
		"id": "sk_return_wind_powder", "quality": QUALITY_COMMON, "name": "回风粉", "category": "机动", "attribute": ATTRIBUTE_TIDE, "behavior": BEHAVIOR_RETURN_WIND_POWDER,
		"description": "第一次闪避结束后短时间内再按空格，可朝当前移动方向再闪一次。",
		"color": COLOR_TIDE, "base_damage": 0.0, "power": [0.0, 0.0, 0.0, 0.0, 0.0],
		"cooldowns": [9.0, 9.0, 8.5, 8.5, 8.0], "window": [.35, .38, .41, .44, .48],
	},
	{
		"id": "sk_renewal_flask", "quality": QUALITY_COMMON, "name": "回春瓶", "category": "回复", "attribute": ATTRIBUTE_AETHER, "behavior": BEHAVIOR_RENEWAL_FLASK,
		"description": "生命未满时在自己脚下生成固定的回复池，留在池内可持续回血。",
		"color": COLOR_AETHER, "base_damage": 0.0, "power": [0.0, 0.0, 0.0, 0.0, 0.0],
		"cooldowns": [12.0, 12.0, 11.5, 11.5, 11.0], "radius_units": 1.25, "duration": 3.0, "tick_interval": .5, "heal": [2.0, 2.5, 3.0, 3.5, 4.0],
	},
	{
		"id": "sk_dew_tonic", "quality": QUALITY_FINE, "name": "甘露剂", "category": "回复", "attribute": ATTRIBUTE_AETHER, "behavior": BEHAVIOR_DEW_TONIC,
		"description": "缺血且附近有敌人时，持续移动且未受击可回复生命。受击会打断蓄积。",
		"color": COLOR_AETHER, "base_damage": 0.0, "power": [0.0, 0.0, 0.0, 0.0, 0.0],
		"cooldowns": [9.0, 9.0, 8.5, 8.5, 8.0], "charge_time": 2.0, "range_units": 6.0, "heal": [8.0, 9.0, 10.0, 11.0, 12.0],
	},
	{
		"id": "sk_magnesium_ribbon", "quality": QUALITY_COMMON, "name": "热熔带", "category": "进攻", "attribute": ATTRIBUTE_STARFIRE, "behavior": &"magnesium_ribbon",
		"description": "朝怪群甩开一条弯曲的热熔带。白热火头沿带烧过，碰到的敌人各受一次伤害。",
		"color": COLOR_STARFIRE, "base_damage": 1.0, "power": [26.0, 30.0, 34.0, 38.0, 42.0],
		"cooldowns": [4.2, 4.2, 4.03, 4.03, 3.86], "range_units": 5.5,
	},
	{
		"id": "sk_cinder_moths", "quality": QUALITY_COMMON, "name": "火蛾", "category": "进攻", "attribute": ATTRIBUTE_STARFIRE, "behavior": &"cinder_moths",
		"description": "在最近敌人身上点亮灯芯。三只火蛾从不同方向先后扑中同一目标。",
		"color": COLOR_STARFIRE, "base_damage": 1.0, "power": [10.0, 12.0, 13.0, 15.0, 16.0],
		"cooldowns": [4.0, 4.0, 3.84, 3.84, 3.68], "range_units": 5.0,
	},
	{
		"id": "sk_copper_stamp", "quality": QUALITY_FINE, "name": "熔火印章", "category": "进攻", "attribute": ATTRIBUTE_STARFIRE, "behavior": &"copper_stamp",
		"description": "铜模从怪群上空砸下，一击压伤落地时仍在印面下的敌人。",
		"color": COLOR_STARFIRE, "base_damage": 1.0, "power": [38.0, 44.0, 49.0, 55.0, 61.0],
		"cooldowns": [5.2, 5.2, 4.99, 4.99, 4.78], "range_units": 5.0,
	},
	{
		"id": "sk_ember_flail", "quality": QUALITY_COMMON, "name": "流火摆锤", "category": "进攻", "attribute": ATTRIBUTE_STARFIRE, "behavior": &"ember_flail",
		"description": "敌人靠近时甩出摆锤。锤头绕施放处扫一整圈，碰到的敌人各受一次伤害。",
		"color": COLOR_STARFIRE, "base_damage": 1.0, "power": [32.0, 37.0, 42.0, 46.0, 51.0],
		"cooldowns": [3.4, 3.4, 3.26, 3.26, 3.13], "range_units": 1.9,
	},
	{
		"id": "sk_iceland_prism", "quality": QUALITY_FINE, "name": "棱镜射线", "category": "进攻", "attribute": ATTRIBUTE_CRYSTAL_CORE, "behavior": &"iceland_prism",
		"description": "在最近敌人方向展开镜面。同时射出三束窄光，每个敌人只受一击。",
		"color": COLOR_CRYSTAL_CORE, "base_damage": 1.0, "power": [24.0, 28.0, 31.0, 35.0, 38.0],
		"cooldowns": [3.8, 3.8, 3.65, 3.65, 3.5], "range_units": 5.5,
	},
	{
		"id": "sk_geode_jaws", "quality": QUALITY_COMMON, "name": "合牙石", "category": "控制", "attribute": ATTRIBUTE_CRYSTAL_CORE, "behavior": &"geode_jaws",
		"description": "两片弧形晶牙从最近敌人的两侧升起。合拢时夹伤敌人，额外定住普通怪。",
		"color": COLOR_CRYSTAL_CORE, "base_damage": 1.0, "power": [20.0, 23.0, 26.0, 29.0, 32.0],
		"cooldowns": [5.5, 5.5, 5.28, 5.28, 5.06], "range_units": 4.5,
	},
	{
		"id": "sk_mica_armor", "quality": QUALITY_FINE, "name": "晶体甲", "category": "防护", "attribute": ATTRIBUTE_CRYSTAL_CORE, "behavior": &"mica_armor",
		"description": "敌人靠近时，三片晶甲浮在背后。每次有效受击剥落一片，抵消部分伤害。",
		"color": COLOR_CRYSTAL_CORE, "base_damage": 0.0, "power": [0.0, 0.0, 0.0, 0.0, 0.0],
		"cooldowns": [12.0, 12.0, 11.52, 11.52, 11.04], "range_units": 3.0, "absorb": [6.0, 7.0, 8.0, 9.0, 10.0],
	},
	{
		"id": "sk_sandcrystal_die", "quality": QUALITY_COMMON, "name": "晶体滚骰", "category": "进攻", "attribute": ATTRIBUTE_CRYSTAL_CORE, "behavior": &"sandcrystal_die",
		"description": "朝怪群滚出晶骰，每翻过一格压伤路上的敌人。最多滚三格，停下后碎成砂。",
		"color": COLOR_CRYSTAL_CORE, "base_damage": 1.0, "power": [12.0, 14.0, 16.0, 17.0, 19.0],
		"cooldowns": [4.4, 4.4, 4.22, 4.22, 4.05], "range_units": 4.8,
	},
	{
		"id": "sk_shadow_shuttle", "quality": QUALITY_COMMON, "name": "缝影梭", "category": "进攻", "attribute": ATTRIBUTE_AETHER, "behavior": &"shadow_shuttle",
		"description": "两名敌人相邻时，从脚下射出银梭。它击中第一个敌人后弹向第二个，各造成一次伤害。",
		"color": COLOR_AETHER, "base_damage": 1.0, "power": [19.0, 22.0, 25.0, 28.0, 30.0],
		"cooldowns": [4.1, 4.1, 3.94, 3.94, 3.77], "range_units": 5.0,
	},
	{
		"id": "sk_wraith_whale", "quality": QUALITY_COMMON, "name": "沸腾馏液", "category": "进攻", "attribute": ATTRIBUTE_AETHER, "behavior": &"wraith_whale",
		"description": "向怪群送出一股馏液。药液沸起后形成一道向前涌动的浪头，扫过的敌人各受一次伤害。",
		"color": COLOR_AETHER, "base_damage": 1.0, "power": [34.0, 39.0, 44.0, 49.0, 54.0],
		"cooldowns": [5.6, 5.6, 5.38, 5.38, 5.15], "range_units": 5.5,
	},
	{
		"id": "sk_vital_scales", "quality": QUALITY_FINE, "name": "秤命天平", "category": "回复", "attribute": ATTRIBUTE_AETHER, "behavior": &"vital_scales",
		"description": "缺血时，头顶的天平称出一颗药珠，射向最近的敌人。药珠打掉敌人生命时，立即为你回血。",
		"color": COLOR_AETHER, "base_damage": 1.0, "power": [18.0, 21.0, 23.0, 26.0, 29.0],
		"cooldowns": [8.0, 8.0, 7.68, 7.68, 7.36], "range_units": 4.0, "heal": [6.0, 7.0, 8.0, 9.0, 10.0],
	},
	{
		"id": "sk_carbon_paper", "quality": QUALITY_FINE, "name": "喷火管", "category": "进攻", "attribute": ATTRIBUTE_STARFIRE, "behavior": &"carbon_paper",
		"description": "向怪群喷出扇形火舌，火焰由近及远推进，每个敌人只受一次伤害。",
		"color": COLOR_STARFIRE, "base_damage": 1.0, "power": [25.0, 29.0, 33.0, 36.0, 40.0],
		"cooldowns": [3.3, 3.3, 3.17, 3.17, 3.04], "range_units": 4.5,
	},
	{
		"id": "sk_furnace_lens", "quality": QUALITY_FINE, "name": "熔火射线", "category": "进攻", "attribute": ATTRIBUTE_STARFIRE, "behavior": &"furnace_lens",
		"description": "法阵在身前展开并旋转，射出贯穿敌人的熔火射线。",
		"color": COLOR_STARFIRE, "base_damage": 1.0, "power": [30.0, 34.0, 39.0, 43.0, 48.0],
		"cooldowns": [3.8, 3.8, 3.65, 3.65, 3.5], "range_units": 5.5,
	},
	{
		"id": "sk_condensing_tube", "quality": QUALITY_COMMON, "name": "冷凝水滴", "category": "进攻", "attribute": ATTRIBUTE_TIDE, "behavior": &"condensing_tube",
		"description": "朝最近敌人砸下一颗重水滴，打伤落点附近的怪。",
		"color": COLOR_TIDE, "base_damage": 1.0, "power": [26.0, 30.0, 34.0, 38.0, 42.0],
		"cooldowns": [3.3, 3.3, 3.17, 3.17, 3.04], "range_units": 5.0, "radius_units": 0.72,
	},
	{
		"id": "sk_wash_bottle", "quality": QUALITY_FINE, "name": "水流鞭", "category": "进攻", "attribute": ATTRIBUTE_TIDE, "behavior": &"wash_bottle",
		"description": "先抽击最近敌人，再从上往下甩鞭扫过。",
		"color": COLOR_TIDE, "base_damage": 1.0, "power": [23.0, 26.0, 30.0, 33.0, 37.0],
		"cooldowns": [3.0, 3.0, 2.88, 2.88, 2.76], "range_units": 3.0,
	},
	{
		"id": "sk_flow_baffle", "quality": QUALITY_COMMON, "name": "水牢泡泡", "category": "控制", "attribute": ATTRIBUTE_TIDE, "behavior": &"flow_baffle",
		"description": "用水泡困住最近的普通怪 0.7 秒，泡破时造成伤害。精英、首领及免控敌人只受伤害。",
		"color": COLOR_TIDE, "base_damage": 1.0, "power": [18.0, 21.0, 23.0, 26.0, 29.0],
		"cooldowns": [3.7, 3.7, 3.55, 3.55, 3.4], "range_units": 4.0,
	},
	{
		"id": "sk_crystal_spring", "quality": QUALITY_COMMON, "name": "晶簧片", "category": "控制", "attribute": ATTRIBUTE_CRYSTAL_CORE, "behavior": &"crystal_spring",
		"description": "薄晶在最近敌人脚下弹直，击伤踩在上面的怪，并将普通怪短暂弹起。",
		"color": COLOR_CRYSTAL_CORE, "base_damage": 1.0, "power": [20.0, 23.0, 26.0, 29.0, 32.0],
		"cooldowns": [3.8, 3.8, 3.65, 3.65, 3.5], "range_units": 4.0, "radius_units": 0.58,
	},
	{
		"id": "sk_rift_wedge", "quality": QUALITY_COMMON, "name": "碎晶星", "category": "进攻", "attribute": ATTRIBUTE_CRYSTAL_CORE, "behavior": &"rift_wedge",
		"description": "五枚飞晶在最近敌人身边旋转，向内合击一次，打伤一格内的敌人。",
		"color": COLOR_CRYSTAL_CORE, "base_damage": 1.0, "power": [30.0, 34.0, 39.0, 43.0, 48.0],
		"cooldowns": [4.0, 4.0, 3.84, 3.84, 3.68], "range_units": 4.75, "radius_units": 1.0,
	},
	{
		"id": "sk_tuning_fork", "quality": QUALITY_FINE, "name": "传音叉", "category": "进攻", "attribute": ATTRIBUTE_AETHER, "behavior": &"tuning_fork",
		"description": "音叉在最近敌人身边敲响，一圈声浪震伤周围的怪。",
		"color": COLOR_AETHER, "base_damage": 1.0, "power": [24.0, 28.0, 31.0, 35.0, 38.0],
		"cooldowns": [3.6, 3.6, 3.46, 3.46, 3.31], "range_units": 4.5, "radius_units": 1.2,
	},
]

# 两项素材各有一级即可解锁配方；fusion 配方接替素材施放，其余配方额外施放。
const CHAINS: Array[Dictionary] = [
	{"id": &"combo_furnace", "name": "熔火炉", "parents": ["sk_blast_flask", "sk_fire_oil"],
		"attribute": ATTRIBUTE_STARFIRE, "cooldown": 9.0, "color": COLOR_STARFIRE},
	{"id": &"combo_thunder_coat", "name": "雷衣", "parents": ["sk_brittle_mark", "sk_thunder_salt"],
		"attribute": ATTRIBUTE_STARFIRE, "cooldown": 12.0, "color": COLOR_STARFIRE},
	{"id": &"combo_tide_mirror", "name": "回浪镜", "parents": ["sk_mithril_drop", "sk_wind_flask"],
		"attribute": ATTRIBUTE_TIDE, "cooldown": 8.5, "color": COLOR_TIDE},
	{"id": &"combo_rewind_anchor", "name": "回流锚", "parents": ["sk_gravity_stone", "sk_mercury_ring"],
		"attribute": ATTRIBUTE_TIDE, "cooldown": 9.5, "color": COLOR_TIDE},
	{"id": &"combo_cleanser", "name": "净路剂", "parents": ["sk_corrosive_flask", "sk_return_wind_powder"],
		"attribute": ATTRIBUTE_TIDE, "cooldown": 10.0, "color": COLOR_TIDE},
	{"id": &"combo_crystal_gate", "name": "晶门", "parents": ["sk_crystal_growth", "sk_wind_boots"],
		"attribute": ATTRIBUTE_CRYSTAL_CORE, "cooldown": 10.0, "color": COLOR_CRYSTAL_CORE},
	{"id": &"combo_crystal_wall", "name": "寒晶墙", "parents": ["sk_crystal_growth", "sk_frost_powder"],
		"attribute": ATTRIBUTE_CRYSTAL_CORE, "cooldown": 12.0, "color": COLOR_CRYSTAL_CORE},
	{"id": &"combo_opening_counter", "name": "照影", "parents": ["sk_soul_needle", "sk_feather_draught"],
		"attribute": ATTRIBUTE_AETHER, "cooldown": 8.0, "color": COLOR_AETHER},
	{"id": &"combo_dew_pickup", "name": "收露瓶", "parents": ["sk_renewal_flask", "sk_dew_tonic"],
		"attribute": ATTRIBUTE_AETHER, "cooldown": 11.0, "color": COLOR_AETHER},
	{"id": &"combo_moth_lamp", "name": "逐火引线", "fusion": true, "parents": ["sk_magnesium_ribbon", "sk_cinder_moths"],
		"attribute": ATTRIBUTE_STARFIRE, "cooldown": 10.0, "color": COLOR_STARFIRE,
		"description": "沿敌群当前的位置铺一条引线。火头顺线烧过去，经过谁就烧伤谁。"},
	{"id": &"combo_hot_rivet", "name": "离心铸星", "fusion": true, "parents": ["sk_copper_stamp", "sk_ember_flail"],
		"attribute": ATTRIBUTE_STARFIRE, "cooldown": 8.5, "color": COLOR_STARFIRE,
		"description": "旋炉甩出铜星。撞上第一个敌人时，它裂成三枚小星，分头飞向后排。"},
	{"id": &"combo_polarizer", "name": "折光晶牢", "fusion": true, "parents": ["sk_iceland_prism", "sk_mica_armor"],
		"attribute": ATTRIBUTE_CRYSTAL_CORE, "cooldown": 9.0, "color": COLOR_CRYSTAL_CORE,
		"description": "三面晶壁在强敌脚下折成牢笼，暂时困住敌人。晶牢塌缩时击伤仍在里面的目标。首领可以走出。"},
	{"id": &"combo_crystal_rollers", "name": "噬晶滚核", "fusion": true, "parents": ["sk_geode_jaws", "sk_sandcrystal_die"],
		"attribute": ATTRIBUTE_CRYSTAL_CORE, "cooldown": 9.5, "color": COLOR_CRYSTAL_CORE,
		"description": "琥珀晶心裹着青金色外壳滚过敌群。每碾过一个新敌人，外壳便吸入碎矿、长大一圈，最多长大两次。"},
	{"id": &"combo_copy_film", "name": "缝影拉链", "fusion": true, "parents": ["sk_shadow_shuttle", "sk_spirit_gel"],
		"attribute": ATTRIBUTE_AETHER, "cooldown": 10.0, "color": COLOR_AETHER,
		"description": "在两敌影子间结出拉链，向中央收拢。合扣时，夹伤缝口里的敌人。"},
	{"id": &"combo_distilling_scales", "name": "逆沸天平", "fusion": true, "parents": ["sk_wraith_whale", "sk_vital_scales"],
		"attribute": ATTRIBUTE_AETHER, "cooldown": 11.0, "color": COLOR_AETHER,
		"description": "头顶沸秤能挡下一击的部分伤害。砝码按实挡伤害压低秤盘，将双倍伤害的蒸汽喷向敌人。"},
	{"id": &"combo_louver_lamp", "name": "百叶焰灯", "fusion": true, "parents": ["sk_carbon_paper", "sk_furnace_lens"],
		"attribute": ATTRIBUTE_STARFIRE, "cooldown": 4.9, "color": COLOR_STARFIRE, "base_damage": 65.0, "range_units": 3.6,
		"description": "灯罩朝近敌张开，一扇火光瞬间照伤前方怪群。"},
	{"id": &"combo_rain_rack", "name": "行雨架", "parents": ["sk_mist_flask", "sk_condensing_tube"],
		"attribute": ATTRIBUTE_TIDE, "cooldown": 7.2, "color": COLOR_TIDE, "base_damage": 29.0, "range_units": 5.0,
		"description": "雨架在最近敌人头顶凝雾成雨，一排雨柱齐落，击伤雨幕中的敌人。"},
	{"id": &"combo_sluice_gate", "name": "截流闸", "fusion": true, "parents": ["sk_wash_bottle", "sk_flow_baffle"],
		"attribute": ATTRIBUTE_TIDE, "cooldown": 4.5, "color": COLOR_TIDE, "base_damage": 50.0, "range_units": 3.5,
		"description": "水闸从最近敌人两侧同时合拢，夹伤两闸之间的一排怪。"},
	{"id": &"combo_tilting_slab", "name": "翻岩台", "fusion": true, "parents": ["sk_crystal_spring", "sk_rift_wedge"],
		"attribute": ATTRIBUTE_CRYSTAL_CORE, "cooldown": 5.0, "color": COLOR_CRYSTAL_CORE, "base_damage": 58.0, "range_units": 4.5,
		"description": "近敌脚下的岩板侧翻，把一片普通怪掀向同一侧。首领留在原位受击。"},
	{"id": &"combo_soul_record", "name": "刻魂唱盘", "fusion": true, "parents": ["sk_tuning_fork", "sk_soul_needle"],
		"attribute": ATTRIBUTE_AETHER, "cooldown": 4.8, "color": COLOR_AETHER, "base_damage": 48.0, "range_units": 5.0,
		"description": "唱针一落，最近至多三名敌人的蜡印同时震响，各受一击。"},
]

static func combo_by_id(combo_id: StringName) -> Dictionary:
	for chain: Dictionary in CHAINS:
		if chain.id == combo_id:
			return chain
	return {}

static func by_id(id: StringName) -> Dictionary:
	for row in ROWS:
		if StringName(row.id) == id:
			return row
	const CATALOG := preload("res://scripts/skills/quality_skill_catalog.gd")
	if String(id) in CATALOG.NEW_IDS:
		return CATALOG.definition(id)
	return {}

static func quality_of(id: StringName) -> StringName:
	return by_id(id).get("quality", &"")

static func ids() -> Array[String]:
	var result: Array[String] = []
	for row in ROWS:
		result.append(row.id)
	return result

extends RefCounted

# Keep retired slots vacant. The other recipe costs, quality, icons and stat indices must not shift.
const RETIRED_LAMP := "sk_sulfur_wick_lamp"
const RETIRED_WEIR := "sk_drip_weir"
const RETIRED_BLADE := "sk_obsidian_blade"
const RETIRED_WAX := "sk_effigy_wax"
const SKILLS := {
	"sk_thunder_salt": ["闪电瓶", "star", 1],
	"sk_fire_oil": ["火焰足迹", "star", 2],
	"sk_magnesium_ribbon": ["热熔带", "star", 3],
	"sk_brittle_mark": ["脆化瓶", "star", 4],
	"sk_cinder_moths": ["火蛾", "star", 5],
	"sk_carbon_paper": ["喷火管", "star", 6],
	"sk_ember_flail": ["流火摆锤", "star", 8],
	"sk_copper_stamp": ["熔火印章", "star", 9],
	"sk_furnace_lens": ["熔火射线", "star", 10],
	"sk_roasting_sieve": ["跳火星", "star", 11],
	"sk_blast_flask": ["爆裂药瓶", "star", 12],
	"sk_mist_flask": ["迷雾瓶", "tide", 1],
	"sk_condensing_tube": ["冷凝水滴", "tide", 2],
	"sk_flow_baffle": ["水牢泡泡", "tide", 3],
	"sk_wind_flask": ["风压瓶", "tide", 4],
	"sk_return_wind_powder": ["回风粉", "tide", 5],
	"sk_wash_bottle": ["水流鞭", "tide", 6],
	"sk_gravity_stone": ["引力石", "tide", 8],
	"sk_corrosive_flask": ["蚀骨药剂", "tide", 9],
	"sk_mithril_drop": ["秘银液滴", "tide", 10],
	"sk_siphon_tube": ["牵引水链", "tide", 11],
	"sk_mercury_ring": ["水银环", "tide", 12],
	"sk_crystal_spring": ["晶簧片", "crystal", 1],
	"sk_frost_powder": ["冰晶封印", "crystal", 2],
	"sk_wind_boots": ["风纹靴", "crystal", 3],
	"sk_rift_wedge": ["碎晶星", "crystal", 4],
	"sk_sandcrystal_die": ["晶体滚骰", "crystal", 5],
	"sk_geode_jaws": ["合牙石", "crystal", 6],
	"sk_quartz_reed": ["石英晶片", "crystal", 7],
	"sk_mica_armor": ["晶体甲", "crystal", 9],
	"sk_iceland_prism": ["棱镜射线", "crystal", 10],
	"sk_calcite_anvil": ["晶壁冲击", "crystal", 11],
	"sk_crystal_growth": ["晶簇", "crystal", 12],
	"sk_soul_needle": ["魂针", "aether", 1],
	"sk_spirit_gel": ["灵胶", "aether", 2],
	"sk_renewal_flask": ["回春瓶", "aether", 3],
	"sk_shadow_shuttle": ["缝影梭", "aether", 4],
	"sk_dew_tonic": ["甘露剂", "aether", 5],
	"sk_wraith_whale": ["沸腾馏液", "aether", 6],
	"sk_pulse_bandage": ["脉纹绷带", "aether", 7],
	"sk_tuning_fork": ["传音叉", "aether", 8],
	"sk_feather_draught": ["轻羽药", "aether", 10],
	"sk_dual_chamber_needle": ["双腔药针", "aether", 11],
	"sk_vital_scales": ["秤命天平", "aether", 12],
}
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
	var index := recipe_index(id)
	if index == 0:
		return ""
	if index <= 6:
		return "common"
	return "fine" if index <= 10 else "epic"

static func budget(id: String) -> float:
	return 18.0 + 2.0 * recipe_index(id) if SKILLS.has(id) else 0.0

const MAGIC_BOLT_DESCRIPTION := "自动攻击最近的敌人。不带技能时，魔法弹能装 %d 枚符文。"

const TUNING := {
	"sk_thunder_salt": {"base_damage":10,"range_units":6,"description":"扔出药瓶，瓶碎时引来闪电击伤目标。优先攻击精英和首领。"},
	"sk_fire_oil": {"base_damage":5.5,"duration":2,"tick_interval":0.5,"lay_time":2,"description":"有敌人靠近时，沿路留下火焰，灼伤追兵。"},
	"sk_magnesium_ribbon": {"base_damage":24,"description":"朝怪群甩出一道弧形火带，扫伤沿途的敌人。"},
	"sk_brittle_mark": {"duration":2.5,"radius_units":1.4,"vulnerability":0.2,"description":"泼出药液，让敌人短时间内受到更多伤害。"},
	"sk_cinder_moths": {"base_damage":9,"description":"三只火蛾从不同方向接连扑向最近的敌人。"},
	"sk_carbon_paper": {"base_damage":30,"description":"朝敌人最密集的方向喷出一片扇形火焰。"},
	"sk_ember_flail": {"base_damage":34,"description":"敌人靠近时，抡起火锤横扫一圈。"},
	"sk_copper_stamp": {"base_damage":36,"description":"召出熔火印章，从怪群头顶砸下，击伤落点附近的敌人。"},
	"sk_furnace_lens": {"base_damage":38,"range_units":5.5,"description":"瞄准最近的敌人，短暂蓄力后射出一道贯穿敌群的火光。"},
	"sk_roasting_sieve": {"base_damage":10,"range_units":6,"description":"火星在敌人之间跳跃，最多打四下。附近只有一个敌人时，就反复打它。"},
	"sk_blast_flask": {"base_damage":42,"radius_units":1.9,"description":"把药瓶扔向敌人最密集的地方，落地就炸。"},
	"sk_mist_flask": {"base_damage":0.0,"radius_units":1.5,"duration":2,"ticks":4,"slow":0.6,"description":"洒下一片迷雾，让闯入的敌人减速 60%。"},
	"sk_condensing_tube": {"base_damage":22,"radius_units":0.75,"description":"在最近的敌人头顶凝出一颗大水滴，落下时砸伤周围的敌人。"},
	"sk_flow_baffle": {"base_damage":16,"range_units":4.0,"description":"水泡困住最近的敌人，破裂时造成伤害。精英和首领只受伤，不会被困住。"},
	"sk_wind_flask": {"base_damage":0,"description":"朝敌人最密集的方向吹出一阵风，推开最多五只普通怪。"},
	"sk_return_wind_powder": {"window":0.35,"description":"闪避结束后立刻再按一次闪避，就能再冲一段。"},
	"sk_wash_bottle": {"base_damage":18,"description":"先抽打最近的敌人，再挥鞭扫过前方。同一个敌人能挨两下。"},
	"sk_gravity_stone": {"base_damage":18,"duration":1,"description":"扔出引力石，持续伤害周围的敌人，并把附近的普通怪拉向中心。"},
	"sk_corrosive_flask": {"base_damage":6,"duration":3,"radius_units":1.75,"ticks":6,"slow":0,"description":"扔出药瓶，在地上留下一滩腐蚀药液。踩在上面的敌人会持续掉血。"},
	"sk_mithril_drop": {"base_damage":19,"targets":3,"description":"液滴从最近的敌人开始弹跳，最多击中三个不同的敌人。"},
	"sk_siphon_tube": {"base_damage":14,"description":"用水链击伤最近的两个敌人，把它们拉向彼此。敌人落单时也会受伤。"},
	"sk_mercury_ring": {"base_damage":42,"radius_units":3,"description":"敌人靠近时，脚下向外扩散一圈水银，击伤扫过的敌人。"},
	"sk_crystal_spring": {"base_damage":14,"description":"晶片从最近的敌人脚下弹起，击伤周围的敌人，把一只普通怪弹到空中。"},
	"sk_frost_powder": {"duration":1.1,"description":"掷出冰晶，冻住落点附近最多两只普通怪。"},
	"sk_wind_boots": {"description":"下次闪避最远能多冲三格。"},
	"sk_rift_wedge": {"base_damage":26,"radius_units":1.0,"description":"五枚飞晶围住最近的敌人，随即向中间合击，打伤附近的敌人。"},
	"sk_sandcrystal_die": {"base_damage":9,"description":"晶骰朝怪群连滚三次，每次落地都能砸伤敌人。"},
	"sk_geode_jaws": {"base_damage":20,"description":"两排晶牙从两侧合拢，咬伤敌人，并把一只普通怪夹在原地。"},
	"sk_quartz_reed": {"base_damage":32,"description":"晶片从敌人脚下弹起，裂成三片向前射出。"},
	"sk_mica_armor": {"absorb":6,"layers":3,"description":"敌人靠近时，身后浮起三片护甲。每次挨打碎一片，抵挡部分伤害。"},
	"sk_iceland_prism": {"base_damage":38,"description":"朝最近的敌人展开棱镜，同时射出三道光束。"},
	"sk_calcite_anvil": {"base_damage":24,"description":"竖起一道晶壁向前撞击，打伤沿途的敌人，最多推开两个。"},
	"sk_crystal_growth": {"base_damage":7,"count":6,"description":"朝怪群接连升起六簇晶柱，同一个敌人可能连续中招。"},
	"sk_soul_needle": {"base_damage":7,"count":1,"description":"每两秒向最近的敌人射针，命中有机会回血。"},
	"sk_spirit_gel": {"base_damage":16,"slow":0.3,"slow_duration":2,"description":"朝最近的敌人扔出灵胶，击伤它并让它减速。"},
	"sk_renewal_flask": {"duration":2,"radius_units":1.25,"heal":3,"tick_interval":0.5,"description":"缺血时在脚下洒出一滩药液。站在里面就能持续回血。"},
	"sk_shadow_shuttle": {"base_damage":13,"description":"两个敌人挨得近时，从脚下射出飞梭，击中一个再弹向另一个。"},
	"sk_dew_tonic": {"heal":14,"charge_time":2,"range_units":6,"description":"缺血且附近有敌人时，连续跑两秒就能回血。途中挨打要重新计时。"},
	"sk_wraith_whale": {"base_damage":30,"description":"向怪群泼出一股沸腾的药浪，烫伤沿途的敌人。"},
	"sk_pulse_bandage": {"heal":16,"description":"缺血且附近有敌人时，自动包扎，两秒后回血。中途受伤就立刻回血。"},
	"sk_tuning_fork": {"base_damage":34,"radius_units":1.25,"description":"在最近的敌人身边敲响音叉，用声波震伤周围的敌人。"},
	"sk_feather_draught": {"charge_time":1,"duration":2,"speed_bonus":0.76,"description":"附近有敌人时，连续跑一秒，就能加速两秒。"},
	"sk_dual_chamber_needle": {"base_damage":20,"heal":10,"speed":475,"return_speed":620,"return_ratio":0.5,"return_limit":3,"radius_units":0.75,"description":"药针射向最远的敌人。药流沿途卷回，击伤最多三个敌人，回到身边时回血。"},
	"sk_vital_scales": {"base_damage":26,"heal":8,"description":"缺血时，天平朝最近的敌人射出药珠。打伤敌人就能回血。"},
}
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
	row.cooldowns = 3.0 if id == "sk_thunder_salt" else (2.0 if id == "sk_soul_needle" else 6.0)
	row.power = 1.0
	return row

extends RefCounted

# Stable save IDs are shared with legacy profiles. Recipe order is never a reaction key.
const SKILLS := {
	"sk_thunder_salt": ["雷盐", "star", 1],
	"sk_fire_oil": ["火油", "star", 2],
	"sk_magnesium_ribbon": ["镁带", "star", 3],
	"sk_brittle_mark": ["脆化刻印", "star", 4],
	"sk_cinder_moths": ["扑灯火蛾", "star", 5],
	"sk_carbon_paper": ["炭纹折纸", "star", 6],
	"sk_sulfur_wick_lamp": ["硫芯灯", "star", 7],
	"sk_ember_flail": ["流火摆锤", "star", 8],
	"sk_copper_stamp": ["赤铜烙印", "star", 9],
	"sk_furnace_lens": ["炉芯透镜", "star", 10],
	"sk_roasting_sieve": ["焙金筛", "star", 11],
	"sk_blast_flask": ["爆裂药瓶", "star", 12],
	"sk_mist_flask": ["迷雾瓶", "tide", 1],
	"sk_condensing_tube": ["冷凝管", "tide", 2],
	"sk_flow_baffle": ["折流板", "tide", 3],
	"sk_wind_flask": ["风压瓶", "tide", 4],
	"sk_return_wind_powder": ["回风粉", "tide", 5],
	"sk_wash_bottle": ["弯嘴洗瓶", "tide", 6],
	"sk_drip_weir": ["滴流堰", "tide", 7],
	"sk_gravity_stone": ["引力石", "tide", 8],
	"sk_corrosive_flask": ["蚀骨药剂", "tide", 9],
	"sk_mithril_drop": ["秘银液滴", "tide", 10],
	"sk_siphon_tube": ["虹吸管", "tide", 11],
	"sk_mercury_ring": ["水银环", "tide", 12],
	"sk_crystal_spring": ["晶簧片", "crystal", 1],
	"sk_frost_powder": ["霜粉", "crystal", 2],
	"sk_wind_boots": ["风纹靴", "crystal", 3],
	"sk_rift_wedge": ["裂岩楔", "crystal", 4],
	"sk_sandcrystal_die": ["砂晶滚骰", "crystal", 5],
	"sk_geode_jaws": ["合牙石", "crystal", 6],
	"sk_quartz_reed": ["石英哨片", "crystal", 7],
	"sk_obsidian_blade": ["黑曜飞刃", "crystal", 8],
	"sk_mica_armor": ["云母叠甲", "crystal", 9],
	"sk_iceland_prism": ["冰洲棱镜", "crystal", 10],
	"sk_calcite_anvil": ["方解石砧", "crystal", 11],
	"sk_crystal_growth": ["晶簇", "crystal", 12],
	"sk_soul_needle": ["魂针", "aether", 1],
	"sk_spirit_gel": ["灵胶", "aether", 2],
	"sk_renewal_flask": ["回春瓶", "aether", 3],
	"sk_shadow_shuttle": ["缝影梭", "aether", 4],
	"sk_dew_tonic": ["甘露剂", "aether", 5],
	"sk_wraith_whale": ["沸腾馏液", "aether", 6],
	"sk_pulse_bandage": ["脉纹绷带", "aether", 7],
	"sk_tuning_fork": ["传音叉", "aether", 8],
	"sk_effigy_wax": ["代形蜡", "aether", 9],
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

const TUNING := {
	"sk_thunder_salt": {"base_damage":10,"range_units":6,"description":"向 6 格内精英或首领投盐，空缺时选最近敌人。每 3 秒落一道单体雷，每道 10 伤，六秒共 20。"},
	"sk_fire_oil": {"base_damage":5.5,"duration":2,"tick_interval":0.5,"lay_time":2,"description":"近敌时移动拖出油迹；在 2 秒内跳 4 次，每跳共 5.5 伤。油迹重叠仍共用该跳。"},
	"sk_magnesium_ribbon": {"base_damage":24,"description":"向怪群甩一条弧形白热镁带，火头沿带烧过，触及各敌只命中一次，共 24 伤。"},
	"sk_brittle_mark": {"duration":2.5,"radius_units":1.4,"vulnerability":0.2,"description":"药瓶打在怪群中心，1.4 格内附易伤 2.5 秒，使后续本体伤害增加 20%；整次易伤最多增加 26 点实伤。自身不造成伤害。"},
	"sk_cinder_moths": {"base_damage":9,"description":"点亮最近敌人的灯芯，三只蛾从三个方向扑中该敌，依次 9、9、10 伤。目标死亡则余蛾散去。"},
	"sk_carbon_paper": {"base_damage":30,"description":"火纸在目标脚下左右摊开，横排同帧结算共 30 伤，同敌最多一次。"},
	"sk_sulfur_wick_lamp": {"base_damage":32,"range_units":5,"description":"向 5 格内生命比例最低的敌人投一盏灯。芯火在 0.25 秒后凝成单枚火珠，打中目标造成 32 伤。"},
	"sk_ember_flail": {"base_damage":34,"description":"敌人进入近圈时，火锤绕当前施放点扫一整周后消散，擦中者共 34 伤。"},
	"sk_copper_stamp": {"base_damage":36,"description":"铜模锁定怪群当前落点，抬高后 0.45 秒砸下，仍在印面内的敌人共受 36 伤。"},
	"sk_furnace_lens": {"base_damage":38,"range_units":5.5,"description":"镜面朝最近敌人放一道 5.5 格细火束，天然透过前排，线上共 38 伤。"},
	"sk_roasting_sieve": {"base_damage":10,"description":"在怪群上方翻筛，向最多 4 名不同敌人各落一粒金火砂，每粒 10 伤；优先未带印者。"},
	"sk_blast_flask": {"base_damage":42,"radius_units":1.9,"description":"对最密集的可达怪群抛瓶，落地瞬间在 1.9 格内炸出共 42 伤，每敌一次。"},
	"sk_mist_flask": {"base_damage":3.5,"radius_units":1.5,"duration":2,"ticks":4,"slow":0.3,"description":"对怪群投雾，固定 1.5 格药区内 2 秒跳 4 次，每跳共 3.5 伤；另锁进雾时最近一敌减速 30% 持续 2 秒。四次雾伤合计 14。"},
	"sk_condensing_tube": {"base_damage":22,"radius_units":0.75,"description":"管口对准最近敌人滴下一颗重水，落点 0.75 格内共 22 伤。"},
	"sk_flow_baffle": {"base_damage":16,"description":"敌人近身时斜板侧拍，共 16 伤；最近两名可移动普通怪各侧移 1 格。"},
	"sk_wind_flask": {"base_damage":0,"description":"朝敌人最多的方向喷一扇风，最多 5 名普通怪各退 1.3 格，无伤。"},
	"sk_return_wind_powder": {"window":0.35,"description":"原闪避结束后 0.35 秒内可再次闪避，沿移动方向额外前行 3.5 格；无伤，未输入不消耗就绪。"},
	"sk_wash_bottle": {"base_damage":18,"description":"先向最近敌人直喷 12 伤，再向侧面扫水共 18 伤。一次施放内同敌可各吃一段。"},
	"sk_drip_weir": {"base_damage":12,"description":"沿怪群来路铺一条固定水带，2 秒内两次脉动各共 12 伤；最先踏入的两名敌人各减速 40% 持续 1 秒。"},
	"sk_gravity_stone": {"base_damage":18,"duration":1,"description":"落点连续牵引 1 秒，共 18 伤；距中心最近的最多 4 名普通怪各向内最多移 1 格。"},
	"sk_corrosive_flask": {"base_damage":6,"duration":3,"radius_units":1.75,"ticks":6,"slow":0,"description":"对怪群投一瓶药液，落地铺 1.75 格药池，3 秒内跳 6 次，每跳共 6 伤。"},
	"sk_mithril_drop": {"base_damage":19,"targets":3,"description":"从最近敌人弹向下一名不同敌人，最多三敌，依次 19、12、7 伤。没有下个目标则落地。"},
	"sk_siphon_tube": {"base_damage":14,"description":"连接最近两名不同敌人，各 14 伤并沿管各向中点最多移动 1.5 格；单敌只接一端。"},
	"sk_mercury_ring": {"base_damage":42,"radius_units":3,"description":"有近敌时从脚下扩散水银环至 3 格，本轮共 42 伤，每敌至多命中一次。"},
	"sk_crystal_spring": {"base_damage":14,"description":"最近敌人脚下的薄晶弹直，落点共 14 伤，弹起一名普通怪 0.6 秒。"},
	"sk_frost_powder": {"duration":1.1,"description":"向聚集普通怪撒霜，落点选最多两名各冻结 1.1 秒，无伤。"},
	"sk_wind_boots": {"description":"技能就绪时下一次普通闪避沿原方向额外移动最多 3 格，墙体截短。完成真实闪避才算发动。"},
	"sk_rift_wedge": {"base_damage":26,"description":"岩楔自最近敌人脚下朝其身后劈开地裂，沿线共 26 伤。"},
	"sk_sandcrystal_die": {"base_damage":9,"description":"方晶沿怪群方向翻三格，三次压地各共 9、9、10 伤，到尽头碎散。"},
	"sk_geode_jaws": {"base_damage":20,"description":"两侧晶齿合拢，共 20 伤；夹住最近一名普通怪 1 秒。"},
	"sk_quartz_reed": {"base_damage":32,"description":"在最近敌人脚下敲下一片倒伏石英，0.6 秒后弹起，沿敌人来向喷三片晶屑，总计共 32 伤；同敌最多中一次。"},
	"sk_obsidian_blade": {"base_damage":14,"targets":3,"description":"飞刃横扫前方，最多擦过三名不同敌人，依次 14、10、10 伤。"},
	"sk_mica_armor": {"absorb":6,"layers":3,"description":"有近敌且无旧甲时在身后生三片护甲，每次受击剥去一片，最多各吸收 6 点。"},
	"sk_iceland_prism": {"base_damage":38,"description":"朝最近敌人一次分出三束窄光，三束共享共 38 伤，同一敌人最多结算一次。"},
	"sk_calcite_anvil": {"base_damage":24,"description":"在怪群侧缘竖起晶砧，再横移半格拍向外侧，共 24 伤；可移动的最近两敌各向砧面朝向推 2 格。"},
	"sk_crystal_growth": {"base_damage":7,"count":6,"description":"朝怪群方向依序起六簇晶柱，每簇共 7 伤；敌人仍在下一簇范围时可再命中。"},
	"sk_soul_needle": {"base_damage":7,"count":1,"description":"向最近敌人每 2 秒射一针，连续三次依次 7、7、6 伤。每针实际扣血后各自判一次以太。"},
	"sk_spirit_gel": {"base_damage":16,"slow":0.3,"slow_duration":2,"description":"投一团灵胶，命中第一敌造成 16 伤，并减速 30% 持续 2 秒。"},
	"sk_renewal_flask": {"duration":2,"radius_units":1.25,"heal":3,"tick_interval":0.5,"description":"缺血时在脚下开 1.25 格药池，2 秒内每 0.5 秒为池内玩家回复 3 点，上限 12。"},
	"sk_shadow_shuttle": {"base_damage":13,"description":"检测到两只相邻敌人后从玩家脚下射梭，先撞第一敌、再弹第二敌，各 13 伤。"},
	"sk_dew_tonic": {"heal":14,"charge_time":2,"range_units":6,"description":"缺血且 6 格内有敌时，持续移动两秒并保持未受击，立即回复 14；受击打断。"},
	"sk_wraith_whale": {"base_damage":30,"description":"向怪群送出一股馏液，沸起的液浪向前扫过，每敌只结一次，共 30 伤。"},
	"sk_pulse_bandage": {"heal":16,"description":"战斗中有近敌时扣上绷带，2 秒后结算一次最多 16 治疗；期间真实受伤提前结算。原招仅在缺血时包扎。"},
	"sk_tuning_fork": {"base_damage":34,"radius_units":1.25,"description":"在最近敌人身边敲响音叉，声环扫过周围 1.25 格，共 34 伤，每敌一次。"},
	"sk_effigy_wax": {"base_damage":36,"description":"优先精英或首领，捏碎对应蜡像，单敌 36 伤。"},
	"sk_feather_draught": {"charge_time":1,"duration":2,"speed_bonus":0.76,"description":"有近敌且连续移动 1 秒后提高跑速，持续 2 秒；以基础步速 3.125 格/秒计加速 76%，最多额外走 4.75 格。"},
	"sk_dual_chamber_needle": {"base_damage":20,"heal":10,"description":"朝最近敌人射出双腔针，扎中造成 20 伤，并在落点留下 1 滴药；角色 3 秒内碰到药滴最多回复 10。"},
	"sk_vital_scales": {"base_damage":26,"heal":8,"description":"缺血时头顶出现天平，放出的药珠命中最近敌人造成 26 伤，实际扣血后另行回复最多 8。"},
}
const NEW_IDS := ["sk_sulfur_wick_lamp", "sk_roasting_sieve", "sk_drip_weir", "sk_siphon_tube", "sk_quartz_reed", "sk_calcite_anvil", "sk_pulse_bandage", "sk_dual_chamber_needle"]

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
	row.power = [1.0, 1.08, 1.16, 1.24, 1.32]
	return row

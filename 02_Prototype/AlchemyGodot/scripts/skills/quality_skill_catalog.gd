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

const TUNING := {
	"sk_thunder_salt": {"base_damage":10,"range_units":6,"description":"每 3 秒抛出闪电瓶，瓶子碎裂时引下闪电，对目标造成 10 点伤害。优先攻击 6 格内的精英或首领。"},
	"sk_fire_oil": {"base_damage":5.5,"duration":2,"tick_interval":0.5,"lay_time":2,"description":"附近有敌人时，移动留下持续燃烧的足迹。每段燃烧 2 秒，每 0.5 秒造成 5.5 点伤害，重叠处不会重复伤害。"},
	"sk_magnesium_ribbon": {"base_damage":24,"description":"朝怪群甩出弧形热熔带，白热火头沿带扫过，触及的敌人各命中一次，共 24 点伤害。"},
	"sk_brittle_mark": {"duration":2.5,"radius_units":1.4,"vulnerability":0.2,"description":"向怪群抛出脆化瓶，使 1.4 格内敌人易伤 2.5 秒，后续本体伤害增加 20%，最多额外造成 26 点伤害。药瓶本身不造成伤害。"},
	"sk_cinder_moths": {"base_damage":9,"description":"点亮最近敌人的灯芯，三只蛾从三个方向扑中该敌，依次 9、9、10 伤。目标死亡则余蛾散去。"},
	"sk_carbon_paper": {"base_damage":30,"description":"向敌人最密集的方向喷出扇形火焰，火舌由近及远扫过 4.5 格，每个敌人只命中一次，共 30 点伤害。"},
	"sk_ember_flail": {"base_damage":34,"description":"敌人进入近圈时，火锤绕当前施放点扫一整周后消散，擦中者共 34 伤。"},
	"sk_copper_stamp": {"base_damage":36,"description":"熔火印章升至怪群上方，0.45 秒后砸向锁定的位置，范围内共造成 36 点伤害。"},
	"sk_furnace_lens": {"base_damage":38,"range_units":5.5,"description":"朝最近敌人展开旋转法阵，蓄力后射出 5.5 格的贯穿射线，沿线共造成 38 点伤害。"},
	"sk_roasting_sieve": {"base_damage":10,"range_units":6,"description":"火星追向 6 格内最近敌人，命中后跳向 3 格内的下一名敌人，优先未命中者。落单时原地回弹，最多 4 击，每击 10 点伤害。"},
	"sk_blast_flask": {"base_damage":42,"radius_units":1.9,"description":"对最密集的可达怪群抛瓶，落地瞬间在 1.9 格内炸出共 42 伤，每敌一次。"},
	"sk_mist_flask": {"base_damage":0.0,"radius_units":1.5,"duration":2,"ticks":4,"slow":0.6,"description":"投出半径 1.5 格、持续 2 秒的迷雾。每名敌人首次入雾时减速 60%，持续 2 秒，不造成伤害。"},
	"sk_condensing_tube": {"base_damage":22,"radius_units":0.75,"description":"在最近敌人头顶凝结一颗沉重水滴并落下，落点 0.75 格内共 22 伤。"},
	"sk_flow_baffle": {"base_damage":16,"range_units":4.0,"description":"锁定 4 格内最近的敌人，0.7 秒后水泡破裂，造成 16 点伤害。普通怪被困到破泡，精英、首领和免控敌人仍可行动。"},
	"sk_wind_flask": {"base_damage":0,"description":"朝敌人最多的方向喷一扇风，最多 5 名普通怪各退 1.3 格，无伤。"},
	"sk_return_wind_powder": {"window":0.35,"description":"原闪避结束后 0.35 秒内可再次闪避，沿移动方向额外前行 3.5 格；无伤，未输入不消耗就绪。"},
	"sk_wash_bottle": {"base_damage":18,"description":"先抽击最近的敌人造成 12 点伤害，再从上往下甩鞭横扫，共 18 点伤害。同一敌人可分别受到两段伤害。"},
	"sk_gravity_stone": {"base_damage":18,"duration":1,"description":"落点连续牵引 1 秒，共 18 伤；距中心最近的最多 4 名普通怪各向内最多移 1 格。"},
	"sk_corrosive_flask": {"base_damage":6,"duration":3,"radius_units":1.75,"ticks":6,"slow":0,"description":"对怪群投一瓶药液，落地铺 1.75 格药池，3 秒内跳 6 次，每跳共 6 伤。"},
	"sk_mithril_drop": {"base_damage":19,"targets":3,"description":"从最近敌人弹向下一名不同敌人，最多三敌，依次 19、12、7 伤。没有下个目标则落地。"},
	"sk_siphon_tube": {"base_damage":14,"description":"用水链拉近最近的两名敌人，各造成 14 点伤害，各向中点移动最多 1.5 格。只有一名敌人时仍可造成伤害。"},
	"sk_mercury_ring": {"base_damage":42,"radius_units":3,"description":"有近敌时从脚下扩散水银环至 3 格，本轮共 42 伤，每敌至多命中一次。"},
	"sk_crystal_spring": {"base_damage":14,"description":"最近敌人脚下的薄晶弹直，落点共 14 伤，弹起一名普通怪 0.6 秒。"},
	"sk_frost_powder": {"duration":1.1,"description":"向普通怪投出冰晶，冻结落点附近最多两名普通怪 1.1 秒，不造成伤害。"},
	"sk_wind_boots": {"description":"技能就绪时下一次普通闪避沿原方向额外移动最多 3 格，墙体截短。完成真实闪避才算发动。"},
	"sk_rift_wedge": {"base_damage":26,"radius_units":1.0,"description":"五枚飞晶围绕最近敌人的位置旋转，0.3 秒后向内合击，半径 1 格内共造成 26 点伤害，每敌只中一次。"},
	"sk_sandcrystal_die": {"base_damage":9,"description":"朝怪群滚出一枚晶骰，连续翻滚三格，每次落地分别造成 9、9、10 点伤害。"},
	"sk_geode_jaws": {"base_damage":20,"description":"两片弧形晶牙从两侧合拢，造成 20 点伤害，夹住一名普通怪 1 秒。"},
	"sk_quartz_reed": {"base_damage":32,"description":"石英晶片从目标脚下弹起，0.6 秒后向前分射三片，共造成 32 点伤害，每敌只中一次。"},
	"sk_mica_armor": {"absorb":6,"layers":3,"description":"有近敌且无旧甲时在身后生三片护甲，每次受击剥去一片，最多各吸收 6 点。"},
	"sk_iceland_prism": {"base_damage":38,"description":"展开一面棱镜，朝最近敌人同时射出三束光，共造成 38 点伤害，每敌只中一次。"},
	"sk_calcite_anvil": {"base_damage":24,"description":"在怪群侧面立起晶壁，向外拍出半格，共造成 24 点伤害，将最近的两名可移动敌人推开 2 格。"},
	"sk_crystal_growth": {"base_damage":7,"count":6,"description":"朝怪群方向依序起六簇晶柱，每簇共 7 伤；敌人仍在下一簇范围时可再命中。"},
	"sk_soul_needle": {"base_damage":7,"count":1,"description":"向最近敌人每 2 秒射一针，连续三次依次 7、7、6 伤。每针实际扣血后各自判一次以太。"},
	"sk_spirit_gel": {"base_damage":16,"slow":0.3,"slow_duration":2,"description":"投一团灵胶，命中第一敌造成 16 伤，并减速 30% 持续 2 秒。"},
	"sk_renewal_flask": {"duration":2,"radius_units":1.25,"heal":3,"tick_interval":0.5,"description":"缺血时在脚下开 1.25 格药池，2 秒内每 0.5 秒为池内玩家回复 3 点，上限 12。"},
	"sk_shadow_shuttle": {"base_damage":13,"description":"检测到两只相邻敌人后从玩家脚下射梭，先撞第一敌、再弹第二敌，各 13 伤。"},
	"sk_dew_tonic": {"heal":14,"charge_time":2,"range_units":6,"description":"缺血且 6 格内有敌时，持续移动两秒并保持未受击，立即回复 14；受击打断。"},
	"sk_wraith_whale": {"base_damage":30,"description":"向怪群送出一股馏液，沸起的液浪向前扫过，每敌只结一次，共 30 伤。"},
	"sk_pulse_bandage": {"heal":16,"description":"战斗中有近敌时扣上绷带，2 秒后结算一次最多 16 治疗；期间真实受伤提前结算。原招仅在缺血时包扎。"},
	"sk_tuning_fork": {"base_damage":34,"radius_units":1.25,"description":"在最近敌人身边敲响音叉，声环扫过周围 1.25 格，共 34 伤，每敌一次。"},
	"sk_feather_draught": {"charge_time":1,"duration":2,"speed_bonus":0.76,"description":"有近敌且连续移动 1 秒后提高跑速，持续 2 秒；以基础步速 3.125 格/秒计加速 76%，最多额外走 4.75 格。"},
	"sk_dual_chamber_needle": {"base_damage":20,"heal":10,"speed":475,"return_speed":620,"return_ratio":0.5,"return_limit":3,"radius_units":0.75,"description":"射向最远的敌人，命中造成 20 点伤害。两股药流沿途卷回，最多再击中 3 名敌人，各造成 10 点伤害。回到身边时回复最多 10 点生命。"},
	"sk_vital_scales": {"base_damage":26,"heal":8,"description":"缺血时头顶出现天平，放出的药珠命中最近敌人造成 26 伤，实际扣血后另行回复最多 8。"},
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

extends RefCounted

const CHART := preload("res://scripts/skills/quality_skill_catalog.gd")
const GENERAL := ["split","quick","film","gather","concentrate","slowfield","stride","link","extract","overflow"]
const SPECIAL := [
	"burst","bounce","pierce","reversal","follow","decoy","focus","pin","store","trap","reserve_damage","gild",
	"damage_up","area_up","heal_up","control_time","cast_range","zone_time","push_distance","shot_speed","kill_chain",
	"rapid","volley","spread","orbit","pull","shatter","retort","imbue","crit_chance","crit_damage"
]
const NAMES := {
	"crit_chance": "暴击",
	"crit_damage": "爆伤",
	"split": "分裂",
	"rapid": "连射",
	"volley": "齐射",
	"kill_chain": "追击",
	"spread": "扩散",
	"pierce": "穿透",
	"bounce": "弹射",
	"reversal": "折返",
	"follow": "随行",
	"orbit": "环绕",
	"decoy": "诱影",
	"pull": "牵引",
	"push_distance": "推拉距离",
	"burst": "爆裂",
	"shatter": "碎裂",
	"retort": "反击",
	"link": "连心",
	"overflow": "溢流",
	"gild": "点金",
	"pin": "钉地",
	"extract": "萃能",
	"imbue": "浸染",
	"slowfield": "缓流",
	"damage_up": "强击",
	"quick": "速炼",
	"area_up": "扩域",
	"heal_up": "增效",
	"control_time": "延控",
	"cast_range": "施放距离",
	"zone_time": "场地持续时间",
	"shot_speed": "投射物速度",
	"focus": "聚束",
	"trap": "伏击",
	"store": "封存",
	"reserve_damage": "留剂",
	"concentrate": "浓炼",
	"stride": "步炼",
	"film": "护膜",
	"gather": "摄取",
}
const STAT_BONUSES := {
	"crit_chance": [.20,.35,.50],
	"crit_damage": [.60,1.05,1.50],
	"damage_up": [0.25,0.5,0.8],
	"area_up": [0.25,0.5,0.8],
	"heal_up": [0.3,0.55,0.85],
	"control_time": [0.35,0.65,1],
	"cast_range": [0.25,0.45,0.7],
	"zone_time": [0.75,1.5,2.5],
	"push_distance": [0.35,0.6,0.9],
	"shot_speed": [0.35,0.65,1],
}
const DESCRIPTIONS := {
	"crit_chance": "这招更容易暴击",
	"crit_damage": "暴击时打得更痛",
	"split": "多放几份，优先打不同敌人",
	"rapid": "追着目标连射，打倒就换人",
	"volley": "向左右两侧同时发出攻击",
	"kill_chain": "这招杀敌后，立刻再放一次",
	"spread": "让控制或易伤传给附近敌人",
	"pierce": "穿过敌人，继续打后排",
	"bounce": "命中后弹向附近的敌人",
	"reversal": "飞回来时再打一次",
	"follow": "地上的药区跟着你走",
	"orbit": "从背后绕身飞行。单装时碰敌即停，搭配其他符文时能沿途擦伤敌人",
	"decoy": "移动后留下残影引开小怪",
	"pull": "攻击前先把附近小怪拉到一起",
	"push_distance": "增加推开或拉近的距离",
	"burst": "每段攻击首次命中时都会爆炸",
	"shatter": "先控制或施加易伤，再打出碎片",
	"retort": "挡伤、擦身或回血后挨打会反击",
	"link": "打中一个，连着的敌人也受伤",
	"overflow": "多余的击杀伤害传给附近敌人",
	"gild": "杀敌多掉金币和经验，每招一次",
	"pin": "推拉或击飞后定住敌人",
	"extract": "捡经验球能缩短这招的冷却",
	"imbue": "碰到药区带上药效，否则增伤",
	"slowfield": "让身边的敌人和敌方飞弹变慢",
	"damage_up": "这招造成的伤害更高",
	"quick": "这招冷却得更快",
	"area_up": "扩大这招的作用范围",
	"heal_up": "这招能回更多血",
	"control_time": "这招能控制敌人更久",
	"cast_range": "这招能打到更远的敌人",
	"zone_time": "让地上的效果持续更久",
	"shot_speed": "射出去的攻击飞得更快",
	"focus": "把攻击集中成一记重击",
	"trap": "在附近设伏，敌人靠近就出招",
	"store": "存下多余的治疗，受伤自动回血",
	"reserve_damage": "存下部分伤害，下次出招用",
	"concentrate": "这招更强，但冷却延长10%",
	"stride": "移动时加快这招的冷却",
	"film": "施放时给自己套上护盾",
	"gather": "出招时吸来材料和经验球",
}
const WHITELIST := {
	"rapid": ["magic_bolt","sk_thunder_salt","sk_cinder_moths","sk_condensing_tube","sk_mithril_drop","sk_soul_needle","sk_spirit_gel","sk_dual_chamber_needle"],
	"volley": ["magic_bolt","sk_magnesium_ribbon","sk_carbon_paper","sk_furnace_lens","sk_condensing_tube","sk_soul_needle","sk_spirit_gel","sk_dual_chamber_needle"],
	"spread": ["sk_brittle_mark","sk_mist_flask","sk_flow_baffle","sk_wind_flask","sk_crystal_spring","sk_frost_powder","sk_geode_jaws","sk_spirit_gel"],
	"pierce": ["magic_bolt","sk_soul_needle","sk_spirit_gel","sk_shadow_shuttle","sk_dual_chamber_needle"],
	"bounce": ["magic_bolt","sk_thunder_salt","sk_cinder_moths","sk_condensing_tube","sk_flow_baffle","sk_soul_needle","sk_spirit_gel","sk_dual_chamber_needle","sk_vital_scales"],
	"reversal": ["magic_bolt","sk_magnesium_ribbon","sk_furnace_lens","sk_condensing_tube","sk_wash_bottle","sk_mithril_drop","sk_mercury_ring","sk_sandcrystal_die","sk_quartz_reed","sk_soul_needle","sk_spirit_gel","sk_shadow_shuttle","sk_wraith_whale"],
	"follow": ["sk_mist_flask","sk_gravity_stone","sk_corrosive_flask","sk_renewal_flask"],
	"orbit": ["magic_bolt","sk_cinder_moths","sk_condensing_tube","sk_mithril_drop","sk_quartz_reed","sk_soul_needle","sk_spirit_gel"],
	"decoy": ["sk_return_wind_powder","sk_wind_boots","sk_feather_draught"],
	"pull": ["sk_thunder_salt","sk_brittle_mark","sk_copper_stamp","sk_blast_flask","sk_mist_flask","sk_condensing_tube","sk_flow_baffle","sk_corrosive_flask","sk_crystal_spring","sk_frost_powder","sk_rift_wedge","sk_geode_jaws","sk_quartz_reed","sk_crystal_growth","sk_tuning_fork"],
	"push_distance": ["sk_wind_flask","sk_gravity_stone","sk_siphon_tube","sk_calcite_anvil"],
	"burst": ["magic_bolt","sk_thunder_salt","sk_magnesium_ribbon","sk_cinder_moths","sk_furnace_lens","sk_roasting_sieve","sk_condensing_tube","sk_flow_baffle","sk_wash_bottle","sk_mithril_drop","sk_siphon_tube","sk_crystal_spring","sk_sandcrystal_die","sk_quartz_reed","sk_soul_needle","sk_spirit_gel","sk_shadow_shuttle","sk_dual_chamber_needle","sk_vital_scales"],
	"shatter": ["sk_brittle_mark","sk_mist_flask","sk_flow_baffle","sk_wind_flask","sk_gravity_stone","sk_crystal_spring","sk_frost_powder","sk_geode_jaws","sk_calcite_anvil","sk_spirit_gel"],
	"retort": ["sk_return_wind_powder","sk_wind_boots","sk_mica_armor","sk_renewal_flask","sk_dew_tonic","sk_pulse_bandage","sk_feather_draught"],
	"pin": ["sk_wind_flask","sk_gravity_stone","sk_siphon_tube","sk_crystal_spring","sk_calcite_anvil"],
	"imbue": ["magic_bolt","sk_thunder_salt","sk_magnesium_ribbon","sk_cinder_moths","sk_carbon_paper","sk_furnace_lens","sk_condensing_tube","sk_wash_bottle","sk_mithril_drop","sk_sandcrystal_die","sk_quartz_reed","sk_iceland_prism","sk_soul_needle","sk_spirit_gel","sk_shadow_shuttle","sk_wraith_whale","sk_dual_chamber_needle","sk_vital_scales"],
	"area_up": ["sk_fire_oil","sk_magnesium_ribbon","sk_brittle_mark","sk_carbon_paper","sk_ember_flail","sk_copper_stamp","sk_furnace_lens","sk_blast_flask","sk_mist_flask","sk_condensing_tube","sk_wind_flask","sk_wash_bottle","sk_gravity_stone","sk_corrosive_flask","sk_mercury_ring","sk_crystal_spring","sk_frost_powder","sk_rift_wedge","sk_sandcrystal_die","sk_geode_jaws","sk_quartz_reed","sk_iceland_prism","sk_calcite_anvil","sk_crystal_growth","sk_renewal_flask","sk_wraith_whale","sk_tuning_fork","sk_dual_chamber_needle"],
	"heal_up": ["sk_renewal_flask","sk_dew_tonic","sk_pulse_bandage","sk_dual_chamber_needle","sk_vital_scales"],
	"control_time": ["sk_mist_flask","sk_flow_baffle","sk_crystal_spring","sk_frost_powder","sk_geode_jaws","sk_spirit_gel"],
	"cast_range": ["magic_bolt","sk_thunder_salt","sk_magnesium_ribbon","sk_brittle_mark","sk_cinder_moths","sk_carbon_paper","sk_copper_stamp","sk_furnace_lens","sk_roasting_sieve","sk_blast_flask","sk_mist_flask","sk_condensing_tube","sk_flow_baffle","sk_gravity_stone","sk_corrosive_flask","sk_mithril_drop","sk_siphon_tube","sk_crystal_spring","sk_frost_powder","sk_rift_wedge","sk_geode_jaws","sk_quartz_reed","sk_iceland_prism","sk_calcite_anvil","sk_soul_needle","sk_spirit_gel","sk_shadow_shuttle","sk_wraith_whale","sk_tuning_fork","sk_dual_chamber_needle","sk_vital_scales"],
	"zone_time": ["sk_fire_oil","sk_mist_flask","sk_gravity_stone","sk_corrosive_flask","sk_renewal_flask"],
	"shot_speed": ["magic_bolt","sk_thunder_salt","sk_brittle_mark","sk_cinder_moths","sk_roasting_sieve","sk_blast_flask","sk_mist_flask","sk_gravity_stone","sk_corrosive_flask","sk_mithril_drop","sk_frost_powder","sk_soul_needle","sk_spirit_gel","sk_shadow_shuttle","sk_dual_chamber_needle","sk_vital_scales"],
	"focus": ["magic_bolt","sk_thunder_salt","sk_cinder_moths","sk_carbon_paper","sk_furnace_lens","sk_roasting_sieve","sk_wash_bottle","sk_rift_wedge","sk_quartz_reed","sk_iceland_prism","sk_crystal_growth","sk_soul_needle","sk_spirit_gel"],
	"trap": ["sk_thunder_salt","sk_brittle_mark","sk_copper_stamp","sk_blast_flask","sk_mist_flask","sk_condensing_tube","sk_gravity_stone","sk_corrosive_flask","sk_crystal_spring","sk_frost_powder","sk_rift_wedge","sk_geode_jaws","sk_quartz_reed","sk_tuning_fork"],
	"store": ["sk_renewal_flask","sk_dew_tonic","sk_pulse_bandage","sk_dual_chamber_needle","sk_vital_scales"],
}
const PAIR_HINTS := {
	"area_up+focus": "向心收束 · 重击也会伤到目标身边的敌人",
	"cast_range+trap": "远布 · 能在更远的地方设伏",
	"shot_speed+trap": "灵敏伏击 · 敌人离得更远也能触发伏击",
	"area_up+spread": "外圈扩散 · 能传给更远处没中招的敌人",
	"pull+spread": "拉网 · 先拉拢敌人，再往更远处扩散",
	"quick+rapid": "急速连发 · 连射更快，还能多射一发",
	"rapid+volley": "连续齐射 · 每次补射也会向两侧开火",
	"cast_range+volley": "侧翼重击 · 最外侧两道攻击能打出80%伤害",
	"orbit+shot_speed": "疾旋 · 绕得更快，能扫到更多敌人",
	"focus+orbit": "聚束环绕 · 投射物变粗，绕行时也能打得更疼",
	"concentrate+imbue": "双层药性 · 借到药效也能多打15%伤害",
	"heal_up+retort": "反击回春 · 反击伤害的25%回血，最多6点",
	"retort+stride": "借力 · 反击一次，冷却按多走两格算",
	"damage_up+pull": "聚力重击 · 打刚拉来的敌人，第一击多打30%",
	"follow+pull": "回收 · 把小怪拉到你脚下的药区",
	"follow+split": "并行药区 · 分出的药区错开位置，跟着你走",
	"follow+trap": "巡回 · 药区先停半秒，再跟着你走",
	"crit_chance+crit_damage": "一击必中 · 连续3次没暴击，下一击必暴击",
	"burst+crit_chance": "暴烈 · 首击暴击，第一次爆炸增伤35%",
	"bounce+pierce": "沿途分针 · 穿透敌人时还能弹向其他目标",
	"burst+pierce": "沿线起爆 · 穿过的前两个敌人也会引发爆炸",
	"bounce+burst": "越跳越响 · 弹得越多，炸得越广，最多炸3次",
	"burst+reversal": "回程引爆 · 改在飞回时引爆，首爆伤害更高",
	"pierce+reversal": "回针带人 · 飞回来时把沿途的小怪拉向你",
	"focus+split": "合为一击 · 分出的攻击合成一记更强的重击",
	"focus+volley": "扇面收尖 · 两侧攻击合拢，一起打向同一目标",
	"focus+rapid": "连续重击 · 最后一发打中原目标，伤害更高",
	"orbit+split": "卫星弹 · 多发一起绕着你转，圈子更大",
	"orbit+reversal": "回收护路 · 飞回时再扫半圈，补打漏掉的敌人",
	"area_up+follow": "沿途留药 · 走过的地方也会留下药效",
	"split+trap": "连锁布阵 · 一处触发，附近的伏击跟着发动",
	"pull+trap": "收网 · 伏击触发时，先拉拢小怪再出招",
	"burst+pull": "合心炸 · 拉动至少2只小怪，首爆增伤25%",
	"pin+push_distance": "撞墙钉 · 敌人撞墙后会被定住更久",
	"shatter+spread": "裂痕接力 · 被波及的敌人也会留下裂痕",
	"control_time+shatter": "迟碎 · 裂痕留得更久，早点打碎多一片",
	"decoy+slowfield": "留阵脱身 · 残影也会让周围敌人减速",
	"film+retort": "挡反 · 护盾挡伤就反击，全部挡下更强",
	"film+store": "自动护身 · 护盾不够时，用一份存药挡伤",
	"link+overflow": "沿线转移 · 多余伤害传给连线上血最多的敌人",
	"burst+kill_chain": "炸杀再投 · 炸死敌人也能触发追击",
	"rapid+reserve_damage": "压轴一击 · 存下的伤害加到最后一发上",
	"gather+gild": "即时收药 · 自动捡起点金额外掉的金币和经验",
	"extract+gather": "入袋回转 · 一次吸来3颗经验球，冷却再减5%",
	"follow+zone_time": "药效收尾 · 药区最后会在原地多留半秒",
}
const ROUTES := {
	"magic_bolt": [["pierce","bounce"],["orbit","reversal"]],
	"sk_thunder_salt": [["burst","kill_chain"],["focus","rapid"]],
	"sk_fire_oil": [["stride","zone_time"],["split","area_up"]],
	"sk_magnesium_ribbon": [["crit_chance","crit_damage"],["volley","burst"]],
	"sk_brittle_mark": [["spread","shatter"],["pull","trap"]],
	"sk_cinder_moths": [["bounce","burst"],["focus","reserve_damage"]],
	"sk_carbon_paper": [["volley","area_up"],["focus","imbue"]],
	"sk_ember_flail": [["crit_chance","crit_damage"],["split","reserve_damage"]],
	"sk_copper_stamp": [["split","pull"],["trap","area_up"]],
	"sk_furnace_lens": [["cast_range","volley"],["focus","burst"]],
	"sk_roasting_sieve": [["burst","kill_chain"],["focus","reserve_damage"]],
	"sk_blast_flask": [["trap","split"],["pull","concentrate"]],
	"sk_mist_flask": [["follow","area_up"],["trap","pull"]],
	"sk_condensing_tube": [["orbit","reversal"],["pull","burst"]],
	"sk_flow_baffle": [["spread","control_time"],["bounce","burst"]],
	"sk_wind_flask": [["push_distance","pin"],["spread","shatter"]],
	"sk_return_wind_powder": [["decoy","slowfield"],["film","retort"]],
	"sk_wash_bottle": [["crit_chance","crit_damage"],["focus","area_up"]],
	"sk_gravity_stone": [["follow","zone_time"],["pin","shatter"]],
	"sk_corrosive_flask": [["follow","area_up"],["trap","pull"]],
	"sk_mithril_drop": [["orbit","shot_speed"],["rapid","burst"]],
	"sk_siphon_tube": [["pin","burst"],["link","push_distance"]],
	"sk_mercury_ring": [["reversal","area_up"],["crit_chance","crit_damage"]],
	"sk_crystal_spring": [["trap","pin"],["pull","burst"]],
	"sk_frost_powder": [["spread","shatter"],["trap","pull"]],
	"sk_wind_boots": [["stride","retort"],["film","retort"]],
	"sk_rift_wedge": [["pull","area_up"],["focus","trap"]],
	"sk_sandcrystal_die": [["crit_chance","crit_damage"],["burst","kill_chain"]],
	"sk_geode_jaws": [["pull","trap"],["control_time","shatter"]],
	"sk_quartz_reed": [["focus","reserve_damage"],["orbit","burst"]],
	"sk_mica_armor": [["film","retort"],["split","concentrate"]],
	"sk_iceland_prism": [["focus","imbue"],["split","area_up"]],
	"sk_calcite_anvil": [["push_distance","pin"],["shatter","area_up"]],
	"sk_crystal_growth": [["focus","area_up"],["focus","pull"]],
	"sk_soul_needle": [["pierce","bounce"],["orbit","reversal"]],
	"sk_spirit_gel": [["bounce","burst"],["spread","shatter"]],
	"sk_renewal_flask": [["follow","zone_time"],["store","film"]],
	"sk_shadow_shuttle": [["pierce","reversal"],["concentrate","imbue"]],
	"sk_dew_tonic": [["stride","heal_up"],["store","film"]],
	"sk_wraith_whale": [["concentrate","imbue"],["split","imbue"]],
	"sk_pulse_bandage": [["store","film"],["retort","slowfield"]],
	"sk_tuning_fork": [["trap","pull"],["split","area_up"]],
	"sk_feather_draught": [["stride","retort"],["film","retort"]],
	"sk_dual_chamber_needle": [["pierce","bounce"],["imbue","heal_up"]],
	"sk_vital_scales": [["bounce","burst"],["store","heal_up"]],
}
const TIERS := {
	"crit_chance": ["暴击率 +20%","暴击率 +35%","暴击率 +50%"],
	"crit_damage": ["暴击伤害 +60%","暴击伤害 +105%","暴击伤害 +150%"],
	"split": ["多1份，效果为35%","多2份，每份35%","多3份，每份35%"],
	"rapid": ["补1发，伤害45%","补2发，每发40%","补3发，每发35%"],
	"volley": ["每侧1道，伤害55%","每侧2道，伤害55%","每侧3道，伤害55%"],
	"kill_chain": ["连同首次最多4次","连同首次最多5次","最多6次，最后一击全伤"],
	"spread": ["2格内再传2人","2.5格内再传3人","3格内再传4人"],
	"pierce": ["再穿3人，伤害70%","再穿6人，伤害70%","射程内能一直穿透"],
	"bounce": ["再弹2次，伤害55%","再弹4次，伤害60%","再弹6次，最后分叉"],
	"reversal": ["回程伤害60%","回程伤害75%","回程伤害90%，会转向"],
	"follow": ["范围不变","持续时间 +25%","持续时间 +50%，留药痕"],
	"orbit": ["绕半圈，搭配时擦伤30%","绕1圈，搭配时擦伤40%","绕更大一圈，搭配时擦伤50%"],
	"decoy": ["引开3只，持续2秒","引开5只，持续2.5秒","引开7只，3秒后推开"],
	"pull": ["3.5格内最多拉4只","4格内最多拉6只","4.5格内最多拉8只"],
	"push_distance": ["距离 +35%","距离 +60%","距离 +90%，撞墙停顿"],
	"burst": ["首爆伤害45%，之后减半","首爆伤害60%，之后减半","首爆75%，外圈再震一次"],
	"shatter": ["飞出2片，每片25%","飞出3片，每片30%","飞出4片，每片35%"],
	"retort": ["反击造成12点伤害","反击造成19点伤害","反击26点，波及两侧"],
	"link": ["连2人，传递30%伤害","连3人，传递40%伤害","连4人，传递50%伤害"],
	"overflow": ["转移65%伤害","转移85%伤害","全部转移，可分给两人"],
	"gild": ["多1金币、1经验","多1金币、2经验","多2金币、2经验，自动捡"],
	"pin": ["定身0.8秒","定身1.2秒","定身1.6秒，再减速1秒"],
	"extract": ["每颗减少8%冷却","每颗减少12%冷却","每颗减16%，首颗减20%"],
	"imbue": ["附加药效100%","附加药效140%","药效180%，可附两次"],
	"slowfield": ["减速35%，持续2秒","减速50%，持续2.5秒","减速65%，持续3秒"],
	"damage_up": ["伤害 +25%","伤害 +50%","伤害 +80%"],
	"quick": ["冷却时间 -20%","冷却时间 -35%","冷却时间 -50%"],
	"area_up": ["范围 +25%","范围 +50%","范围 +80%"],
	"heal_up": ["治疗量 +30%","治疗量 +55%","治疗量 +85%"],
	"control_time": ["控制时间 +35%","控制时间 +65%","控制时间 +100%"],
	"cast_range": ["距离 +25%","距离 +45%","距离 +70%"],
	"zone_time": ["持续时间 +0.75秒","持续时间 +1.5秒","持续时间 +2.5秒"],
	"shot_speed": ["飞行速度 +35%","飞行速度 +65%","飞行速度 +100%"],
	"focus": ["重击伤害 +35%","重击伤害 +65%","重击伤害 +100%"],
	"trap": ["最多3处，感应1.75格","最多4处，感应2格","最多5处，可连环触发"],
	"store": ["存下65%","存下85%","全部存下，最多两份"],
	"reserve_damage": ["最高单次伤害的25%","最高单次伤害的40%","最高单次伤害的60%"],
	"concentrate": ["效果 +35%","效果 +60%","效果 +90%"],
	"stride": ["每走1格减0.12秒","每走1格减0.2秒","每走1格减0.28秒"],
	"film": ["6点护盾，持续2.5秒","10点护盾，持续3秒","15点护盾，持续3.5秒"],
	"gather": ["吸取范围4格","吸取范围6格","吸取范围8格，速度翻倍"],
}
const NO_DAMAGE := ["sk_mist_flask","sk_brittle_mark","sk_frost_powder","sk_wind_flask","sk_feather_draught","sk_wind_boots","sk_return_wind_powder","sk_renewal_flask","sk_dew_tonic","sk_mica_armor","sk_pulse_bandage"]
const SOCKET_COUNT := 3
const TEN_BOLT_SOCKET_COUNT := 10
const NEW := CHART.NEW_IDS

static func chain_limit(level: int) -> int:
	return 3 + mini(level, 3) if level > 0 else 1

static func stat_bonus(rune: String, level: int) -> float:
	if level < 1 or level > 3 or not STAT_BONUSES.has(rune):
		return 0.0
	return float(STAT_BONUSES[rune][level - 1])

static func supports(host: String, rune: String) -> bool:
	if host != "magic_bolt" and not CHART.SKILLS.has(host):
		return false
	if rune in GENERAL:
		return true
	if rune in ["gild","reserve_damage","damage_up","kill_chain","crit_chance","crit_damage"]:
		return host not in NO_DAMAGE
	return host in WHITELIST.get(rune, [])

static func host_name(host: String) -> String:
	if host == "magic_bolt":
		return "魔法弹"
	return CHART.title(host)

static func socket_count(host: String, ten_bolt_slots: bool) -> int:
	if host == "magic_bolt":
		return TEN_BOLT_SOCKET_COUNT if ten_bolt_slots else 0
	return SOCKET_COUNT

static func supported_slots(host: String, rune: String, ten_bolt_slots: bool) -> Array:
	if not supports(host,rune):
		return []
	return range(socket_count(host,ten_bolt_slots))

static func recommendations(host: String) -> Array:
	return ROUTES.get(host, []).duplicate(true)

static func pair_hint(a: String, b: String) -> String:
	return str(PAIR_HINTS.get(a + "+" + b if a < b else b + "+" + a, ""))

static func tier_hint(rune: String, level: int) -> String:
	if not TIERS.has(rune):
		return ""
	return str(TIERS[rune][clampi(level-1,0,2)])

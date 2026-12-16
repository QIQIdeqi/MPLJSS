extends RefCounted

const CHART := preload("res://scripts/skills/quality_skill_catalog.gd")
const GENERAL := ["split","quick","film","gather","concentrate","slowfield","stride","link","extract","overflow"]
const SPECIAL := [
	"burst","bounce","pierce","reversal","follow","decoy","focus","pin","store","trap","reserve_damage","gild",
	"damage_up","area_up","heal_up","control_time","cast_range","zone_time","push_distance","shot_speed","kill_chain"
]
const NAMES := {"split":"分裂","quick":"速炼","film":"护膜","gather":"摄取","concentrate":"浓炼","slowfield":"缓流","stride":"步炼","link":"连心","extract":"萃能","overflow":"溢流","burst":"爆裂","bounce":"弹射","pierce":"穿透","reversal":"折返","follow":"随行","decoy":"诱影","focus":"聚束","pin":"钉地","store":"封存","trap":"伏击","reserve_damage":"留剂","gild":"点金","kill_chain":"追击",
	"damage_up":"强击", "area_up":"扩域", "heal_up":"增效", "control_time":"延控",
	"cast_range":"施放距离", "zone_time":"场地持续时间", "push_distance":"推拉距离", "shot_speed":"投射物速度"}
## Fractional increases for scaled stats; zone_time adds seconds at the original cadence.
const STAT_BONUSES := {
	"damage_up":[0.10, 0.16, 0.22],
	"area_up":[0.08, 0.14, 0.20],
	"heal_up":[0.15, 0.25, 0.35],
	"control_time":[0.15, 0.25, 0.35],
	"cast_range":[0.10, 0.20, 0.30],
	"zone_time":[0.5, 1.0, 1.5],
	"push_distance":[0.15, 0.30, 0.45],
	"shot_speed":[0.20, 0.35, 0.50],
}
const DESCRIPTIONS := {
	"kill_chain":"击杀后立即再放一次，群杀只触发一次。含首次最多连放 4／5／6 次。",
	"damage_up":"本技能直接和持续伤害提高 10／16／22%。",
	"area_up":"本技能实际生效的半径或宽度增加 8／14／20%。",
	"heal_up":"本技能的治疗量提高 15／25／35%。",
	"control_time":"本技能施加的减速、冻结或夹持时间延长 15／25／35%。",
	"cast_range":"本技能施放距离增加 10／20／30%，可从更远处选中目标。",
	"zone_time":"本技能的场地多保留 0.5／1／1.5 秒，按原有间隔继续生效。",
	"push_distance":"本技能推开或拉动敌人的距离增加 15／30／45%。",
	"shot_speed":"本技能的投射物飞行速度提高 20／35／50%，更早抵达目标。",
	"split":"再释放一次；整轮冷却为原来的 170／156／140%。",
	"quick":"冷却缩短 15／22／30%。",
	"film":"发动时获得 4／7／10 点护盾，持续 2 秒。",
	"gather":"收拢 2.5／4／6 格内的材料和经验球。",
	"concentrate":"主效果增强 30／45／60%，冷却延长 25%。",
	"slowfield":"身边敌人和敌弹减速 25／40／55%，持续 2 秒。",
	"stride":"改为步行恢复，所需路程为原冷却可行距离的 75／65／55%。",
	"link":"连起两敌，单独打伤一端时传递 20／35／50% 实伤。",
	"extract":"每颗经验球恢复本招完整冷却的 5／8／10%。",
	"overflow":"过量击杀向另一敌转移 50／75／100% 余伤。",
	"burst":"首击炸伤邻敌，半径为基准的 150／170／200%。",
	"bounce":"从首个敌人再弹向 1／2／3 个新敌人。",
	"pierce":"贯穿前排再打中最多 1／2／3 敌。",
	"reversal":"回程再次命中，伤害为去程的 60／75／90%。",
	"follow":"持续区随身，半径为原来的 60／75／90%。",
	"decoy":"机动后留影 1.5 秒，最多引走 2／4／6 名普通怪。",
	"focus":"把多路攻击收束到一敌，单敌基准伤害 ×1.30／1.55／1.80。",
	"pin":"位移结束后将普通怪钉住 0.6／1.0／1.4 秒。",
	"store":"满血时储存一次治疗的 60／80／100%。",
	"trap":"脚下埋伏，最多同时保留 1／2／3 处，各持续 18 秒。",
	"reserve_damage":"储存本次实伤的 15／25／35%，补入下次本体伤害。",
	"gild":"本招击杀额外掉落 1 金1经验／1金2经验／2金2经验。"
}
const WHITELIST := {
	"area_up": [
		"sk_fire_oil", "sk_mercury_ring", "sk_wind_flask", "sk_renewal_flask", "sk_frost_powder",
		"sk_blast_flask", "sk_brittle_mark", "sk_corrosive_flask", "sk_mist_flask", "sk_gravity_stone",
		"sk_crystal_growth", "sk_quartz_reed", "sk_calcite_anvil", "sk_carbon_paper",
		"sk_furnace_lens", "sk_condensing_tube", "sk_wash_bottle", "sk_crystal_spring",
		"sk_rift_wedge", "sk_tuning_fork", "sk_copper_stamp", "sk_geode_jaws", "sk_ember_flail",
		"sk_magnesium_ribbon", "sk_iceland_prism", "sk_sandcrystal_die", "sk_wraith_whale", "sk_dual_chamber_needle"
	],
	"heal_up": [
		"sk_renewal_flask", "sk_dew_tonic", "sk_dual_chamber_needle", "sk_pulse_bandage", "sk_vital_scales"
	],
	"control_time": [
		"sk_frost_powder", "sk_spirit_gel", "sk_mist_flask", "sk_crystal_spring",
		"sk_geode_jaws", "sk_flow_baffle"
	],
	"cast_range": [
		"magic_bolt", "sk_thunder_salt", "sk_frost_powder", "sk_blast_flask", "sk_brittle_mark",
		"sk_mithril_drop", "sk_gravity_stone", "sk_corrosive_flask", "sk_mist_flask",
		"sk_spirit_gel", "sk_soul_needle", "sk_roasting_sieve",
		"sk_siphon_tube", "sk_quartz_reed", "sk_calcite_anvil", "sk_dual_chamber_needle", "sk_carbon_paper",
		"sk_furnace_lens", "sk_condensing_tube", "sk_flow_baffle", "sk_crystal_spring", "sk_rift_wedge",
		"sk_tuning_fork", "sk_magnesium_ribbon", "sk_cinder_moths", "sk_copper_stamp", "sk_geode_jaws",
		"sk_shadow_shuttle", "sk_wraith_whale", "sk_vital_scales", "sk_iceland_prism"
	],
	"zone_time": [
		"sk_fire_oil", "sk_renewal_flask", "sk_corrosive_flask", "sk_mist_flask"
	],
	"push_distance": [
		"sk_wind_flask", "sk_calcite_anvil", "sk_gravity_stone", "sk_siphon_tube"
	],
	"shot_speed": [
		"magic_bolt", "sk_thunder_salt", "sk_frost_powder", "sk_blast_flask", "sk_brittle_mark",
		"sk_mithril_drop", "sk_gravity_stone", "sk_corrosive_flask", "sk_mist_flask",
		"sk_spirit_gel", "sk_soul_needle", "sk_dual_chamber_needle", "sk_shadow_shuttle", "sk_vital_scales",
		"sk_cinder_moths", "sk_roasting_sieve"
	],
	"burst":["sk_flow_baffle","sk_thunder_salt","sk_cinder_moths"],
	"bounce":["sk_spirit_gel","sk_vital_scales","sk_dual_chamber_needle"],
	"pierce":["sk_soul_needle","magic_bolt"],
	"reversal":["sk_magnesium_ribbon","sk_sandcrystal_die","sk_wraith_whale","sk_wash_bottle"],
	"follow":["sk_renewal_flask","sk_mist_flask","sk_corrosive_flask"],
	"decoy":["sk_wind_boots","sk_return_wind_powder","sk_feather_draught"],
	"focus":["sk_iceland_prism","sk_carbon_paper","sk_wash_bottle","sk_roasting_sieve"],
	"pin":["sk_wind_flask","sk_crystal_spring","sk_siphon_tube","sk_calcite_anvil"],
	"store":["sk_dew_tonic","sk_vital_scales","sk_pulse_bandage"],
	"trap":["sk_condensing_tube","sk_copper_stamp","sk_crystal_spring","sk_tuning_fork","sk_geode_jaws","sk_blast_flask","sk_quartz_reed"]
}
const NO_DAMAGE := ["sk_mist_flask","sk_brittle_mark","sk_frost_powder","sk_wind_flask","sk_feather_draught","sk_wind_boots","sk_return_wind_powder","sk_renewal_flask","sk_dew_tonic","sk_mica_armor","sk_pulse_bandage"]
const SOCKET_COUNT := 5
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
	if rune in ["gild","reserve_damage","damage_up","kill_chain"]:
		return host not in NO_DAMAGE
	return host in WHITELIST.get(rune, [])

static func host_name(host: String) -> String:
	if host == "magic_bolt":
		return "魔法弹"
	return CHART.title(host)

static func socket_count(host: String, ten_bolt_slots: bool) -> int:
	return TEN_BOLT_SOCKET_COUNT if host == "magic_bolt" and ten_bolt_slots else SOCKET_COUNT

static func supported_slots(host: String, rune: String, ten_bolt_slots: bool) -> Array:
	if not supports(host,rune):
		return []
	return range(socket_count(host,ten_bolt_slots))

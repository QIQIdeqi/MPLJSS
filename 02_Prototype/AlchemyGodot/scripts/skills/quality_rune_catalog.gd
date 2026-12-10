extends RefCounted

const CHART := preload("res://scripts/skills/quality_skill_catalog.gd")
const GENERAL := ["split","quick","film","gather","concentrate","slowfield","stride","link","extract","overflow"]
const SPECIAL := [
	"burst","bounce","pierce","reversal","follow","decoy","focus","pin","store","trap","reserve_damage","gild",
	"damage_up","area_up","heal_up","control_time","cast_range","zone_time","push_distance","shot_speed"
]
const NAMES := {"split":"分裂","quick":"速炼","film":"护膜","gather":"摄取","concentrate":"浓炼","slowfield":"缓流","stride":"步炼","link":"连心","extract":"萃能","overflow":"溢流","burst":"爆裂","bounce":"弹射","pierce":"穿透","reversal":"折返","follow":"随行","decoy":"诱影","focus":"聚束","pin":"钉地","store":"封存","trap":"伏击","reserve_damage":"留剂","gild":"点金",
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
	"damage_up":"本技能直接和持续伤害提高 10／16／22%。",
	"area_up":"本技能实际生效的半径或宽度增加 8／14／20%。",
	"heal_up":"本技能的治疗量提高 15／25／35%。",
	"control_time":"本技能施加的减速、冻结或夹持时间延长 15／25／35%。",
	"cast_range":"本技能施放距离增加 10／20／30%，可从更远处选中目标。",
	"zone_time":"本技能的场地多保留 0.5／1／1.5 秒，按原有间隔继续生效。",
	"push_distance":"本技能推开或拉动敌人的距离增加 15／30／45%。",
	"shot_speed":"本技能的投射物飞行速度提高 20／35／50%，更早抵达目标。",
	"split":"再释放一次；整轮冷却为原来的 170／156／140%。完成追加时支援反应。",
	"quick":"冷却缩短 15／22／30%。完成缩短后的冷却并再次发动时支援反应。",
	"film":"发动时获得 4／7／10 点护盾，持续 2 秒。实际挡伤时支援反应。",
	"gather":"收拢 2.5／4／6 格内的材料和经验球。实际收取吸来的掉落时支援反应。",
	"concentrate":"主效果增强 30／45／60%，冷却延长 25%。主效果实际生效时支援反应。",
	"slowfield":"身边敌人和敌弹减速 25／40／55%，持续 2 秒。实际减速时支援反应。",
	"stride":"改为步行恢复，所需路程为原冷却可行距离的 75／65／55%。走到就绪时支援反应。",
	"link":"连起两敌，单独打伤一端时传递 20／35／50% 实伤。传伤扣血时支援反应。",
	"extract":"每颗经验球恢复本招完整冷却的 5／8／10%。真实缩短冷却时支援反应。",
	"overflow":"过量击杀向另一敌转移 50／75／100% 余伤。转移成功时支援反应。",
	"burst":"首击炸伤邻敌，半径为基准的 150／170／200%。炸伤另一敌时支援反应。",
	"bounce":"从首个敌人再弹向 1／2／3 个新敌人。下一跳命中时支援反应。",
	"pierce":"贯穿前排再打中最多 1／2／3 敌。打中后排时支援反应。",
	"reversal":"回程再次命中，伤害为去程的 60／75／90%。回程命中时支援反应。",
	"follow":"持续区随身，半径为原来的 60／75／90%。移动半格后区域生效时支援反应。",
	"decoy":"机动后留影 1.5 秒，最多引走 2／4／6 名普通怪。改变敌人追逐目标时支援反应。",
	"focus":"把多路攻击收束到一敌，单敌基准伤害 ×1.30／1.55／1.80。重击生效时支援反应。",
	"pin":"位移结束后将普通怪钉住 0.6／1.0／1.4 秒。实际定住敌人时支援反应。",
	"store":"满血时储存一次治疗的 60／80／100%。受伤后兑现回血时支援反应。",
	"trap":"脚下埋伏，最多同时保留 1／2／3 处，各持续 18 秒。实际踩中时支援反应。",
	"reserve_damage":"储存本次实伤的 15／25／35%，补入下次本体伤害。额外扣血时支援反应。",
	"gild":"本招击杀额外掉落 1 金1经验／1金2经验／2金2经验。实际发放时支援反应。"
}
const WHITELIST := {
	"area_up": [
		"sk_fire_oil", "sk_mercury_ring", "sk_wind_flask", "sk_renewal_flask", "sk_frost_powder",
		"sk_blast_flask", "sk_brittle_mark", "sk_corrosive_flask", "sk_mist_flask", "sk_gravity_stone",
		"sk_crystal_growth", "sk_drip_weir", "sk_quartz_reed", "sk_calcite_anvil", "sk_carbon_paper",
		"sk_furnace_lens", "sk_condensing_tube", "sk_wash_bottle", "sk_flow_baffle", "sk_crystal_spring",
		"sk_rift_wedge", "sk_tuning_fork", "sk_copper_stamp", "sk_geode_jaws", "sk_ember_flail",
		"sk_magnesium_ribbon", "sk_iceland_prism", "sk_sandcrystal_die", "sk_wraith_whale"
	],
	"heal_up": [
		"sk_renewal_flask", "sk_dew_tonic", "sk_dual_chamber_needle", "sk_pulse_bandage", "sk_vital_scales"
	],
	"control_time": [
		"sk_frost_powder", "sk_spirit_gel", "sk_mist_flask", "sk_drip_weir", "sk_crystal_spring",
		"sk_geode_jaws"
	],
	"cast_range": [
		"magic_bolt", "sk_thunder_salt", "sk_frost_powder", "sk_blast_flask", "sk_brittle_mark",
		"sk_mithril_drop", "sk_gravity_stone", "sk_corrosive_flask", "sk_mist_flask", "sk_obsidian_blade",
		"sk_spirit_gel", "sk_soul_needle", "sk_sulfur_wick_lamp", "sk_roasting_sieve", "sk_drip_weir",
		"sk_siphon_tube", "sk_quartz_reed", "sk_calcite_anvil", "sk_dual_chamber_needle", "sk_carbon_paper",
		"sk_furnace_lens", "sk_condensing_tube", "sk_crystal_spring", "sk_rift_wedge", "sk_effigy_wax",
		"sk_tuning_fork", "sk_magnesium_ribbon", "sk_cinder_moths", "sk_copper_stamp", "sk_geode_jaws",
		"sk_shadow_shuttle", "sk_wraith_whale", "sk_vital_scales", "sk_iceland_prism"
	],
	"zone_time": [
		"sk_fire_oil", "sk_renewal_flask", "sk_corrosive_flask", "sk_mist_flask", "sk_drip_weir"
	],
	"push_distance": [
		"sk_wind_flask", "sk_flow_baffle", "sk_calcite_anvil", "sk_gravity_stone", "sk_siphon_tube"
	],
	"shot_speed": [
		"magic_bolt", "sk_thunder_salt", "sk_frost_powder", "sk_blast_flask", "sk_brittle_mark",
		"sk_mithril_drop", "sk_gravity_stone", "sk_corrosive_flask", "sk_mist_flask", "sk_obsidian_blade",
		"sk_spirit_gel", "sk_soul_needle", "sk_dual_chamber_needle", "sk_shadow_shuttle", "sk_vital_scales",
		"sk_cinder_moths"
	],
	"burst":["sk_thunder_salt","sk_cinder_moths","sk_effigy_wax","sk_sulfur_wick_lamp"],
	"bounce":["sk_spirit_gel","sk_vital_scales","sk_dual_chamber_needle"],
	"pierce":["sk_soul_needle","magic_bolt"],
	"reversal":["sk_magnesium_ribbon","sk_sandcrystal_die","sk_wraith_whale","sk_wash_bottle"],
	"follow":["sk_renewal_flask","sk_mist_flask","sk_corrosive_flask","sk_drip_weir"],
	"decoy":["sk_wind_boots","sk_return_wind_powder","sk_feather_draught"],
	"focus":["sk_iceland_prism","sk_carbon_paper","sk_wash_bottle","sk_roasting_sieve"],
	"pin":["sk_wind_flask","sk_flow_baffle","sk_crystal_spring","sk_siphon_tube","sk_calcite_anvil"],
	"store":["sk_dew_tonic","sk_vital_scales","sk_pulse_bandage"],
	"trap":["sk_condensing_tube","sk_copper_stamp","sk_crystal_spring","sk_tuning_fork","sk_geode_jaws","sk_blast_flask","sk_quartz_reed"]
}
const NO_DAMAGE := ["sk_brittle_mark","sk_frost_powder","sk_wind_flask","sk_feather_draught","sk_wind_boots","sk_return_wind_powder","sk_renewal_flask","sk_dew_tonic","sk_mica_armor","sk_pulse_bandage"]
const TWO_GENERAL := ["sk_brittle_mark","sk_frost_powder","sk_mica_armor"]
const NEW := CHART.NEW_IDS

static func stat_bonus(rune: String, level: int) -> float:
	if level < 1 or level > 3 or not STAT_BONUSES.has(rune):
		return 0.0
	return float(STAT_BONUSES[rune][level - 1])

static func supports(host: String, rune: String) -> bool:
	if host != "magic_bolt" and not CHART.SKILLS.has(host):
		return false
	if rune in GENERAL:
		return true
	if rune in ["gild","reserve_damage","damage_up"]:
		return host not in NO_DAMAGE
	return host in WHITELIST.get(rune, [])

static func host_name(host: String) -> String:
	if host == "magic_bolt":
		return "魔法弹"
	return CHART.title(host)

static func supported_slots(host: String, rune: String, ten_bolt_slots: bool) -> Array:
	if not supports(host,rune):
		return []
	if host == "magic_bolt" and ten_bolt_slots:
		return range(10)
	if rune in SPECIAL:
		return [1]
	return [0,1] if host in TWO_GENERAL else [0]

static func slot_type_name(host: String, slot: int, ten_bolt_slots: bool) -> String:
	if host == "magic_bolt" and ten_bolt_slots:
		return "通用／专用"
	if slot == 0:
		return "通用"
	if host in TWO_GENERAL:
		return "通用／专用" if SPECIAL.any(func(rune): return supports(host, rune)) else "通用"
	return "专用"

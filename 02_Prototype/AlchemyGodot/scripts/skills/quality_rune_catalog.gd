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
	"crit_chance": "本招暴击率增加20／35／50个百分点，最高100%。仅本体判定。",
	"crit_damage": "本招暴击伤害倍率加60／105／150个百分点。角色基础150%时，暴击造成210／255／300%伤害。",
	"split": "同拍多放1／2／3份，各35%，不延长冷却。优先分打，单敌只多吃一份。",
	"rapid": "对首个目标间隔0.12秒补1／2／3发，各45／40／35%。目标倒下后，未发出的补弹转向其2.5格内的敌人，三级可转向原射程内的敌人。",
	"volley": "向左右各展开1／2／3道攻击，侧路55%，同敌只取最高一路。",
	"kill_chain": "击杀立即追击，爆裂击杀也算。含首轮至多4／5／6波，追击伤害60%，三级末波100%。",
	"spread": "状态再传给附近2／3／4名敌人，时长60／75／90%。",
	"pierce": "穿过首敌后继续打3／6／不限个目标，后排承受70%伤害。",
	"bounce": "命中后再弹2／4／6次，伤害55／60／65%，三级末跳分叉。",
	"reversal": "沿原路折回，返程再打60／75／90%伤害，三级可偏向未伤敌人。",
	"follow": "药区随身，保留完整范围。持续增加0／25／50%，三级途经处留药。",
	"orbit": "先绕身半圈／一圈／一圈再出手，擦伤30／40／50%，三级扩大轨道。",
	"decoy": "机动留下残影2／2.5／3秒，引走3／5／7名普通怪，三级消散时推开。",
	"pull": "主击前从3.5／4／4.5格内拉拢4／6／8名普通怪，最多移动2.25／2.65／3格。",
	"push_distance": "推拉距离增加35／60／90%，三级撞墙停顿0.4秒。",
	"burst": "首次命中向周围1.25／1.6／1.9格爆开，造成45／60／75%伤害，三级追加外震。",
	"shatter": "控制或易伤留痕，下一次本体命中打出2／3／4片碎片，各25／30／35%。",
	"retort": "挡伤、掠过敌人或治疗后受伤时反击，造成12／19／26伤害。",
	"link": "连起2／3／4敌4秒，将单端实伤的30／40／50%传给未受击端。",
	"overflow": "将过量击杀的65／85／100%余伤转给邻敌，三级可平分给两敌。",
	"gild": "本招击杀额外掉1金1经验／1金2经验／2金2经验。每轮一次，三级自动收取。",
	"pin": "推拉或弹起后定身0.8／1.2／1.6秒，三级结束后追加1秒减速。",
	"extract": "每颗常规经验球推进冷却8／12／16%，三级首颗另加4%。每轮上限50%。",
	"imbue": "穿过药区借取药性，附效强度100／140／180%。无药区也有额外伤害。",
	"slowfield": "身边敌人与敌弹减速35／50／65%，持续2／2.5／3秒。",
	"damage_up": "直接与持续伤害提高25／50／80%。",
	"quick": "自然冷却缩短20／35／50%。",
	"area_up": "技能半径或宽度扩大25／50／80%。",
	"heal_up": "本招治疗提高30／55／85%。",
	"control_time": "控制时长增加35／65／100%。",
	"cast_range": "施放距离增加25／45／70%。",
	"zone_time": "场地延长0.75／1.5／2.5秒。引力石最多额外拉动0.15／0.30／0.50格。",
	"shot_speed": "投射物速度提高35／65／100%。",
	"focus": "将攻击收成一次重击，单体基准×1.35／1.65／2.00。保留附带控制，弹速也会加快收束。",
	"trap": "附近随机布置2／3／4处伏击，持续12秒。感应半径1.75／2／2.25格，三级可连带邻阵。",
	"store": "储存65／85／100%溢出治疗，受伤自动回补，三级可存两份。",
	"reserve_damage": "将本次最高单段实伤的25／40／60%留到下一次施放。",
	"concentrate": "本招主效果提高35／60／90%，冷却延长10%。",
	"stride": "正常冷却，每走1格额外推进0.12／0.20／0.28秒。",
	"film": "发动获得6／10／15点护盾，持续2.5／3／3.5秒。",
	"gather": "发动时吸取4／6／8格内的材料与经验球，三级加速。",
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
	"area_up+focus": "向心收束 · 保留聚束主击。合拢时在目标周围1.25／1.5／1.8格内擦伤最近的2／3／4名旁敌，各受聚束前基准的35%，不重复打主目标。",
	"cast_range+trap": "远布 · 伏击在更远处也能布阵，最远距离从3.5格按施放距离提升25%／45%／70%。",
	"shot_speed+trap": "灵敏伏击 · 伏击的感应半径额外增加0.25／0.40／0.55格，原技能的伤害范围不变。",
	"area_up+spread": "外圈扩散 · 扩散从首个受控者寻找未中招敌人，搜索半径也随扩域增加25%／50%／80%。",
	"pull+spread": "拉网 · 实际拉动敌人后，扩散可从首个受控者搜索至4／4.5／5格。与扩域并用时取较远距离。",
	"quick+rapid": "急速连发 · 补射间隔缩至0.08秒，末发前多补一发25%伤害。",
	"cast_range+volley": "侧翼重击 · 最外侧两道的伤害由55%提高到80%，同一敌人仍只取最高一路。",
	"orbit+shot_speed": "疾旋 · 起手0.30秒转完相同圈数，环绕擦伤的判定半宽增加0.25格。",
	"concentrate+imbue": "双层药性 · 触发浸染时保留额外15%原击伤害，穿过药区也能同时打出。",
	"heal_up+retort": "反击回春 · 反击主目标实际扣血的25%回复给玩家，最多6点，不能封存。",
	"retort+stride": "借力 · 反击命中时按多走两格推进本招冷却，仍受50%返还上限限制。",
	"damage_up+pull": "聚力重击 · 本招击中本波实际拉动的敌人时，首段伤害再提高30%，每敌一次。",
	"follow+pull": "回收 · 向随身药区中心拉怪，免拉目标保留原补偿。",
	"follow+split": "并行药区 · 分裂出副药区时，副区在主区半径的1.2倍处错开跟随。回春瓶仍按原规则分配治疗。",
	"follow+trap": "巡回 · 伏击触发后，药区在触发处停留0.5秒，再跟随玩家。",
	"crit_chance+crit_damage": "一击必中 · 本招连续3次本体命中未暴击，下一次本体伤害必定暴击。暴击后重新计数。",
	"burst+crit_chance": "暴烈 · 本招起手第一击暴击时，首爆伤害额外提高35%，爆炸不会连锁。",
	"bounce+pierce": "沿途分针 · 主弹继续直行。每个首次命中的不同敌人向侧面发出一跳，剩余额度从最后落点继续；同波不重复找同一名弹射目标。",
	"burst+pierce": "沿线起爆 · 除首击外，再取前两处新贯穿点各炸一次，后两爆伤害减半。单敌每波最多吃两次爆裂。",
	"bounce+burst": "越跳越响 · 每跳使本波下次爆裂半径再加10%，最多40%。首击、中途首个新跳点与末跳各炸一次，只有一跳时只补一次。跳点爆炸伤害减半。多条规则合计最多3个爆心，最后一爆优先留给末跳。",
	"burst+reversal": "回程引爆 · 去程留下亮点，首爆移到回程第一次命中时，变为原爆裂的140%。回程扑空就在折返点引爆。与多爆并用时其余两次只在回程依次补。",
	"pierce+reversal": "回针带人 · 返程将首次擦中的普通怪向玩家拖0.6格，每波最多3敌，离玩家不足1.5格即停。首领不动。",
	"focus+split": "合为一击 · 取消分散的副体命中。将标准基准的35/50/65%加到聚束的倍率上，按分裂等级。例，两枚Ⅰ级合为170%，不再乘分裂数量。",
	"focus+volley": "扇面收尖 · 扇面只保留起手，从两侧向主目标合击；以齐射等级追加25/40/55个百分点。与分裂同时收束时两项只取高值，较低项改为打击旁边最多2敌各30%。",
	"focus+rapid": "连续重击 · 聚束增强第一击，补射只按未聚束的首段算。最后一发击中原目标时另加首段20%，丢失目标不补。",
	"orbit+split": "卫星弹 · 副体和本体等间距入轨，角度均分，擦伤仍每敌一次，额外扩大环绕半径0.25格。",
	"orbit+reversal": "回收护路 · 回程到身边后再扫半圈，敌人必须未吃过起手擦伤才能受伤。",
	"area_up+follow": "沿途留药 · 行进时每0.6格留一段原区域宽度的药痕，持续0.8秒，随行Ⅲ改为1.2秒，替换原0.6秒。共用同敌计时，不叠同跳，最多5段。",
	"split+trap": "连锁布阵 · 附近随机布主、副阵，保留上限至少能容纳本次一组。任一触发后，邻近同组隔0.12秒依次触发，同敌副击上限照旧。",
	"pull+trap": "收网 · 敌人进入触发半径时先吸，再播原招。牵引中心改为触发点，每次伏击只牵引一次。",
	"burst+pull": "合心炸 · 优先将爆炸圈外的敌人拉进首爆范围。至少拉动2名敌人时，首爆伤害额外提高25%。",
	"pin+push_distance": "撞墙钉 · 推拉实际被墙截断时，未用完的每格距离换0.2秒额外定身，最多0.6秒；与推拉Ⅲ撞墙停顿取较长。",
	"shatter+spread": "裂痕接力 · 传播目标也能挂痕，共用每波3枚限额。主目标在场时保留1枚主痕，最多2枚派给侧翼；碎片不碎第二颗。",
	"control_time+shatter": "迟碎 · 裂痕等待时间跟随延控的倍率延长。裂痕打碎时，剩余控制超过0.5秒，增加1片，不延长实际控制。",
	"decoy+slowfield": "留阵脱身 · 保留随身缓流，在影子脚下生成半径减半的同档减速区，时长不超过影子和缓流剩余时间，重合取高。",
	"film+retort": "挡反 · 同招护膜真实吸收也能触发反击。若一次吸收了整次来袭伤害，反击多50%，与甲片触发共用0.8秒。",
	"film+store": "自动护身 · 预测扣血前，已有膜不够抵挡才耗最早的一份存液，换等量2秒盾，溢出的盾保留。消耗的这份不再回血，每次受击只用一份。",
	"link+overflow": "沿线转移 · 本体击杀连线端点时，先把余伤传到线上生命最高的活端，不再向线外重复发放。三级平分给两个仍存活的端点。",
	"burst+kill_chain": "炸杀再投 · 本招打A，爆裂杀B也能拿到下一波资格。先找仍存活的敌人，不投向尸体。每波只记一次，技能原有冷却照走。",
	"rapid+reserve_damage": "压轴一击 · 存量改由本轮最后一次补射释放。若提前断射，留到下一次自然施放的首次命中，此次不覆盖存量，用过即清。",
	"gather+gild": "即时收药 · 点金成立时额外收取本次额外奖励，金币例外只收这一份。点金Ⅲ已有自收，则改为另外吸一次2格普通经验球。",
	"extract+gather": "入袋回转 · 一次吸入至少3颗常规经验球时，额外推进本招5%冷却。算在50%上限内，奖励球不计数。",
	"follow+zone_time": "药效收尾 · 随身场地自然结束时，最后位置保留0.5秒定点药区，按原间隔补至多1跳。引力石不重复拉伤，迷雾仍只判首次入雾。",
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
	"crit_chance": ["暴击率+20%","暴击率+35%","暴击率+50%"],
	"crit_damage": ["暴击倍率+60%","暴击倍率+105%","暴击倍率+150%"],
	"split": ["多1份，各35%","多2份，各35%","多3份，各35%"],
	"rapid": ["补1发，45%，就近转火","补2发，各40%，就近转火","补3发，各35%，全射程转火"],
	"volley": ["左右各1道，展角50°","左右各2道，展角80°","左右各3道，展角110°，外缘加粗50%"],
	"kill_chain": ["含首轮最多4波","最多5波","最多6波，末波恢复100%"],
	"spread": ["2格内再传2敌，持续60%","2.5格内3敌，持续75%","3格内4敌，持续90%"],
	"pierce": ["再穿3敌","再穿6敌","贯穿剩余射程，尾端亮起"],
	"bounce": ["2跳，每跳55%","4跳，每跳60%","6跳，每跳65%，末跳可分叉"],
	"reversal": ["回程60%","回程75%","回程90%，偏向未伤敌"],
	"follow": ["保留100%半径","半径不变，持续+25%","持续+50%，边缘拖留0.6秒"],
	"orbit": ["绕半圈，擦伤30%","绕1圈，擦伤40%","绕1圈，擦伤50%，外圈再扫远0.6格"],
	"decoy": ["留2秒，吸引3敌","留2.5秒，吸引5敌","留3秒，吸引7敌，消散时推开0.8格"],
	"pull": ["3.5格内拉2.25格，最多4敌","4格内拉2.65格，最多6敌","4.5格内拉3格，最多8敌"],
	"push_distance": ["位移+35%","位移+60%","位移+90%，撞墙时停顿0.4秒"],
	"burst": ["半径1.25格，45%","1.6格，60%","1.9格，75%，外沿再震一次"],
	"shatter": ["2片，各25%","3片，各30%","4片，各35%，优先飞向未伤敌"],
	"retort": ["一次12伤","一次19伤","一次26伤，余波向侧面扫1格"],
	"link": ["连2敌，传30%","连3敌，传40%","连4敌，传50%"],
	"overflow": ["转移65%","转移85%","转移100%，可拆给两敌"],
	"gild": ["1金、1经验","1金、2经验","2金、2经验，顺带收取本次奖励"],
	"pin": ["定身0.8秒","定身1.2秒","定身1.6秒，结束时再减速40%共1秒"],
	"extract": ["每球8%","每球12%","每球16%，首颗另加4%"],
	"imbue": ["附效按基准100%","附效按140%","附效按180%，可染两条不同弹道"],
	"slowfield": ["2格内减速35%，2秒","2.5格内减速50%，2.5秒","3格内减速65%，3秒"],
	"damage_up": ["+25%","+50%","+80%"],
	"quick": ["缩短20%","缩短35%","缩短50%"],
	"area_up": ["+25%","+50%","+80%"],
	"heal_up": ["+30%","+55%","+85%"],
	"control_time": ["持续+35%","持续+65%","持续+100%"],
	"cast_range": ["距离+25%","距离+45%","距离+70%"],
	"zone_time": ["+0.75秒","+1.5秒","+2.5秒"],
	"shot_speed": ["速度+35%","速度+65%","速度+100%"],
	"focus": ["单体基准×1.35","×1.65","×2.00"],
	"trap": ["2处，感应1.75格","3处，感应2格","4处，感应2.25格，可接力"],
	"store": ["存溢出量65%","存85%","存100%，可存两份"],
	"reserve_damage": ["留25%","留40%","留60%"],
	"concentrate": ["主效+35%","主效+60%","主效+90%"],
	"stride": ["每走1格再推进0.12秒","每格0.20秒","每格0.28秒"],
	"film": ["6点，持续2.5秒","10点，持续3秒","15点，持续3.5秒"],
	"gather": ["吸4格","吸6格","吸8格，牵引速度翻倍"],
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
	return TEN_BOLT_SOCKET_COUNT if host == "magic_bolt" and ten_bolt_slots else SOCKET_COUNT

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

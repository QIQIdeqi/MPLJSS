extends RefCounted
const SKILLS := preload("res://data/skills/skill_data.gd")

# 能力 id 常量
const ABILITY_INITIAL := "initial"    # 初始能力（永久可用，不施加改造）
const ABILITY_BURST := "burst"        # 爆裂炼金
const ABILITY_BOUNCE := "bounce"      # 弹射炼金
const ABILITY_PIERCE := "pierce"      # 穿透炼金
const ABILITY_SPLIT := "split"        # 分裂炼金
const ABILITY_ECHO := "echo"          # 回响炼金

const ABILITY_REVERSAL := "reversal"
const ABILITY_RESERVE := "reserve"
const REVERSAL_DAMAGE_RATIO := 0.60

const SPLIT_DAMAGE_RATIO := 0.60
const SPLIT_AREA_RATIO := 0.80

# 改造效果类型（effect_type）
const EFFECT_BURST := "burst"         # 范围爆发
const EFFECT_BOUNCE := "bounce"       # 弹射转移
const EFFECT_PIERCE := "pierce"       # 贯穿
const EFFECT_SPLIT := "split"         # 分裂子攻击
const EFFECT_ECHO := "echo"           # 延迟复现

const ABILITIES := [
	{
		"id": "burst", "effect_type": "burst", "name": "爆裂符文", "trait": "单体直伤",
		"desc": "一次施放首次打伤敌人时爆炸，波及附近其他敌人。",
		"skills": ["sk_thunder_salt", "sk_cinder_moths", "combo_distilling_scales"],
	},
	{
		"id": "bounce", "effect_type": "bounce", "name": "弹射符文", "trait": "单体命中",
		"desc": "首次击伤敌人后，弹向附近其他敌人。品质越高，最多弹射次数越多。",
		"skills": ["sk_spirit_gel", "sk_vital_scales", "combo_thunder_coat", "combo_hot_rivet"],
	},
	{
		"id": "pierce", "effect_type": "pierce", "name": "穿透符文", "trait": "直线弹体",
		"desc": "弹体穿过前排后继续直飞，最多再打中一名敌人，撞墙或飞到尽头时消失。",
		"skills": ["sk_soul_needle", "magic_bolt"],
	},
	{
		"id": "split", "effect_type": "split", "name": "分裂符文", "trait": "分路覆盖",
		"desc": "一次施放可分向多路。品质决定路数和每路效果。",
		"skills": ["sk_mithril_drop", "sk_corrosive_flask", "sk_mist_flask", "sk_crystal_growth", "sk_fire_oil", "sk_frost_powder", "sk_renewal_flask", "sk_copper_stamp", "combo_crystal_wall"],
	},
	{
		"id": "echo", "effect_type": "echo", "name": "回响符文", "trait": "留印接力",
		"desc": "在一名敌人头顶留下回响印。另一项技能直接打伤它时，消耗印记并缩短留印技能的冷却。",
		"skills": ["sk_blast_flask", "sk_brittle_mark", "sk_gravity_stone", "sk_obsidian_blade", "sk_mercury_ring", "sk_wind_flask",
			"sk_ember_flail", "sk_iceland_prism", "sk_geode_jaws", "sk_shadow_shuttle",
			"combo_furnace", "combo_opening_counter", "combo_rewind_anchor", "combo_polarizer", "combo_copy_film"],
	},
	{
		"id": "reversal", "effect_type": "reversal", "name": "折返符文", "trait": "原路返回",
		"desc": "行进攻击沿原路返回，回程每敌最多再受一次 60% 伤害。使用晶门时，可从出口再穿回入口一次。",
		"skills": ["sk_magnesium_ribbon", "sk_sandcrystal_die", "sk_wraith_whale", "combo_moth_lamp", "combo_crystal_rollers", "combo_crystal_gate"],
	},
	{
		"id": "reserve", "effect_type": "reserve", "name": "蓄放符文", "trait": "护甲反击",
		"desc": "每碎一片云母，就向附近最近且无遮挡的敌人射出一枚晶片，伤害等于这片甲实际挡下的伤害 ×2。",
		"skills": ["sk_mica_armor"],
	},
]

static func by_id(id: String) -> Dictionary:
	for ab in ABILITIES:
		if ab.id == id:
			return ab
	return {}

static func ids() -> Array[String]:
	var result: Array[String] = []
	for ab in ABILITIES:
		result.append(ab.id)
	return result

static func supports(rune_id: String, skill_id: String) -> bool:
	return skill_id in by_id(rune_id).get("skills", [])

static func skill_names(rune_id: String) -> String:
	var names := PackedStringArray()
	for id: String in by_id(rune_id).get("skills", []):
		if id == "magic_bolt":
			names.append("魔法弹")
		elif id.begins_with("combo_"):
			names.append(SKILLS.combo_by_id(id).name)
		else:
			names.append(SKILLS.by_id(id).name)
	return "、".join(names)

extends RefCounted

const MATERIALS := preload("res://data/materials/material_data.gd")
const ABILITIES := preload("res://data/alchemy_abilities/alchemy_ability_data.gd")

# A stable id survives recipe/tag changes. Version is part of the discovery record.
const RECIPES := [
	{"id":"recipe_burst", "base":"burst", "name":"爆裂符文", "tags":["fire","water"], "rate":0.80},
	{"id":"recipe_bounce", "base":"bounce", "name":"弹射符文", "tags":["water","wind"], "rate":0.80},
	{"id":"recipe_pierce", "base":"pierce", "name":"穿透符文", "tags":["earth","spirit"], "rate":0.80},
	{"id":"recipe_split", "base":"split", "name":"分裂符文", "tags":["earth","fire"], "rate":0.80},
	{"id":"recipe_echo", "base":"echo", "name":"回响符文", "tags":["fire","spirit"], "rate":0.60},
	{"id":"recipe_reversal", "base":"reversal", "name":"折返符文", "tags":["earth","wind"], "rate":0.60},
	{"id":"recipe_reserve", "base":"reserve", "name":"蓄放符文", "tags":["water","spirit"], "rate":0.60},
	{"id":"recipe_fire_ring", "base":"fire_ring", "name":"灼环火种", "tags":["fire","fire"], "rate":0.60},
	{"id":"recipe_venom_wind", "base":"venom_wind", "name":"腐风瓶", "tags":["poison","wind"], "rate":0.60, "requires":"corrosion"},
]
const BLUEPRINTS := {
	"earth+fire":{"id":"clip", "name":"配方夹", "desc":"固定一张已发现的专方，按 F 优先用最低品阶材料填入两槽。"},
	"water+wind":{"id":"compass", "name":"寻材盘", "desc":"标记一张已知配方，下局会显示要带回的素材。"},
	"earth+spirit":{"id":"corrosion", "name":"腐蚀工艺", "desc":"解锁腐风瓶专方。让风带走毒性。"},
}
const SPECIAL_DESC := {
	"fire_ring":"每 8 秒向 96 范围内的敌人造成 18 点火伤。",
	"venom_wind":"每 10 秒标记 160 范围内最近敌人，连续 3 秒各造成 8 点毒伤。",
	"spark":"本局首次有敌人进入 80 范围时对最近一敌造成 12 点伤害。",
}
const STAMPS := {"rush":"急引章","tempo":"快慢章"}

static func tag_key(tags: Array) -> String:
	var sorted := tags.duplicate()
	sorted.sort()
	return "+".join(sorted)

static func recipe(recipe_id: String) -> Dictionary:
	for r in RECIPES:
		if r.id == recipe_id:
			return r
	return {}

static func recipe_for(key: String, blueprints: Dictionary) -> Dictionary:
	for r in RECIPES:
		if tag_key(r.tags) == key and (not r.has("requires") or blueprints.get(r.get("requires", ""), false)):
			return r
	return {}

const GRADE_EFFECTS := {
	"split":[{"rays":2,"damage_scale":0.7},{"rays":3,"damage_scale":1.0},{"rays":4,"damage_scale":1.2}],
	"burst":[{"radius_scale":1.5},{"radius_scale":1.7},{"radius_scale":2.0}],
	"bounce":[{"extra_jumps":1},{"extra_jumps":2},{"extra_jumps":3}],
}
const GRADES := ["common","fine","superior"]
const QUALITY_SUPPLIES := ["spark","fire_ring","venom_wind"]

static func quality_entry_item(key: String) -> bool:
	return key.get_slice("~",0) in QUALITY_SUPPLIES and not item(key).is_empty()
const GRADE_NAMES := ["普通","精良","优质"]

static func item_key(base: String, flawed: bool = false, quench: int = 0, stamp: String = "", aftershock: bool = false, grade: String = "common") -> String:
	var parts := PackedStringArray([base])
	if flawed:
		parts.append("flawed")
	if quench > 0:
		parts.append("q%d" % quench)
	if not stamp.is_empty():
		parts.append(stamp)
	if aftershock:
		parts.append("aftershock")
	if grade != "common":
		parts.append(grade)
	return "~".join(parts)

# Reject malformed/unknown combinations on save-load and entry. The six plain
# original ability IDs are also the normal quality inventory keys.
static func item(key: String) -> Dictionary:
	if key.is_empty():
		return {}
	var parts := key.split("~")
	var base := parts[0]
	var def := recipe("recipe_" + base)
	if base != "spark" and def.is_empty():
		return {}
	var flawed := parts.has("flawed")
	var quench := 2 if parts.has("q2") else int(parts.has("q1"))
	var stamp := "rush" if parts.has("rush") else ("tempo" if parts.has("tempo") else "")
	var aftershock := parts.has("aftershock")
	var grade := "fine" if parts.has("fine") else ("superior" if parts.has("superior") else "common")
	if grade != "common" and (flawed or not GRADE_EFFECTS.has(base)):
		return {}
	if item_key(base, flawed, quench, stamp, aftershock, grade) != key or (flawed and (quench > 0 or aftershock)) or (not flawed and stamp != "") or (base == "spark" and parts.size() > 1):
		return {}
	var title := String(def.get("name","粗炼火花"))
	var desc := String(SPECIAL_DESC.get(base, ABILITIES.by_id(base).get("desc","")))
	var index := GRADES.find(grade)
	var effects: Dictionary = GRADE_EFFECTS[base][index].duplicate() if GRADE_EFFECTS.has(base) else {}
	match base:
		"split":
			desc = "一次施放可分向 %d 路，每路伤害为基础的 %d%%。" % [effects.rays, roundi(effects.damage_scale * 100.0)]
		"burst":
			desc += " 溅射半径增加 %d%%。" % roundi((effects.radius_scale - 1.0) * 100.0)
		"bounce":
			desc = "首次击伤敌人后，最多再弹射 %d 次；附近没有可弹射的目标时结束。" % effects.extra_jumps
	if not ABILITIES.by_id(base).is_empty():
		desc += "\n适用技能　" + ABILITIES.skill_names(base)
	if flawed:
		title = "漏封的" + title
		match base:
			"fire_ring": desc = "仅爆开一次，造成 24 点范围火伤。"
			"venom_wind": desc = "仅喷发一次，造成 16 点毒伤。"
			_: desc = "首次有效基础技能施放起，以下能力仅持续 6 秒。" + desc
	if quench > 0:
		title += "·淬火" + ("Ⅰ" if quench == 1 else "Ⅱ")
		desc += " 前 30 秒基础技能冷却间隔乘 %.2f。" % (0.95 if quench == 1 else 0.90)
	if stamp != "":
		title += "·" + String(STAMPS[stamp])
		desc += " 前后各 8 秒，基础技能伤害依次乘 1.15、0.85。" if stamp == "rush" else " 前后各 8 秒，基础技能冷却间隔依次乘 0.80、4/3。"
	if aftershock:
		title += "·余震"
		desc += " 首次基础技能命中追加 10 点伤害。"
	return {"base":base, "grade":grade, "effects":effects, "quality":"flawed" if flawed else "normal", "quench":quench, "stamp":stamp, "aftershock":aftershock, "name":title + "·" + str(GRADE_NAMES[index]), "desc":desc}

static func validate() -> bool:
	var keys := {}
	for r in RECIPES:
		var key := tag_key(r.tags)
		if keys.has(key) or r.tags.size() != 2 or (ABILITIES.by_id(r.base).is_empty() and not SPECIAL_DESC.has(r.base)):
			return false
		for tag in r.tags:
			if not MATERIALS.TAG_NAMES.has(tag):
				return false
		keys[key] = true
	return true

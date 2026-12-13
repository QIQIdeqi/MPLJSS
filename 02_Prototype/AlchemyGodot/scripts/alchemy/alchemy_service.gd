class_name AlchemyService
extends RefCounted

const BINDINGS := preload("res://scripts/settings/controls.gd")

signal experiment_result(result: Dictionary)
const CATALOG := preload("res://scripts/alchemy/workshop_catalog.gd")
const MATERIALS := preload("res://data/materials/material_data.gd")
const TALENTS := preload("res://scripts/talents/talent_service.gd")
const TIER_NAMES := ["低","中","高"]
const VERSION := 2
const SLAG_EXCHANGE_COST := 2

var profile: ProfileStore
var processing := false
var quality_supplies_only := false
var _talents: TALENTS
var _catalog_valid := false

func setup(p_profile: ProfileStore) -> void:
	profile = p_profile
	_talents = TALENTS.new(profile)
	_catalog_valid = CATALOG.validate()

func is_recipe_found(recipe_id: String) -> bool:
	var record: Dictionary = profile.workshop.discoveries.get(recipe_id,{})
	return int(record.get("version",0)) == VERSION

func ability_name(ability_id: String) -> String:
	return CATALOG.item(ability_id).get("name",ability_id)

func _counts(materials: Array) -> Dictionary:
	var need := {}
	for id in materials:
		need[id] = int(need.get(id,0)) + 1
	return need

func _mode(held_ms: int, stamp: String, known: bool, unlocked: int) -> String:
	if unlocked >= 3 and CATALOG.STAMPS.has(stamp):
		return "seal"
	if unlocked >= 2:
		if held_ms >= 1450:
			return "over"
		if held_ms >= 1350:
			return "quench2"
		if held_ms >= 1150:
			return "quench1"
	if unlocked >= 1 and held_ms >= 600 and held_ms < 900 and (not known or profile.material_count("slag") > 0):
		return "steady"
	return "normal"

func preview(materials: Array, purpose: String = "battle", held_ms: int = 0, stamp: String = "") -> Dictionary:
	var unlocked: int = _talents.workshop_processing_tier()
	var p := {"valid":false, "error":"请放入两份材料", "kind":"", "key":"", "recipe_id":"", "known":false,
		"title":"等待投料", "base_rate":0.0, "rate":0.0, "risk":"", "tier":0, "pity":0, "blueprint_id":"",
		"blueprint_title":"", "blueprint_desc":"", "mode":"normal", "fee":0, "loss_hint":"", "tier_unlocked":unlocked,
		"sequence":profile.workshop.next_sequence}
	if not _catalog_valid:
		p.error = "配方表无效"
		return p
	if materials.size() != 2:
		return p
	var a := MATERIALS.by_id(str(materials[0]))
	var b := MATERIALS.by_id(str(materials[1]))
	if a.is_empty() or b.is_empty():
		return p
	if a.get("skill_only", false) or b.get("skill_only", false):
		p.error = "此素材用于技能配方，请在技能炼成页选取目标。"
		return p
	if not profile.has_materials(_counts(materials)):
		p.error = "两份投料的库存不足"
		return p
	p.key = CATALOG.tag_key([a.tag,b.tag])
	var r := CATALOG.recipe_for(p.key, profile.workshop.blueprints)
	if quality_supplies_only and not r.is_empty() and not CATALOG.quality_entry_item(r.base):
		r = {}
	var bp: Dictionary = CATALOG.BLUEPRINTS.get(p.key,{})
	if not bp.is_empty() and not profile.workshop.blueprints.has(bp.id):
		p.blueprint_id = bp.id
		p.blueprint_title = bp.name
		p.blueprint_desc = BINDINGS.story_hint(bp.desc)
	if purpose not in ["battle","blueprint"] or (purpose == "blueprint" and p.blueprint_id == ""):
		p.error = "当前材料没有可开工的蓝图"
		return p
	p.tier = mini(a.tier,b.tier)
	p.pity = profile.workshop.pity[p.tier]
	p.valid = true
	p.error = ""
	if purpose == "blueprint" or r.is_empty():
		p.kind = "blueprint" if purpose == "blueprint" else "general"
		p.title = p.blueprint_title if purpose == "blueprint" else "粗炼火花"
		p.known = true
		p.risk = "必成"
		p.base_rate = 1.0
		p.rate = 1.0
		p.loss_hint = "消耗两份材料"
		return p
	p.kind = "risky"
	p.recipe_id = r.id
	p.known = is_recipe_found(r.id)
	var discovery: Dictionary = profile.workshop.discoveries.get(r.id, {})
	p.tried = p.known and bool(discovery.get("tried", true))
	p.title = r.name if p.known else "未知专方"
	p.base_rate = r.rate
	p.risk = "平稳" if r.rate >= 0.8 else "躁动"
	p.mode = "guaranteed" if p.pity == 3 else _mode(held_ms, stamp, p.tried, unlocked)
	p.rate = r.rate
	match p.mode:
		"guaranteed": p.rate = 1.0
		"steady":
			p.rate = minf(0.95, float(r.rate) + 0.15)
			p.fee = 1 if p.tried else 0
		"quench1": p.rate = float(r.rate) - 0.10
		"quench2": p.rate = float(r.rate) - 0.20
		"seal","over": p.rate = 0.0
	if a.id == b.id:
		p.loss_hint = "失手保留一份%s" % a.name
	elif a.tier == b.tier:
		p.loss_hint = "同阶材料，失手随机保留一份"
	else:
		p.loss_hint = "失手保留%s，消耗%s" % ([a.name,b.name] if a.tier > b.tier else [b.name,a.name])
	return p

# Each channel has its own stream. Reversing a pair or skipping a roll does not change another roll.
func _roll(sequence: int, materials: Array, channel: String) -> float:
	var rng := RandomNumberGenerator.new()
	rng.seed = ("%s/%d/%s/%s" % [profile.workshop.seed,sequence,CATALOG.tag_key(materials),channel]).hash()
	return rng.randf_range(0.0, 1.0 - 0.0000001)

func _returned_material(sorted: Array, sequence: int, forced: Dictionary) -> String:
	var a := MATERIALS.by_id(sorted[0])
	var b := MATERIALS.by_id(sorted[1])
	if a.tier != b.tier:
		return a.id if a.tier > b.tier else b.id
	var choice := float(forced.return_roll) if forced.has("return_roll") else _roll(sequence,sorted,"return")
	return a.id if choice < 0.5 else b.id

func _reject(reason: String) -> Dictionary:
	return {"ok":false, "success":false, "error":reason, "message":reason, "ability_id":"", "recipe_id":""}

# The caller captures sequence before locking the bellows. A replay returns the
# last receipt even after a reload or after consuming the last material.
func commit_brew(materials: Array, purpose: String, held_ms: int, stamp: String, sequence: int, forced: Dictionary = {}) -> Dictionary:
	if processing:
		return _reject("正在记账")
	var sorted := materials.duplicate()
	sorted.sort()
	var request := [sorted,purpose,held_ms,stamp]
	var receipt: Dictionary = profile.workshop.receipt
	if sequence == int(receipt.get("sequence",-1)) and request == receipt.get("request",[]):
		return receipt.result.duplicate(true)
	if sequence != int(profile.workshop.next_sequence):
		return _reject("本炉已变更，请重新预览")
	var p := preview(sorted,purpose,held_ms,stamp)
	if not p.valid:
		return _reject(p.error)
	processing = true
	var before := profile.snapshot()
	var result := _settle(sorted,p,stamp,sequence,forced)
	profile.workshop.next_sequence = sequence + 1
	profile.workshop.receipt = {"sequence":sequence,"request":request,"result":result.duplicate(true)}
	if not profile.save_profile():
		profile.restore(before)
		processing = false
		return _reject("保存失败，未消耗材料，请重试")
	processing = false
	experiment_result.emit(result)
	return result

func _settle(materials: Array, p: Dictionary, stamp: String, sequence: int, forced: Dictionary) -> Dictionary:
	var ws: Dictionary = profile.workshop
	var spent := _counts(materials)
	var base := String(p.recipe_id).trim_prefix("recipe_")
	var output := ""
	var returned := ""
	var outcome: String = p.kind
	var result_name := ""
	match p.kind:
		"blueprint":
			ws.blueprints[p.blueprint_id] = true
			result_name = "点亮" + String(p.blueprint_title)
		"general":
			output = "spark"
			ws.general[p.key] = true
		"risky":
			var natural: bool = p.mode in ["normal","steady","quench1","quench2"]
			var success: bool = p.mode == "guaranteed"
			if natural:
				var roll := float(forced.success_roll) if forced.has("success_roll") else _roll(sequence,materials,"success")
				success = roll < float(p.rate)
			if success:
				ws.pity[p.tier] = 0
				var residue: Dictionary = ws.residue
				var aftershock: bool = p.mode == "normal" and residue.get("state","") == "ready" and CATALOG.recipe(p.recipe_id).tags.has(residue.get("tag",""))
				if aftershock:
					ws.residue = {}
				var quench := 2 if p.mode == "quench2" else int(p.mode == "quench1")
				var grade := "common"
				if natural and CATALOG.GRADE_EFFECTS.has(base):
					var grade_roll := float(forced.grade_roll) if forced.has("grade_roll") else _roll(sequence,materials,"grade")
					grade = "common" if grade_roll < 0.75 else ("fine" if grade_roll < 0.95 else "superior")
				output = CATALOG.item_key(base,false,quench,"",aftershock,grade)
				outcome = {"common":"small_success","fine":"success","superior":"great_success"}[grade]
			elif p.mode == "seal":
				outcome = "flawed"
				output = CATALOG.item_key(base,true,0,stamp)
			else:
				returned = _returned_material(materials,sequence,forced)
				spent[returned] -= 1
				if spent[returned] == 0:
					spent.erase(returned)
				if natural:
					ws.pity[p.tier] = mini(3, int(ws.pity[p.tier]) + 1)
					ws.residue = {"state":"wall","tag":MATERIALS.by_id(returned).tag,"run_id":""}
				outcome = "failure"
				result_name = "失败 · 零产出"
	if p.fee:
		spent["slag"] = int(spent.get("slag",0)) + int(p.fee)
	for id in spent:
		profile.material_inventory[id] = profile.material_count(id) - int(spent[id])
	if output != "":
		profile.ability_inventory[output] = profile.ability_count(output) + 1
		result_name = ability_name(output) + " ×1"
	var costs := PackedStringArray()
	for id in spent:
		costs.append("%s ×%d" % [MATERIALS.name_of(id),spent[id]])
	var msg := "%s　｜　消耗 %s" % [result_name,"、".join(costs)]
	if returned != "":
		msg += "　｜　保留%s" % MATERIALS.name_of(returned)
	if p.kind == "risky":
		profile.mark_recipe_found(p.recipe_id)
		ws.discoveries[p.recipe_id] = {"version":VERSION,"last":result_name}
		msg += "　｜　%s阶保底 %d/3" % [TIER_NAMES[p.tier],ws.pity[p.tier]]
	return {"ok":true,"success":true,"error":"","outcome":outcome,"mode":p.mode,"ability_id":output,
		"quantity":int(output != ""),"grade":CATALOG.item(output).get("grade",""),
		"recipe_id":p.recipe_id,"message":msg,"spent":spent,"returned":returned,"sequence":sequence}

func experiment(materials: Array) -> Dictionary:
	return commit_brew(materials,"battle",0,"",profile.workshop.next_sequence)

func exchange_slag() -> Dictionary:
	if processing:
		return _reject("正在记账")
	var fire_powder := MATERIALS.MATERIAL_FIRE_POWDER
	if profile.material_count(fire_powder) < SLAG_EXCHANGE_COST:
		return _reject("兑换炉渣需要火粉 ×%d" % SLAG_EXCHANGE_COST)
	var before := profile.snapshot()
	profile.material_inventory[fire_powder] = profile.material_count(fire_powder) - SLAG_EXCHANGE_COST
	profile.material_inventory["slag"] = profile.material_count("slag") + 1
	if not profile.save_profile():
		profile.restore(before)
		return _reject("兑换保存失败，未消耗火粉")
	return {"ok":true,"error":"","message":"消耗火粉 ×%d，获得炉渣 ×1。" % SLAG_EXCHANGE_COST}

func journal() -> Array[Dictionary]:
	var rows: Array[Dictionary] = []
	var ws: Dictionary = profile.workshop
	for r in CATALOG.RECIPES:
		if quality_supplies_only and not CATALOG.quality_entry_item(r.base):
			continue
		var known := is_recipe_found(r.id)
		var record: Dictionary = ws.discoveries.get(r.id,{})
		rows.append({"recipe_id":r.id,"title":r.name if known else "未发现专方","known":known,
			"tags":r.tags if known else [], "rate":r.rate if known else 0.0,"last":String(record.get("last","")).replace("触媒", "符文"),
			"hint":"让风带走毒性" if r.get("requires","") == "corrosion" and ws.blueprints.has("corrosion") and not known else ""})
	for key: String in ws.general:
		rows.append({"recipe_id":"general:"+key,"title":"粗炼火花","known":true,"tags":Array(key.split("+")),
			"rate":1.0,"last":"粗炼火花","hint":""})
	return rows

func set_journal_choice(recipe_id: String, tracking: bool) -> bool:
	if not profile.workshop.blueprints.has("compass" if tracking else "clip"):
		return false
	if not recipe_id.is_empty() and (CATALOG.recipe(recipe_id).is_empty() or not is_recipe_found(recipe_id)):
		return false
	var before := profile.snapshot()
	profile.workshop["tracked" if tracking else "favorite"] = recipe_id
	if profile.save_profile():
		return true
	profile.restore(before)
	return false

func favorite_materials() -> Array:
	var r := CATALOG.recipe(profile.workshop.favorite)
	var selected := []
	if r.is_empty() or not profile.workshop.blueprints.has("clip"):
		return selected
	for tag in r.tags:
		var best := ""
		var tier := 3
		for m in MATERIALS.MATERIALS:
			if m.tag == tag and m.tier < tier and profile.material_count(m.id) > selected.count(m.id):
				best = m.id
				tier = m.tier
		if best.is_empty():
			return []
		selected.append(best)
	return selected

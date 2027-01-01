extends RefCounted
## Village talent ledger. Mutations called during brewing, entry and settlement
## belong to the caller's existing save transaction.
const CHART := preload("res://data/talents/star_chart.gd")
const SECTION := "star_workshop"
const PRIMARY := ["fire_powder", "dew", "earth_core", "magic_shard"]
const SKILLS := preload("res://scripts/skills/quality_skill_catalog.gd")
const RUNES := preload("res://scripts/skills/quality_rune_catalog.gd")
const MATERIALS := preload("res://data/materials/material_data.gd")

static func ranks(profile) -> Dictionary:
	if not CHART.ENABLED or profile == null or int(profile.save.get_value("talents","star_version",0)) != 1:
		return {}
	return load("res://scripts/talents/talent_service.gd").new(profile).rank_snapshot()

static func state(profile) -> Dictionary:
	return profile.save.get_value(SECTION, "state", {}).duplicate(true)

static func put(profile, data: Dictionary) -> void:
	profile.save.set_value(SECTION, "state", data)

static func _commit(profile, backup: Dictionary) -> bool:
	if profile.save_profile():
		return true
	profile.restore(backup)
	return false

static func _forge():
	return load("res://scripts/alchemy/quality_workshop.gd")

static func _cost(id: String) -> Dictionary:
	var recipe: Dictionary = _forge().recipe(id)
	if recipe.is_empty():
		return {}
	return {recipe.main:recipe.main_units, recipe.aux:recipe.aux_units}

static func _charge(profile, amounts: Dictionary, sign_value: int) -> void:
	for id in amounts:
		profile.material_inventory[id] = profile.material_count(id) + sign_value * int(amounts[id])

static func ensure_offers(profile) -> void:
	var talents := ranks(profile)
	var data := state(profile)
	if not data.get("offers", []).is_empty():
		return
	var hot := int(talents.get("w2",0)) > 0 and data.has("cycle")
	var bounty := int(talents.get("w6",0)) > 0
	if not hot and not bounty:
		return
	var preferred: Array = []
	var other: Array = []
	var pity: Dictionary = profile.save.get_value("quality_skills","pity",{})
	for id in SKILLS.ids():
		if SKILLS.base_id(id) != id or not profile.has_crafted_skill(id) or not profile.has_materials(_cost(id)):
			continue
		var rate := int(_forge().recipe(id).rate) + int(CHART.TABLE.by_id.w1.params.step) * int(talents.get("w1",0))
		if hot and rate < CHART.TABLE.by_id.w1.params.limit and int(pity.get(id,0)) < 3:
			preferred.append(id)
		elif bounty:
			other.append(id)
	var rng := RandomNumberGenerator.new()
	rng.seed = ("%s:%s:hot" % [profile.workshop.seed,data.get("cycle","first")]).hash()
	var offers: Array = []
	var boosted: Array = []
	for pool: Array in [preferred, other]:
		while not pool.is_empty() and offers.size() < CHART.TABLE.by_id.w2.params.offers:
			var id: String = pool.pop_at(rng.randi_range(0,pool.size()-1))
			offers.append(id)
			if hot and int(_forge().recipe(id).rate) + int(CHART.TABLE.by_id.w1.params.step) * int(talents.get("w1",0)) < CHART.TABLE.by_id.w1.params.limit and int(pity.get(id,0)) < 3:
				boosted.append(id)
	if offers.is_empty():
		return
	var backup: Dictionary = profile.snapshot()
	data.offers = offers
	data.boosted = boosted
	put(profile,data)
	_commit(profile,backup)

# Within a batch ranks stay fixed, but the single-use fire bonus changes per attempt.
static func adjust_preview(profile, id: String, p: Dictionary, rank_snapshot: Variant = null) -> void:
	var talents: Dictionary = ranks(profile) if rank_snapshot == null else rank_snapshot
	var data := state(profile)
	p.base_rate = p.rate
	p.steady_bonus = int(CHART.TABLE.by_id.w1.params.step) * int(talents.get("w1",0))
	p.fire_bonus = 0
	if p.teaching or p.failures >= 3:
		p.rate = 100
		return
	var eligible: bool = id in data.get("boosted",[]) and not data.get("hot_used",false)
	if eligible and int(talents.get("w2",0)) > 0 and p.base_rate + p.steady_bonus < CHART.TABLE.by_id.w1.params.limit:
		p.fire_bonus = CHART.TABLE.by_id.w2.params.bonus
	p.rate = mini(CHART.TABLE.by_id.w1.params.limit, int(p.base_rate+p.steady_bonus+p.fire_bonus))

static func record_brew(profile, id: String, p: Dictionary, learned: bool, rng: RandomNumberGenerator,
		copies: int = 1, rank_snapshot: Variant = null) -> String:
	var data := state(profile)
	var talents: Dictionary = ranks(profile) if rank_snapshot == null else rank_snapshot
	var extra := ""
	if p.fire_bonus > 0:
		data.hot_used = true
	if learned:
		var personal: Dictionary = data.get("personal",{})
		# Both twins are personal stock. Samples and charge rolls belong to the brew.
		personal[id] = int(personal.get(id,0)) + copies
		data.personal = personal
		if int(talents.get("w6",0)) > 0 and SKILLS.base_id(id) in data.get("offers",[]):
			var samples: Dictionary = data.get("samples",{})
			samples[id] = int(samples.get(id,0)) + 1
			data.samples = samples
			extra += "　已装入试方签。"
		if int(talents.get("w5",0)) > 0 and not data.get("charged",false) and p.rate < 100:
			var misses := int(data.get("misses",0))
			if misses >= CHART.TABLE.by_id.w5.params.misses or rng.randf() < CHART.TABLE.by_id.w5.params.chance:
				data.charged = true
				data.misses = 0
				extra += "　炉纹已点亮。"
			else:
				data.misses = misses + 1
	put(profile,data)
	return extra

static func can_compass(level: String) -> bool:
	if level == "greyford_wilds":
		return true
	var entry = load("res://levels/catalog.tres").find_level(StringName(level))
	return entry != null and entry.selectable and entry.layout != null and entry.layout.infinite

static func prepare_entry(profile, level: String, planned: Array, options: Variant = null) -> Dictionary:
	var talents := ranks(profile)
	var data := state(profile)
	var draft: Dictionary = options if options is Dictionary else profile.save.get_value(SECTION,"draft",{})
	var result := {"ok":true,"reason":"","costs":{},"elite_material":"","fixed_host":"","fixed_rune":"",
		"charged":false,"compass":false,"bounty_skill":"","has_incubator":false}
	if not CHART.ENABLED:
		return result
	if int(talents.get("w4",0)) > 0 and draft.get("elite_material","") in PRIMARY:
		result.elite_material = draft.elite_material
	if int(talents.get("w7",0)) > 0 and not str(draft.get("fixed_rune","")).is_empty():
		var host: String = draft.get("fixed_host","magic_bolt")
		var carried := host == "magic_bolt" if planned.is_empty() else host in planned
		if not carried or not RUNES.supports(host,draft.fixed_rune):
			result.ok = false
			result.reason = "请为本次出战技能重新选择定纹。"
			return result
		result.fixed_host = host
		result.fixed_rune = draft.fixed_rune
	result.compass = int(talents.get("w8",0)) > 0 and draft.get("compass",false) and can_compass(level)
	var need: int = (CHART.TABLE.by_id.w7.params.cost if result.fixed_rune != "" else 0) + (CHART.TABLE.by_id.w8.params.cost if result.compass else 0)
	for id in PRIMARY:
		var count := mini(need, int(profile.material_count(id)))
		if count > 0:
			result.costs[id] = count
			need -= count
	if need > 0:
		result.ok = false
		result.reason = "定纹或罗盘还差 %d 份普通主料，请取消一项或补齐。" % need
	result.charged = int(talents.get("w5",0)) > 0 and data.get("charged",false)
	var incubator: Dictionary = data.get("incubator",{})
	result.has_incubator = not incubator.is_empty() and int(incubator.get("kills",0)) < 30
	if int(talents.get("w6",0)) > 0:
		for id in planned:
			if int(data.get("samples",{}).get(id,0)) > 0:
				result.bounty_skill = id
				break
	return result

static func accept_entry(profile, run_id: String, planned: Array, prep: Dictionary) -> void:
	var data := state(profile)
	_charge(profile,prep.costs,-1)
	if prep.charged:
		data.charged = false
	var personal: Dictionary = data.get("personal",{})
	var samples: Dictionary = data.get("samples",{})
	var incubated: Dictionary = data.get("incubated",{})
	var gifted: Dictionary = data.get("gifted",{})
	var stock: Dictionary = profile.quality_skill_stock()
	for id in planned:
		var personal_count := int(personal.get(id,0))
		var known := personal_count + int(gifted.get(id,0)) + int(incubated.get(id,0))
		if prep.bounty_skill == id and int(samples.get(id,0)) > 0:
			samples[id] -= 1
			personal[id] = maxi(0,int(personal.get(id,0))-1)
		elif int(stock.get(id,0)) >= known:
			continue  # Spend an unverified legacy copy first.
		elif int(gifted.get(id,0)) > 0:
			gifted[id] -= 1
		elif int(incubated.get(id,0)) > 0:
			incubated[id] -= 1
		elif personal_count > 0:
			personal[id] -= 1
			samples[id] = mini(int(samples.get(id,0)),int(personal[id]))
	data.gifted = gifted
	data.incubated = incubated
	data.personal = personal
	data.samples = samples
	data.entry = {"id":run_id,"charged":prep.charged,"bounty":prep.bounty_skill,"incubator":prep.has_incubator}
	put(profile,data)
	if CHART.ENABLED:
		profile.save.set_value(SECTION,"draft",{})

# Reclaim only paid slots. Field mixes and catalyst substitutions are temporary.
static func _reclaim(profile, run_id:String, report:Dictionary, data:Dictionary) -> String:
	if not report.get("reached_boss",false) and not report.get("boss",false) and int(report.get("events",0))<1:
		return ""
	if profile.save.get_value("entry","last_id","")!=run_id:
		return ""
	var paid:Variant=profile.save.get_value("entry","skill_copies",[])
	if not paid is Array or paid.size()<3 or paid.size()>5:
		return ""
	var seen:Dictionary={}
	for id in paid:
		if not id is String or not SKILLS.SKILLS.has(id) or seen.has(id): return ""
		seen[id]=true
	var stock:Dictionary=profile.quality_skill_stock()
	var gifted:Dictionary=data.get("gifted",{})
	var names:=PackedStringArray()
	for id in paid.slice(0,2 if paid.size()==5 else 1):
		stock[id]=int(stock.get(id,0))+1
		gifted[id]=int(gifted.get(id,0))+1
		names.append(SKILLS.title(id))
	data.gifted=gifted
	profile.save.set_value("quality_skills","stock",stock)
	return "留样入库："+"、".join(names)

static func settle(profile, run_id: String, report: Dictionary) -> void:
	var data := state(profile)
	if run_id.is_empty() or data.get("last_settled","") == run_id:
		return
	var entry: Dictionary = data.get("entry",{})
	if entry.get("id","") != run_id:
		return
	var notes: Array = []
	data.reclaim=_reclaim(profile,run_id,report,data)
	if data.reclaim!="": notes.append(data.reclaim)
	if CHART.ENABLED and report.get("safe",false) and (report.get("boss",false) or int(report.get("events",0)) > 0):
		data.cycle = run_id
		data.offers = []
		data.boosted = []
		data.hot_used = false
	if CHART.ENABLED and report.get("bounty_done",false) and entry.get("bounty","") != "":
		profile.save.set_value("village","coins",int(profile.save.get_value("village","coins",0))+6)
		notes.append("试方赏金 +6 金")
	if entry.get("charged",false) and (not CHART.ENABLED or report.get("unused_charge",false)):
		data.charged = true
		notes.append("未展示的炉纹已归还")
	var jar: Dictionary = data.get("incubator",{})
	if CHART.ENABLED and entry.get("incubator",false) and not jar.is_empty() and int(jar.kills) < 30:
		jar.kills = 30 if report.get("boss",false) else mini(30,int(jar.kills)+maxi(0,int(report.get("kills",0))))
		data.incubator = jar
		notes.append("驻炉温养 %d / 30" % jar.kills)
	data.last_settled = run_id
	data.return_notes = notes
	data.erase("entry")
	put(profile,data)

static func village_action(profile, action: String, first: String, second: String = "", expected_revision := -1) -> String:
	if not CHART.ENABLED:
		return "天赋暂未开放。"
	var talents := ranks(profile)
	var data := state(profile)
	var revision := int(data.get("revision",0))
	var key := [action,first,second]
	if expected_revision >= 0 and expected_revision != revision:
		var receipt: Dictionary = data.get("receipt",{})
		if receipt.get("revision",-1) == expected_revision and receipt.get("key",[]) == key:
			return str(receipt.message)
		return "库存记录已更新，请重新确认。"
	var backup: Dictionary = profile.snapshot()
	var message := ""
	match action:
		"exchange":
			if int(talents.get("w3",0)) == 0 or first not in MATERIALS.ids() or MATERIALS.quality_of(first) != "common" or first == second or second not in PRIMARY or profile.material_count(first) < 3:
				return "需要 3 份同种普通材料，请选择另一种主料。"
			_charge(profile,{first:3},-1)
			_charge(profile,{second:1},1)
			message = "已换得%s ×1。" % MATERIALS.name_of(second)
		"salvage":
			var personal: Dictionary = data.get("personal",{})
			var stock: Dictionary = profile.quality_skill_stock()
			if int(talents.get("w9",0)) == 0 or int(personal.get(first,0)) < 1 or int(stock.get(first,0)) < 1 or first in profile.quality_loadout() and int(stock[first]) <= 1:
				return "没有可拆的空闲亲炼成品。"
			var p: Dictionary = _forge().recipe(first)
			if p.is_empty():
				return "配方无效。"
			personal[first] -= 1
			data.personal = personal
			var samples: Dictionary = data.get("samples",{})
			samples[first] = mini(int(samples.get(first,0)),int(personal[first]))
			data.samples = samples
			stock[first] -= 1
			profile.save.set_value("quality_skills","stock",stock)
			var units := clampi(floori(float(p.main_units)/2.0),1,3)
			_charge(profile,{p.main:units},1)
			message = "拆剂返还%s ×%d。" % [MATERIALS.name_of(p.main),units]
		"incubate":
			var inputs := _cost(first)
			if int(talents.get("w10",0)) == 0 or not data.get("incubator",{}).is_empty() or inputs.is_empty() or not profile.has_crafted_skill(first) or not profile.has_materials(inputs):
				return "请选有材料的熟方，并先处理现有温养。"
			var potion := SKILLS.potion(first)
			if potion != "":
				var stock: Dictionary = _forge().potion_stock(profile)
				if stock[potion] < 1:
					return "药剂不足。击败庄园主后可在「药剂炼金」中补充。"
				stock[potion] -= 1
				profile.save.set_value("quality_skills","potions",stock)
			_charge(profile,inputs,-1)
			data.incubator = {"skill":first,"inputs":inputs,"kills":0,"potion":potion}
			message = "材料已寄存，出战累计击败 30 个敌人或 1 位首领后可领取。"
		"cancel", "collect":
			var jar: Dictionary = data.get("incubator",{})
			if int(talents.get("w10",0)) == 0 or jar.is_empty() or str(jar.skill) != first:
				return "炉单已变化，请重新查看。"
			if action == "cancel" and int(jar.kills) < 30:
				_charge(profile,jar.inputs,1)
				if jar.get("potion","") != "":
					var stock: Dictionary = _forge().potion_stock(profile)
					stock[jar.potion] += 1
					profile.save.set_value("quality_skills","potions",stock)
				message = "已退回寄存材料。"
			elif action == "collect" and int(jar.kills) >= 30:
				var stock: Dictionary = profile.quality_skill_stock()
				var incubated: Dictionary = data.get("incubated",{})
				incubated[first] = int(incubated.get(first,0))+1
				data.incubated = incubated
				stock[first] = int(stock.get(first,0))+1
				profile.save.set_value("quality_skills","stock",stock)
				message = "温养完成，已领取%s ×1。" % SKILLS.title(first)
			else:
				return "炉单状态已变化。"
			data.erase("incubator")
		_:
			return "无效操作。"
	data.revision = revision + 1
	data.receipt = {"revision":revision,"key":key,"message":message}
	put(profile,data)
	return message if _commit(profile,backup) else "保存失败，库存已还原。"

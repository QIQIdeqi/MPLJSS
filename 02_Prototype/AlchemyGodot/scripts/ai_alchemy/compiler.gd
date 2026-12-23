extends RefCounted
## 只编译白名单标量。这里是数值的唯一裁决点，UI、归档重读和战斗均走同一路径。
const P := preload("res://scripts/ai_alchemy/protocol.gd")
# 正式表六秒技能的单次整招标杆：喷火管 30、熔火印章 36、爆裂药瓶 42。
const BASE := [0.0, 30.0, 36.0, 42.0]
const MAX_CONTACTS := 32
const MAX_ACTIONS := 48
const MAX_RECEIPTS := 42
const HEAL_WINDOW := 30.0
# 回春瓶整招 12、绷带 16。新纯治疗阵至少达到回春瓶的 2/3、5/6、全量。
const WARD_MINIMUM := [0.0,8.0,10.0,12.0]
const MAX_ACTIVE := 10
const AREA := ["field", "ward", "trail"]
const SELF := ["ring", "orbit", "trail", "ward"]
const LABELS := {"family":"属性", "shape":"形态", "cost":"墨量", "trigger":"发动", "aim":"选敌",
	"power":"总威力", "heal":"治疗", "status":"附效", "finish":"尾声", "strength":"强度",
	"ticks":"段数", "targets":"目标", "cooldown":"冷却", "reach":"射程", "radius":"半径",
	"duration":"时长", "speed":"弹速", "seed":"构图编号", "motif":"纹样", "trail":"尾迹", "palette":"色调"}

static func from_text(text: String, choice: Dictionary) -> Dictionary:
	var raw := P.parse_spell(text)
	if raw.has("error"):
		return raw
	return compile(raw.spec, choice)

static func _fit(v: float, low: float, high: float) -> float:
	return snappedf(clampf(v, low, high), 0.05)

static func _limit_range(s: Dictionary) -> void:
	s.reach = _fit(s.reach, 2, 6)
	s.radius = _fit(s.radius, 0.75, 3.0)
	s.duration = _fit(s.duration, 0.35, 3)
	s.speed = int(clampf(s.speed, 320, 680))
	s.targets = clampi(int(s.targets), 1, 5)
	s.ticks = clampi(int(s.ticks), 1, 6)
	match s.shape:
		"bolt":
			s.ticks = mini(3,s.ticks)
			s.targets = clampi(s.targets,2,3) if s.finish in ["burst","return"] else 1
			s.radius = 0.18
		"chain":
			s.ticks = clampi(s.ticks,2,4)
			s.targets = clampi(s.targets,2,s.ticks)
			s.radius = _fit(s.radius,1.5,3.0)
		"fan":
			s.reach = minf(s.reach, 4.5)
			s.radius = 0.0
		"beam":
			s.reach = minf(s.reach,5.5)
			s.radius = 0.35
		"ring":
			s.radius = _fit(s.radius,1.5,3)
			s.reach = s.radius
			s.duration = _fit(s.duration,0.4,0.85)
		"orbit":
			s.radius = _fit(s.radius,1,2.4)
			s.duration = _fit(s.duration,1,2)
			s.reach = s.radius + 0.3
		"sigil":
			s.duration = _fit(s.duration,0.35,1.2)
			s.radius = minf(1.65,s.radius)
		"field":
			s.radius = minf(s.radius,1.75)
		"trail":
			s.trigger = "moving"
			s.radius = minf(s.radius,1.0)
			s.reach = minf(s.reach,4)
		"ward":
			s.targets = 1
			s.reach = 0.0
			s.radius = minf(s.radius,1.5)
			s.finish = "none"
			s.status = "none"
			s.power = 0.0
			s.heal = maxf(4.0,s.heal)
	if s.shape in AREA:
		s.ticks = clampi(s.ticks,2,6)
		s.duration = maxf(s.duration,0.4 * s.ticks)
	elif s.shape not in ["bolt","chain"]:
		s.ticks = 1
	if s.shape not in AREA + ["orbit","sigil","ring"]:
		s.duration = 0.0
	if s.shape not in ["bolt","chain"]:
		s.speed = 0
	if s.shape in SELF:
		s.aim = "nearest"

static func _limit_status(s: Dictionary) -> void:
	match s.status:
		"slow": s.strength = _fit(s.strength,0.3,0.6)
		"root": s.strength = _fit(s.strength,0.4,1.25)
		"freeze": s.strength = _fit(s.strength,0.4,1.1)
		"push","pull": s.strength = _fit(s.strength,0.4,1.3)
		"burn": s.strength = 0.25
		_: s.strength = 0.0

static func control_limit(s: Dictionary) -> int:
	match s.status:
		"freeze","root": return mini(2,s.targets)
		"pull","push": return mini(4,s.targets)
		"none","burn": return 0
		_: return s.targets

static func control_cost(s: Dictionary) -> float:
	var n := control_limit(s)
	var weight := 1.0 + 0.25 * maxi(0,n-1)
	match s.status:
		"freeze","root": return 10.0 * s.strength * weight
		"slow": return 10.0 * 1.5 * s.strength * weight
		"push","pull": return 4.0 * s.strength * weight
	return 0.0

static func ceiling(s: Dictionary) -> float:
	# 比例延展到 6 秒。快施按闪电瓶 10 / 3 约束，慢施也不能突破史诗峰值。
	var maximum: float = BASE[int(s.cost)]
	if s.cooldown < 6.0:
		return lerpf(10.0,maximum,(float(s.cooldown) - 3.0) / 3.0)
	return maximum

static func complexity_cost(s: Dictionary) -> float:
	var charge := maxf(0.0, float(s.targets) - 3.0)
	if s.shape not in SELF:
		charge += maxf(s.reach - 5.0,0.0)
	if s.shape in ["field","trail","sigil","ring","orbit"]:
		charge += maxf(s.radius - 1.5,0.0) * 2.0
	if s.shape in AREA:
		charge += maxf(0.0, s.duration - 2.0) + maxf(0.0, s.ticks - 4.0) * 0.5
	if s.shape == "chain":
		charge += float(s.ticks - 1)
	if s.finish != "none":
		charge += 2.0
	return charge

static func spent(s: Dictionary) -> float:
	return s.power + 2.0 * s.heal + control_cost(s) + complexity_cost(s)

static func _budget(s: Dictionary) -> void:
	s.cooldown = _fit(s.cooldown,3,8)
	# 为持续、控制、治疗和追踪留出时间；控制或宽域技能不能借短冷却锁死普通敌人。
	if s.shape in AREA or s.status not in ["none","burn"] or s.heal > 0.0:
		s.cooldown = maxf(6.0,s.cooldown)
	if s.shape in ["chain","orbit","ring"] or s.finish != "none":
		s.cooldown = maxf(s.cooldown,4.5)
	var left := ceiling(s) - control_cost(s) - complexity_cost(s)
	var allowance := 16.0 if s.shape == "ward" else 8.0
	var floor_power := 0 if s.shape == "ward" else 2
	s.heal = floorf(clampf(s.heal,0,minf(allowance,(left - floor_power) * 0.5)))
	if s.shape != "ward":
		s.power = floorf(clampf(s.power,2.0,left - 2.0 * s.heal) * 10.0 + 0.00001) / 10.0

static func compile(raw: Dictionary, choice: Dictionary = {}) -> Dictionary:
	var reason := P.scalar_error(raw)
	if not reason.is_empty():
		return {"error":reason}
	if not choice.is_empty():
		var invalid := P.choice_error(choice)
		if not invalid.is_empty():
			return {"error":invalid}
	var s := raw.duplicate()
	for key: String in ["family","shape","trigger","status","cost"] + P.EXTRA.keys():
		if choice.has(key) and (key == "cost" or choice[key] != ""):
			s[key] = choice[key]
	for key: String in P.COUNTS:
		if choice.has(key):
			s[key]=choice[key]
	if s.shape=="chain" and choice.has("targets") and not choice.has("ticks"):
		s.ticks=maxi(int(s.ticks),s.targets)
	if s.shape=="bolt" and choice.has("targets") and choice.get("finish","")=="":
		if choice.targets>1 and s.finish not in ["burst","return"]:
			s.finish="burst"
		elif choice.targets==1 and s.finish in ["burst","return"]:
			s.finish="none"
	s.cost = clampi(int(s.cost),1,3)
	s.seed = clampi(int(s.seed),0,65535)
	var incompatible := P.conflict(s.shape,choice)
	if not incompatible.is_empty():
		return {"error":incompatible}
	_limit_range(s)
	for key: String in P.COUNTS:
		if choice.has(key) and s[key]!=choice[key]:
			return {"error":"%s和形态或尾声冲突。请调整咒语后重炼。"%P.COUNT_LABELS[key]}
	_limit_status(s)
	# 仅在有玩家条件的首次生成时补足。旧配方的标识、读档、试放和伤害回执保持原值。
	if not choice.is_empty() and s.shape=="ward":
		s.heal=maxf(WARD_MINIMUM[s.cost],s.heal)
	_budget(s)
	var repairs := PackedStringArray()
	for key: String in LABELS:
		if raw[key] == s[key] or (key in P.NUMBERS and is_equal_approx(raw[key],s[key])):
			continue
		var before := str(raw[key])
		var after := str(s[key])
		var table := P.names(key)
		if table.has(raw[key]):
			before = table[raw[key]]
			after = table.get(s[key],after)
		repairs.append("%s %s→%s" % [LABELS[key], before, after])
	var program := _program(s)
	if program.actions > MAX_ACTIONS or program.contacts > MAX_CONTACTS or program.receipts > MAX_RECEIPTS or spent(s) > ceiling(s) + 0.0001:
		return {"error":"效果过于复杂，请减少段数、附效或目标数。"}
	return {"spec":s, "id":identifier(s), "program":program, "repairs":repairs,
		"used":spent(s), "limit":ceiling(s)}

static func identifier(s: Dictionary) -> String:
	return "ink_" + JSON.stringify(s,"",true).sha256_text().left(24)

static func _program(s: Dictionary) -> Dictionary:
	# 非递归。第一段命中至多派生一个尾声，每次主伤害至多两段余烬。
	var pulses := int(s.ticks)
	var contacts := pulses if s.shape in ["chain","bolt"] else int(s.targets) * pulses
	var tail: bool = s.finish != "none"
	if tail:
		contacts += 1 if s.finish == "echo" else mini(3,s.targets)
	var burn: bool = s.status == "burn"
	var actions := pulses + (1 if tail else 0) + (2 * int(s.targets) if burn else 0)
	return {"on":s.trigger, "select":s.aim, "cast":s.shape, "hit":s.status, "then":s.finish,
		"pulses":pulses, "contacts":contacts, "receipts":contacts + (2 * int(s.targets) if burn else 0), "actions":actions, "control":control_limit(s),
		"per_wave":s.power * (0.75 if tail else 1.0) / pulses,
		"tail_power":s.power * 0.25 if tail else 0.0,
		"max_damage":s.power * maxf(1,float(s.targets) / 3.0) if s.shape != "chain" else s.power,
		"radius_px":s.radius * 64.0, "reach_px":s.reach * 64.0}

static func gameplay_key(s: Dictionary) -> String:
	var core := s.duplicate()
	for key: String in ["name","family","seed","palette","motif","trail"]:
		core.erase(key)
	return identifier(core)

static func validated_loadout(specs: Array) -> Array:
	if specs.size() > P.SLOTS:
		return []
	var found := {}
	var loadout: Array = []
	var ink := 0
	var healing := 0.0
	for raw in specs:
		if not raw is Dictionary:
			return []
		var entry := compile(raw)
		if entry.has("error") or found.has(gameplay_key(entry.spec)):
			return []
		ink += entry.spec.cost
		healing += entry.spec.heal * 6.0 / entry.spec.cooldown
		if ink > P.CAPACITY or healing > HEAL_WINDOW + 0.0001:
			return []
		found[gameplay_key(entry.spec)] = true
		loadout.append(entry)
	return loadout

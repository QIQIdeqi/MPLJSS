extends RefCounted
## One quote per recipe result. No provider, player stats, time or random state.
## SkillRuntime still owns the actual collision, attributes, crit and receipts.
const RULES := preload("res://scripts/skills/ability_balance_rules.gd")
const CATALOG := preload("res://scripts/skills/quality_skill_catalog.gd")
const DATA := RULES.DATA
const TILE := 64.0

static func _price(items: Array) -> float:
	var sum := 0.0
	for pair: Array in items:
		sum += float(pair[1])*float(DATA.PRICES[pair[0]])
	return sum

static func _charge(ledger: Array, stage: String, key: String, unit: String, quantity: float, weight: float) -> float:
	var cost := quantity*weight
	if quantity>0.0:
		ledger.append({"stage":stage,"effect":key,"unit":unit,"quantity":quantity,"weight":weight,"cost":cost})
	return cost

static func _record(ledger: Array, stage: String, items: Array, scale: float) -> float:
	var total := 0.0
	for pair: Array in items:
		var i := int(pair[0])
		total += _charge(ledger,stage,DATA.TERMS[i],DATA.UNITS[i],float(pair[1])*scale,DATA.PRICES[i])
	return total

static func _contact(ledger: Array, steps: Array, pool: float) -> Dictionary:
	var cfg := RULES.STATUS
	var px := int(cfg.push) if "push" in steps else (int(cfg.pull) if "pull" in steps else 0)
	var ms := int(cfg.slow_ms) if "slow" in steps else 0
	var distance_price := float(DATA.PRICES[DATA.TERMS.find("move")])
	var control_price := float(DATA.PRICES[DATA.TERMS.find("control")])
	var requested := px/TILE*distance_price + ms*0.001*float(cfg.slow)*control_price
	# A mixed effect pays for the enemy component from at most its equal
	# share. Any unused points can fund the one capped self-heal.
	var heal_price := float(DATA.PRICES[DATA.TERMS.find("heal")])
	var heal_hp := 0.0
	if "heal" in steps:
		var reserved := minf(requested,pool/steps.size())
		heal_hp = _floor(minf(cfg.heal_hp,(pool-reserved)/heal_price))
		pool = reserved
	if requested>pool:
		var scale := pool/requested
		px = floori(px*scale)
		ms = floori(ms*scale)
	var cost := 0.0
	for step: String in steps:
		if step=="heal":
			cost += _charge(ledger,"first_paid","heal","hp",heal_hp,heal_price)
		elif step=="slow":
			cost += _charge(ledger,"first_paid",step,"lost_speed_s",ms*0.001*float(cfg.slow),control_price)
		else:
			cost += _charge(ledger,"first_paid",step,"tile",px/TILE,distance_price)
	var result := {"points":cost,"pixels":px,"slow_ms":ms,"slow":cfg.slow if ms>0 else 0.0}
	if heal_hp>0.0:
		result.heal_hp = heal_hp
	return result

static func _floor(value: float) -> float:
	return floorf(value*RULES.PRECISION)/RULES.PRECISION

static func _points(value: float) -> float:
	return roundf(value*RULES.PRECISION)/RULES.PRECISION

static func quote(base: Dictionary, spec: Dictionary) -> Dictionary:
	# Do not quote a derivative, edits, arbitrary stages or model-supplied amounts.
	# Every recipe consumes exactly 1+1 for one level-one outcome. The optional
	# potion selects the actual native variant. Batch size gives no power.
	var id: Variant = base.get("id")
	if not id is String or not CATALOG.SKILLS.has(id) or base!=CATALOG.definition(id):
		return {}
	var opts := RULES.choices(base)
	if spec.size()!=opts.size():
		return {}
	for key in opts:
		if not spec.get(key) is String or spec[key] not in opts[key]:
			return {}
	var risk := RULES.exposure(base)
	if risk.is_empty():
		return {}
	var scalable := _price(risk.scalable)
	var fixed := _price(risk.fixed)
	var native := scalable+fixed
	var seconds := float(base.cooldowns)
	if scalable<=0.0 or seconds<=0.0:
		return {}
	# Recover the source's strength using only the frozen original sample.
	# Changes trade at the smaller of common throughput and scalable output.
	# Neither crowded outliers nor fixed procs can inflate marginal credit.
	var rate := native/(DATA.BASE*seconds)
	var exchange := minf(scalable,DATA.BASE*seconds)
	var focus: String = spec.focus
	var change := 0.0 if focus=="native" else (-DATA.QUICK if focus=="quick" else DATA.HEAVY)
	var shift := change*exchange/native
	var cd := seconds*(1.0+shift)
	var hold := int(RULES.CHARGE_MS[spec.charge])
	var credit := 0.0
	if focus=="heavy":
		credit = exchange*minf(hold*0.001/seconds,DATA.POWER-DATA.HEAVY)
	var strength := rate*cd+credit/DATA.BASE
	var pool := DATA.BASE*strength
	var ledger := []
	var extra := _contact(ledger,RULES.CONTACTS[spec.contact],exchange*DATA.EFFECT_SHARE)
	var aim := _charge(ledger,"target","far","selection",1.0 if spec.aim=="far" else 0.0,RULES.marginal(risk,"far"))
	var utility := 0.0
	var values := {"cooldowns":cd}
	var tune := RULES.tune_field(base,focus)
	if not tune.is_empty():
		var slope := RULES.marginal(risk,focus)
		if slope<=0.0 or float(base[tune])<=0.0:
			return {}
		var area := focus=="wide" or (focus=="reach" and int(base.number) in RULES.RADIAL)
		var delta := (pool-native)/(slope*native)
		var factor := _floor(sqrt(1.0+delta) if area else (1.0+delta))
		values[tune] = float(base[tune])*factor
		var quantity := (factor*factor if area else factor)-1.0
		utility = _charge(ledger,"geometry",focus,"area_gain" if area else "relative_gain",quantity,slope*native)
	# The fixed secondary component is never multiplied. A larger radius
	# pays for the covered area. Allocate the residual once before any hits.
	var surplus := pool-native-float(extra.points)-aim-utility
	var scale := 1.0 + surplus/scalable
	if absf(surplus)<0.000000001:
		scale = 1.0
	var field: String = RULES.FIELDS[base.primary]
	var multiplier := _floor(scale)
	if field=="radius_units":
		var elasticity := RULES.marginal(risk,"control") if scale>1.0 else 1.0
		multiplier = _floor(sqrt(maxf(0.0,1.0+(scale-1.0)/elasticity)))
		scale = 1.0+(multiplier*multiplier-1.0)*elasticity
	else:
		scale = multiplier
	values[field] = float(base.get(field,1.0))*multiplier
	var spent := float(extra.points)+aim+utility
	spent += _record(ledger,"fixed",risk.fixed,1.0)
	spent += _record(ledger,"primary",risk.scalable,scale)
	if not is_finite(spent) or not is_finite(pool) or _points(spent)>_points(pool) or multiplier<=0.0 or cd<=0.0:
		return {}
	return {"revision":RULES.REVISION,"source":id,"role":base.primary,"hold_ms":hold,
		"values":values,"contact":extra,"exposure":risk,"base":DATA.BASE,"source_rate":rate,
		"strength_coefficient":strength,"allowance":_points(pool),"spent":_points(spent),
		"shift":shift*RULES.UNIT,"hold_credit":credit,"ledger":ledger,"primary":scale}

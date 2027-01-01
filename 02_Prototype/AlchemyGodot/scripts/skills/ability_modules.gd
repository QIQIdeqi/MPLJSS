extends RefCounted
## A closed description of the original cast, usable by tools and the furnace.
## Native timing, motion, collision and cleanup remain owned by SkillManager.
## Descriptions, labels and hit shares are never executable callbacks.
const BALANCE := preload("res://scripts/skills/ability_balance.gd")
const RULES := BALANCE.RULES
const CATALOG := BALANCE.CATALOG
const NATIVE := preload("res://data/skills/native_ability_programs.gd")
const RUNTIME := {"damage":"_hit","secondary_damage":"guard_damage","absorb":"absorb_mica",
	"heal":"quality_heal","move":"displace","slow":"quality_slow","root":"root_left",
	"haste":"walk_bonus","protection":"hurt_cooldown","trait":"family_first_hit"}
const DEFAULT := {"when":"ready","charge":"instant","aim":"native","focus":"native","contact":"native"}

static func _card(base: Dictionary) -> Dictionary:
	var n := int(base.get("number",0))
	if n<=0 or n>NATIVE.ROWS.size():
		return {}
	var card: Dictionary = NATIVE.ROWS[n-1]
	return card if card.id==base.get("id") else {}

static func summary(id: String) -> Dictionary:
	if not CATALOG.SKILLS.has(id):
		return {}
	var card := _card(CATALOG.definition(id))
	if card.is_empty():
		return {}
	var effects := PackedStringArray()
	for step: Dictionary in card.effects:
		if step.op!="trait" and not effects.has(step.op):
			effects.append(step.op)
	return {"target":card.target,"timing":card.timing,"operations":Array(effects)}

static func compose(base: Dictionary, spec: Dictionary) -> Dictionary:
	var q := BALANCE.quote(base,spec)
	if q.is_empty():
		return {}
	var card := _card(base)
	if card.is_empty():
		return {}
	var steps := []
	for effect: Dictionary in card.effects:
		if not RUNTIME.has(effect.op):
			return {}
	for key: String in RULES.CONTACTS[spec.contact]:
		if key=="heal":
			steps.append({"op":"heal","target":"self","hp":q.contact.heal_hp})
		elif key=="slow":
			steps.append({"op":"slow","fraction":q.contact.slow,"seconds":q.contact.slow_ms*0.001})
		else:
			steps.append({"op":"move","direction":key,"maximum_px":q.contact.pixels})
	return {"native":card,"quote":q,"gate":spec.when,"aim":spec.aim,
		"contact":spec.contact,"first_paid":steps}

# Expose the same contract for existing skills and a legal declaration.
# Consumers get their own copy. Never give the model a writeable node graph.
static func describe(id: String, spec: Dictionary=DEFAULT) -> Dictionary:
	if not CATALOG.SKILLS.has(id):
		return {}
	var base := CATALOG.definition(id)
	var plan := compose(base,spec)
	if plan.is_empty():
		return {}
	var a: Dictionary = plan.native
	var q: Dictionary = plan.quote
	var inputs := {}
	for field in RULES.DATA.FIELDS:
		if base.has(field): inputs[field] = base[field]
	inputs.merge(q.values,true)
	var stages := [
		{"op":"gate","all":a.gates,"extra":plan.gate,"hold_ms":q.hold_ms},
		{"op":"choose","selector":a.pick,"aim":plan.aim,"origin":a.placement,"reach_factor":a.reach_factor,
			"offset_factor":a.rim_offset,"recipients":a.target},
		{"op":"launch","motion":a.motion,"form":a.form,"footprint":a.footprint,"geometry":a.geometry},
		{"op":"schedule","clock":a.clock,"reference_lifetime":a.lifetime,"rule":a.timing},
		{"op":"resolve","native":a.effects,"formula":a.formula,"on_first_paid":plan.first_paid},
		{"op":"finish","rule":a.expiry,"cancel":["unequip","clear_active","generation_change"]}
	]
	return {"version":q.revision,"id":id,"number":base.number,"recipe":base.base_id,"variant":base.potion,
		"primary":base.primary,"inputs":inputs,"stages":stages,"balance":q}.duplicate(true)

# Integral audit values avoid JSON float round-trip ambiguity. Rebuilding must
# reproduce both the projected row digest and this private immutable receipt.
static func receipt(id: String, design: Dictionary) -> Dictionary:
	if not CATALOG.SKILLS.has(id):
		return {}
	var spec := design.duplicate()
	spec.erase("name")
	spec.erase("tone")
	var q := BALANCE.quote(CATALOG.definition(id),spec)
	if q.is_empty():
		return {}
	var audit := {"revision":q.revision,"calibration":RULES.DATA.SOURCE,
		"scale":int(RULES.PRECISION),"values":{},"terms":[]}
	for k in ["base","strength_coefficient","allowance","spent"]:
		audit[k] = roundi(float(q[k])*RULES.PRECISION)
	for k in q.values:
		audit.values[k] = roundi(float(q.values[k])*RULES.PRECISION)
	audit.rounding = audit.spent
	for term: Dictionary in q.ledger:
		audit.rounding -= roundi(float(term.cost)*RULES.PRECISION)
		audit.terms.append([term.stage,term.effect,term.unit,roundi(term.quantity*RULES.PRECISION),
			roundi(term.weight*RULES.PRECISION),roundi(term.cost*RULES.PRECISION)])
	return audit

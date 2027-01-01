extends SceneTree
## Exhaust every whitelisted numeric choice, including every trigger/charge.
## Computation never touches networking, storage, RNG or the player's character.
const B := preload("res://scripts/skills/ability_balance.gd")
const C := B.CATALOG
const R := B.RULES
const D := R.DATA
const RECIPE := preload("res://scripts/skills/ability_recipe.gd")
const NATURAL := {"when":"ready","charge":"instant","aim":"native","focus":"native","contact":"native"}
var failures := []
var checks := 0
var cases := 0
var worst := 0.0
var smallest := 2.0
var largest := 0.0
var detail := 0

func check(ok: bool, n: int, key: String) -> void:
	checks += 1
	if not ok and failures.size()<12:
		failures.append([n,key])

func evaluate(row: Dictionary, spec: Dictionary, neutral: Dictionary, expected: Dictionary) -> Dictionary:
	var n := int(row.number)
	var q := B.quote(row,spec)
	cases += 1
	check(not q.is_empty(),n,"empty "+str(spec))
	if q.is_empty():
		return {}
	if not expected.is_empty():
		check(q==expected,n,"trigger cannot issue extra credit")
		return q
	detail += 1
	var k: String = R.FIELDS[row.primary]
	var ratio := float(q.values[k])/float(row.get(k,1.0))
	var ceiling := 1.0+D.POWER
	check(is_finite(ratio) and ratio>0.0 and ratio<=ceiling+0.000001,n,"primary")
	smallest = minf(smallest,ratio)
	largest = maxf(largest,ratio)
	var cost := 0.0
	var effect_cost := 0.0
	var heal_cost := 0.0
	for line: Dictionary in q.ledger:
		check(line.quantity>0 and line.weight>=0 and line.quantity*line.weight==line.cost,n,"line")
		cost += line.quantity*line.weight
		if line.stage=="first_paid":
			effect_cost += line.cost
			if line.effect=="heal":
				heal_cost += line.cost
	var allowed := float(q.base)*float(q.strength_coefficient)
	worst = maxf(worst,cost-allowed)
	check(q.spent<=q.allowance and cost<=allowed+1.0e-8,n,"overspend")
	check(absf(q.spent-cost)<0.000001 and absf(q.allowance-allowed)<0.000001,n,"audit units")
	check(q.hold_ms==R.CHARGE_MS[spec.charge] and q.hold_credit>=0.0,n,"delay")
	check(q.values.cooldowns>=row.cooldowns*(1.0-D.QUICK)-.000001,n,"fastest rate")
	check(q.values.cooldowns<=row.cooldowns*(1.0+D.HEAVY)+.000001,n,"slowest rate")
	check((q.values.cooldowns<row.cooldowns)==(spec.focus=="quick"),n,"quick")
	check((q.values.cooldowns==row.cooldowns)==(spec.focus=="native"),n,"ordinary cadence")
	check(absf(effect_cost-q.contact.points)<0.000001,n,"first_paid")
	if spec.focus!="heavy" or spec.charge=="instant":
		check(q.hold_credit==0.0,n,"no credit")
	else:
		check(q.hold_credit<=q.base*q.hold_ms*0.001+.000001,n,"actual paid time")
	check(q.allowance/(q.values.cooldowns+q.hold_ms*0.001)<=neutral.allowance/row.cooldowns+.000002,n,"no free throughput")
	if spec.contact!="native":
		check(effect_cost>0.0 and effect_cost<=D.EFFECT_SHARE*q.base*row.cooldowns+.000001,n,"contact share")
		check((q.contact.slow_ms>0)==spec.contact.contains("slow"),n,"slow present")
		check((q.contact.pixels>0)==(spec.contact.contains("push") or spec.contact.contains("pull")),n,"shift present")
		check(q.contact.pixels<=R.STATUS.push and q.contact.slow_ms<=R.STATUS.slow_ms,n,"bounds")
		var hp := float(q.contact.get("heal_hp",0.0))
		check((hp>0.0)==spec.contact.contains("heal") and hp<=R.STATUS.heal_hp,n,"self heal cap")
		check(heal_cost==hp*D.PRICES[D.TERMS.find("heal")],n,"pay self heal once")
	var field := R.tune_field(row,spec.focus)
	if not field.is_empty():
		check(q.values[field]>row[field] and q.primary<=1.000001,n,"geometry paid")
	var result := RECIPE.build(row,spec)
	check(result.get("contact_heal",0.0)==q.contact.get("heal_hp",0.0),n,"same self payment")
	for attr in q.values:
		check(result.get(attr)==q.values[attr],n,"exact parameter "+attr)
	return q

func _initialize() -> void:
	var from := 1
	var to := C.ids().size()
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--from="): from = arg.get_slice("=",1).to_int()
		if arg.begins_with("--to="): to = arg.get_slice("=",1).to_int()
	check(from>=1 and from<=to and to<=200,0,"bounds")
	for n in range(from,to+1):
		var id := C.from_number(n)
		var src := C.definition(id)
		var opts := R.choices(src)
		var neutral := B.quote(src,NATURAL)
		if neutral.is_empty():
			check(false,n,"profile")
			continue
		check(neutral.primary==1.0 and neutral.allowance==neutral.spent,n,"neutral")
		var cp := src.duplicate(true)
		cp.base_damage = 1.0e25
		check(B.quote(cp,NATURAL).is_empty(),n,"edited quantity")
		cp = src.duplicate(true)
		cp.cooldowns = NAN
		check(B.quote(cp,NATURAL).is_empty(),n,"edited clock")
		for key in ["power","allowance","strengthCoefficient","values","loop","hits","events","degree","period","charge_ms","heal_hp","contact_heal"]:
			var forged := NATURAL.duplicate()
			forged[key] = INF
			check(B.quote(src,forged).is_empty(),n,"reject "+key)
		for focus: String in opts.focus:
			for aim: String in opts.aim:
				for charge: String in opts.charge:
					for contact: String in opts.contact:
						var same := {}
						for gate: String in opts.when:
							var spec := {"when":gate,"charge":charge,"aim":aim,"focus":focus,"contact":contact}
							var q := evaluate(src,spec,neutral,same)
							if same.is_empty(): same = q
		check(C.definition(id)==src and B.quote(src,NATURAL)==neutral,n,"stable original")
		if n%50==0:
			print("BALANCE source=",n," cases=",cases," errors=",failures.size())
	if from==1 and to==200:
		check(cases==220368 and detail==36728,0,"all legal declarations")
	print("BALANCE checked=",checks," cases=",cases," independent=",detail," range=",smallest,"..",largest,
		" max_debt=",String.num(worst,12)," errors=",failures)
	quit(0 if failures.is_empty() else 1)

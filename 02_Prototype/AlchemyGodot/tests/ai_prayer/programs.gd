extends SceneTree
const API := preload("res://scripts/skills/ability_modules.gd")
const C := API.CATALOG
const JSON_RECORD := preload("res://scripts/ai/records.gd")
const RECIPE := preload("res://scripts/skills/ability_recipe.gd")
const LEGACY := preload("res://scripts/ai/prayer/archive_v1.gd")
var failed := []
var checks := 0
var ops := {}

func check(passed: bool, mark: String) -> void:
	checks += 1
	if not passed and failed.size()<8: failed.append(mark)

func _initialize() -> void:
	check(API.NATIVE.ROWS.size()==200,"native rows")
	check(API.describe("pr1_fake").is_empty() and API.summary("deleted").is_empty(),"unknown")
	var v1 := {"name":"枝露","tone":"dawn","contact":"push_slow","degree":2,"hold_ms":180,"aim":"native","when":"ready","focus":"heavy"}
	check(not LEGACY.translate("sk_fireball",v1).is_empty(),"preserve old recipe")
	v1.contact = "push_heal"
	check(LEGACY.translate("sk_fireball",v1).is_empty(),"new effects require a new budget")
	for n in range(1,201):
		var id := C.from_number(n)
		var base := C.definition(id)
		var x := API.describe(id)
		check(not x.is_empty() and x.number==n,id)
		if x.is_empty(): continue
		var names := ["gate","choose","launch","schedule","resolve","finish"]
		check(x.id==id and x.recipe==base.base_id and x.variant==base.potion,"origin "+id)
		check(x.stages.size()==names.size() and x.balance.source==id,"pipeline "+id)
		for j in names.size():
			check(x.stages[j].op==names[j],"stage "+id)
		var resolve: Dictionary = x.stages[4]
		check(resolve.native.size()>0 and resolve.on_first_paid.is_empty(),"natural events "+id)
		check(x.stages[3].clock.size()>0 and x.stages[3].reference_lifetime.native_s>0,"clock "+id)
		var display := API.summary(id)
		for part: Dictionary in resolve.native:
			check(API.RUNTIME.has(part.op) and not part.target.is_empty(),"op "+id)
			ops[part.op] = ops.get(part.op,0)+1
			if part.has("field"): check(x.inputs.has(part.field),"actual key "+id)
			if part.op!="trait": check(part.op in display.operations,"visible effect "+id)
		check(x.inputs.cooldowns==base.cooldowns,"native time "+id)
		if n in [109,168]: check(x.stages[2].footprint=="range_units","radial")
		if n==60: check(x.stages[3].clock.cycle==3 and x.stages[3].clock.burst==3,"third")
		if n==168: check(x.stages[3].clock.count==4,"rain")
		if n==80: check(resolve.native[0].shares==[1.2],"marked bubble")
		if n==149: check(resolve.native[1].points==6 and resolve.native[2].points==4,"reform")
		# A caller can edit the diagnostic copy, never the authored operation.
		resolve.native[0].op = "unknown"
		check(API.describe(id).stages[4].native[0].op!="unknown","isolated view "+id)
		var spec := API.DEFAULT.duplicate()
		spec.when = "moving"
		spec.focus = "heavy"
		spec.charge = "held"
		if base.primary=="damage": spec.contact = "slow_push"
		var made := API.describe(id,spec)
		var projected := RECIPE.build(base,spec)
		check(made.stages[0].extra=="moving" and made.stages[0].hold_ms==360,"hold "+id)
		check(made.stages[4].native==API.describe(id).stages[4].native,"same owner "+id)
		if base.primary=="damage":
			var more: Array = made.stages[4].on_first_paid
			check(more.size()==2 and more[0].op=="slow" and more[1].op=="move","order "+id)
			check(more[1].maximum_px==projected.move_px and more[0].fraction==projected.slow_fraction,"effect parameters "+id)
			var healing := spec.duplicate()
			healing.contact = "slow_heal"
			var mixed := API.describe(id,healing)
			var hp: Array = mixed.stages[4].on_first_paid
			var paid := API.receipt(id,healing)
			check(hp.size()==2 and hp[0].op=="slow" and hp[1].op=="heal" and hp[1].target=="self","recovery order "+id)
			check(hp[1].hp==mixed.balance.contact.heal_hp and paid.terms[1].slice(0,4)==["first_paid","heal","hp",roundi(hp[1].hp*paid.scale)],"health receipt "+id)
		for k in made.balance.values: check(projected[k]==made.inputs[k],"project "+id+"."+k)
		if base.primary=="shield":
			var scale := 1.6 if n==146 else 1.0
			if n in [141,142,144,145,146,148,150]:
				check((String.num(projected.shield*scale,2)+"点伤害") in projected.description,"assigned shield "+id)
				check(not (str(roundi(base.shield*scale))+"点伤害") in projected.description,"old cap removed "+id)
			if n==148: check((String.num(projected.shield*1.5,2)+"点伤害") in projected.description,"conditional shield")
			check((str(roundi(base.shards))+"点伤害") in projected.description,"fixed shatter "+id)
			if n==149: check("恢复4点生命" in projected.description,"unchanged heal")
		var proof := API.receipt(id,spec)
		check(proof.spent<=proof.allowance and proof.allowance>0 and proof.revision==made.version,"receipt "+id)
		check(proof.calibration==API.RULES.DATA.SOURCE and proof.terms.size()==made.balance.ledger.size(),"terms "+id)
		var lines := 0
		for term: Array in proof.terms: lines += term[5]
		check(lines+proof.rounding==proof.spent and absi(proof.rounding)<=proof.terms.size(),"rounding "+id)
		var bytes := JSON_RECORD.encode(proof)
		check(JSON_RECORD.encode(JSON.parse_string(bytes))==bytes and bytes.length()<JSON_RECORD.LIMIT,"serial "+id)
		check(C.definition(id)==base,"immutable "+id)
		for key in ["unknown","casts","script","new_path","side_effects","op","exec","loops"]:
			var bad := spec.duplicate()
			bad[key] = "injection"
			check(API.describe(id,bad).is_empty(),"closed "+key)
	check(ops.size()==API.RUNTIME.size() and ops.damage==160 and ops.trait==160,"coverage")
	print("PROGRAMS checks=",checks," observed=",ops," errors=",failed)
	quit(0 if failed.is_empty() else 1)

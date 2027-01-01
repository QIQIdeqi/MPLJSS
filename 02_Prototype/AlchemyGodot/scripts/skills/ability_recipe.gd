extends RefCounted
## Closed, source-relative composition. No ability identifiers, callables,
## resource paths, script text or unbounded timings are accepted as inputs.
## The existing cast and hit owners invoke the two optional hooks below.
const WHEN := {"ready":"", "moving":"仅移动时出手。", "still":"仅停步时出手。",
	"wounded":"仅在自己缺血时出手。", "low_health":"仅在自己血量低于一半时出手。",
	"dash_ready":"仅闪避已就绪时出手。"}
const AIM := {"native":"", "far":"优先瞄准射程内最远的可达敌人。"}
const MODULES := preload("res://scripts/skills/ability_modules.gd")
const BALANCE := MODULES.BALANCE
const RULES := BALANCE.RULES
const HOLD_MS := RULES.CHARGE_MS
const CONTACTS := RULES.CONTACTS
const PRIMARY := {"damage":"伤害", "heal":"回复量", "movement":"移速加成", "shield":"护盾量", "control":"半径"}
const PRIMARY_FIELD := RULES.FIELDS
const TUNE_FIELD := RULES.TUNE
const TUNE_LABEL := {"reach":"射程","wide":"半径","flight":"飞行速度"}

static func choices(base: Dictionary) -> Dictionary:
	return RULES.choices(base)

static func valid_value(_key: String, v: Variant, allowed: Array) -> bool:
	return v is String and v in allowed

static func build(base: Dictionary, spec: Dictionary) -> Dictionary:
	var compiled := MODULES.compose(base,spec)
	if compiled.is_empty():
		return {}
	var q: Dictionary = compiled.quote
	var row := base.duplicate(true)
	row.merge(q.values,true)
	row.balance_revision = q.revision
	row.cast_when = compiled.gate
	row.hold_ms = q.hold_ms
	row.target_order = compiled.aim
	if spec.focus=="native" and spec.when=="ready" and spec.aim=="native" and q.hold_ms==0 and spec.contact=="native":
		row.same_action = base.id
	var text: String = WHEN[spec.when]
	if row.hold_ms>0:
		text += "满足条件后蓄力%s秒。" % String.num(row.hold_ms*0.001,2).trim_suffix("0")
	text += AIM[spec.aim]
	var steps: Array = CONTACTS[spec.contact]
	if not steps.is_empty():
		row.contact = compiled.contact
		row.move_px = q.contact.pixels
		row.slow_fraction = q.contact.slow
		row.slow_seconds = q.contact.slow_ms*0.001
		if q.contact.has("heal_hp"):
			row.contact_heal = q.contact.heal_hp
		var effects := PackedStringArray()
		for step in steps:
			match step:
				"heal": effects.append("回复自身%s点生命" % String.num(row.contact_heal,3))
				"slow": effects.append("减速%d%%持续%s秒" % [roundi(row.slow_fraction*100),String.num(row.slow_seconds,3).trim_suffix("0").trim_suffix("0").trim_suffix(".")])
				"push": effects.append("击退%d像素" % row.move_px)
				"pull": effects.append("拉近%d像素" % row.move_px)
		var ending := "。" if spec.contact=="heal" else "，受阻或免疫时受限。"
		text += "本体首次实伤后%s%s" % ["再".join(effects),ending]
	# Object text comes from the actual allocated base values. Native
	# secondary amounts, tick shares and on-hit receipts remain native.
	var changes := PackedStringArray()
	var field: String = PRIMARY_FIELD[base.primary]
	var ratio := float(row[field])/float(base.get(field,1.0))
	if not is_equal_approx(ratio,1.0):
		changes.append("基础%s%+.1f%%" % [PRIMARY[base.primary],(ratio-1.0)*100.0])
	if TUNE_FIELD.has(spec.focus):
		var key := RULES.tune_field(base,spec.focus)
		changes.append("%s%+.1f%%" % [TUNE_LABEL[spec.focus],(float(row[key])/float(base[key])-1.0)*100.0])
	if q.shift!=0:
		changes.append("冷却%+.1f%%" % (q.shift*0.01))
	row.trade = text+("，".join(changes)+"。" if not changes.is_empty() else "")
	row.description = _description(base,row,compiled.native)+("\n"+row.trade if not row.trade.is_empty() else "")
	return row

# Only the authored guard descriptions embed a mutable cap in their prose.
# Do not rewrite secondary shatter, pulse or healing amounts.
static func _description(base: Dictionary, row: Dictionary, card: Dictionary) -> String:
	var text: String = base.description
	if base.primary!="shield":
		return text
	var ratios: Array = card.effects[0].ratios
	var facing: float = ratios[0] if card.form=="facing" else 1.0
	var before := str(roundi(base.shield*facing))+"点伤害"
	var after := String.num(row.shield*facing,2)+"点伤害"
	if text.contains(before):
		text = text.replace(before,after)
	if card.form=="conditional":
		text += "低于半血时至多抵挡%s点伤害。" % String.num(row.shield*float(ratios[0]),2)
	return text

# A pulse can overlap a different pulse before the first one has passed.
# Remember every emitted phase for this target for the life of the cast.
# The engine assigns steps. A declaration cannot add one or reset the ledger.
static func claim(cast: Dictionary, target: int, step: int) -> bool:
	if cast.is_empty() or target<=0 or step<0:
		return false
	var victims: Dictionary = cast.get_or_add("_priced_hits",{})
	var stages: Dictionary = victims.get_or_add(target,{})
	if stages.has(step):
		return false
	stages[step] = true
	return true

static func permits(rule: String, context: Dictionary) -> bool:
	match rule:
		"ready": return true
		"moving": return context.get("moving",false)
		"still": return context.has("moving") and not context.moving
		"wounded": return float(context.get("missing_health",0.0))>0.0
		"low_health": return context.get("low_health",false)
		"dash_ready": return context.get("dodge_ready",false)
	return false

static func prepare(manager, runtime, previous: float, delta: float, origin: Vector2, direction: Vector2) -> bool:
	# Only natural casts reach here, after the live target/geometry checks.
	# No reservations or saved target. Returning before this hook cancels the hold.
	var seconds := int(runtime.base.hold_ms)*0.001
	var elapsed := previous+maxf(0.0,delta)
	if elapsed+0.000001>=seconds:
		return true
	runtime.prepared_for = elapsed
	if previous==0.0 and elapsed>0.0:
		runtime.preparation += 1
		manager._emit_fx(runtime,"windup",origin,origin+direction,{"fx_id":"quality_contact_fx",
			"attribute":runtime.base.attribute,"caster":weakref(manager),"skill":weakref(runtime),"token":runtime.preparation,"seconds":seconds})
	return false

static func contact(manager, runtime, cast: Dictionary, enemy: Dictionary, generation: int) -> void:
	# A natural cast can claim one sequence even if its first target dies
	# or resists. Claim before any callback that may re-enter settlement.
	if cast.get("contact_used",false) or cast.get("_split",false) or cast.get("_chasing",false):
		return
	cast.contact_used = true
	for step in CONTACTS[runtime.base.contact]:
		if generation!=manager._battle_generation or manager.runtime_for(runtime.skill_id)!=runtime:
			return
		# Self-healing has a different recipient. A lethal paid hit still
		# qualifies, while a dead target can never be pushed or slowed.
		if step=="heal":
			manager.quality_heal(runtime,runtime.base.contact_heal,manager.quality_context.get("heal",Callable()),cast)
			continue
		if not manager._living(enemy):
			continue
		if step=="slow":
			manager.quality_slow(runtime,cast,enemy,runtime.base.slow_fraction,runtime.base.slow_seconds)
			continue
		if enemy.get("displacement_immune",false) or enemy.get("root_left",0.0)>0.0 or enemy.get("freeze_left",0.0)>0.0:
			continue
		var from: Vector2 = cast.fx_origin
		var point: Vector2 = enemy.body.position
		var direction := from.direction_to(point)
		var limit := float(runtime.base.move_px)
		if step=="pull":
			direction = -direction
			limit = minf(limit,maxf(0.0,from.distance_to(point)-16.0))
		if limit>0.0 and not direction.is_zero_approx():
			manager.quality_move(runtime,cast,enemy,direction*limit,limit)

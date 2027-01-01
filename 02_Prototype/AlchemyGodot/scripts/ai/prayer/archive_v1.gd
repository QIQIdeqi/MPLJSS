extends RefCounted
## Frozen v1 bundle reader. Used solely to verify already-referenced data and
## reconstruct its exact digest during offline repair. Cannot admit new drafts.
const PLAN := preload("res://scripts/ai/prayer/plan.gd")
const R := PLAN.RECIPE
const WHEN := R.WHEN
const AIM := R.AIM
const CONTACTS := {"native":[], "push":["push"], "pull":["pull"], "slow":["slow"],
	"push_slow":["push","slow"], "slow_push":["slow","push"],
	"pull_slow":["pull","slow"], "slow_pull":["slow","pull"]}
const PRIMARY := R.PRIMARY
const PRIMARY_FIELD := R.PRIMARY_FIELD
const TUNE_FIELD := R.TUNE_FIELD
const TUNE_LABEL := R.TUNE_LABEL
const DEGREES := [1,2,3]
const PERCENT := [5,10,15]
const DISTANCES := [16,24,32]
const SLOW_SECONDS := [0.4,0.6,0.8]
const SLOW := 0.20

static func translate(action: String, design: Dictionary) -> Dictionary:
	if design.size()!=8 or not design.has("degree") or not design.has("hold_ms") or design.get("focus")=="native":
		return {}
	for key in ["degree","hold_ms"]:
		var v: Variant = design[key]
		if not typeof(v) in [TYPE_INT,TYPE_FLOAT] or not is_finite(v) or v<0 or v>600 or floorf(v)!=v:
			return {}
	if int(design.degree) not in DEGREES or not CONTACTS.has(design.get("contact")):
		return {}
	var current := design.duplicate()
	current.erase("degree")
	current.erase("hold_ms")
	current.charge = R.HOLD_MS.find_key(int(design.hold_ms))
	return PLAN.validate(action,current)

static func projection(base: Dictionary, spec: Dictionary) -> Dictionary:
	# Called after translate. Never used for a fresh compilation.
	var row := base.duplicate(true)
	var tier := int(spec.degree)
	var fraction: float = PERCENT[tier-1] / 100.0
	var cost := -fraction if spec.focus=="quick" else fraction
	var primary: bool = spec.focus in ["heavy","quick"]
	var field: String = PRIMARY_FIELD[base.primary] if primary else TUNE_FIELD[spec.focus]
	var label: String = PRIMARY[base.primary] if primary else TUNE_LABEL[spec.focus]
	var factor := sqrt(1.0+cost) if field=="radius_units" else 1.0+cost
	row[field] = float(row.get(field,1.0)) * factor
	row.cooldowns = float(base.cooldowns) * (1.0+cost)
	row.cast_when = spec.when
	row.hold_ms = int(spec.hold_ms)
	row.target_order = spec.aim
	var text: String = WHEN[spec.when]
	if row.hold_ms>0:
		text += "满足条件后蓄力%s秒。" % String.num(row.hold_ms*0.001,2).trim_suffix("0")
	text += AIM[spec.aim]
	var steps: Array = CONTACTS[spec.contact]
	if not steps.is_empty():
		row.contact = spec.contact
		row.contact_tier = tier
		# An extra action always consumes a share of the ordinary strike.
		# Apply the discount to the source damage before any rune or crit.
		row.base_damage = float(row.base_damage) * (1.0-fraction*steps.size())
		var effects := PackedStringArray()
		for step in steps:
			match step:
				"slow": effects.append("减速%d%%持续%.1f秒" % [roundi(SLOW*100),SLOW_SECONDS[tier-1]])
				"push": effects.append("击退%d像素" % DISTANCES[tier-1])
				"pull": effects.append("拉近%d像素" % DISTANCES[tier-1])
		text += "本体首次实伤后%s，受阻或免疫时受限。" % "再".join(effects)
		if field != "base_damage":
			text += "基础伤害−%d%%。" % (PERCENT[tier-1]*steps.size())
		else:
			factor = float(row.base_damage)/float(base.base_damage)
	row.trade = text+"%s%+.1f%%，冷却%+d%%。" % [label,(factor-1.0)*100.0,roundi(cost*100)]
	row.description = base.description+"\n"+row.trade
	row.name = spec.name
	row.fx_tint = PLAN.TONES[spec.tone]
	row.origin_action = base.id
	return row

static func upgrade_runtime(row: Dictionary) -> void:
	if not row.has("contact"):
		return
	var index := int(row.contact_tier)-1
	row.erase("contact_tier")
	row.move_px = DISTANCES[index] if row.contact!="slow" else 0
	row.slow_fraction = SLOW if "slow" in CONTACTS[row.contact] else 0.0
	row.slow_seconds = SLOW_SECONDS[index] if row.slow_fraction>0.0 else 0.0

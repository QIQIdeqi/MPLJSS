extends RefCounted
## The declaration vocabulary, host-owned timing choices and audited profile.
## Prices are generated from exposure evidence by build_profiles.py.
const DATA := preload("res://data/skills/ability_profiles.gd")
const REVISION := 2
const UNIT := 10000 # basis points of displayed cooldown
const PRECISION := 1000000.0 # multipliers and accounting in millionths of a point
const CHARGE_MS := {"instant":0,"brief":180,"held":360,"long":600}
const FIELDS := {"damage":"base_damage","heal":"heal","movement":"movement_factor","shield":"shield","control":"radius_units"}
const TUNE := {"reach":"range_units","wide":"radius_units","flight":"speed"}
const FOCUS := ["native","heavy","quick"]
const CONDITIONS := ["ready","moving","still","wounded","low_health","dash_ready"]
const CONTACTS := {"native":[], "push":["push"], "pull":["pull"], "slow":["slow"],
	"push_slow":["push","slow"], "slow_push":["slow","push"],
	"pull_slow":["pull","slow"], "slow_pull":["slow","pull"],
	"heal":["heal"], "push_heal":["push","heal"], "pull_heal":["pull","heal"], "slow_heal":["slow","heal"]}
# Upper bounds from actions 183, 169, 184 and the fixed self-heal on 149.
const STATUS := {"push":57, "pull":53, "slow":0.28, "slow_ms":470, "heal_hp":4.0}
# Leave authored locks, the dense-target solver and secondary targets alone.
const FAR := [1,11,21,31,41,51,61,71,81,91,151,161,171]
const FLIGHT := [1,3,4,111,121,151,161]
const WIDTH := ["area","zone","sweep"]
const RADIAL := [109,168] # distillery_casts: these rings read reach as their radius.

static func choices(base: Dictionary) -> Dictionary:
	var n := int(base.number)
	var focus := FOCUS.duplicate()
	var aim := ["native"]
	if base.primary in ["damage","control"]:
		focus.append("reach")
		if n in FAR:
			aim.append("far")
	if base.primary=="damage" and base.behavior in WIDTH:
		focus.append("wide")
	if n in FLIGHT:
		focus.append("flight")
	return {"when":CONDITIONS.duplicate(),"charge":CHARGE_MS.keys(),"aim":aim,"focus":focus,
		"contact":CONTACTS.keys() if base.primary=="damage" and base.base_damage>0 else ["native"]}

static func tune_field(base: Dictionary, focus: String) -> String:
	if focus=="wide" and int(base.number) in RADIAL:
		return "range_units"
	return TUNE.get(focus,"")

static func exposure(base: Dictionary) -> Dictionary:
	var n := int(base.get("number",0))
	if n<1 or n>DATA.TABLE.size():
		return {}
	var row: Array = DATA.TABLE[n-1]
	if row[0]!=base.get("id"):
		return {}
	# Fail closed on an uncalibrated edit to any native timing or quantity.
	for i in DATA.FIELDS.size():
		var v: Variant = base.get(DATA.FIELDS[i],0)
		if typeof(v) not in [TYPE_INT,TYPE_FLOAT] or not is_finite(v) or absf(float(v)-float(row[1][i]))>0.00000001:
			return {}
	return {"scalable":row[2],"fixed":row[3],"marginal":row[4],
		"observed_hits":row[5],"observed_targets":row[6],"observed_lifetime_s":row[7]}

static func marginal(risk: Dictionary, key: String) -> float:
	var i := DATA.MARGINAL.find(key)
	return 0.0 if i<0 else risk.marginal[i]

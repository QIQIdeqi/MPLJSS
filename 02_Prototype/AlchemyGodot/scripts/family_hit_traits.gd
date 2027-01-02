extends RefCounted

const DATA := preload("res://data/skills/skill_data.gd")
const VFX := preload("res://scripts/family_trait_vfx.gd")

static func resolve(field, entry: Dictionary, cast: Dictionary, dealt: float, force_proc := false) -> void:
	if dealt <= 0.0 or cast.is_empty() or not is_instance_valid(entry.get("body")):
		return
	var effect: String = DATA.ON_HIT.get(cast.get("attribute",""),"")
	if effect.is_empty():
		return
	var body: Node2D = entry.body
	var rolled: Dictionary = cast.get_or_add("rolled",{})
	var id := body.get_instance_id()
	if rolled.has(id):
		return
	rolled[id] = true
	if not force_proc and randf() >= DATA.TRAIT_CHANCE:
		return
	if effect == "heal":
		var restored: float = field.heal_player(dealt * DATA.AETHER_HEAL_RATIO)
		if restored > 0.0 and is_instance_valid(field.get("player")):
			VFX.dew(body,field.player)
		return
	_apply_status(field,entry,cast,effect)

# Contact with the palm spill guarantees the normal star status. Reuse
# the cast ledger so the burst cannot roll a second burn on the same body.
static func ignite_once(field, entry: Dictionary, cast: Dictionary) -> void:
	var rolled: Dictionary = cast.get_or_add("rolled",{})
	var id: int = entry.body.get_instance_id()
	if rolled.has(id): return
	rolled[id] = true
	_apply_status(field,entry,cast,"burn")

static func _apply_status(field, entry: Dictionary, cast: Dictionary, effect: String) -> void:
	if float(entry.get("hp",0)) <= 0:
		return
	var host := str(cast.get("skill_id",""))
	var serial := int(cast.get("serial",0))
	var battle = field.get("quality_battle") if is_instance_valid(field) else null
	var runes = battle.runes if battle != null and serial > 0 else null
	var duration := DATA.TIDE_SLOW_SECONDS
	var value := 1.0 - DATA.TIDE_SPEED_FACTOR
	var apply: Callable = slow
	if effect == "burn":
		duration = DATA.BURN_SECONDS
		value = DATA.BURN_DAMAGE
		apply = burn
	elif effect == "fracture":
		duration = DATA.FRACTURE_SECONDS
		value = DATA.FRACTURE_FRACTION
		apply = fracture
	if runes != null:
		# Elemental procs keep their own clock. Native slows and roots opt in at application.
		runes.support.status(runes,host,serial,entry,effect,duration,value,{"apply":apply})
	apply.call(entry,duration,value)

# The same write decides both the remaining time and its display span.
# Shorter overlapping effects keep the current interval. No second clock ticks.
static func apply_duration(entry: Dictionary, effect: String, seconds: float, replace := false) -> void:
	var key := effect + "_left"
	var previous := float(entry.get(key, 0.0))
	entry[key] = seconds if replace else maxf(previous, seconds)
	if replace or seconds > previous:
		entry[effect + "_total"] = seconds

static func burn(entry: Dictionary, seconds: float, amount: float) -> void:
	# Refresh the lifetime, never the clock. Repeated hits cannot postpone the next tick.
	apply_duration(entry,"family_burn",seconds)
	entry.family_burn_damage = amount
	if not entry.has("family_burn_elapsed"):
		entry.family_burn_elapsed = 0.0
		VFX.burn(entry.body)

static func slow(entry: Dictionary, seconds: float, _fraction: float) -> void:
	if entry.get("boss",false) or entry.get("control_immune",false) or entry.get("slow_immune",false):
		return
	apply_duration(entry,"family_tide",seconds)
	VFX.tide(entry.body,entry.family_tide_left)

static func fracture(entry: Dictionary, seconds: float, fraction: float) -> void:
	apply_duration(entry,"fracture",seconds)
	entry.fracture = fraction
	VFX.fracture(entry.body,entry.fracture_left)

static func on_death(_field, entry: Dictionary) -> void:
	clear(entry)
	entry.erase("_hit_counter")

static func clear(entry: Dictionary) -> void:
	_clear_burn(entry)
	clear_tide(entry)
	_clear_fracture(entry)

static func _clear_burn(entry: Dictionary) -> void:
	if entry.erase("family_burn_left"):
		entry.erase("family_burn_total")
		entry.erase("family_burn_elapsed")
		entry.erase("family_burn_damage")
		VFX.clear_burn(entry.body)

static func _clear_fracture(entry: Dictionary) -> void:
	if entry.erase("fracture_left"):
		entry.erase("fracture_total")
		entry.erase("fracture")
		VFX.clear_fracture(entry.body)

static func clear_tide(entry: Dictionary) -> void:
	if entry.erase("family_tide_left"):
		entry.erase("family_tide_total")
		VFX.clear_tide(entry.body)

static func advance(entry: Dictionary, delta: float, field = null) -> void:
	if entry.has("family_tide_left"):
		entry.family_tide_left -= delta
		if entry.family_tide_left <= 0.00001:
			clear_tide(entry)
	if entry.has("fracture_left"):
		entry.fracture_left -= delta
		if entry.fracture_left <= 0.00001:
			_clear_fracture(entry)
	if not entry.has("family_burn_left"):
		return
	entry.family_burn_elapsed += minf(delta,entry.family_burn_left)
	entry.family_burn_left -= delta
	while entry.family_burn_elapsed + 0.00001 >= DATA.BURN_INTERVAL and field != null:
		entry.family_burn_elapsed -= DATA.BURN_INTERVAL
		# A tick can kill and award loot, but is neither a new cast nor another proc.
		entry._qr_side = true
		entry._qr_settled = true
		field.damage_enemy(entry,entry.family_burn_damage)
		entry.erase("_qr_side")
		entry.erase("_qr_settled")
		if not entry.has("family_burn_left") or float(entry.get("hp",0)) <= 0.0:
			return
	if entry.family_burn_left <= 0.00001:
		_clear_burn(entry)

static func walk_scale(entry: Dictionary) -> float:
	var native := float(entry.get("slow_factor",1.0)) if float(entry.get("slow_left",0.0)) > 0.0 else 1.0
	return minf(native,DATA.TIDE_SPEED_FACTOR) if float(entry.get("family_tide_left",0.0)) > 0 else native

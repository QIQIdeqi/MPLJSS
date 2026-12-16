extends RefCounted

const FUSION := preload("res://scripts/run/quality_fusion.gd")
const CAT := preload("res://scripts/skills/quality_skill_catalog.gd")
const RULES := preload("res://scripts/run/quality_reactions.gd")
const VFX := preload("res://scripts/family_trait_vfx.gd")
const DATA := preload("res://data/skills/skill_data.gd")
const WORLD := preload("res://scripts/run/resonance_world_effects.gd")
const EMBER_SHARE := 0.35

var field
var window := {}
var kind := ""
var memory := {}
var clock := 0.0
var debt := 0.0
var debt_due := 0.0
var debt_hosts := []
var shield := 0.0
var shield_until := 0.0
var pending_cooldown := {}
var pending_guard := 0.0
var world := WORLD.new()
var _settling := false

func setup(owner) -> void:
	field = owner
	world.host = weakref(self)

func skills():
	if not is_instance_valid(field):
		return null
	if field.has_method("test_skills"):
		return field.test_skills()
	if field.get("alchemy_system") != null:
		return field.alchemy_system.skills
	return null

func has_targets() -> bool:
	return not FUSION.visible_enemies(field).is_empty()

func begin(recipe: Dictionary) -> float:
	finish()
	_connect_guard()
	if recipe.get("shape") == "5":
		if recipe.get("family") == "crystal":
			grant_crystal()
		return FUSION.cast(field, recipe, recipe.members)
	window = recipe.duplicate(true)
	kind = String(recipe.kind)
	return 0.0

func _connect_guard() -> void:
	var mgr = skills()
	if mgr != null:
		if not mgr.crystal_trait.contact.is_connected(crystal_contact):
			mgr.crystal_trait.contact.connect(crystal_contact)
		if not mgr.crystal_trait.created.is_connected(_crystal_created):
			mgr.crystal_trait.created.connect(_crystal_created)

func finish() -> void:
	window.clear()
	kind = ""
	memory.clear()

func snapshot() -> Dictionary:
	var guard_left := pending_guard
	var mgr = skills()
	if kind in ["crystal_32","crystal_2111"] and mgr != null:
		guard_left = maxf(guard_left,float(mgr.crystal_trait.remaining))
	return {"window":window.duplicate(true),"memory":memory.duplicate(true),"clock":clock,"debt":debt,
		"debt_due":debt_due,"debt_hosts":debt_hosts.duplicate(),"shield":shield,"shield_until":shield_until,"pending_cooldown":pending_cooldown.duplicate(),
		"guard_left":guard_left,"copies":world.persist()}

func restore(state: Dictionary) -> void:
	finish()
	window = state.get("window",{}).duplicate(true)
	kind = String(window.get("kind",""))
	memory = state.get("memory",{}).duplicate(true)
	# Entity ids belong to the old scene. Player-owned balances survive transport.
	for key in ["trace","anchor","linked","marked","frozen","slowed","mirror","seen_target"]:
		memory.erase(key)
	clock = float(state.get("clock",0))
	debt = float(state.get("debt",0))
	debt_due = float(state.get("debt_due",0))
	debt_hosts = state.get("debt_hosts",[]).duplicate()
	shield = float(state.get("shield",0))
	shield_until = float(state.get("shield_until",0))
	pending_cooldown = state.get("pending_cooldown",{}).duplicate()
	pending_guard = float(state.get("guard_left",0.0))
	_connect_guard()
	world.restore(state.get("copies",[]))

func size_of(id: String) -> int:
	if not window.get("members",[]).has(id):
		return 0
	return window.groups.get(CAT.family(id),[]).size()

func once(key: String) -> bool:
	if memory.has(key):
		return false
	memory[key] = true
	return true

func serial(cast: Dictionary) -> String:
	return str(cast.get("resonance_serial", cast.get("serial",-1)))

func factor(id: String, key: String, cast := {}) -> float:
	var recipe_kind := String(cast.get("res_stat_kind",kind))
	if recipe_kind not in ["star_41","crystal_41"]:
		return 1.0
	var weight := int(cast.get("res_size",size_of(id)))
	if weight <= 0:
		return 1.0
	var stat := String({"damage_up":"damage","heal_up":"heal","area_up":"area","cast_range":"range",
		"push_distance":"push","control_time":"control"}.get(key,key))
	if RULES.stat_field(id,recipe_kind == "crystal_41") != stat:
		return 1.0
	return 1.40 if weight == 1 else 1.20

func cooldown_factor(id: String) -> float:
	var size := size_of(id)
	if kind == "tide_41" and size > 0:
		return 1.5 if size == 1 else 1.25
	return 1.0

func begin_cast(id: String, cast: Dictionary) -> void:
	var size := size_of(id)
	cast.res_stat_kind = kind
	cast.res_size = size
	if kind in ["star_41","crystal_41"] and size > 0:
		# The original cast and its split branch share a single receipt, including delayed hits.
		cast.res_stat_receipt = {"counted":false,"effective":false,"fringe":false}
	var mgr = skills()
	if pending_cooldown.has(id) and mgr != null:
		var rt = mgr.runtime_for(id)
		if rt != null:
			var before := float(rt.cooldown_left)
			rt.tick(float(pending_cooldown[id]))
			cooldown_receipt(id, before, rt.cooldown_left, 0.0, "急流储存兑现秒")
		pending_cooldown.erase(id)
	if size == 0:
		return
	if kind == "star_311" and size == 3 and int(memory.get("rush",0)) > 0:
		memory.rush -= 1
		cast.rush = true
	if kind == "crystal_32":
		if size == 3 and once("crystal_armed"):
			grant_crystal()
		elif size == 2 and mgr != null and mgr.crystal_trait.remaining > 0 and memory.has("crystal_armed") and not memory.has("stored") and world.can_store(id):
			memory.stored = id

func grant_crystal() -> void:
	var mgr = skills()
	if mgr == null or not is_instance_valid(field.get("player")):
		return
	var context: Dictionary = mgr.quality_context.duplicate()
	context.player = field.player
	context.force_crystal_proc = true
	mgr.crystal_trait.on_cast(field.player.position, [], context)

func crystal_contact(enemy: Dictionary) -> void:
	if kind == "crystal_32" and memory.has("stored") and not enemy.get("elite",false) and not enemy.get("boss",false):
		var id := String(memory.stored)
		memory.erase("stored")
		world.replay(id, enemy, float(CAT.TUNING.get(id,{}).get("base_damage",0)), true)

func advance(dt: float, fighting: bool) -> void:
	if pending_guard > 0 and skills() != null:
		_connect_guard()
		var pair_guard: bool = memory.get("pair_guard",false)
		grant_crystal()
		skills().crystal_trait.remaining = pending_guard
		memory.pair_guard = pair_guard
		pending_guard = 0.0
	clock += dt
	if shield_until <= clock:
		shield = 0.0
	if debt > 0 and debt_due <= clock:
		var due := debt
		debt = 0.0
		debt_hosts.clear()
		if is_instance_valid(field) and field.has_method("resonance_settle_debt"):
			field.resonance_settle_debt(due)
	world.advance(dt, fighting)
	if kind == "crystal_32" and memory.has("stored"):
		var mgr = skills()
		if mgr != null and mgr.crystal_trait.remaining <= 0:
			memory.erase("stored")

func prepare_state(state: Dictionary) -> void:
	var cast: Dictionary = state.get("family_cast",{})
	if cast.get("rush",false) and state.has("impact_at") and float(state.impact_at) > 0:
		state.impact_at *= 0.65
		cast.rush_advanced = true

func prepare_hit(id: String, cast: Dictionary, enemy: Dictionary, raw: float) -> float:
	if raw <= 0 or _settling:
		return raw
	# A paid oil/poison cast may leave its last ticks after the eight-second window.
	# Its own snapshot must still return the amount that was spent on its first hit.
	if cast.get("rush",false) and not cast.get("rush_advanced",false):
		var ticks := int({"sk_fire_oil":4,"sk_corrosive_flask":6}.get(id,1))
		var key := "rush_hit_" + str(enemy.body.get_instance_id())
		if ticks > 1:
			var first := not cast.has(key)
			cast[key] = true
			return raw * (1.0 + 0.3 * (ticks - 1) if first else 0.7)
		if not cast.has("rush_used"):
			cast.rush_used = true
			return raw * 1.2
	if size_of(id) == 0:
		return raw
	if kind == "star_2111" and size_of(id) == 1:
		raw += _withdraw("excess")
	elif kind == "aether_32" and size_of(id) == 2:
		raw += _withdraw("white")
	return raw

func prepare_heal(id: String, cast: Dictionary, raw: float) -> float:
	if raw <= 0 or not is_instance_valid(field) or field.hp >= field.max_health() and debt <= 0:
		return raw
	if size_of(id) == 1 and kind == "star_2111":
		raw += 0.5 * _withdraw("excess")
	if size_of(id) == 2 and kind == "aether_32":
		raw += _withdraw("red")
	if debt_hosts.has(id) and debt > 0:
		var pay := minf(raw,debt)
		debt -= pay
		raw -= pay
		credit(id, pay, "抵掉欠伤")
	return raw

func _withdraw(key: String) -> float:
	var amount := float(memory.get(key,0))
	memory.erase(key)
	return amount

func stat_receipt(id: String, cast: Dictionary, key: String, actual: float, baseline: float) -> void:
	if not cast.has("res_stat_receipt") or actual <= baseline + 0.00001 or factor(id,key,cast) <= 1.0:
		return
	_count_stat(id,cast)

func fringe_receipt(id: String, cast: Dictionary, key: String) -> void:
	if not cast.has("res_stat_receipt") or factor(id,key,cast) <= 1.0:
		return
	cast.res_stat_receipt.fringe = true
	if cast.res_stat_receipt.effective:
		_count_stat(id,cast)

func _count_stat(id: String, cast: Dictionary) -> void:
	var receipt: Dictionary = cast.res_stat_receipt
	if not receipt.counted:
		receipt.counted = true
		credit(id,1.0,"烈性受益施放" if cast.res_stat_kind=="star_41" else "固形受益施放")

func cooldown_receipt(id: String, before: float, after: float, baseline: float, label: String) -> void:
	# Compare the two remaining cooldowns after clamping, including near-ready frames.
	var earned := maxf(0.0,maxf(0.0,before-baseline)-after)
	if earned <= 0.000001 or not is_instance_valid(field) or field.get("quality_battle")==null:
		return
	if once("clock-report:"+label+id):
		credit(id,earned,label)
	else:
		field.quality_battle.record_actual(id,label,earned)

func prepare_guard(id: String, per_layer: float, layers: int) -> float:
	var capacity := per_layer * layers
	if kind == "star_2111" and size_of(id) == 1:
		capacity += 0.5 * _withdraw("excess")
	if debt_hosts.has(id) and debt > 0:
		var pay := minf(capacity,debt)
		debt -= pay
		capacity -= pay
		credit(id,pay,"抵掉欠伤")
	return capacity / maxi(1,layers)

func incoming(amount: float) -> float:
	var blocked := minf(shield,amount)
	shield -= blocked
	amount -= blocked
	if amount > 0.0 and kind == "aether_311" and memory.get("can_defer",false):
		memory.can_defer = false
		debt = amount * 0.30
		debt_due = clock + 3.0
		debt_hosts = window.members.filter(func(id):return size_of(id)==1)
		return amount - debt
	return amount

func protect_dew() -> bool:
	if kind != "crystal_2111" or size_of("sk_dew_tonic") != 1:
		return false
	var mgr = skills()
	if mgr == null or mgr.crystal_trait.remaining <= 0 or not memory.get("pair_guard",false):
		return false
	mgr.crystal_trait.reset()
	memory.erase("pair_guard")
	credit("sk_dew_tonic",1,"保住蓄力")
	return true

func crystal_created(id: String) -> void:
	if kind == "crystal_2111":
		memory.pair_guard = size_of(id) == 2

func _crystal_created() -> void:
	var mgr = skills()
	if mgr != null:
		crystal_created(String(mgr._family_cast.get("skill_id","")))

func projectile_factor(source: Dictionary, ordinary: bool) -> float:
	if not ordinary or kind != "tide_2111" or not FUSION.living(source) or source.get("boss",false):
		return 1.0
	var keyed: Dictionary = memory.get("slowed",{})
	if float(keyed.get(str(source.body.get_instance_id()),0)) > clock and float(source.get("family_tide_left",0)) > 0:
		return 0.65
	return 1.0

func hit(id: String, cast: Dictionary, enemy: Dictionary, hp_before: float, uncapped: float, actual: float) -> void:
	if _settling or actual <= 0:
		return
	stat_receipt(id,cast,"damage",actual,uncapped/factor(id,"damage",cast))
	if size_of(id)==0:
		event(id,cast,"damage",actual,enemy)
		return
	var size := size_of(id)
	if kind == "star_2111" and size == 2 and actual >= hp_before:
		memory.excess = minf(window.budget * 0.50, float(memory.get("excess",0)) + EMBER_SHARE * maxf(uncapped - hp_before,0))
	if kind == "aether_32" and size == 3:
		memory.red = minf(field.max_health() * 0.15,float(memory.get("red",0)) + actual * 0.1)
	elif kind == "aether_32" and size == 2 and memory.has("red") and field.hp < field.max_health():
		# Healing skills currently all belong to the majority family. Pay red on
		# confirmed damage only when neither member of the pair can use it for a heal.
		var pair: Array = window.groups[CAT.family(id)]
		if not pair.any(func(host): return RULES.capable(host,"heal")):
			var healed: float = field.heal_player(_withdraw("red"))
			credit(id,healed,"红瓶治疗")
	event(id,cast,"damage",actual,enemy)
	if kind == "tide_2111" and size == 2 and cast.get("res_tide_target",-1) == enemy.body.get_instance_id():
		bucket("slowed")[str(enemy.body.get_instance_id())] = clock + float(enemy.family_tide_left)

func bucket(key: String) -> Dictionary:
	if not memory.has(key):
		memory[key] = {}
	return memory[key]

func credit(id: String, amount: float, label: String) -> void:
	if amount <= 0 or not is_instance_valid(field) or field.get("quality_battle") == null:
		return
	var q = field.quality_battle
	if q.has_method("record_resonance"):
		q.record_resonance(id,label,amount)

func event(id: String, cast: Dictionary, action: String, amount: float, enemy := {}) -> void:
	if _settling or amount <= 0:
		return
	if cast.has("res_stat_receipt"):
		cast.res_stat_receipt.effective = true
		if cast.res_stat_receipt.fringe:
			_count_stat(id,cast)
	if kind.is_empty() or size_of(id) == 0:
		return
	var size := size_of(id)
	var key := str(enemy.body.get_instance_id()) if is_instance_valid(enemy.get("body")) else ""
	match kind:
		"star_32":
			if key.is_empty():
				return
			if size == 3 and FUSION.living(enemy):
				enemy.family_fire_mark = true
				FUSION.fire_visuals(field).oil(enemy.body)
			elif size == 2 and enemy.get("family_fire_mark",false) and float(bucket("fuse").get(key,-2)) + 1 <= clock and once("ignite"+key+":"+serial(cast)):
				bucket("fuse")[key] = clock
				enemy.erase("family_fire_mark")
				VFX.clear_oil(enemy.body)
				FUSION.fire_visuals(field).furnace(enemy.body)
				for other in field.enemies.duplicate():
					if FUSION.living(other) and enemy.body.position.distance_to(other.body.position) <= DATA.STARFIRE_MARK_RADIUS:
						derived_hit(id,other,DATA.STARFIRE_MARK_DAMAGE,true)
		"star_311":
			if size == 1 and once("rush_"+id):
				memory.rush = int(memory.get("rush",0)) + 1
		"star_221", "crystal_221":
			if key != "":
				world.cross(id,cast,action,amount,enemy)
		"tide_32":
			if key != "":
				world.recall(id,enemy)
		"tide_311":
			if size == 1 and key != "":
				world.relocate(id,enemy.body.position)
		"tide_2111":
			if size == 1:
				world.clear_shots(id,cast,enemy)
		"crystal_311":
			if size == 1 and once("fix_"+id):
				memory.fix = int(memory.get("fix",0)) + 1
			elif size == 3 and key != "" and action in ["control","freeze","slow"]:
				world.note_control(id,enemy)
		"aether_41":
			if float(bucket("paid").get(id,-2)) + 1 <= clock and once("life:"+id+":"+serial(cast)):
				bucket("paid")[id] = clock
				var portion: float = field.max_health() * (0.04 if size == 1 else 0.02)
				var healed: float = field.heal_player(portion)
				var before_shield := shield
				shield = minf(field.max_health()*0.08,shield+portion-healed)
				shield_until = clock + 3.0
				credit(id,healed,"回流治疗")
				credit(id,shield-before_shield,"回流新生护盾")
		"aether_32":
			if size == 3 and action == "heal":
				memory.white = minf(field.max_health()*0.15,float(memory.get("white",0))+amount*0.5)
		"aether_311":
			if size == 3 and once("armed_debt"):
				memory.can_defer = true
		"aether_221":
			if key != "":
				world.link(id,cast,action,amount,enemy)
		"aether_2111":
			if key != "":
				world.inherit_state(id,enemy)

func derived_hit(id: String, target: Dictionary, amount: float, independent := false) -> float:
	if not FUSION.living(target) or amount <= 0:
		return 0
	var prior := _settling
	_settling = true
	# Only a new flat base value can roll. Transferred damage already used the host hit.
	var value: float = field.strike_enemy(target,amount) if independent else field.damage_enemy(target,amount)
	_settling = prior
	credit(id,value,"共鸣追加伤害")
	return value

func enemy_died(enemy: Dictionary) -> void:
	if kind == "aether_2111":
		world.collect_state(enemy)

extends RefCounted

const FUSION := preload("res://scripts/run/quality_fusion.gd")
const CAT := preload("res://scripts/skills/quality_skill_catalog.gd")
const RULES := preload("res://scripts/run/quality_reactions.gd")
const WORLD := preload("res://scripts/run/resonance_world_effects.gd")

var field
var window := {}
var kind := ""
var memory := {}
var clock := 0.0
var shield := 0.0
var shield_until := 0.0
var pending_cooldown := {}
var suspended := false
var world := WORLD.new()
var shield_host := ""

func setup(owner) -> void:
	field = owner
	world.host = weakref(self)
	world.field = owner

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

func can_release(pure: bool) -> bool:
	if pure:
		return has_targets()
	# Menu-only roster simulations have no world or targets.
	return field == null or world.has_target()

func begin(recipe: Dictionary) -> float:
	finish()
	if recipe.shape == "5":
		if recipe.family == "crystal":
			grant_crystal()
		return FUSION.cast(field, recipe, recipe.members)
	window = recipe.duplicate(true)
	kind = str(recipe.kind)
	if is_instance_valid(field):
		world.start(window)
	return 0.0

func finish() -> void:
	world.stop()
	window = {}
	kind = ""
	suspended = false
	memory = {}

func snapshot() -> Dictionary:
	return {"window":window.duplicate(true), "memory":memory.duplicate(true), "clock":clock,
		"shield":shield,"shield_until":shield_until,"shield_host":shield_host,
		"pending_cooldown":pending_cooldown.duplicate(), "reaction":world.snapshot()}

func restore(state: Dictionary) -> void:
	finish()
	window = state.get("window",{}).duplicate(true)
	kind = str(window.get("kind",""))
	memory = state.get("memory",{}).duplicate(true)
	clock = float(state.get("clock",0))
	shield = float(state.get("shield",0))
	shield_until = float(state.get("shield_until",0))
	shield_host = str(state.get("shield_host",""))
	pending_cooldown = state.get("pending_cooldown",{}).duplicate()
	world.forget_targets()
	world.memo = state.get("reaction",{}).duplicate(true)
	world.blends.restore(world.memo.get("pending",[]))
	world.memo.erase("pending")

func resume(recipe: Dictionary, age: float) -> void:
	if kind != recipe.kind or not world.memo.has("version"):
		memory = {}
		world.memo = {}
	window = recipe.duplicate(true)
	kind = str(recipe.kind)
	if is_instance_valid(field):
		world.start(window,age)

func size_of(id: String) -> int:
	return window.groups.get(CAT.family(id),[]).size() if id in window.get("members",[]) else 0

func once(key: String) -> bool:
	if memory.has(key):
		return false
	memory[key] = true
	return true

func factor(id: String, key: String, cast := {}) -> float:
	var mode := str(cast.get("res_stat_kind",kind))
	var weight := int(cast.get("res_size",size_of(id)))
	var strong := bool(cast.get("res_strong",window.get("strong",false)))
	# Persistent fields take the live boost on subsequent ticks, never retroactively.
	if key in ["damage_up","damage","heal_up","heal"] and id in ["sk_corrosive_flask","sk_fire_oil","sk_renewal_flask"]:
		mode = kind
		weight = size_of(id)
		strong = bool(window.get("strong",false))
	if weight <= 0 or mode not in ["star_41","crystal_41"] or suspended:
		return 1.0
	var stat := String({"damage_up":"damage","heal_up":"heal","area_up":"area","cast_range":"range",
		"push_distance":"push","control_time":"control"}.get(key,key))
	if RULES.stat_field(id,mode == "crystal_41") != stat:
		return 1.0
	return 1.4 if weight == 1 else (1.3 if strong else 1.2)

func cooldown_factor(id: String) -> float:
	var size := size_of(id)
	if kind == "tide_41" and size > 0 and not suspended:
		return 1.50 if size == 1 else (1.375 if window.strong else 1.25)
	return 1.0

func begin_cast(id: String, cast: Dictionary) -> void:
	cast.res_stat_kind = kind
	cast.res_size = size_of(id)
	cast.res_strong = bool(window.get("strong",false))
	if kind in ["star_41","crystal_41"] and cast.res_size > 0:
		cast.res_stat_receipt = {"counted":false,"effective":false,"fringe":false}
	if pending_cooldown.has(id) and skills() != null:
		var rt = skills().runtime_for(id)
		if rt != null:
			var before := float(rt.cooldown_left)
			rt.tick(float(pending_cooldown[id]))
			cooldown_receipt(id,before,rt.cooldown_left,0.0,"急流储存兑现秒")
		pending_cooldown.erase(id)

func grant_crystal() -> void:
	var mgr = skills()
	if mgr == null or not is_instance_valid(field.get("player")):
		return
	var context: Dictionary = mgr.quality_context.duplicate()
	context.player = field.player
	context.force_crystal_proc = true
	mgr.crystal_trait.on_cast(field.player.position, [], context)

func advance(dt: float, fighting: bool) -> void:
	clock += dt
	if shield_until <= clock:
		shield = 0.0
	if fighting and is_instance_valid(field):
		world.blends.advance(world,dt)
	if fighting and not kind.is_empty() and is_instance_valid(field):
		if kind == "tide_41":
			_bank(dt)
		world.advance(dt)

func _bank(dt: float, minimum := 0.0) -> void:
	var mgr = skills()
	if mgr == null:
		return
	for rt: SkillRuntime in mgr.runtimes:
		var id := String(rt.skill_id)
		if size_of(id) == 0 or (minimum == 0.0 and not rt.ready()):
			continue
		var before := float(pending_cooldown.get(id,0))
		var amount := dt * (cooldown_factor(id)-1.0) + rt.cooldown() * minimum
		pending_cooldown[id] = minf(rt.cooldown()*0.25,before+amount)
		if pending_cooldown[id] > before:
			memory.benefit = true

func prepare_state(state: Dictionary) -> void:
	var id := str(state.get("family_cast",{}).get("skill_id",""))
	if id.is_empty() or not is_instance_valid(field):
		return
	for key in ["target","center","end","target_pos"]:
		var at = state.get(key)
		if at is Dictionary and is_instance_valid(at.get("body")):
			at = at.body.position
		if at is Vector2:
			world.note(id,at)
			return

func prepare_hit(id: String, cast: Dictionary, enemy: Dictionary, raw: float) -> float:
	if raw <= 0.0 or not enemy.get("boss",false) or cast.get("res_stat_kind","") != "crystal_41":
		return raw
	var receipt: Dictionary = cast.get("res_stat_receipt",{})
	if receipt.is_empty() or receipt.get("boss_hit",false) or receipt.fringe or RULES.stat_field(id,true) not in ["range","area"]:
		return raw
	if world.enemies().size() != 1:
		return raw
	receipt.boss_hit = true
	var rate := 0.20 if int(cast.res_size) == 1 else (0.15 if cast.get("res_strong",false) else 0.10)
	cast.res_boss_base = raw
	return raw * (1.0+rate)

func stat_receipt(id: String, cast: Dictionary, key: String, actual: float, baseline: float) -> void:
	if actual <= baseline + 0.00001 or factor(id,key,cast) <= 1.0:
		return
	if cast.has("res_stat_receipt"):
		_count_stat(id,cast)
	elif kind == "star_41" and once("zone:"+id):
		credit(id,1.0,"烈性受益施放")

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
	var earned := maxf(0.0,maxf(0.0,before-baseline)-after)
	if earned <= 0.000001 or not is_instance_valid(field) or field.get("quality_battle")==null:
		return
	if once("clock-report:"+label+id):
		credit(id,earned,label)
	else:
		field.quality_battle.record_actual(id,label,earned)

func add_shield(id: String, amount: float) -> void:
	if amount <= 0.0:
		return
	var before := shield
	shield = minf(field.max_health()*0.08,shield+amount)
	shield_until = clock + 3.0
	if shield > before:
		shield_host = id
		memory.benefit = true

func incoming(amount: float) -> float:
	var blocked := minf(shield,amount)
	shield -= blocked
	if blocked > 0:
		credit(shield_host,blocked,"共鸣护盾吸收")
	world.on_block(blocked)
	return amount - blocked

func hit(id: String, cast: Dictionary, enemy: Dictionary, _hp_before: float, uncapped: float, actual: float) -> void:
	if actual <= 0:
		return
	if cast.has("res_boss_base"):
		if actual > float(cast.res_boss_base):
			_count_stat(id,cast)
		cast.erase("res_boss_base")
	stat_receipt(id,cast,"damage",actual,uncapped/factor(id,"damage",cast))
	event(id,cast,"damage",actual,enemy)

func credit(id: String, amount: float, label: String) -> void:
	if amount <= 0 or not is_instance_valid(field) or field.get("quality_battle") == null:
		return
	memory.benefit = true
	field.quality_battle.record_resonance(id,label,amount)

func event(id: String, cast: Dictionary, action: String, amount: float, enemy := {}) -> void:
	if amount <= 0 or not is_instance_valid(field):
		return
	if cast.has("res_stat_receipt"):
		cast.res_stat_receipt.effective = true
		if cast.res_stat_receipt.fringe:
			_count_stat(id,cast)
	if is_instance_valid(enemy.get("body")):
		world.note(id,enemy.body.position)
	elif action in ["guard","heal","movement","dash","speed","self"] and is_instance_valid(field.player):
		world.note(id,field.player.position)
	if suspended or kind.is_empty() or size_of(id) == 0:
		return
	if window.shape == "41" and once("flash:"+id+":"+str(cast.get("resonance_serial",cast.get("serial",-1)))):
		var at: Vector2 = enemy.body.position if is_instance_valid(enemy.get("body")) else field.player.position
		world.fx("boost",field.player.position,at,46.0 if size_of(id)==1 else 32.0,0.33,[],"",CAT.family(id),1)
	if window.shape == "2111":
		world.queue_blend(id)
	elif kind == "aether_41":
		var serial := str(cast.get("resonance_serial",cast.get("serial",-1)))
		if float(memory.get("paid:"+id,-2)) + 1 <= clock and once("life:"+id+":"+serial):
			memory["paid:"+id] = clock
			var portion: float = field.max_health() * (0.04 if size_of(id)==1 else (0.03 if window.strong else 0.02))
			var healed: float = field.heal_player(portion)
			add_shield(id,portion-healed)
			credit(id,healed,"回流治疗")

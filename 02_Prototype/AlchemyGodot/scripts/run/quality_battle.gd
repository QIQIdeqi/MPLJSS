extends RefCounted

signal fifth_changed(previous: String, current: String)
signal checkpoint_requested
signal skill_benefited(host: String)

const REACTIONS := preload("res://scripts/run/quality_reactions.gd")
const EFFECTS := preload("res://scripts/run/fixed_resonance_effects.gd")
const FUSION := preload("res://scripts/run/quality_fusion.gd")
const CATALOG := preload("res://scripts/skills/quality_skill_catalog.gd")
const RUNES := preload("res://scripts/skills/quality_runes.gd")
const PERIOD := 20.0
const WINDOW := 8.0
const VERSION := 2
const CATALYST_TYPES := ["star","tide","crystal","aether","wild"]
const REPORT_FORMAT := {"damage":"额外伤害 %.1f","heal":"有效治疗 %.1f","absorb":"实际吸收 %.1f","control":"额外控制 %.1f 秒","movement":"额外位移 %.1f 格"}
var effects := EFFECTS.new()
var runes := RUNES.new()
var planned: Array[String] = []
var active: Array[String] = []
# Expedition-only preparations never enter the paid town loadout.
const FIELD_FORMULAS := ["sk_soul_needle","sk_fire_oil","sk_mist_flask","sk_brittle_mark","sk_magnesium_ribbon"]
var field_mix: Array[String] = []
var gate_brew := ""
var pair_hits:=0
var pair_counts:Dictionary={}
var pair_heal:=0.0
var sealed_waves:=0
var absorbed:=0.0
var ward_block:=0.0
var seal:=0.0
var spring:=""

func prepare_field_sample(id:String) -> bool:
	if id not in FIELD_FORMULAS or id in active or active.size()>=4 or field_mix.size()>=2:
		return false
	field_mix.append(id)
	_activate_roster()
	return true

var recipe := {}
var elapsed := 0.0
var window_left := 0.0
var support_elapsed := 0.0
var last := {}
var totals := {}
var occurrences := {}
var fusion_damage := 0.0
var beat := 0
var rewarded_level := 1
var catalyst := {}
var temporary_skill := ""
var catalyst_random := RandomNumberGenerator.new()
var first_bottle_received := false
var windup_visual := {}
var impact_time_left := 0.0

func setup(field: Node, ids: Array) -> void:
	runes.setup(field)
	effects.setup(field)
	for raw_id in ids:
		var id := str(raw_id)
		if planned.size() == 5:
			break
		if CATALOG.SKILLS.has(id) and id not in planned:
			planned.append(id)
	_activate_roster()

func _activate_roster() -> void:
	active.assign(planned)
	active.append_array(field_mix)
	runes.set_hosts(active)
	recipe = REACTIONS.preview(active)

func configure_talents(ranks: Dictionary, run_id: String, fixed_rune := "", carries_furnace := false) -> void:
	if runes.talent_configured:
		return
	runes.configure_talents(ranks, planned.is_empty(), fixed_rune, carries_furnace)
	if not run_id.is_empty():
		catalyst_random.seed = ("catalyst/" + run_id).hash()
		if runes.has_talent("c2"):
			runes.enqueue("%s:level:2" % run_id)

func slot_order() -> Array:
	return active.duplicate()

static func saved_slot_order(state: Dictionary) -> Array:
	var ids: Array = state.get("planned",[]).duplicate()
	for id in state.get("field_mix",[]):
		if id in FIELD_FORMULAS and id not in ids and ids.size()<4: ids.append(id)
	var guest := str(state.get("temporary_skill",""))
	if int(state.get("version",0)) == VERSION and _legal_guest(ids,guest):
		ids[4] = guest
	return ids

func preview_resonance(order: Array) -> Dictionary:
	return recipe if order == active else REACTIONS.preview(order)

func sync_level(level: int, run_id: String) -> void:
	for next in range(rewarded_level + 1, level + 1):
		rewarded_level = next
		runes.enqueue("%s:level:%d" % [run_id, next])

func _support(delta: float) -> void:
	support_elapsed += delta
	while support_elapsed + 0.000001 >= 6.0:
		support_elapsed = maxf(0.0, support_elapsed - 6.0)
		runes.clear_activity()
		if runes.has_talent("c7"):
			runes.recharge_reaction(active,0.5*clampi(int(runes.talent_ranks.c7),1,2))

func advance(delta: float, fighting: bool) -> void:
	if delta <= 0.0:
		return
	impact_time_left = maxf(0.0, impact_time_left - delta)
	if fighting:
		_support(delta)
	else:
		cancel_windup()
	if recipe.is_empty():
		effects.advance(delta,fighting)
		return
	var left := delta
	while left > 0.000001:
		var step := left
		if window_left > 0.0:
			step = minf(step,window_left)
		if fighting:
			step = minf(step,maxf(0.0,PERIOD-elapsed))
		if step > 0.0:
			effects.advance(step,fighting)
			if is_instance_valid(effects.field) and effects.field.get("ended"):
				return
			left -= step
			if fighting:
				elapsed = minf(PERIOD,elapsed+step)
				_update_windup()
			if window_left > 0.0:
				window_left = maxf(0.0,window_left-step)
				if window_left <= 0.000001:
					window_left = 0.0
					effects.finish()
					_restore_original()
					checkpoint_requested.emit()
		if fighting and elapsed + 0.000001 >= PERIOD:
			if not _fire():
				# A charged pure recipe holds through an invulnerable phase.
				elapsed = PERIOD
				if left > 0.0:
					effects.advance(left,fighting)
				return
		elif step <= 0.0:
			return

func _fire() -> bool:
	if recipe.is_empty() or window_left > 0.0:
		return false
	var pure := str(recipe.shape) == "5"
	cancel_windup()
	if pure and not effects.has_targets():
		return false
	last = recipe
	elapsed = 0.0
	beat += 1
	occurrences[last.label] = int(occurrences.get(last.label,0))+1
	window_left = 0.0 if pure else WINDOW
	if pure:
		impact_time_left = 0.26
	else:
		FUSION.play_resonance(effects.field, last, FUSION.visible_enemies(effects.field))
	fusion_damage += effects.begin(last)
	if pure:
		effects.finish()
		_restore_original()
	checkpoint_requested.emit()
	return true

func cancel_windup() -> void:
	if not windup_visual.is_empty():
		windup_visual.finished = true
		windup_visual = {}

func _update_windup() -> void:
	var age := elapsed - (PERIOD - FUSION.WINDUP_SECONDS)
	if recipe.get("shape") != "5" or age < -0.000001 or elapsed >= PERIOD:
		return
	if windup_visual.is_empty():
		var targets := FUSION.visible_enemies(effects.field)
		if not targets.is_empty():
			windup_visual = FUSION.play_resonance(effects.field, recipe, targets, true, maxf(0.0, age))
	else:
		windup_visual.age = age

func preview_charge() -> bool:
	if recipe.is_empty() or window_left > 0.0:
		return false
	if recipe.shape != "5" or not effects.has_targets():
		return charge_practice()
	elapsed = maxf(elapsed, PERIOD - FUSION.WINDUP_SECONDS)
	_update_windup()
	return true

# The test panel invokes the ordinary commit so snapshots, payouts and timers match.
func charge_practice() -> bool:
	if recipe.is_empty() or window_left > 0.0:
		return false
	elapsed = PERIOD
	return _fire()

static func _legal_guest(ids: Array, target: String) -> bool:
	return ids.size()==5 and CATALOG.SKILLS.has(target) and target not in ids and CATALOG.quality(target)==CATALOG.quality(str(ids[4]))

func grant_catalyst(type: String) -> bool:
	if type not in CATALYST_TYPES or not catalyst.is_empty() or active.size()!=5:
		return false
	var candidates := {}
	for id in CATALOG.ids():
		var family := CATALOG.family(id)
		if (type == "wild" or type == family) and _legal_guest(planned,id):
			if not candidates.has(family):
				candidates[family] = []
			candidates[family].append(id)
	var target := ""
	if not candidates.is_empty():
		var families := candidates.keys()
		var pool: Array = candidates[families[catalyst_random.randi_range(0,families.size()-1)]]
		target = str(pool[catalyst_random.randi_range(0,pool.size()-1)])
	catalyst = {"type":type,"source":planned[4],"target":target}
	first_bottle_received = true
	checkpoint_requested.emit()
	return true

func offer_catalyst(elite: bool) -> bool:
	if active.size()!=5 or not catalyst.is_empty():
		return false
	if first_bottle_received:
		if not elite:
			return false
		if catalyst_random.randf() >= 0.25:
			checkpoint_requested.emit()
			return false
	return grant_catalyst(CATALYST_TYPES[catalyst_random.randi_range(0,CATALYST_TYPES.size()-1)])

func _catalyst_reason() -> String:
	if active.size()!=5:
		return "携带五个技能时才可使用催化液。"
	if not temporary_skill.is_empty():
		return "本次临时换技归还后可用。"
	if window_left>0.0:
		return "当前共鸣强化结束后可用。"
	if not _legal_guest(planned,str(catalyst.get("target",""))):
		return "该属性的同品质技能都已在本组。可保留或丢弃。"
	return ""

func catalyst_preview() -> Dictionary:
	if catalyst.is_empty() or planned.size()!=5:
		return {}
	var result := catalyst.duplicate()
	var target := str(result.target)
	result.reason = _catalyst_reason()
	result.usable = str(result.reason).is_empty()
	result.before = REACTIONS.preview(planned)
	result.after = {}
	result.borrowed = []
	result.dormant = []
	if _legal_guest(planned,target):
		var next := planned.duplicate()
		next[4] = target
		result.after = REACTIONS.preview(next)
		for uid in runes.slots.get(planned[4],[]):
			if not runes.instances.has(uid):
				continue
			var rune: String = runes.instances[uid].rune
			var dest: Array = result.borrowed if runes.supports(target,rune) else result.dormant
			dest.append(str(runes.NAMES[rune]))
	return result

func use_catalyst() -> bool:
	if catalyst.is_empty() or not _catalyst_reason().is_empty():
		return false
	var target: String = catalyst.target
	catalyst.clear()
	_change_fifth(target)
	checkpoint_requested.emit()
	return true

func discard_catalyst() -> bool:
	if catalyst.is_empty():
		return false
	catalyst.clear()
	checkpoint_requested.emit()
	return true

func _change_fifth(target: String) -> void:
	cancel_windup()
	var previous := active[4]
	temporary_skill = target
	var current := planned[4] if target.is_empty() else target
	active[4] = current
	runes.set_borrowed_host(planned[4],target)
	recipe = REACTIONS.preview(active)
	fifth_changed.emit(previous,current)

func _restore_original() -> void:
	if not temporary_skill.is_empty():
		_change_fifth("")

func record_actual(host: String, kind: String, amount: float) -> void:
	if amount <= 0.0 or not CATALOG.SKILLS.has(host):
		return
	if not totals.has(host):
		totals[host] = {}
	totals[host][kind] = float(totals[host].get(kind,0.0))+amount

func record_resonance(host: String, label: String, amount: float) -> void:
	record_actual(host,label,amount)
	if amount > 0.0:
		skill_benefited.emit(host)

func report_lines() -> PackedStringArray:
	var lines := PackedStringArray()
	var effects:=PackedStringArray()
	if absorbed>0:
		var source:="封签" if spring!="clear" else ("苔膜" if planned.is_empty() else "封签与苔膜")
		effects.append("%s抵挡 %s"%[source,String.num(absorbed,1).trim_suffix(".0")])
	if pair_hits>0:
		var counts:=PackedStringArray()
		for reaction in pair_counts:
			counts.append("%s ×%d"%[reaction,pair_counts[reaction]])
		if pair_heal>0: counts.append("实回 %s 生命"%String.num(pair_heal,1).trim_suffix(".0"))
		effects.append("双药反应 %d 次"%pair_hits if counts.is_empty() else "  ".join(counts))
	if ward_block>0: effects.append("凝甲抵挡 %s"%String.num(ward_block,1).trim_suffix(".0"))
	if sealed_waves>0: effects.append("封住扇弹 %d 次"%sealed_waves)
	if not effects.is_empty(): lines.append("  ·  ".join(effects))
	var most := ""
	for label in occurrences:
		if most.is_empty() or int(occurrences[label]) > int(occurrences[most]):
			most = label
	if not most.is_empty():
		lines.append("最常共鸣　%s ×%d" % [most,occurrences[most]])
	if fusion_damage > 0.0:
		lines.append("五槽共鸣　全屏实际伤害 %.1f" % fusion_damage)
	for id in totals:
		var parts := PackedStringArray()
		for kind in totals[id]:
			parts.append(str(REPORT_FORMAT.get(kind,str(kind)+" %.1f")) % totals[id][kind])
		if not parts.is_empty():
			var title := CATALOG.title(id)
			lines.append("%s　%s" % [title if id in planned else ("野外调和·" if id in field_mix else "第五槽临时·")+title,"　".join(parts)])
	return lines

func snapshot() -> Dictionary:
	return {"version":VERSION,"planned":planned.duplicate(),"field_mix":field_mix.duplicate(),"pair_hits":pair_hits,"pair_counts":pair_counts.duplicate(),"pair_heal":pair_heal,"sealed_waves":sealed_waves,"absorbed":absorbed,"spring":spring,"seal":seal,"gate_brew":gate_brew,"elapsed":elapsed,"support_elapsed":support_elapsed,
		"beat":beat,"rewarded_level":rewarded_level,"last":last.duplicate(true),"window_left":window_left,
		"totals":totals.duplicate(true),"occurrences":occurrences.duplicate(),"fusion_damage":fusion_damage,
		"runes":runes.snapshot(),"effects":effects.snapshot(),"temporary_skill":temporary_skill,
		"catalyst":catalyst.duplicate(),"first_bottle":first_bottle_received,"catalyst_rng":str(catalyst_random.state)}

func restore(state: Dictionary, level: int) -> void:
	cancel_windup()
	impact_time_left = 0.0
	# Formerly locked skills are already paid for in the saved manifest.
	temporary_skill = ""
	catalyst.clear()
	first_bottle_received = false
	last = {}
	elapsed = 0.0
	window_left = 0.0
	support_elapsed = 0.0
	beat = 0
	effects.restore({})
	runes.set_borrowed_host("","")
	rewarded_level = clampi(int(state.get("rewarded_level",level)),1,maxi(1,level))
	field_mix.clear()
	pair_hits=maxi(0,int(state.get("pair_hits",0)))
	pair_counts.clear()
	var counts=state.get("pair_counts",{})
	if counts is Dictionary:
		for pair in preload("res://scripts/trial_battle.gd").PAIRS:
			var amount:=clampi(int(counts.get(pair[2],0)),0,pair_hits)
			if amount>0: pair_counts[pair[2]]=amount
	pair_heal=clampf(float(state.get("pair_heal",0)),0.0,4.0*int(pair_counts.get("凝露",0)))
	sealed_waves=maxi(0,int(state.get("sealed_waves",0)))
	absorbed=clampf(float(state.get("absorbed",0.0)),0,34)
	spring=state.get("spring","") if state.get("spring","") in ["clear","pure","spark"] else ""
	seal=clampf(float(state.get("seal",0.0)),0.0,34.0)
	gate_brew = state.get("gate_brew","") if state.get("gate_brew","") in ["dew","boil","reserve","ward"] else ""
	for id in state.get("field_mix",[]):
		if id in FIELD_FORMULAS and id not in planned and id not in field_mix and field_mix.size()<2 and field_mix.size()+planned.size()<4:
			field_mix.append(id)
	_activate_roster()
	runes.restore(state.get("runes",{}))
	_activate_roster()
	fusion_damage = maxf(0.0,float(state.get("fusion_damage",0.0)))
	totals = state.totals.duplicate(true) if state.get("totals") is Dictionary else {}
	occurrences = state.occurrences.duplicate(true) if state.get("occurrences") is Dictionary else {}
	if int(state.get("version",0)) != VERSION:
		return
	if not recipe.is_empty():
		elapsed = clampf(float(state.get("elapsed",0.0)),0.0,PERIOD)
	support_elapsed = clampf(float(state.get("support_elapsed",0.0)),0.0,6.0)
	beat = maxi(0,int(state.get("beat",0)))
	if active.size()==5:
		var guest := str(state.get("temporary_skill",""))
		if _legal_guest(planned,guest):
			temporary_skill = guest
			active[4] = guest
			runes.set_borrowed_host(planned[4],guest)
			recipe = REACTIONS.preview(active)
		var bottle: Variant = state.get("catalyst",{})
		if bottle is Dictionary and bottle.get("type") in CATALYST_TYPES and bottle.get("source")==planned[4]:
			var candidate := str(bottle.get("target",""))
			if candidate.is_empty() or (_legal_guest(planned,candidate) and bottle.type in ["wild",CATALOG.family(candidate)]):
				catalyst = {"type":str(bottle.type),"source":planned[4],"target":candidate}
	first_bottle_received = bool(state.get("first_bottle",false))
	if state.has("catalyst_rng"):
		catalyst_random.state = int(state.catalyst_rng)
	var old_last: Variant = state.get("last",{})
	if old_last is Dictionary and old_last.get("members") is Array:
		last = REACTIONS.preview(old_last.members)
	window_left = clampf(float(state.get("window_left",0.0)),0.0,WINDOW) if not last.is_empty() and last==recipe and last.shape!="5" else 0.0
	if state.get("effects") is Dictionary:
		effects.restore(state.effects)
	# Pre-majority saves may carry another family's window on the same skills.
	# Preserve its remaining time without replaying a trigger or carrying over the old family's counters.
	if window_left > 0.0 and effects.kind != recipe.kind:
		effects.begin(recipe)
	elif window_left <= 0.0:
		effects.finish()

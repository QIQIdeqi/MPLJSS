extends RefCounted

signal fifth_changed(previous: String, current: String)
signal checkpoint_requested
signal reacted
signal skill_benefited(host: String)

const TALENTS := preload("res://data/talents/star_chart.gd")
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
var cycle := preload("res://scripts/run/resonance_cycle.gd").new()
var effects := EFFECTS.new()
var runes := RUNES.new()
var planned: Array[String] = []
var active: Array[String] = []
# Expedition-only preparations never enter the paid town loadout.
const FIELD_FORMULAS := ["sk_soul_needle","sk_firewall","sk_mist_flask","sk_ground_spike","sk_wave"]
var field_mix: Array[String] = []
var gate_brew := ""
var pair_hits:=0
var pair_counts:Dictionary={}
var pair_heal:=0.0
var sealed_waves:=0
var absorbed:=0.0
var ward_block:=0.0
var seal:=0.0
var assay_ward:=0.0
# One completed sample, carried to the granary with this expedition only.
var root_tone:=""
var root_waves:=0
const ROOT_GROUND = preload("res://scripts/world_events/root_ground.gd")
var root_axis := Vector2.ZERO
var root_ice_hits := 0
var root_fire_damage := 0.0

func root_area() -> String:
	if root_axis.is_zero_approx() or root_tone.is_empty(): return ""
	return ROOT_GROUND.direction(root_axis) + ("侧霜阵" if root_tone=="trace" else "侧火线")

func ground_tip() -> String:
	var area:=root_area()
	if area.is_empty(): return ""
	var boost:=root_partner() in active
	return area + (" · 引敌入阵冻 %d 秒"%(3 if boost else 2) if root_tone=="trace" else " · 引敌过线再打 +%d"%(18 if boost else 12))

func ground_result(entry: Dictionary) -> String:
	var area:=root_area()
	if area.is_empty(): return ""
	if root_tone=="trace":
		var count:=root_ice_hits-int(entry.get("ice_hits",0))
		return area+("冻住 %d 只"%count if count>0 else " · 引稻草人入阵")
	var dealt:=root_fire_damage-float(entry.get("fire_damage",0.0))
	return area+("追击 +%s"%String.num(dealt,1).trim_suffix(".0") if dealt>0.0 else " · 过线后再打")

const ROOT_FROST:=3.0
const ROOT_BURN:=0.35
var film_charges:=0

const FILM_HITS:=12
var film_tone:=-1
var film_hits:=0
var film_heat:=0
var film_used:=0
var film_guard:=0
var film_damage:=0.0

func root_effect() -> String:
	if root_tone=="trace": return "冷滴 · 首批稻草人冰封 %d 秒"%int(ROOT_FROST)
	if root_tone=="haste": return "热滴 · 首批稻草人失去 %d%% 生命"%roundi(ROOT_BURN*100)
	return ""

func root_partner() -> String:
	var source: String = {"trace":"sk_mist_flask","haste":"sk_firewall"}.get(root_tone,"")
	for id in active:
		if CATALOG.rule_id(id)==source: return id
	return source

func root_primed() -> bool:
	return root_partner() in active and (active.size()==5 or preload("res://scripts/trial_battle.gd").can_react(active))

func film_label() -> String:
	return ["冰镀","焰镀","回镀"][film_tone if film_tone>=0 else 2]

func film_effect() -> String:
	return ["护膜 +12","护膜 +8，下次命中 +18 伤害","护膜 +8"][film_tone if film_tone>=0 else 2]

func film_trigger() -> String:
	return "五槽共鸣触发" if active.size()>=5 else "双药反应或累计命中首领 12 次触发"

func infuse_stone(tone:=-1):
	film_tone=clampi(tone,-1,1)
	film_charges=mini(3,film_charges+1 if film_charges>0 else 2)

func coat_from_stone() -> bool:
	if film_charges<=0: return false
	film_charges-=1
	film_used+=1
	film_hits=0
	var guard:=12 if film_tone==0 else 8
	film_guard+=guard
	assay_ward+=guard
	if film_tone==1: film_heat+=18
	return true

func film_hit() -> int:
	# Count only direct hits. A reaction on this hit has already reset the counter.
	if film_charges>0 and active.size()<5:
		film_hits+=1
		if film_hits>=FILM_HITS: reacted.emit()
	var amount:=film_heat
	film_heat=0
	return amount

func record_heat(extra:int,attempted:float,dealt:float) -> void:
	# Overkill and first-hit limits do not create another damage payment.
	film_damage+=clampf(dealt-(attempted-float(extra)),0.0,float(extra))

var spring:=""

func prepare_field_sample(id:String) -> bool:
	if id not in FIELD_FORMULAS or CATALOG.in_roster(active,id) or active.size()>=4 or field_mix.size()>=2:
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
var changed_team:=false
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
	cycle.reset()
	runes.setup(field)
	effects.setup(field)
	for raw_id in ids:
		var id := str(raw_id)
		if planned.size() == 5:
			break
		if CATALOG.available_at(id,field) and not CATALOG.in_roster(planned,id):
			planned.append(id)
	_activate_roster()

func _activate_roster() -> void:
	active.assign(planned)
	active.append_array(field_mix)
	runes.set_hosts(active)
	recipe = cycle.preview(REACTIONS.preview(active))

func configure_talents(ranks: Dictionary, run_id: String, fixed_rune := "", carries_furnace := false) -> void:
	if runes.talent_configured:
		return
	runes.configure_talents(ranks, planned.is_empty(), fixed_rune, carries_furnace)
	if not run_id.is_empty():
		catalyst_random.seed = ("catalyst/" + run_id).hash()
		if beat == 0 and elapsed == 0.0:
			cycle.reset(run_id)
			recipe = cycle.preview(recipe)
		if runes.has_talent("c2"):
			runes.enqueue("%s:level:2" % run_id)

func slot_order() -> Array:
	return active.duplicate()

static func compatible_roster(state: Dictionary) -> Dictionary:
	var current := state
	var previous: Array = state.get("planned",[]).duplicate()
	for id in state.get("field_mix",[]):
		previous.append(id)
	var bottle: Variant = state.get("catalyst",{})
	if bottle is Dictionary and bottle.has("target"): previous.append(str(bottle.target))
	if state.has("temporary_skill"): previous.append(str(state.temporary_skill))
	for old in previous:
		if not CATALOG.LEGACY.has(old): continue
		var preferred := CATALOG.migrate_id(old)
		var choices := [preferred]
		for id in CATALOG.base_ids():
			if id != preferred and CATALOG.family(id) == CATALOG.family(preferred):
				choices.append(id)
		current = _replace_retired(current,old,choices)
	return current

static func _replace_retired(state: Dictionary, old: String, choices: Array) -> Dictionary:
	var ids: Array = state.get("planned",[])
	var guest := str(state.get("temporary_skill",""))
	var bottle: Variant = state.get("catalyst",{})
	var target := str(bottle.get("target","")) if bottle is Dictionary else ""
	var mixes: Array = state.get("field_mix",[])
	if not ids.has(old) and old not in mixes and guest != old and target != old:
		return state
	# Only the paid run gets a substitute. Prefer a free slot,
	# preserving its family and order without consuming any stock.
	var migrated := state.duplicate(true)
	var replacement := ""
	if ids.has(old) or old in mixes:
		var field_slot := not ids.has(old)
		for id in choices:
			if not CATALOG.in_roster(ids,id) and id not in mixes and id != guest and (not field_slot or id in FIELD_FORMULAS):
				replacement = id
				break
		if field_slot and replacement.is_empty():
			for id in FIELD_FORMULAS:
				if not CATALOG.in_roster(ids,id) and id not in mixes:
					replacement = id
					break
		if replacement.is_empty(): return state
		if field_slot:
			migrated.field_mix[mixes.find(old)] = replacement
		else:
			migrated.planned[ids.find(old)] = replacement
		var slots: Dictionary = migrated.get("runes",{}).get("slots",{})
		if slots.has(old):
			slots[replacement] = slots[old]
			slots.erase(old)
			for mark in migrated.runes.get("marks",{}).values():
				if mark is Dictionary and mark.get("host") == old:
					mark.host = replacement
		if bottle is Dictionary and bottle.get("source") == old:
			migrated.catalyst.source = replacement
	elif guest == old:
		replacement = _retired_guest(ids, choices)
		migrated.temporary_skill = replacement
	if target == old or (not target.is_empty() and target == replacement and ids.has(old)):
		migrated.catalyst.target = _retired_guest(migrated.planned, choices)
	var previous: Variant = migrated.get("last")
	if previous is Dictionary and previous.get("members") is Array and old in previous.members and not replacement.is_empty():
		previous.members[previous.members.find(old)] = replacement
	return migrated

static func _retired_guest(ids: Array, choices: Array) -> String:
	for id in choices:
		if _legal_guest(ids,id):
			return id
	# A fifth skill can now be one of five same-family bases. Keep a paid
	# guest in that family using a variant if every base is occupied.
	for id in CATALOG.ids():
		if CATALOG.family(id)==CATALOG.family(choices[0]) and _legal_guest(ids,id): return id
	return ""

static func saved_slot_order(state: Dictionary) -> Array:
	state = compatible_roster(state)
	var ids: Array = state.get("planned",[]).duplicate()
	for id in state.get("field_mix",[]):
		if id in FIELD_FORMULAS and not CATALOG.in_roster(ids,id) and ids.size()<4: ids.append(id)
	var guest := str(state.get("temporary_skill",""))
	if int(state.get("version",0)) == VERSION and _legal_guest(ids,guest):
		ids[4] = guest
	return ids

func preview_resonance(order: Array) -> Dictionary:
	return recipe if order == active else cycle.preview(REACTIONS.preview(order))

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
			runes.recharge_reaction(active,float(TALENTS.TABLE.by_id.c7.params.recharge) * clampi(int(runes.talent_ranks.c7),1,2))

func advance(delta: float, fighting: bool) -> void:
	if delta <= 0.0:
		return
	impact_time_left = maxf(0.0, impact_time_left - delta)
	if fighting:
		_support(delta)
	if recipe.is_empty():
		effects.advance(delta)
		return
	var left := delta
	while left > 0.000001:
		# 场上有无目标只决定何时释放，不影响蓄力和强化剩余时间。
		var step := minf(left,maxf(0.0,PERIOD-elapsed))
		if window_left > 0.0:
			step = minf(step,window_left)
		if step > 0.0:
			effects.advance(step)
			if is_instance_valid(effects.field) and effects.field.get("ended"):
				return
			left -= step
			elapsed = minf(PERIOD,elapsed+step)
			_update_windup()
			if window_left > 0.0:
				window_left = maxf(0.0,window_left-step)
				if window_left <= 0.000001:
					window_left = 0.0
					effects.finish()
					_restore_original()
					recipe = cycle.preview(recipe)
					checkpoint_requested.emit()
		if elapsed + 0.000001 >= PERIOD:
			# 实场以各类共鸣自己的目标判定为准，无场景的模拟才借用战斗标志。
			if (effects.field == null and not fighting) or not _fire():
				elapsed = PERIOD
				if left > 0.0:
					effects.advance(left)
				return
		elif step <= 0.0:
			return

func _fire() -> bool:
	if recipe.is_empty() or window_left > 0.0:
		return false
	var pure := REACTIONS.effect_for(recipe) == "screen"
	cancel_windup()
	if not effects.can_release(pure):
		return false
	if not last.is_empty() and last.members!=recipe.members: changed_team=true
	last = recipe.duplicate(true)
	cycle.consume(last)
	elapsed = 0.0
	beat += 1
	reacted.emit()
	occurrences[last.label] = int(occurrences.get(last.label,0))+1
	window_left = 0.0 if pure else WINDOW
	if pure:
		impact_time_left = 0.26
	fusion_damage += effects.begin(last)
	if pure:
		effects.finish()
		_restore_original()
		recipe = cycle.preview(recipe)
	checkpoint_requested.emit()
	return true

func cancel_windup() -> void:
	if not windup_visual.is_empty():
		windup_visual.finished = true
		windup_visual = {}

func _update_windup() -> void:
	var age := elapsed - (PERIOD - FUSION.WINDUP_SECONDS)
	if age < -0.000001 or elapsed >= PERIOD or REACTIONS.effect_for(recipe) != "screen":
		return
	if windup_visual.is_empty():
		var targets := FUSION.visible_enemies(effects.field)
		if not targets.is_empty():
			windup_visual = FUSION.play_resonance(effects.field, recipe, targets, true, maxf(0.0, age))
	else:
		windup_visual.age = age

func preview_charge(mode := -1, accent := "") -> bool:
	if recipe.is_empty() or window_left > 0.0:
		return false
	if REACTIONS.effect_for(recipe) != "screen" or not effects.has_targets():
		return charge_practice(mode,accent)
	recipe = cycle.preview(recipe,mode,accent)
	elapsed = maxf(elapsed, PERIOD - FUSION.WINDUP_SECONDS)
	_update_windup()
	return true

# The test panel invokes the ordinary commit so snapshots, payouts and timers match.
func charge_practice(mode := -1, accent := "") -> bool:
	if recipe.is_empty() or window_left > 0.0:
		return false
	recipe = cycle.preview(recipe,mode,accent)
	elapsed = PERIOD
	return _fire()

static func _legal_guest(ids: Array, target: String) -> bool:
	return ids.size()==5 and CATALOG.known(str(ids[4])) and CATALOG.SKILLS.has(target) and not CATALOG.in_roster(ids,target)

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
		return "没有可替换的技能。可保留或丢弃。"
	return ""

func catalyst_preview() -> Dictionary:
	if catalyst.is_empty() or planned.size()!=5:
		return {}
	var result := catalyst.duplicate()
	var target := str(result.target)
	result.reason = _catalyst_reason()
	result.usable = str(result.reason).is_empty()
	result.before = cycle.preview(REACTIONS.preview(planned))
	result.after = {}
	result.borrowed = []
	result.dormant = []
	if _legal_guest(planned,target):
		var next := planned.duplicate()
		next[4] = target
		result.after = cycle.preview(REACTIONS.preview(next))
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
	recipe = cycle.preview(REACTIONS.preview(active))
	fifth_changed.emit(previous,current)

func _restore_original() -> void:
	if not temporary_skill.is_empty():
		_change_fifth("")

func record_actual(host: String, kind: String, amount: float) -> void:
	if amount <= 0.0 or not CATALOG.known(host):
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
	if root_waves>0:
		effects.append(("冷滴冰封" if root_tone=="trace" else "热滴灼伤")+" %d 批稻草人"%root_waves)
	if ward_block>0: effects.append("凝甲抵挡 %s"%String.num(ward_block,1).trim_suffix(".0"))
	if sealed_waves>0: effects.append("雾泉打断封垄 %d 次"%sealed_waves)
	if not effects.is_empty(): lines.append("  ·  ".join(effects))
	var ground:=PackedStringArray()
	if root_ice_hits>0: ground.append("霜阵冻住 %d 名敌人"%root_ice_hits)
	if root_fire_damage>0.0: ground.append("火线追击 +%s 已计入命中"%String.num(root_fire_damage,1).trim_suffix(".0"))
	if not ground.is_empty(): lines.append("本趟合计 · "+"  ·  ".join(ground))
	if film_guard>0:
		var coating:="%s ×%d  ·  生成护膜 %d"%[film_label(),film_used,film_guard]
		if film_damage>0.0:
			coating+="  ·  加伤 %s 已计入命中"%String.num(film_damage,1).trim_suffix(".0")
		lines.append(coating)
	var most := ""
	for label in occurrences:
		if most.is_empty() or int(occurrences[label]) > int(occurrences[most]):
			most = label
	if not most.is_empty():
		lines.append("最常共鸣　%s ×%d" % [most,occurrences[most]])
	if fusion_damage > 0.0:
		lines.append("五槽共鸣　全屏实际伤害 %.1f" % fusion_damage)
	# A 3+2 relay, domain or joint attack uses a host to route combat
	# receipts. That host is not the sole author of the party's damage.
	var source:=totals
	var title_override:=""
	if not last.is_empty() and (last.get("shape","") in ["32","311","221"] or changed_team or occurrences.size()>1):
		var combined:={}
		for id in totals:
			for kind in totals[id]:
				combined[kind]=float(combined.get(kind,0.0))+float(totals[id][kind])
		if not combined.is_empty():
			title_override="多配方合计" if occurrences.size()>1 else str(last.label)+" · "+REACTIONS.ratio(last)
			source={"team":combined}
			if changed_team and occurrences.size()==1: title_override+=" · 换技合计"
			if occurrences.size()==1 and last.shape=="32" and not changed_team:
				lines.append("起手 · "+REACTIONS._names(last.groups[last.family])+"　"+REACTIONS.role(last))
	for id in source:
		var parts := PackedStringArray()
		for kind in source[id]:
			parts.append(str(REPORT_FORMAT.get(kind,str(kind)+" %.1f")) % source[id][kind])
		if not parts.is_empty():
			var title:=title_override
			if title.is_empty():
				title=CATALOG.title(id)
				if id not in planned: title=("野外调和·" if id in field_mix else "第五槽临时·")+title
			lines.append("%s　%s" % [title,"　".join(parts)])
	return lines

func snapshot() -> Dictionary:
	return {"version":VERSION,"cycle":cycle.snapshot(),"planned":planned.duplicate(),"field_mix":field_mix.duplicate(),"pair_hits":pair_hits,"pair_counts":pair_counts.duplicate(),"pair_heal":pair_heal,"sealed_waves":sealed_waves,"absorbed":absorbed,
		"ward_block":ward_block,"root_tone":root_tone,"root_waves":root_waves,"root_axis":root_axis,"ice_hits":root_ice_hits,"fire_damage":root_fire_damage,"spring":spring,"seal":seal,"assay_ward":assay_ward,"film_charges":film_charges,"film_tone":film_tone,"film_hits":film_hits,"film_heat":film_heat,"film_used":film_used,"gate_brew":gate_brew,"elapsed":elapsed,"support_elapsed":support_elapsed,
		"beat":beat,"rewarded_level":rewarded_level,"last":last.duplicate(true),"window_left":window_left,
		"totals":totals.duplicate(true),"occurrences":occurrences.duplicate(),"fusion_damage":fusion_damage,
		"changed_team":changed_team,"film_guard":film_guard,"film_damage":film_damage,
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
	changed_team=bool(state.get("changed_team",false))
	elapsed = 0.0
	window_left = 0.0
	support_elapsed = 0.0
	beat = 0
	effects.restore({})
	cycle.restore(state.get("cycle",{}))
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
	ward_block=maxf(0.0,float(state.get("ward_block",0.0)))
	root_tone=state.get("root_tone","") if state.get("root_tone","") in ["trace","haste"] else ""
	var axis=state.get("root_axis")
	root_axis=axis.normalized() if axis is Vector2 and axis.is_finite() and not root_tone.is_empty() else Vector2.ZERO
	root_ice_hits=maxi(0,int(state.get("ice_hits",0)))
	root_fire_damage=maxf(0.0,float(state.get("fire_damage",0)))
	root_waves=0 if root_tone.is_empty() else clampi(int(state.get("root_waves",0)),0,2)
	spring=state.get("spring","") if state.get("spring","") in ["clear","pure","spark"] else ""
	film_charges=clampi(int(state.get("film_charges",0)),0,3)
	film_tone=clampi(int(state.get("film_tone",-1)),-1,1)
	film_hits=clampi(int(state.get("film_hits",0)),0,FILM_HITS-1)
	film_heat=clampi(int(state.get("film_heat",0)),0,54)
	film_used=clampi(int(state.get("film_used",0)),0,3)
	film_guard=clampi(int(state.get("film_guard",0)),0,12*film_used)
	film_damage=clampf(float(state.get("film_damage",0)),0.0,18.0*film_used)
	assay_ward=clampf(float(state.get("assay_ward",0.0)),0.0,56.0)
	seal=clampf(float(state.get("seal",0.0)),0.0,34.0)
	gate_brew = state.get("gate_brew","") if state.get("gate_brew","") in ["dew","boil","reserve","ward"] else ""
	for id in state.get("field_mix",[]):
		if id in FIELD_FORMULAS and not CATALOG.in_roster(planned,id) and id not in field_mix and field_mix.size()<2 and field_mix.size()+planned.size()<4:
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
			recipe = cycle.preview(REACTIONS.preview(active))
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
		var base := REACTIONS.preview(old_last.members)
		if not base.is_empty():
			last = cycle.preview(base,int(bool(old_last.get("strong",false))),str(old_last.get("accent","")))
			if last.strong and last.shape == "2111" and old_last.get("extra") in CATALYST_TYPES.slice(0,4):
				last.extra = old_last.extra
	if not last.is_empty() and last.members == active and last.shape != "5":
		window_left = clampf(float(state.get("window_left",0.0)),0.0,WINDOW)
	if window_left > 0.0:
		recipe = last.duplicate(true)
	if state.get("effects") is Dictionary:
		effects.restore(state.effects)
	if window_left > 0.0:
		effects.resume(recipe,WINDOW-window_left)
	else:
		effects.finish()

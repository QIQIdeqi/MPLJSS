extends RefCounted

# The gate is the single source of truth. Never capture a failed attempt as a new gate.
static func entry(state:Dictionary,manor:=false) -> Dictionary:
	var key:="manor_gate" if manor else "road_gate"
	if state.get("run_rewards_saved",false) or state.has("road_gate" if manor else "manor_gate"): return {}
	# An old mid-fight checkpoint is not a receipt for a fresh attempt.
	if manor and not state.has(key) and (state.has("resume_boss_hp") or state.has("manor")): return {}
	var gate=state.get(key,state)
	if not gate is Dictionary or gate.get("run_id","")!=state.get("run_id","") or gate.get("run_id","")=="" or gate.get("run_rewards_saved",false) or not gate.get("quality_battle") is Dictionary or gate.quality_battle.is_empty():
		return {}
	if gate.has(key): return {}
	return gate

const PAIRS=preload("res://scripts/trial_battle.gd")

# Only fill vacant field slots. A learned recipe, paid slot, or rune is never
# overwritten to make the suggestion fit.
static func trial_mix(build:Dictionary) -> Array:
	var mix:Array=build.get("field_mix",[])
	var active:Array=PAIRS.SKILLS.rule_ids(build.get("planned",[])+mix)
	if PAIRS.can_react(active) or active.size()>=4: return []
	# A hot sample can be rekindled by oil. Keep the last slot free for
	# mist when oil by itself cannot complete a pair (e.g. thunder salt).
	if build.get("root_tone","")=="haste" and PAIRS.OIL not in active:
		if PAIRS.can_react(active+[PAIRS.OIL]): return [PAIRS.OIL]
		if mix.is_empty() and active.size()<=2: return [PAIRS.OIL,PAIRS.MIST]
	var loan:Array=[]
	for id in [PAIRS.MIST,PAIRS.NEEDLE]:
		if id in active: continue
		if mix.size()+loan.size()>=2 or active.size()>=4: break
		active.append(id)
		loan.append(id)
		if PAIRS.can_react(active): return loan
	return []

static func manor_options(field) -> Array:
	var kit=field.quality_battle
	# After clearing the story, assists depend on this visit, not old losses.
	var losses:=int(field.save.get_value("trial","mist_losses",0)) if field.boss.first_encounter else int(field.incoming_run.get("manor_attempt",0))+1
	var choices:=["reserve"]
	if PAIRS.can_react(kit.active):
		choices.append("boil")
		if losses>=2: choices.append("ward")
	elif field.boss.first_encounter and not trial_mix(entry(field.incoming_run,true).get("quality_battle",{})).is_empty():
		choices.append("mix")
	return choices

static func manor_replay(state:Dictionary,brew:String,maximum:float) -> Dictionary:
	var gate:=entry(state,true)
	if gate.is_empty() or brew not in ["reserve","boil","ward","mix"] or maximum<=0.0: return {}
	if brew=="mix":
		var extra:=trial_mix(gate.quality_battle)
		if extra.is_empty(): return {}
		# An accepted loan lasts through retries but never becomes paid stock.
		gate=gate.duplicate(true)
		var mix:Array=gate.quality_battle.get("field_mix",[]).duplicate()
		mix.append_array(extra)
		gate.quality_battle.field_mix=mix
		brew=""
	var replay:=gate.duplicate(true)
	# Restore only the original, unsettled manifest. No kills or drops from a loss.
	for key in ["resume_position","boss_talent_hits","resume_boss_hp","resume_manor_max_hp","manor"]:
		replay.erase(key)
	replay.hp=maximum
	replay.manor_attempt=maxi(0,int(state.get("manor_attempt",0)))+1
	replay.quality_battle.gate_brew=brew
	replay.manor_gate=gate
	return replay

static func can_change_coat(gate:Dictionary) -> bool:
	if not preload("res://scripts/alchemy/quality_gathering.gd").stone_collected(gate.get("gathering",{}).get("sites",[])): return false
	var build:Dictionary=gate.get("quality_battle",{})
	return build.get("film_tone",-1)!=1 or int(build.get("film_charges",0))<3

static func prepare(state:Dictionary,brew:String,maximum:float) -> Dictionary:
	var gate:=entry(state)
	if gate.is_empty() or brew not in ["reserve","ember"]: return {}
	var replay:=gate.duplicate(true)
	for key in ["resume_position","boss_talent_hits","resume_boss_hp","road_gate"]:
		replay.erase(key)
	replay.hp=maximum
	replay.road_attempt=int(state.get("road_attempt",0))+1
	var battle:Dictionary=replay.quality_battle
	if brew=="reserve":
		battle.gate_brew="reserve"
	else:
		if not can_change_coat(gate): return {}
		battle.film_tone=1
		battle.film_charges=clampi(int(battle.get("film_charges",0))+1,2,3)
		battle.gate_brew=""
	# Never nest the previous replay in a checkpoint.
	replay.road_gate=gate
	return replay

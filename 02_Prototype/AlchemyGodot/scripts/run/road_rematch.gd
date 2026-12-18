extends RefCounted

# The gate is the single source of truth. Never capture a failed attempt as a new gate.
static func entry(state:Dictionary) -> Dictionary:
	var gate=state.get("road_gate",state)
	if not gate is Dictionary or gate.get("run_id","")!=state.get("run_id","") or gate.get("run_id","")=="" or gate.get("run_rewards_saved",false) or gate.get("quality_battle",{}).is_empty():
		return {}
	return gate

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
		if not preload("res://scripts/alchemy/quality_gathering.gd").stone_collected(gate.get("gathering",{}).get("sites",[])): return {}
		battle.film_tone=1
		battle.film_charges=clampi(int(battle.get("film_charges",0))+1,2,3)
		battle.gate_brew=""
	# Never nest the previous replay in a checkpoint.
	replay.road_gate=gate
	return replay

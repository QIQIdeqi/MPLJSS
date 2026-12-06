extends RefCounted
## Wilds-only budgets. Residence changes how many common enemies appear,
## never their stats, which still scale with character level.
const STANDARD_EVENT := preload("res://scripts/world_events/pressure.gd")
const ACTIVE_OPENING := 10.0
const DRAINED_AT := 78.0

static func ambient(level: int, residence: float) -> Dictionary:
	var rank := clampf(float(level - 1),0.0,19.0)
	var taper := smoothstep(ACTIVE_OPENING,DRAINED_AT,residence)
	var peak := mini(9,5+floori(rank*.28))
	return {"batch":maxi(1,roundi(lerpf(float(peak),1.0,taper))),
		"interval":lerpf(maxf(1.75,3.6-rank*.095),14.0,taper),
		"cap":roundi(lerpf(14.0+rank*.55,3.0+rank*.11,taper)),
		"freshness":1.0-taper}

static func event(level: int, major: bool) -> Dictionary:
	var rank := clampf(float(level-1),0.0,17.0)
	# Higher headcount, not health sponges. Freeze these at event acceptance.
	var plan := {"first_wave":16+floori(rank*.58), "wave_step":4,
		"sector": (15+floori(rank*.44)) if major else (11+floori(rank*.35)),
		"recovery":15+floori(rank*.52), "raider":10+floori(rank*.36),
		"altar_escort":12+floori(rank*.46), "support":12+floori(rank*.40),
		"live_cap":68 if major else 49, "attack_slots":mini(9,5+floori(rank*.27))}

	# Treat the previous curve as a floor reference, while retaining rescaled
	# caps and level-at-acceptance semantics in the Wilds.
	var previous := STANDARD_EVENT.plan(level)
	for key in ["first_wave","sector","recovery","raider","altar_escort","support"]:
		plan[key]=maxi(int(plan[key]),ceili(1.85*int(previous[key])))
	return plan

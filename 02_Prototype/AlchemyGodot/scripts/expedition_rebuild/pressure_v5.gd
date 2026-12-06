extends RefCounted
## Wilds-only budgets. Residence changes how many common enemies appear,
## never their stats, which still scale with character level.
const ENEMY := preload("res://scripts/field_enemy.gd")
const STANDARD_EVENT := preload("res://scripts/world_events/pressure.gd")
const ACTIVE_OPENING := 10.0
const DRAINED_AT := 78.0

static func ambient(level: int, residence: float) -> Dictionary:
	var rank := clampf(float(level - 1),0.0,19.0)
	var taper := smoothstep(ACTIVE_OPENING,DRAINED_AT,residence)
	var peak := mini(17,6+floori(rank*.67+.39*minf(rank,3.0)))
	return {"batch":maxi(1,roundi(lerpf(float(peak),1.0,taper))),
		"interval":lerpf(maxf(1.80,3.12-rank*.17),14.0,taper),
		"cap":roundi(lerpf(minf(48.0,16.0+rank*2.8),3.0+rank*.11,taper)),
		"freshness":1.0-taper}

static func _growth(level: int) -> float:
	return clampf(float(level-1),0.0,25.0)

static func skill_damage_scale(level: int) -> float:
	var n := _growth(level)
	return .55 + .18*n/(n+9.0)

static func hero_hp(base: float, level: int) -> float:
	var n := _growth(level)
	return base+14.0*n/(n+6.0)

static func ordinary_attack_scale(level: int) -> float:
	var n := _growth(level)
	return 1.0+.25*n/(n+5.0)

static func ordinary_attacks(level: int) -> Vector2i:
	var n := _growth(level)
	return Vector2i(mini(6,3+floori(n/5.0)),1+int(n>=8.0))

static func common_hp_scale(kind: int, level: int, from_event: bool) -> float:
	var n := _growth(level)
	if kind in [ENEMY.Kind.SLIME, ENEMY.Kind.BAT]:
		# Trash still falls to a good area hit and makes the crowd readable.
		return 1.0+.13*n/(n+7.0)
	var hardening := (.98 if from_event else .81) if kind in [ENEMY.Kind.SKELETON,ENEMY.Kind.SPIDER] else (.94 if from_event else .70)
	return 1.0+hardening*n/(n+2.5)*smoothstep(0.0,3.0,n)


static func terrain_level(key: Vector2i) -> int:
	var depth := maxi(absi(key.x),absi(key.y))
	return 1+depth+floori(float(maxi(0,depth-6))*.35)

static func terrain_modifiers(area_level: int, player_level: int) -> Vector2:
	# Geography does not follow you: coming back stronger lowers the same ratio.
	# A small offset prevents the second region being a wall for a new character.
	var ratio := clampf((float(area_level)+1.5)/(float(maxi(1,player_level))+1.5),.45,2.7)
	if ratio >= 1.0:
		return Vector2(minf(2.85,pow(ratio,1.25)),minf(1.62,1.0+.42*(ratio-1.0)))
	return Vector2(maxf(.75,pow(ratio,.66)),maxf(.84,pow(ratio,.35)))


static func event(level: int, major: bool) -> Dictionary:
	var rank := clampf(float(level-1),0.0,17.0)
	# Higher headcount, not health sponges. Freeze these at event acceptance.
	var plan := {"first_wave":16+floori(rank*.58), "wave_step":4,
		"mechanism_patrol":4+floori(rank*.15), "altar_sentries":6+floori(rank*.18),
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

extends RefCounted
## Wilds-only budgets. Residence changes how many common enemies appear,
## never their stats, which still scale with character level.
const STANDARD_EVENT := preload("res://scripts/world_events/pressure.gd")
const ORDINARY_LEVEL := preload("res://levels/ordinary_pressure.gd")
const STARTER_ROUTE_XP := 55
const NEXT_ROUTE_BASE_XP := 62
const NEXT_ROUTE_XP_STEP := 10
const LATER_ROUTE_XP_CAP := 110
const RAMP_RINGS := 5
const XP_TABLE_LEVELS := 128
# Build once, not once per monster birth. This covers the entire playable grid.
static var _terrain_xp_by_level := _build_terrain_xp_by_level()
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
	# Quality skills use a fixed authored rank; leveling offers runes, not
	# the old skill-rank multiplier. Keep their opening payload and give a
	# small always-on gain independent of which three runes are offered.
	return .95 + .20*n/(n+5.0)

static func hero_hp(base: float, level: int) -> float:
	var n := _growth(level)
	return base+14.0*n/(n+6.0)

static func ordinary_attack_scale(level: int) -> float:
	var n := _growth(level)
	return 1.0+.25*n/(n+5.0)

static func ordinary_attacks(level: int) -> Vector2i:
	var n := _growth(level)
	return Vector2i(mini(6,3+floori(n/5.0)),1+int(n>=8.0))

static func common_hp_scale(_kind: int, level: int, from_event: bool) -> float:
	var n := ORDINARY_LEVEL.progress(level)
	if from_event:
		# A separate wave/role budget is already applied. Keep authored
		# per-role HP and a small residual from the event curve.
		return 1.0/(1.0+minf(.30,.023*n))
	# The shared campaign curve already scales by archetype sturdiness.
	# Remove its shared floor once; leave the sturdy delta and fixed terrain
	# effective, without putting a second player-level factor on every mob.
	return 1.0/(1.0+.089*n/(1.0+.018*n))


static func _build_terrain_xp_by_level() -> PackedInt32Array:
	var table := PackedInt32Array([0])
	var cumulative := 0
	for level in range(1, XP_TABLE_LEVELS):
		cumulative += ORDINARY_LEVEL.xp_needed(level)
		table.append(cumulative)
	return table


@warning_ignore("integer_division")
static func expected_terrain_xp(depth: int) -> int:
	if depth <= 0:
		return 0
	var prior_outer_rings := depth - 1
	var ramp := mini(RAMP_RINGS, prior_outer_rings)
	# Sum of the first completed rings' fixed XP budgets: 55, then
	# 62 + 10*i up to the 110 cap. Do not simulate the player's actual run.
	return STARTER_ROUTE_XP + NEXT_ROUTE_BASE_XP * ramp + NEXT_ROUTE_XP_STEP * ramp * (ramp - 1) / 2 \
		+ (prior_outer_rings - ramp) * LATER_ROUTE_XP_CAP


static func terrain_level(key: Vector2i) -> int:
	var depth := maxi(absi(key.x), absi(key.y))
	if depth == 0:
		return 1
	var xp := mini(expected_terrain_xp(depth), _terrain_xp_by_level[-1])
	var route_level := _terrain_xp_by_level.bsearch(xp, false)
	# Leave the first step fair for a player still learning combat. The
	# frontier then keeps one level of tension for the expected route.
	return route_level + int(depth >= 2)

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

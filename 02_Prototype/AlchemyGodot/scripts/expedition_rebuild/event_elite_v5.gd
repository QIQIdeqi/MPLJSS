extends RefCounted
## Opt-in leader profile for Wilds world events. This is not the ordinary
## encounter elite, a boss, or a per-level mutation of the enemy archetype.
const ENEMY := preload("res://scripts/field_enemy.gd")
const FOOTPRINT_SCALE := 3.0 # Event collision and terrain clearance only. Both calves use the same art size.
const CLEARANCE := FOOTPRINT_SCALE * ENEMY.FOOT_RADIUS + 1.0
const ATTACK_FACTOR := 5.0
const ALTAR_HP_FACTOR := 8.8
const EMPOWERED_HP_FACTOR := 9.6
const SUPPORT_DAMAGE_PER_STACK := 0.10
const MIN_RETAINED_HEALTH := 0.90


static func health(ordinary_event_hp: float, ordinary_field_hp: float, empowered: bool) -> float:
	var nominal := roundf(ordinary_event_hp * (EMPOWERED_HP_FACTOR if empowered else ALTAR_HP_FACTOR))
	# Rounding cannot take a leader outside the 5–10× same-species budget.
	var relative_cap := 10.0 if empowered else 9.5
	return clampf(nominal, ceilf(ordinary_field_hp * 5.0), floorf(ordinary_field_hp * relative_cap))


static func health_after_terrain(area_hp: float, nominal_hp: float, common_hp: float) -> float:
	# A shallow region should stay easier, without shrinking a leader into
	# an opening rotation. Give the same-region normal monster the final
	# say if the two acceptance constraints conflict at a very low rank.
	var common_area_hp := common_hp * area_hp / nominal_hp
	var engagement_floor := minf(nominal_hp * MIN_RETAINED_HEALTH, common_area_hp * 10.0)
	return maxf(area_hp, engagement_floor)

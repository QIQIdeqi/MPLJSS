extends RefCounted
## Objective sizes are functions of the acceptance level; individual enemy HP
## uses the current level at actual spawn. Leveling cannot move the goalposts.
const CURVE := preload("res://levels/ordinary_pressure.gd")
const RAIDER_STRIKE_SCALE := 0.42
const RECOVERY_ITEMS := 3
const WAVE_COUNT := 2
const RAID_COUNT := 3
const CHARGE_FIRST := 8.0
const CHARGE_REPEAT := 5.0
const EMPOWERED_MASTERY_TIME := 45.0

static func plan(level: int) -> Dictionary:
	var n := CURVE.progress(level)
	return {"first_wave": mini(15, 8 + roundi(0.55 * n)),
		"sector": mini(9, 5 + roundi(0.34 * n)),
		"raider": mini(8, 5 + roundi(0.28 * n)),
		"recovery": mini(12, 7 + roundi(0.45 * n)),
		"altar_escort": mini(10, 5 + roundi(0.45 * n)),
		"support": mini(9, 5 + roundi(0.34 * n)),
		"live_cap": mini(30, 18 + roundi(1.08 * n)),
		"attack_slots": mini(6, 3 + roundi(0.27 * n))}

static func wave_size(index: int, budget: Dictionary) -> int:
	return int(budget.first_wave) + index * int(budget.get("wave_step",2))

static func wave_total(budget: Dictionary) -> int:
	return wave_size(0, budget) + wave_size(1, budget)

## Keep common event foes sweepable; retain the tougher elite identity.
static func health_ceiling(role: String, level: int, bolt_damage: float) -> float:
	var rank := minf(CURVE.progress(level), 14.0)
	var hits := 3.25 + rank * 0.085
	match role:
		"elite": hits = 15.0 + rank * 0.20
		"carrier": hits = 4.25 + rank * 0.085
		"support", "raider": hits -= 0.4
	return bolt_damage * hits

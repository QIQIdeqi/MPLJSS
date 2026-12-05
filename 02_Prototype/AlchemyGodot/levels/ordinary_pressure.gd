extends RefCounted
## One level curve for all normal fields and the hero in their Boss arenas.
## A separate repeating relief window never raises the baseline with time.
const HARD_CAP := 64
const ACTIVE_SECONDS := 20.0
const RECOVERY_SECONDS := 7.5
const BOLT_INTERVAL := 0.47

static func progress(player_level: int) -> float:
	return float(maxi(0, player_level - 1))

static func bolt_damage(player_level: int) -> float:
	return 3.0 + progress(player_level) / 3.0

static func xp_needed(player_level: int) -> int:
	var n := progress(player_level)
	return maxi(1, roundi(6.0 + 3.0 * n + 1.03 * n * n / (1.0 + 0.06 * n)))

static func is_recovery(seconds: float) -> bool:
	return fposmod(seconds, ACTIVE_SECONDS + RECOVERY_SECONDS) >= ACTIVE_SECONDS

static func plan(player_level: int, recovery: bool, opening_count := 0) -> Dictionary:
	var n := progress(player_level)
	var cap := clampi(8 + 4 * int(n), mini(opening_count, HARD_CAP), HARD_CAP)
	var interval := maxf(0.32, 1.4 / (1.0 + 0.265 * n / (1.0 + 0.05 * n)))
	var batch := mini(6, 1 + roundi(0.43 * n + 0.12 * minf(n, 3.0)))
	var slots := mini(6, 2 + floori(n / 4.0))
	var ranged_slots := 1 + int(n >= 9.0 and not recovery)
	return {"recovering": recovery, "interval": interval * (2.4 if recovery else 1.0),
		"batch": maxi(1, roundi(batch * 0.33)) if recovery else batch,
		"capacity": maxi(1, floori(cap * 0.70)) if recovery else cap,
		"attack_slots": maxi(1, slots - int(recovery)), "ranged_slots": ranged_slots}

static func ordinary_stats(player_level: int, base_hp: float, damage: float, speed: float,
		region_hp: float, region_damage: float, ranged: bool) -> Dictionary:
	var n := progress(player_level)
	var sturdy := clampf((base_hp - 8.0) / 8.0, 0.0, 1.0)
	return {"hp": base_hp * region_hp * (1.0 + (0.093 + 0.065 * sturdy) * n / (1.0 + 0.018 * n)),
		"damage_multiplier": minf(1.8, damage * region_damage * (0.82 + 0.25 * n / (10.0 + n)) * (0.86 if ranged else 1.0)),
		"speed_multiplier": minf(1.2, speed * (1.0 + 0.14 * n / (12.0 + n)))}

## Event roles keep independent tuning and authored HP multipliers.
static func event_stats(player_level: int, base_hp: float, damage: float, speed: float) -> Dictionary:
	var n := progress(player_level)
	return {"hp": base_hp * (1.0 + minf(0.45, 0.035 * n)),
		"damage_multiplier": minf(1.8, damage * (1.0 + minf(0.18, 0.015 * n))),
		"speed_multiplier": minf(1.2, speed * (1.0 + minf(0.08, 0.006 * n)))}

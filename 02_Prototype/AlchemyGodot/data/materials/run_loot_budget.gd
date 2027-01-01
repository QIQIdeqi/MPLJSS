extends RefCounted
## A run spends opportunities on emission, not collection. Walking away from
## a pickup, changing chunks or spending it at a camp cannot reroll it.
## Gameplay time excludes pauses and the separate Boss room.

const MATERIAL_INTERVAL := 29.0
const COIN_INTERVAL := 4.0
const FIRST_EVENT_POOL := 3
const EVENT_BONUS_INTERVAL := 300.0
const BACKLOG := 60.0
const MAX_COINS_PER_KILL := 4

var next_material := 0.0
var next_coin := 0.0
var event_bonus := 0


func snapshot() -> Dictionary:
	return {"material":next_material, "coin":next_coin, "bonus":event_bonus}


func restore(record: Dictionary, seconds: float) -> void:
	# Pre-V0.3 saves have already paid the old cadence for their elapsed time.
	next_material = float(record.get("material", seconds))
	next_coin = float(record.get("coin", seconds))
	event_bonus = int(record.get("bonus", FIRST_EVENT_POOL + floori(seconds / EVENT_BONUS_INTERVAL)))


## x = base ingredient, y = coins. The level's kill strides pick the first
## eligible kill. Slow builds need never wait a full stride once a slot is due.
## Elites may take the next slot early. A burst of kills cannot multiply it.
func defeat(seconds: float, kills: int, elite: bool, rng: RandomNumberGenerator,
		material_stride: int, coin_stride: int) -> Vector2i:
	var reward := Vector2i.ZERO
	var mat_time := seconds + (MATERIAL_INTERVAL if elite else 0.0)
	if mat_time >= next_material and (elite or kills % material_stride == 0 or seconds >= next_material + 2.5):
		reward.x = 1
		next_material = maxf(next_material, seconds - BACKLOG) + MATERIAL_INTERVAL * rng.randf_range(0.84, 1.16)
	var coin_time := seconds + (COIN_INTERVAL if elite else 0.0)
	if coin_time >= next_coin and (elite or kills % coin_stride == 0 or seconds >= next_coin + 1.0):
		next_coin = maxf(next_coin, seconds - BACKLOG)
		while reward.y < MAX_COINS_PER_KILL and next_coin <= coin_time:
			reward.y += 1
			next_coin += COIN_INTERVAL * rng.randf_range(0.78, 1.22)
	return reward


## Events pay the best items first when sharing a dense stretch of the route.
## The first three units and one extra every five minutes are independent
## of the monster cadence, covering the first full mastery reward.
## A normal event always grants at least one item, a large one at least two.
func event_rewards(seconds: float, offered: Array[String], large: bool) -> Array[String]:
	var repeats := 2 if large else 1
	var extra := maxi(0, FIRST_EVENT_POOL + floori(seconds / EVENT_BONUS_INTERVAL) - event_bonus)
	var slots := maxi(0, 1 + floori((seconds + MATERIAL_INTERVAL - next_material) / MATERIAL_INTERVAL))
	var per_set := clampi(floori(float(extra + slots) / repeats), 1, floori(float(offered.size()) / repeats))
	var used := mini(per_set * repeats, extra)
	event_bonus += used
	next_material = maxf(next_material, seconds - BACKLOG) + (per_set * repeats - used) * MATERIAL_INTERVAL
	# The large offer is [a,b,c,a,b,c]. Trim one set, then repeat that
	# exact set so a two-item payout grants both mastery trophies.
	var rewards := offered.slice(offered.size() - per_set)
	if large:
		rewards.append_array(rewards.duplicate())
	return rewards

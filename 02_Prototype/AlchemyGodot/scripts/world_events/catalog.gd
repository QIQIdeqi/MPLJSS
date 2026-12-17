extends RefCounted
## Validation build. No story flags, no Boss gate or quick alchemy dependencies.

enum Kind { INTERACT, WAVES, SECTORS, ALTARS, RECOVER, DEFEND, EMPOWERED }
const TITLES := ["查验遗迹", "击退伏兵", "清除巢穴", "解除祭坛", "夺回遗物", "守住物资", "截断增援"]
# Wider multi-site activities include the extra walking time; channel and
# encounter duration are unchanged.
const MASTERY_SECONDS := [27.0, 44.0, 61.0, 55.0, 47.0, 0.0, 0.0]
const POOLS := {
	&"greyford_01": [Kind.INTERACT, Kind.WAVES, Kind.SECTORS],
	&"trade_road_02": [Kind.WAVES, Kind.SECTORS, Kind.DEFEND, Kind.INTERACT],
	&"manor_03": [Kind.INTERACT, Kind.SECTORS, Kind.RECOVER],
	&"pilgrimage_04": [Kind.INTERACT, Kind.ALTARS, Kind.DEFEND],
	&"capital_05": [Kind.SECTORS, Kind.RECOVER, Kind.EMPOWERED],
}
# Region art/behavior stays with the existing enemy tables. Validation uses two local kinds per area.
const ROSTER := {
	&"greyford_01": [4, 0], &"trade_road_02": [2, 0], &"manor_03": [5, 3],
	&"pilgrimage_04": [6, 0], &"capital_05": [0, 3],
}
const REWARDS := {
	&"greyford_01": ["dew", "fire_powder"], &"trade_road_02": ["poison_sac", "dew"],
	&"manor_03": ["dew", "fire_powder"], &"pilgrimage_04": ["dew", "fire_powder"],
	&"capital_05": ["fire_powder", "dew"],
}


# Keep region identity in the standard shower and reserve the rare finale for mastery.
const TROPHIES := {
	&"greyford_01": ["wind_crystal", "magic_shard"],
	&"trade_road_02": ["earth_core", "ember_core"],
	&"manor_03": ["poison_sac", "magic_shard"],
	&"pilgrimage_04": ["wind_crystal", "magic_shard"],
	&"capital_05": ["earth_core", "ember_core"],
}

static func payout(level_id: StringName, mastered: bool) -> Array[String]:
	var pair: Array = REWARDS[level_id]
	var trophy: Array = TROPHIES[level_id]
	var primary: String = pair[0]
	var secondary: String = pair[1]
	var refined: String = trophy[0]
	var rewards: Array[String] = [primary, secondary, primary, primary, secondary, primary, primary, refined]
	if mastered:
		rewards.append_array([primary, primary, refined, String(trophy[1])])
	return rewards

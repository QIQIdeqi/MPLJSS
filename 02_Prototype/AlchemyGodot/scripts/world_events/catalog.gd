extends RefCounted
## Validation build. No story flags, no Boss gate or quick alchemy dependencies.

enum Kind { INTERACT, WAVES, SECTORS, ALTARS, RECOVER, DEFEND, EMPOWERED }
const TITLES := ["场景互动", "原地杀怪", "多区域清剿", "卫星祭坛", "战斗回收", "守卫目标", "增援首领"]
const MASTERY_SECONDS := [22.0, 28.0, 36.0, 42.0, 33.0, 0.0, 0.0]
const POOLS := {
	&"greyford_01": [Kind.INTERACT, Kind.WAVES],
	&"trade_road_02": [Kind.WAVES, Kind.SECTORS, Kind.DEFEND],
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

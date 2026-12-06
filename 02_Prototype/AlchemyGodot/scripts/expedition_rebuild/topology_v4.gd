extends "res://scripts/expedition_rebuild/topology_v3.gd"
## The Reaches. Terrain reservations and compound landmarks define the spaces;
## seed chooses regional connections. Neither cell size nor movement is scaled.

const REACH_SIZE := Vector2i(402, 289)
const REGIONS := [
	["surface","沉谷外野","surface",Rect2i(3,3,245,188)],
	["dungeon_mill","废水磨坊暗渠","dungeon",Rect2i(261,5,135,132)],
	["dungeon_crypt","沉陷墓室回廊","dungeon",Rect2i(5,199,171,85)],
	["dungeon_hall","旧厅地窖","dungeon",Rect2i(184,200,119,83)],
	["arena_mill","弃轮井底","arena",Rect2i(264,145,45,42)],
	["arena_crypt","石棺之底","arena",Rect2i(315,153,46,42)],
	["arena_hall","腐化旧厅","arena",Rect2i(325,222,48,47)],
]
# These obstacles divide routes at the scale of a district. Smaller islands
# inside the compounds give actual cover and let the same fight loop back.
const LAND := [
	["陡坡林","woods",Vector2(71,54),Vector2(17,24)],
	["旧河弯","river",Vector2(115,111),Vector2(18,25)],
	["旧河支汊","river",Vector2(145,141),Vector2(10,16)],
	["裂岩山脊","ridge",Vector2(151,62),Vector2(22,19)],
	["战壕岩岛","ridge",Vector2(193,111),Vector2(16,19)],
	["朽木密林","woods",Vector2(55,139),Vector2(13,15)],
]
const PLACES := [
	["entry","雾门驿站","entry","gate_court",Vector2i(25,68),Vector2i(18,17)],
	["birches","白桦猎径","field","tree_enclosure",Vector2i(43,28),Vector2i(23,20)],
	["fork","巨树围环","hub","tree_enclosure",Vector2i(94,24),Vector2i(24,20)],
	["quarry","旧石料场","field","ridge_watch",Vector2i(158,26),Vector2i(27,18)],
	["ridge","背风哨台","field","ridge_watch",Vector2i(213,32),Vector2i(23,24)],
	["pasture","风倒牧坡","field","gate_court",Vector2i(103,73),Vector2i(28,19)],
	["orchard","荒果园","hub","ruin_doublecourt",Vector2i(199,78),Vector2i(26,20)],
	["camp","伐木院","field","sawyard",Vector2i(34,112),Vector2i(26,21)],
	["floodplain","分洪漫滩","field","river_forks",Vector2i(80,119),Vector2i(22,20)],
	["cut","裂石古道","field","side_apse",Vector2i(154,101),Vector2i(26,18)],
	["kilns","烧砖窑群","field","ruin_doublecourt",Vector2i(225,125),Vector2i(18,24)],
	["marsh","双汊河洲","field","river_forks",Vector2i(97,160),Vector2i(29,24)],
	["weir","枯水拦河堰","field","river_forks",Vector2i(165,165),Vector2i(28,20)],
	["ruins","断墙双庭","hub","ruin_doublecourt",Vector2i(216,167),Vector2i(23,19)],
]
# Each variant has a dependable main route, an early direction choice, and
# unequal loops around obstacles. A visible spur may be optional; no required
# progress is placed at the end of a wrong-way dead end.
const TRUNKS := [
	[["entry","camp","wide"],["camp","floodplain","trail"],["floodplain","marsh","wide"],
	 ["marsh","weir","causeway"],["weir","ruins","trail"],["ruins","orchard","trail"],
	 ["orchard","ridge","wide"],["ridge","quarry","pass"],["quarry","fork","wide"],
	 ["fork","birches","trail"],["entry","birches","trail"],["fork","pasture","wide"],
	 ["pasture","cut","wide"],["cut","weir","pass"],["cut","orchard","trail"],
	 ["ruins","kilns","wide"],["kilns","orchard","pass"],["pasture","floodplain","trail"]],
	[["entry","birches","wide"],["birches","fork","trail"],["fork","quarry","wide"],
	 ["quarry","ridge","trail"],["ridge","orchard","wide"],["orchard","kilns","pass"],
	 ["kilns","ruins","wide"],["ruins","weir","wide"],["weir","marsh","causeway"],
	 ["marsh","floodplain","wide"],["floodplain","camp","trail"],["camp","entry","trail"],
	 ["fork","pasture","trail"],["pasture","floodplain","wide"],["pasture","cut","pass"],
	 ["cut","kilns","trail"],["cut","orchard","wide"],["camp","marsh","wide"]],
	[["entry","camp","wide"],["camp","floodplain","trail"],["floodplain","pasture","wide"],
	 ["pasture","fork","trail"],["fork","quarry","wide"],["quarry","ridge","pass"],
	 ["ridge","orchard","wide"],["orchard","cut","trail"],["cut","weir","wide"],
	 ["weir","ruins","wide"],["ruins","kilns","wide"],["kilns","orchard","pass"],
	 ["entry","birches","trail"],["birches","fork","wide"],["floodplain","marsh","wide"],
	 ["marsh","weir","causeway"],["quarry","orchard","trail"],["camp","marsh","pass"]],
]
const CRYPT := [
	["crypt_entry","旧墓阶","dungeon","antechamber",Vector2i(18,214),Vector2i(10,10)],
	["crypt_vest","守墓前厅","dungeon","side_apse",Vector2i(49,220),Vector2i(13,13)],
	["crypt_ring","石廊环室","dungeon","gallery_ring",Vector2i(88,221),Vector2i(18,16)],
	["crypt_cells","浅埋壁龛","dungeon","cistern_cross",Vector2i(124,217),Vector2i(15,10)],
	["crypt_apse","祈愿侧堂","dungeon","side_apse",Vector2i(159,219),Vector2i(12,12)],
	["crypt_drain","低水沿廊","dungeon","antechamber",Vector2i(155,247),Vector2i(12,11)],
	["crypt_vault","供奉间","dungeon","side_apse",Vector2i(92,262),Vector2i(17,14)],
	["crypt_ossuary","叠骨侧窟","dungeon","cistern_cross",Vector2i(56,261),Vector2i(16,15)],
	["crypt_boss_approach","主墓室前门","dungeon","antechamber",Vector2i(21,268),Vector2i(12,12)],
	["crypt_chapel","断烛礼拜堂","dungeon","gallery_ring",Vector2i(126,267),Vector2i(15,12)],
	["crypt_bridge","断棺石桥","dungeon","side_apse",Vector2i(126,243),Vector2i(8,8)],
	["crypt_scriptorium","淹没抄经室","dungeon","side_apse",Vector2i(19,242),Vector2i(10,10)],
]
const CELLARS := [
	["hall_entry","地窖梯口","dungeon","antechamber",Vector2i(199,215),Vector2i(10,11)],
	["hall_side","酒窖侧室","dungeon","side_apse",Vector2i(232,221),Vector2i(15,13)],
	["hall_ring","风化拱廊","dungeon","gallery_ring",Vector2i(216,250),Vector2i(16,12)],
	["hall_boss_approach","旧厅前廊","dungeon","antechamber",Vector2i(285,263),Vector2i(13,12)],
	["hall_arcade","坍塌长廊","dungeon","cistern_cross",Vector2i(267,220),Vector2i(17,13)],
	["hall_court","井下庭院","dungeon","gallery_ring",Vector2i(254,251),Vector2i(17,13)],
	["hall_pantry","旧藏饷库","dungeon","side_apse",Vector2i(194,267),Vector2i(7,10)],
]
const CRYPT_LINKS := [[0,1],[1,2],[2,3],[3,4],[3,10],[10,5],[5,9],[9,6],[6,7],[7,8],[1,11],[11,7]]
const HALL_LINKS := [[0,1],[1,4],[4,5],[5,3],[2,0],[2,5],[2,6]]

static func generate(seed: int) -> Dictionary:
	var result := new()._generate_map(seed)
	result.edition = 4
	result.variant = ["河洲商路","北林大道","断岩支线"][posmod(seed,3)]
	result.side_stores = {"mill_loft":"堆栈材料箱","crypt_apse":"祈愿侧堂藏匣",
		"hall_side":"旧厅酒窖藏匣","hall_pantry":"遗留饷库","crypt_scriptorium":"封蜡文箱",
		"quarry":"石匠工具箱","kilns":"窑工存货","weir":"水工藏箱"}
	return result

func _map_size() -> Vector2i:
	return REACH_SIZE

func _section_specs() -> Array:
	return REGIONS

func _terrain_specs() -> Array:
	return LAND

func _surface_specs() -> Array:
	return PLACES

func _surface_links() -> Array:
	return TRUNKS[_variant]

func _dungeon_specs(id: String) -> Array:
	return CRYPT if id=="dungeon_crypt" else CELLARS

func _dungeon_links(id: String) -> Array:
	if id=="dungeon_crypt":
		var links := CRYPT_LINKS.duplicate(true)
		links.append([2,6] if _variant!=1 else [5,6])
		return links
	var links := HALL_LINKS.duplicate(true)
	links.append([1,2] if _variant!=2 else [4,3])
	return links

func _road_width(kind: String, dungeon: bool) -> float:
	if dungeon:
		return {"tunnel":7.4,"gallery":13.0,"shortcut":7.0}[kind]
	return {"trail":14.5,"pass":9.0,"wide":23.0,"causeway":11.0}[kind]

func _arena_extent() -> Vector2i:
	return Vector2i(19,17)

func _mill_point(p: Vector2) -> Vector2:
	return Vector2(262.0,5.0) + (p-Vector2(168.0,5.0))*Vector2(1.7,1.57)

func _mill_radius(radius: float) -> float:
	return radius * 1.58

func _extra_anchors() -> void:
	_add_elite("elite_quarry","quarry","bulwark")
	_add_elite("elite_orchard","orchard","ambush")
	_add_elite("elite_kilns","kilns","caster")
	_add_elite("elite_crypt_chapel","crypt_chapel","caster")
	_add_elite("elite_hall_court","hall_court","bulwark")

extends RefCounted
## Resolve only shipped cast artwork. Keep authored resource paths in quests
## and spawn tables so custom sprites and the classic set round-trip unchanged.

const DIRECTION := preload("res://scripts/hd2d/art_direction.gd")
const ROOT := "res://art/hd2d/characters/"
const TOWN := "res://art/village_hd/npcs/"
const RESIDENTS := ["npc_captain_down_idle.png", "npc_villager_01.png", "npc_guard_stay.png", "npc_raziel_bench.png"]
# Same order as FieldEnemy.Kind and levels/catalog.tres boss_style.
const MOBS := ["skeleton", "bat", "spider", "wolf", "slime", "mushroom", "water_spirit"]
const BOSSES := ["source", "weaver", "spore", "dusk", "king"]
static var _movement: Array[Texture2D] = []
static var _reactions: Array[Texture2D] = []


static func enabled() -> bool:
	return DIRECTION.enabled()


static func hero(classic: Texture2D) -> Texture2D:
	return load(ROOT + "lilita.png") as Texture2D if enabled() else classic


static func npc(appearance: String) -> Texture2D:
	var path := appearance
	if enabled() and appearance.get_base_dir() + "/" == TOWN and appearance.get_file() in RESIDENTS:
		path = TOWN + "hd2d/" + appearance.get_file()
	return load(path) as Texture2D if not path.is_empty() and ResourceLoader.exists(path, "Texture2D") else null


static func movement(kind: int, original: Texture2D) -> Texture2D:
	if not enabled() or original == null or original.resource_path != "res://art/enemies/%s.png" % MOBS[kind]:
		return original
	if _movement.is_empty():
		for id: String in MOBS:
			_movement.append(load(ROOT + "mobs/%s.png" % id))
			_reactions.append(load(ROOT + "mobs/%s_react.png" % id))
	return _movement[kind]


static func reactions() -> Array[Texture2D]:
	return _reactions


static func boss(style: int, classic: Texture2D, reaction := false) -> Texture2D:
	if not enabled():
		return classic
	var suffix := "_react.png" if reaction else ".png"
	return load(ROOT + "boss/" + BOSSES[style] + suffix) as Texture2D

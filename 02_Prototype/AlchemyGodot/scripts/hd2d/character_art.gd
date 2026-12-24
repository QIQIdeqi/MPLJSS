extends RefCounted
## Resolve built-in residents while preserving authored paths for custom NPCs.

const ROOT := "res://art/hd2d/characters/"
const TOWN := "res://art/village_hd/npcs/"
const RESIDENTS := ["npc_captain_down_idle.png", "npc_villager_01.png", "npc_guard_stay.png", "npc_raziel_bench.png"]
# Same order as levels/catalog.tres boss_style.
const BOSSES := ["source", "weaver", "spore", "dusk", "king"]


static func npc(appearance: String) -> Texture2D:
	var path := appearance
	if appearance.get_base_dir() + "/" == TOWN and appearance.get_file() in RESIDENTS:
		path = TOWN + "hd2d/" + appearance.get_file()
	return load(path) as Texture2D if not path.is_empty() and ResourceLoader.exists(path, "Texture2D") else null


static func boss(style: int, reaction := false) -> Texture2D:
	var suffix := "_react.png" if reaction else ".png"
	return load(ROOT + "boss/" + BOSSES[style] + suffix) as Texture2D

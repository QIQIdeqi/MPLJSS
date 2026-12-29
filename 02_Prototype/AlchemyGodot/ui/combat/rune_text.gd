extends RefCounted

const RUNES := preload("res://scripts/skills/quality_rune_catalog.gd")
static var ACTION: Dictionary = RUNES.DESCRIPTIONS

static func effect(key: String, level: int, host := "") -> String:
	return "%s · %s" % [RUNES.description_for(key,host),RUNES.tier_hint(key,level,host)]

static func short_link(hint: String) -> String:
	return hint.get_slice(" · ",1) if " · " in hint else hint.trim_suffix("。")

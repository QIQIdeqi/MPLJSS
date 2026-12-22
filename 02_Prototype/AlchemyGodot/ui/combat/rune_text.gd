extends RefCounted

const RUNES := preload("res://scripts/skills/quality_rune_catalog.gd")
static var ACTION: Dictionary = RUNES.DESCRIPTIONS

static func effect(key: String, level: int) -> String:
	return "%s · %s" % [ACTION.get(key,""),RUNES.tier_hint(key,level)]

static func short_link(hint: String) -> String:
	return hint.get_slice(" · ",1) if " · " in hint else hint.trim_suffix("。")

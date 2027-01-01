extends RefCounted
## This local phrase table never replaces catalogue or user-authored content globally.
const CATALOG := preload("res://scripts/skills/quality_skill_catalog.gd")
const SHORT: Translation = preload("res://ui/compact_copy_zh.tres")


static func concise(source: String) -> String:
	var phrase := String(SHORT.get_message(source))
	return source if phrase.is_empty() else String(TranslationServer.translate(phrase))


static func description(id: String) -> String:
	return concise(CATALOG.TUNING.get(id, {}).get("description", ""))

extends RefCounted

const RUNES := preload("res://scripts/skills/quality_rune_catalog.gd")
static var ACTION: Dictionary = RUNES.DESCRIPTIONS
const CAPTION := preload("res://scripts/hd2d/skill_caption.gd")


static func effect(key: String, level: int, host := "") -> String:
	return "%s · %s" % [RUNES.description_for(key,host),RUNES.tier_hint(key,level,host)]

static func card(key: String, level: int, host := "") -> Array:
	var action := RUNES.description_for(key,host)
	var value := RUNES.tier_hint(key,level,host)
	value = value.replace("连同首次","含首次").replace("，伤害"," · 伤害")
	return [CAPTION.concise(action),_units(value)]

## A plain stat reads as one label/value pair. Conditional effects, trade-offs
## and multiple modifiers retain both parts of the catalogue entry.
static func breakdown(key: String, level: int, host := "") -> Array:
	var lines := card(key,level,host)
	if key=="quick" or RUNES.STAT_BONUSES.has(key):
		var value: String = lines[1]
		var split := value.find(" ")
		if split>0 and split+1<value.length() and not value.contains("，") and value[split+1] in ["+","-"]:
			return [value.left(split),value.substr(split+1).replace("-","−")]
	lines[0] = CAPTION.concise(lines[0])
	return lines

# Separate a number from adjacent ideographs without splitting decimals,
# signed modifiers, percentages or fractions.
static func _units(text: String) -> String:
	var result := ""
	var previous := 0
	for i in text.length():
		var code := text.unicode_at(i)
		if (code>=0x4e00 and code<=0x9fff and previous>=48 and previous<=57) or (previous>=0x4e00 and previous<=0x9fff and code>=48 and code<=57):
			result += " "
		result += text[i]
		previous = code
	return result

static func short_link(hint: String) -> String:
	var result := hint.split(" · ", true, 1)[-1].trim_suffix("。")
	return CAPTION.concise(result)

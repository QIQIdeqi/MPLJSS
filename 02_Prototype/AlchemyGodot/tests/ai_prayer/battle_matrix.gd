extends "res://tests/distillery_combat.gd"
## Exercise every approved action using the existing gameplay harness. This
## deliberately does not grant these test-only projections to a profile.
const F := preload("res://tests/ai_prayer/fixture.gd")
const RUNES := preload("res://scripts/skills/quality_rune_catalog.gd")
var profile_store: ProfileStore

func _roster() -> Array:
	profile_store = F.stocked()
	var rows := {}
	for source: String in TABLE.ids():
		var d := F.DESIGN.duplicate()
		d.name = "霞"+String.chr(0x4e00+TABLE.number(source))
		d.when = "ready"
		var id: String = "pr1_"+F.PLAN.digest(source).left(32)
		var plan := F.PLAN.validate(source,d)
		_check(not plan.is_empty(),"design")
		var row := F.PLAN.compile_row(source,plan,TABLE.definition(source))
		row.id = id
		rows[id] = row
	TABLE.bind_rows(profile_store,rows)
	var other := F.stocked()
	for id: String in rows:
		var source: String = rows[id].origin_action
		_check(not TABLE.available(id,other),"foreign")
		_check(RUNES.recommendations(id)==RUNES.recommendations(source),"rune routes")
		for rune in RUNES.ALL_RUNES + ["trap","extra","gild","overflow"]:
			_check(RUNES.supports(id,rune)==RUNES.supports(source,rune),"rune compatibility")
			if rune in RUNES.ALL_RUNES:
				_check(RUNES.supported_slots(id,rune,false)==RUNES.supported_slots(source,rune,false),"rune sockets")
				_check(RUNES.description_for(rune,id)==RUNES.description_for(rune,source),"rune text")
				for level in [1,2,3]:
					_check(RUNES.tier_hint(rune,level,id)==RUNES.tier_hint(rune,level,source),"rune tier")
	return rows.keys()

func play_skill_fx(info: Dictionary) -> void:
	if info.event=="distill" and str(info.skill_id).begins_with("pr1_"):
		_check(info.get("fx_tint")==F.PLAN.TONES.dawn,"tint")
		_check(info.state.runtime.skill_id==info.skill_id,"real skill runtime")
	super.play_skill_fx(info)

extends SceneTree

const SKILLS := preload("res://scripts/skills/quality_skill_catalog.gd")
const RECIPES := preload("res://scripts/run/quality_reactions.gd")
const FAMILIES := ["star","tide","crystal","aether"]
const ROWS := {
	"5":["炉心轰燃","覆潮","万晶崩解","万灵归流"],
	"41":["烈性配方","急流配方","固形配方","回流配方"],
	"32":["活印点爆","回潮留客","晶中藏招","红白分馏"],
	"311":["抢火","移池","定形","缓付伤口"],
	"221":["交叉爆破","借潮","对镜折射","双生命契"],
	"2111":["余火接棒","截流","稳式晶甲","遗效继承"],
}
var checks := 0
var failures := 0

func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("FUSION_FAIL ", message)

func _initialize() -> void:
	var families := {}
	for family in FAMILIES:
		families[family] = []
	for id in SKILLS.ids():
		families[SKILLS.family(id)].append(id)
	var totals := {}
	for sample in 1024:
		var input := []
		var counts := {}
		var lead := sample % 4
		for slot in 5:
			var family: String = FAMILIES[(sample >> (2*slot)) % 4]
			var index := int(counts.get(family,0))
			input.append(families[family][index])
			counts[family] = index+1
		var sorted := counts.values()
		sorted.sort()
		sorted.reverse()
		var shape := ""
		for size in sorted:
			shape += str(size)
		var recipe := RECIPES.preview(input)
		check(recipe.get("label","") == ROWS[shape][lead], "wrong recipe "+str(input))
		totals[shape] = int(totals.get(shape,0))+1
	check(totals == {"5":4,"41":60,"32":120,"311":240,"221":360,"2111":240}, "classification totals")
	var partial: Array = families.star.slice(0,4)
	check(RECIPES.preview(partial).is_empty(), "four unlocked skills are incomplete")
	partial.append(partial[0])
	check(RECIPES.preview(partial).is_empty(),"a skill cannot occupy two slots")
	partial[4] = "unknown"
	check(RECIPES.preview(partial).is_empty(),"reject an unknown skill")
	print("FUSION_RULES checks=%d failures=%d" % [checks,failures])
	quit(1 if failures else 0)

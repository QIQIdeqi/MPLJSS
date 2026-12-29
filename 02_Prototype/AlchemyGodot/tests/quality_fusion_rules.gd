extends SceneTree

const SKILLS := preload("res://scripts/skills/quality_skill_catalog.gd")
const RECIPES := preload("res://scripts/run/quality_reactions.gd")
const FAMILIES := ["star","tide","crystal","aether"]
const ROWS := {
	"5":["炉心轰燃","覆潮","万晶崩解","万灵归流"],
	"41":["烈性配方","急流配方","固形配方","回流配方"],
	"32":["引火齐爆","退潮回卷","裂晶回击","抽魂回脉"],
	"311":["踏火炉场","随身漩涡","环身镜阵","汲灵之庭"],
	"221":["烈焰合击","潮门合流","晶棱重压","双脉归一"],
	"2111":["流焰变方","潮汐变方","活晶变方","灵药变方"],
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
	var forms := {}
	for id in SKILLS.ids():
		var shape_name := RECIPES.form(id)
		forms[shape_name] = int(forms.get(shape_name,0))+1
	check(RECIPES.form("sk_soul_orb_v7")=="area" and RECIPES.form("sk_soul_orb")=="point","stationary star field is an area, other orbs stay projectiles")
	check(forms == {"point":59,"area":41,"line":30,"sweep":20,"chain":10,"self":30,"path":10}, "200 hosts have seven joint outlines")
	check(RECIPES.form("sk_wave_v4")=="sweep" and RECIPES.form("sk_renewal_flask")=="self" and RECIPES.form("sk_rolling_stone_v8")=="path","wave, healing and movement guide different strikes")
	var blends := {}
	for family in FAMILIES:
		for accent in FAMILIES:
			if family != accent:
				blends[RECIPES.blend_title(family,accent)] = true
	check(blends.size()==12 and not blends.has(""),"all twelve ordered ingredient pairs are distinct")
	var totals := {}
	var kinds := {}
	for sample in 1024:
		var input := []
		var order := []
		var counts := {}
		for slot in 5:
			var family: String = FAMILIES[(sample >> (2*slot)) % 4]
			var index := int(counts.get(family,0))
			input.append(families[family][index])
			order.append(family)
			counts[family] = index+1
		# Independent oracle: compare count first, then first occurrence.
		var lead := 0
		for i in range(1, FAMILIES.size()):
			var votes := order.count(FAMILIES[i])
			var best := order.count(FAMILIES[lead])
			if votes > best or (votes == best and order.find(FAMILIES[i]) < order.find(FAMILIES[lead])):
				lead = i
		var sorted := counts.values()
		sorted.sort()
		sorted.reverse()
		var shape := ""
		for size in sorted:
			shape += str(size)
		var recipe := RECIPES.preview(input)
		check(recipe.get("label","") == ROWS[shape][lead] and recipe.family == FAMILIES[lead] and recipe.members == input, "wrong recipe "+str(input))
		if shape == "221":
			for slot in 5:
				if counts[order[slot]]==1:
					check(RECIPES.role(recipe).contains(SKILLS.title(input[slot])),"singleton in slot %d leads joint strike"%slot)
		if not kinds.has(recipe.kind):
			check(not RECIPES.boost_text(recipe).is_empty() and RECIPES.full_text(recipe).contains("强效"), "boost preview "+recipe.kind)
		kinds[recipe.kind] = true
		totals[shape] = int(totals.get(shape,0))+1
	check(totals == {"5":4,"41":60,"32":120,"311":240,"221":360,"2111":240}, "classification totals")
	check(kinds.size()==24,"all four families and six shapes remain reachable")
	var example := [families.star[0],families.aether[0],families.star[1],families.aether[1],families.tide[0]]
	check(RECIPES.preview(example).kind == "star_221", "star wins its tie with aether")
	example[4] = families.aether[2]
	check(RECIPES.preview(example).kind == "aether_32", "three aether beat the first star")
	example = [families.tide[0],families.aether[0],families.star[0],families.star[1],families.aether[1]]
	check(RECIPES.preview(example).kind == "aether_221", "skip a singleton before tied pairs")
	for n in 5:
		check(RECIPES.preview(example.slice(0,n)).is_empty(), "no resonance with %d skills" % n)
	var partial: Array = families.star.slice(0,4)
	partial.append(partial[0])
	check(RECIPES.preview(partial).is_empty(),"a skill cannot occupy two slots")
	partial[4] = "unknown"
	check(RECIPES.preview(partial).is_empty(),"reject an unknown skill")
	print("FUSION_RULES checks=%d failures=%d" % [checks,failures])
	quit(1 if failures else 0)

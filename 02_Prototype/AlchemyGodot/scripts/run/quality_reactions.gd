extends RefCounted

const CATALOG := preload("res://scripts/skills/quality_skill_catalog.gd")
const SHAPES := ["5","41","32","311","221","2111"]
const STYLES := {"5":"全屏爆发","41":"属性强化","32":"两段接力","311":"移动领域","221":"定向合击","2111":"随机融合"}
const LABELS := {
	"star": ["炉心轰燃","烈性配方","引火齐爆","踏火炉场","烈焰合击","流焰变方"],
	"tide": ["覆潮","急流配方","退潮回卷","随身漩涡","潮门合流","潮汐变方"],
	"crystal": ["万晶崩解","固形配方","裂晶回击","环身镜阵","晶棱重压","活晶变方"],
	"aether": ["万灵归流","回流配方","抽魂回脉","汲灵之庭","双脉归一","灵药变方"],
}
const DESCRIPTIONS := {
	"star": ["全屏重击，同时引爆已有星火印。","五招药力增强，异色技能增幅最高。","先在怪群中点火，再一起引爆。","走到哪里，五招打过的地方就会复燃。","两股火焰沿带队技能的轨迹同时炸开。","五招各点火一次，副剂改变火焰的去向。"],
	"tide": ["全屏高伤，幸存者短暂减速。","五招加快回转，异色技能最快。","前浪扫过敌人，后浪将它们卷到一起。","漩涡随身移动，将敌人卷向技能落点。","两面水墙把敌人拍进带队技能的轨迹。","五招各唤一道水流，副剂改变水势。"],
	"crystal": ["全屏晶裂，补满随身晶。","强化覆盖或防护，异色技能增幅最高。","先在敌后结晶，再从背后反击。","两面晶镜绕身，反射五招的力量贯穿敌群。","两面晶体沿带队技能的轮廓合拢，压住敌人。","五招各生一枚活晶，副剂改变活晶的行动。"],
	"aether": ["全屏高伤，按实际扣血回流生命。","五招生效时回血，异色技能回得最多，溢出转盾。","先抽出魂光，再沿路伤敌并回血。","靠近敌人抽取生命，溢出转为护盾。","两股魂流交汇，按合击实伤回血。","五招各抽回一份魂光，副剂改变回流效果。"],
}
const FORMS := {
	"sk_thunder_salt":"point",
	"sk_fire_oil":"path",
	"sk_magnesium_ribbon":"sweep",
	"sk_brittle_mark":"area",
	"sk_cinder_moths":"point",
	"sk_carbon_paper":"sweep",
	"sk_ember_flail":"self",
	"sk_copper_stamp":"area",
	"sk_furnace_lens":"line",
	"sk_roasting_sieve":"point",
	"sk_blast_flask":"area",
	"sk_mist_flask":"area",
	"sk_condensing_tube":"point",
	"sk_flow_baffle":"point",
	"sk_wind_flask":"sweep",
	"sk_return_wind_powder":"path",
	"sk_wash_bottle":"sweep",
	"sk_gravity_stone":"area",
	"sk_corrosive_flask":"area",
	"sk_mithril_drop":"point",
	"sk_siphon_tube":"chain",
	"sk_mercury_ring":"self",
	"sk_crystal_spring":"point",
	"sk_frost_powder":"area",
	"sk_wind_boots":"path",
	"sk_rift_wedge":"point",
	"sk_sandcrystal_die":"line",
	"sk_geode_jaws":"point",
	"sk_quartz_reed":"line",
	"sk_mica_armor":"self",
	"sk_iceland_prism":"line",
	"sk_calcite_anvil":"sweep",
	"sk_crystal_growth":"line",
	"sk_soul_needle":"point",
	"sk_spirit_gel":"point",
	"sk_renewal_flask":"self",
	"sk_shadow_shuttle":"chain",
	"sk_dew_tonic":"self",
	"sk_wraith_whale":"sweep",
	"sk_pulse_bandage":"self",
	"sk_tuning_fork":"area",
	"sk_feather_draught":"path",
	"sk_dual_chamber_needle":"line",
	"sk_vital_scales":"self",
}
const FORM_LABELS := {
	"point":"点压","area":"落区","line":"直线","sweep":"横扫",
	"chain":"连线","self":"护身","path":"沿移动方向",
}
# Primary family first. Reversing the two ingredients changes the reaction.
const BLENDS := {
	"star": {
		"tide":["蒸汽爆开","蒸汽从爆心向外扩散"],
		"crystal":["熔晶飞散","熔晶扇形飞散，扫过后排"],
		"aether":["引火回身","火焰沿来路伤敌，回身时回血"],
	},
	"tide": {
		"star":["沸水涡","先卷入敌人，再沸腾重击"],
		"crystal":["凝霜潮","晶带减速敌人，沿原路碎裂"],
		"aether":["回身浪","回浪减速敌人，回身时加盾"],
	},
	"crystal": {
		"star":["爆晶护卫","活晶冲向最近的敌人炸开"],
		"tide":["流镜夹击","活晶绕至敌后，反射光束"],
		"aether":["灵晶护壳","护壳破碎或到期后飞向敌人"],
	},
	"aether": {
		"star":["血焰反哺","抽魂回血，溢出化为追焰"],
		"tide":["群体虹吸","同时抽取生命，沿途减速"],
		"crystal":["凝魂护晶","魂光回血成晶，挡伤或到期后返射"],
	}
}

static func form(host: String) -> String:
	return FORMS.get(host,"")

static func blend_title(family: String, accent: String) -> String:
	return BLENDS[family][accent][0] if BLENDS.has(family) and BLENDS[family].has(accent) else ""

# Each successive entry maps to the stable recipe index within its family.
const PRIMARY := {
	"star": ["damage","damage","damage","vulnerability","damage","damage","damage","damage","damage","damage","damage","damage"],
	"tide": ["control","damage","damage","push","dash","damage","damage","push","damage","damage","push","damage"],
	"crystal": ["control","control","dash","damage","damage","control","damage","damage","absorb","damage","push","damage"],
	"aether": ["damage","damage","heal","damage","heal","damage","heal","damage","damage","speed","damage","heal"],
}
const SOLID := {
	"star": ["range","area","area","area","range","area","range","area","area","area","range","area"],
	"tide": ["area","area","range","area","duration","area","area","area","area","range","range","area"],
	"crystal": ["area","area","dash","area","area","area","area","area","absorb","area","area","area"],
	"aether": ["range","duration","area","range","range","area","range","area","range","duration","area","range"],
}
const STAT_LABELS := {
	"damage":"伤害","heal":"治疗量","control":"控制时间","push":"推拉距离","dash":"闪避距离",
	"absorb":"单层吸收量","speed":"移速加成","vulnerability":"易伤幅度",
	"area":"作用范围","range":"作用距离","duration":"有效时间",
}

static func stat_field(host: String, solid: bool) -> String:
	var family := CATALOG.family(host)
	return str((SOLID if solid else PRIMARY)[family][CATALOG.recipe_index(host)-1]) if not family.is_empty() else ""

static func preview(ids: Array) -> Dictionary:
	if ids.size() != 5:
		return {}
	var groups := {}
	var members: Array[String] = []
	var budget := 0.0
	for raw_id in ids:
		var id := str(raw_id)
		var family := CATALOG.family(id)
		if family.is_empty() or id in members:
			return {}
		members.append(id)
		if not groups.has(family):
			groups[family] = []
		groups[family].append(id)
		budget += float({"common":12,"fine":15,"epic":18}[CATALOG.quality(id)])
	var counts: Array[int] = []
	for group: Array in groups.values():
		counts.append(group.size())
	counts.sort()
	counts.reverse()
	var shape := ""
	for count in counts:
		shape += str(count)
	# Only tied majorities use slot order. A singleton in front cannot lead.
	var lead := ""
	for id in members:
		var family := CATALOG.family(id)
		if groups[family].size() == counts[0]:
			lead = family
			break
	var index := SHAPES.find(shape)
	var kind := "%s_%s" % [lead,shape]
	var result := {"shape":shape, "kind":kind, "family":lead, "members":members, "groups":groups,
		"budget":budget,"label":LABELS[lead][index],"description":DESCRIPTIONS[lead][index]}
	result.details = details(result)
	return result

static func _names(ids: Array) -> String:
	var names := PackedStringArray()
	for id in ids:
		names.append(CATALOG.title(id))
	return "、".join(names)

static func _members_of_size(recipe: Dictionary, count: int) -> Array:
	var found := []
	for id in recipe.members:
		if recipe.groups[CATALOG.family(id)].size() == count:
			found.append(id)
	return found

static func ratio(recipe: Dictionary) -> String:
	var digits := PackedStringArray()
	for digit in String(recipe.shape):
		digits.append(digit)
	return "+".join(digits)

# Small enough for the bottle tooltip and the before/after catalyst comparison.
static func role(recipe: Dictionary) -> String:
	match recipe.shape:
		"5": return "命中屏内可受击的敌人"
		"41": return "重点强化 · "+_names(_members_of_size(recipe,1))
		"32": return _names(_members_of_size(recipe,2))+"接力收招"
		"311": return _names(_members_of_size(recipe,1))+"交替引导"
		"221":
			var leader: String = _members_of_size(recipe,1)[0]
			return "%s带队 · %s" % [CATALOG.title(leader), FORM_LABELS[form(leader)]]
		"2111":
			var accent := str(recipe.get("accent",""))
			var title := blend_title(recipe.family,accent)
			if title.is_empty():
				return "三种副剂随机轮换，每三轮各用一次"
			var line := "%s副剂 · %s" % [CATALOG.FAMILY_NAMES[accent],title]
			var extra := str(recipe.get("extra",""))
			if recipe.get("strong",false) and not blend_title(recipe.family,extra).is_empty():
				line += "\n借用%s · %s" % [CATALOG.FAMILY_NAMES[extra],blend_title(recipe.family,extra)]
			return line
	return ""

static func boost_text(recipe: Dictionary) -> String:
	match recipe.shape:
		"5": return "全屏主伤提高约 33%"
		"41":
			match recipe.family:
				"tide": return "同系四招冷却推进加快 37.5%"
				"aether": return "同系四招每次各回 3% 生命"
				_: return "同系四招增幅升至 30%"
		"32": return "追加一轮威力为原来 2/3 的接力"
		"311": return "领域扩到 3.75 格，反应更强"
		"221": return "最后追加一次 2/3 威力的合击"
		"2111": return "借下剂 1/3 效果，控制不叠加"
	return ""

static func summary(recipe: Dictionary) -> String:
	var lines := PackedStringArray([recipe.description,role(recipe)])
	var accent := str(recipe.get("accent",""))
	if recipe.shape == "2111" and not blend_title(recipe.family,accent).is_empty():
		lines.append(BLENDS[recipe.family][accent][1])
	if recipe.get("strong",false):
		lines.append("强效 · "+boost_text(recipe))
	return "\n".join(lines)

static func details(recipe: Dictionary) -> String:
	var lines := PackedStringArray()
	var same: Array = recipe.groups[recipe.family]
	match recipe.shape:
		"5": lines.append("全屏爆发 · "+_names(same))
		"41":
			var high := bool(recipe.get("strong",false))
			for family in recipe.groups:
				var members: Array = recipe.groups[family]
				var single := members.size() == 1
				var tag := "单招" if single else "四招"
				match recipe.family:
					"tide":
						var value := "50%" if single else ("37.5%" if high else "25%")
						lines.append(tag+"冷却推进 +"+value+"　"+_names(members))
					"aether":
						var value := "4%" if single else ("3%" if high else "2%")
						lines.append(tag+"每次回复 "+value+" 生命　"+_names(members))
					_:
						var stats := PackedStringArray()
						for id in members:
							stats.append("%s（%s）" % [CATALOG.title(id),STAT_LABELS[stat_field(id,recipe.family=="crystal")]])
						var value := "40%" if single else ("30%" if high else "20%")
						lines.append(tag+" +"+value+"　"+"、".join(stats))
		"32":
			lines.append("起手 · "+_names(same))
			lines.append("两轮接力，起手后 0.75 秒收招")
		"311":
			lines.append("领域 · "+_names(same))
			lines.append("药滴绕身，每 2 秒触发一次，共 4 次")
		"221":
			for family in recipe.groups:
				if recipe.groups[family].size()==2:
					lines.append(("主队" if family==recipe.family else "副队")+" · "+_names(recipe.groups[family]))
			lines.append("两队同时合击，每 4 秒一次，共 2 次")
		"2111":
			lines.append("主剂 · "+_names(same))
			var options := PackedStringArray()
			for key in BLENDS[recipe.family]:
				options.append(CATALOG.FAMILY_NAMES[key]+"·"+blend_title(recipe.family,key))
			lines.append("副剂轮换　"+"、".join(options))
	return "；".join(lines)

static func full_text(recipe: Dictionary) -> String:
	var text := summary(recipe)+"\n"+details(recipe).replace("；","\n")
	if not recipe.get("strong",false):
		text += "\n强效时 · "+boost_text(recipe)
	return text

extends RefCounted

const CATALOG := preload("res://scripts/skills/quality_skill_catalog.gd")
const RUNES := preload("res://scripts/skills/quality_rune_catalog.gd")
const WORLD := preload("res://scripts/run/resonance_world_effects.gd")

const SHAPES := ["5","41","32","311","221","2111"]
const LABELS := {
	"star": ["炉心轰燃","烈性配方","活印点爆","抢火","交叉爆破","余火接棒"],
	"tide": ["覆潮","急流配方","回潮留客","移池","借潮","截流"],
	"crystal": ["万晶崩解","固形配方","晶中藏招","定形","对镜折射","稳式晶甲"],
	"aether": ["万灵归流","回流配方","红白分馏","缓付伤口","双生命契","遗效继承"],
}
const DESCRIPTIONS := {
	"star": ["全屏重击，同时引爆已有星火印。","五招主要效果增强，单招增幅最高。","三招组留火印，两招组命中时提前引爆。","两个单招为三招组的下一次施放抢出先手。","两对交替击中同一敌人，把后到的伤害扩散给邻敌。","两招组收集溢伤，三个单招用它强化下一次攻击、治疗或护盾。"],
	"tide": ["全屏高伤，幸存者短暂减速。","五招加快回转，单招最快。","三招组记下敌人位置，两招组命中时将它拉回。","三招组的空药区可移到单招的新命中处。","每对就绪后空等的技能帮搭档缩短冷却，多余时间交给单招。","两招组减速的敌人射出慢弹，三个单招可将普通慢弹冲散。"],
	"crystal": ["全屏晶裂，补满随身晶。","强化覆盖范围或防护，单招增幅最高。","三招组铸晶，两招组存入弱化原招，普通怪撞碎晶体时释放。","两个单招可为三招组保住一次即将消失的场地、护甲或控制。","两对先后作用于同敌，让后到的原效果折向第二个目标。","两招组的随身晶可替正在施放的单招挡下一次受击打断。"],
	"aether": ["全屏高伤，按实际扣血回流生命。","五招实际生效时回血，单招回流最高，满血溢出形成短盾。","三招组伤害存红瓶、治疗存白瓶。两招组用白瓶增伤、红瓶增疗，无治疗时命中可用红瓶回血。","三招组生效后延付部分来伤，两个单招的治疗或新盾优先抵掉欠伤。","两对各绑定一敌，原攻击传伤至另一端，单招可更换一端。","两招组标记的敌人死亡后，单招可把未用尽的易伤或减速移交新敌。"],
}
# Each successive entry maps to the stable recipe index within its family.
const PRIMARY := {
	"star": ["damage","damage","damage","vulnerability","damage","damage","damage","damage","damage","damage","damage","damage"],
	"tide": ["damage","damage","damage","push","dash","damage","damage","push","damage","damage","push","damage"],
	"crystal": ["control","control","dash","damage","damage","control","damage","damage","absorb","damage","push","damage"],
	"aether": ["damage","damage","heal","damage","heal","damage","heal","damage","damage","speed","damage","heal"],
}
const SOLID := {
	"star": ["range","area","area","area","range","area","range","area","area","area","range","area"],
	"tide": ["area","area","area","area","duration","area","area","area","area","range","range","area"],
	"crystal": ["area","area","dash","area","area","area","area","area","absorb","area","area","area"],
	"aether": ["range","duration","area","range","range","area","range","area","range","duration","duration","range"],
}
const STAT_LABELS := {
	"damage":"伤害","heal":"治疗量","control":"控制时间","push":"推拉距离","dash":"闪避距离",
	"absorb":"单层吸收量","speed":"移速加成","vulnerability":"易伤幅度",
	"area":"作用范围","range":"作用距离","duration":"有效时间",
}
const SELF_ONLY := ["sk_return_wind_powder","sk_wind_boots","sk_mica_armor","sk_renewal_flask","sk_dew_tonic","sk_pulse_bandage","sk_feather_draught"]

static func stat_field(host: String, solid: bool) -> String:
	var family := CATALOG.family(host)
	return str((SOLID if solid else PRIMARY)[family][CATALOG.recipe_index(host)-1]) if not family.is_empty() else ""

static func capable(host: String, tag: String) -> bool:
	if not CATALOG.SKILLS.has(host):
		return false
	match tag:
		"movable_zone": return host in WORLD.MOVABLE
		"extend": return host in WORLD.MOVABLE or host in ["sk_fire_oil","sk_renewal_flask","sk_mica_armor"] or RUNES.supports(host,"control_time")
		"interrupt": return host == "sk_dew_tonic"
		"heal": return RUNES.supports(host,"heal_up")
		"shield": return host == "sk_mica_armor"
		"damage": return RUNES.supports(host,"damage_up")
		"enemy": return host not in SELF_ONLY
		"store","reflect": return WORLD.supports_copy(host,tag=="store")
		"inherit": return host in ["sk_brittle_mark","sk_spirit_gel","sk_mist_flask","sk_drip_weir"] or CATALOG.family(host) == "tide"
		"crystal": return CATALOG.family(host) == "crystal"
		"tide": return CATALOG.family(host) == "tide"
	return false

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
	return {"shape":shape, "kind":kind, "family":lead, "members":members, "groups":groups,
		"budget":budget,"label":LABELS[lead][index],"description":DESCRIPTIONS[lead][index],
		"details":_details(kind,groups,shape)}

static func _details(kind: String, groups: Dictionary, shape: String) -> String:
	var parts := PackedStringArray()
	var by_size := {}
	for family in groups:
		var members: Array = groups[family]
		var n := members.size()
		if not by_size.has(n):
			by_size[n] = []
		by_size[n].append_array(members)
		var group_name := str({1:"单招",2:"两招组",3:"三招组",4:"四招组",5:"五同"}[n])
		var display := _names(members)
		if kind in ["star_41","crystal_41"]:
			var stats := PackedStringArray()
			for id in members:
				stats.append("%s（%s）" % [CATALOG.title(id),STAT_LABELS[stat_field(id,kind=="crystal_41")]])
			display = "%s　+%d%%" % ["、".join(stats),40 if n==1 else 20]
		parts.append("%s%s　%s" % [CATALOG.FAMILY_NAMES[family],group_name,display])
	match kind:
		"tide_311": parts.append(_capability_line("可移动药区",by_size[3],["movable_zone"],"三招组缺少对敌固定药区"))
		"crystal_2111":
			parts.append(_capability_line("可护住",by_size[1],["interrupt"],"单招均无受击中断动作"))
			parts.append(_capability_line("产晶",by_size[2],["crystal"],"两招组无法生成随身晶"))
		"crystal_32": parts.append(_capability_line("可封存",by_size[2],["store"],"两招组没有可封存的效果"))
		"crystal_311": parts.append(_capability_line("可续一次",by_size[3],["extend"],"三招组无可延长效果"))
		"aether_311": parts.append(_capability_line("原招可抵欠",by_size[1],["heal","shield"],"单招没有固有治疗或护盾"))
		"aether_32":
			parts.append(_capability_line("红瓶治疗端",by_size[2],["heal"],"两招组无固有治疗，缺血时造成伤害可取用红瓶回血"))
			parts.append(_capability_line("白瓶供给",by_size[3],["heal"],"三招组没有固有治疗"))
		"tide_2111": parts.append(_capability_line("可施潮汐减速",by_size[2],["tide"],"两招组缺少潮汐技能"))
		"tide_32": parts.append("首领免疫拖回")
		"star_221","crystal_221","aether_221": parts.append("需要另一名合法敌人")
	if shape == "5":
		parts.append("对当前屏幕内可受击敌人生效")
	return "；".join(parts)

static func _names(ids: Array) -> String:
	var names := PackedStringArray()
	for id in ids:
		names.append(CATALOG.title(id))
	return "、".join(names)

static func _capability_line(label: String, ids: Array, tags: Array, missing: String) -> String:
	var choices := []
	for id in ids:
		if tags.any(func(tag): return capable(id,tag)):
			choices.append(id)
	return missing if choices.is_empty() else "%s：%s" % [label,_names(choices)]

extends RefCounted
## 明示为离线规则试配。绝不作为真实服务失败后的隐式回退。
const P := preload("res://scripts/ai_alchemy/protocol.gd")
const SHAPES := {"ward":["结界","恢复生命","回复生命","回春","治疗","回血","heal","ward"], "trail":["足迹","留痕","脚印","trail"],
	"chain":["跳","连锁","闪电链","chain"], "beam":["射线","光束","贯穿","beam"],
	"fan":["扇","喷火","fan"], "ring":["震荡","扩散","圆环","ring"], "field":["药池","毒池","火池","地面","field"],
	"orbit":["环绕","旋转","绕身","轨道","orbit"], "sigil":["延迟","延时","落印","法阵","sigil"],
	"bolt":["飞弹","追踪","魔弹","bolt"]}
const EFFECTS := {"freeze":["冻结","冰冻","冻住","freeze"], "root":["定身","禁锢","root"], "burn":["燃烧","灼","烧","burn"],
	"push":["击退","推开","推走","push"], "pull":["牵引","聚拢","拉来","吸向","pull"], "slow":["减速","迟缓","slow"]}
const TRIGGERS := {"dodge":["闪避","翻滚","dodge"], "hurt":["受伤","受击","hurt"], "moving":["走动","移动","行走","moving"],
	"still":["站定","不动","still"], "danger":["低血","濒危","半血","danger"], "crowd":["包围","近身","crowd"]}
const AIMS := {"cluster":["密集","群","聚","cluster"], "elite":["首领","精英","boss"],
	"weakest":["残血","最弱","weak"], "farthest":["最远","远处","far"]}
const FINISH := {"echo":["回响","余响","追击","再击","echo"], "return":["返回","回身","折返","return"],
	"burst":["爆裂","迸裂","炸开","burst"]}
const STEMS := {"star":["赤烬","金灯","炽阳"],"tide":["沧溟","海雾","寒汐"],
	"crystal":["霜棱","琉璃","碎玉"],"aether":["月华","幽羽","星纱"]}
const ENDS := {"bolt":"寻迹","chain":"连珠","beam":"折光","ring":"漪环","fan":"裂扇","field":"雾泽",
	"orbit":"星轮","ward":"返春","sigil":"落印","trail":"遗痕"}

static func _match(t: String, words: Dictionary, fallback: String) -> String:
	for kind: String in words:
		for word: String in words[kind]:
			if t.contains(word):
				return kind
	return fallback

static func _choice(choice: Dictionary, field: String, fallback: String) -> String:
	return choice[field] if choice.get(field,"") != "" else fallback

static func draft(text: String, choice: Dictionary, variation: int) -> Dictionary:
	var t := text.to_lower()
	var dice := RandomNumberGenerator.new()
	dice.seed = P.prompt(t,choice,variation).hash()
	var family: String = choice.family
	var shape := _choice(choice,"shape",_match(t,SHAPES,"bolt"))
	if choice.get("shape","")=="" and not P.conflict(shape,choice).is_empty():
		shape="field" if shape=="trail" else "bolt"
	var status := _choice(choice,"status",_match(t,EFFECTS,{"star":"burn","tide":"slow","crystal":"root","aether":"none"}[family]))
	var trigger := _choice(choice,"trigger",_match(t,TRIGGERS,"auto"))
	var aim := _choice(choice,"aim",_match(t,AIMS,"cluster" if shape in ["field","sigil","fan"] else "nearest"))
	var finish := _choice(choice,"finish",_match(t,FINISH,"none"))
	var n := dice.randi_range(2,4)
	for count in range(1,7):
		var word: String = "一二三四五六"[count-1]
		if t.contains(word+"次") or t.contains(str(count)+"次"):
			n = count
			break
	var pulses := n if shape in ["field","trail","ward","bolt","chain"] else 1
	var heal := 4 if family == "aether" else 0
	var power := 22 + 6 * int(choice.cost)
	if shape == "ward":
		heal = 10 + 2 * int(choice.cost)
		power = 0
		status = "none"
		finish = "none"
	if shape == "trail":
		trigger = "moving"
	return {"name":STEMS[family][(dice.randi() + variation) % 3] + ENDS[shape],
		"family":family,"shape":shape,"trigger":trigger,"aim":aim,"status":status,"finish":finish,
		"cost":choice.cost,"power":power,"heal":heal,"cooldown":6,"targets":4,"ticks":pulses,
		"reach":5.0,"radius":2.4 if shape in ["ring","chain"] else 1.5,"duration":2.0,
		"speed":dice.randi_range(440,630),"strength":0.45 if status == "slow" else 0.8,
		"motif":_choice(choice,"motif",P.MOTIFS[dice.randi() % P.MOTIFS.size()]),"trail":_choice(choice,"trail",P.TRAILS[dice.randi() % P.TRAILS.size()]),
		"palette":_choice(choice,"palette",P.PALETTES[dice.randi() % P.PALETTES.size()]),"seed":dice.randi() % 65536}

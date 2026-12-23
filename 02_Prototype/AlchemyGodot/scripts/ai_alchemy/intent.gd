extends RefCounted
## 把咒语中明确点名的形态、效果与单一数量转为条件。不猜测多义、否定或比较句。
## 其他细节仍由玩家偏好和模型组合。手选优先，冲突时明示。
const P := preload("res://scripts/ai_alchemy/protocol.gd")
const FORMS := {
	"bolt":["追踪弹","追星弹","飞弹","魔弹","追蹤彈","飛彈","魔彈","homing bolt","missile"],
	"beam":["光束","射线","射線","光线贯穿","laser beam","ray of light"],
	"fan":["扇形","锥形","扇面","cone attack"],
	"ring":["扩散环","冲击环","扩散光环","expanding ring"],
	"field":["药池","藥池","毒池","火池","熔岩池","冰池","燃烧池","fire pool"],
	"chain":["冰链","闪电链","连锁","冰鏈","閃電鏈","連鎖","跳跃闪电","chain lightning"],
	"orbit":["绕身","环绕我","绕着我","绕着自己","星轮","orbiting"],
	"sigil":["延时法阵","延迟法阵","引爆法阵","延时阵","delayed sigil"],
	"trail":["足迹","脚印","移动留痕","火焰轨迹","footprints"],
	"ward":["治疗结界","回春结界","羽毛结界","治疗法阵","治療法陣","羽毛結界","回血结界","healing ward"]
}
const STATUSES := {
	"burn":["灼烧","燃烧","烧伤","点燃","灼伤","灼燒","燃燒","燒傷","點燃","灼傷"],
	"freeze":["冻结","冻住","冰冻","凍結","凍住","冰凍"],
	"slow":["减速","缓速","迟缓","減速","緩速","遲緩"],
	"push":["击退","推开敌人","震退","擊退","推開敵人"],
	"pull":["牵引","拉向中心","吸向中心","聚拢敌人","牽引","聚攏敵人"],
	"root":["定身","禁锢","禁錮"]
}
const AMBIGUOUS := ["不","别","別","拒绝","拒絕","不要","无须","避免","除了","类似","仿照","或者","还是","還是","而非","抗性","免疫","解除","清除","受到灼烧","受到燃烧","处于","instead","without","don't","not ","except"]

const TIMING := {
	"hurt":["受伤后","受伤时","受击后","受擊後","受傷時","受傷後"],
	"dodge":["闪避后","翻滚后","閃避後","翻滾後"],"moving":["行走时","移动时","跑动时","移動時"],
	"still":["站定时","原地静止时"],"danger":["六成血以下","生命低于六成"],"crowd":["近身两敌","两敌近身"]
}
const ENDINGS := {"burst":["再爆裂","后爆裂","落点迸裂","後爆裂"], "return":["再折返","后折返","折返回来","折返回來"], "echo":["余响再击","余响追击"]}
const SELECTORS := {"cluster":["最密集","最密处"],"weakest":["最低血量的敌人","血量最低"],"farthest":["最远的敌人","最远的目标"],"elite":["优先精英","先打精英"]}
const PATTERNS := {
	"ticks":[
		"(?:分成|分为|分|脉动|脈動|连续|連續|跳跃|跳躍|跳击|弹跳|弹射|连发|治疗|治療|回复|恢复)@(?:次|段|跳|拍|发)",
		"@(?:次|段|跳|拍)(?:脉动|脈動|跳击|跳躍|跳跃|弹跳|弹射|治疗|治療|回复|恢复)",
		"@(?:发|枚)(?:追踪弹|飞弹|魔弹|追星弹)"],
	"targets":[
		"(?:至多|最多|锁定|击中|命中|攻击|贯穿|穿透|扫过|弹向|跳到)@(?:个|只|名|位|個|隻)?(?:目标|目标敌人|敌人|怪物|目標|敵人)",
		"@(?:个|只|名|位|個|隻)?(?:目标|敌人|怪物|目標|敵人)(?:之间|间|之間|間)"]
}
const DIGITS := "零一二三四五六七八九"
const VALUE := "(?<![0-9零一二三四五六七八九十百千万两兩点.])([0-9零一二三四五六七八九十百千万两兩]+)"

# 只锁定技能本身的数量。“冻结最先接触的两个目标”限制的是附效，不能改成只攻击两名敌人。
static func _counts(text: String) -> Dictionary:
	var found := {}
	for marker: String in AMBIGUOUS + ["每","到达","以上","以下","不到","大概","左右","至少","或是","任选","二选一","可选"]:
		if text.to_lower().contains(marker):
			return {}
	var compact := text.replace(" ","").replace("　","")
	if RegEx.create_from_string("[0-9零一二三四五六七八九十两兩](?:到|至|或|～|~|-)[0-9零一二三四五六七八九十两兩]").search(compact):
		return {}
	for key: String in PATTERNS:
		var values := {}
		for phrase: String in PATTERNS[key]:
			var pattern := RegEx.create_from_string(phrase.replace("@",VALUE))
			for hit in pattern.search_all(compact):
				var word := hit.get_string(1).replace("两","二").replace("兩","二")
				var value := 99
				if word.is_valid_int() and word.length()<=2:
					value=int(word)
				elif word.length()==1 and DIGITS.contains(word):
					value=DIGITS.find(word)
				values[value]=true
		if values.size()==1:
			found[key]=values.keys()[0]
	return found

static func _named(wish: String, words: Dictionary, form := false) -> String:
	var text := wish.to_lower()
	for marker: String in AMBIGUOUS:
		if text.contains(marker):
			return ""
	var found := ""
	for key: String in words:
		for alias: String in words[key]:
			if text.contains(alias):
				if found!="": return ""
				found = key
				break
	if form and text.contains("法阵") and (text.contains("爆炸") or text.contains("引爆")):
		for delay: String in ["延时","延迟","稍后","等一会","等好一会","秒后"]:
			if text.contains(delay):
				return "sigil" if found in ["","sigil"] else ""
	return found

static func named_form(text: String) -> String:
	return _named(text,FORMS,true)

static func resolve(text: String, choice: Dictionary) -> Dictionary:
	var bad := P.intent_error(text,choice)
	if not bad.is_empty():
		return {"error":bad}
	var opts := choice.duplicate()
	var locked := PackedStringArray()
	var overridden := PackedStringArray()
	var detected := {"shape":named_form(text),"status":_named(text,STATUSES),
		"trigger":_named(text,TIMING),"finish":_named(text,ENDINGS),"aim":_named(text,SELECTORS)}
	for key: String in detected:
		var name: String = detected[key]
		if name.is_empty():
			continue
		if opts.get(key,"")=="":
			opts[key] = name
			locked.append(P.names(key)[name])
		elif opts[key]!=name:
			overridden.append(P.names(key)[opts[key]])
	var numbers := _counts(text)
	for key: String in numbers:
		if not opts.has(key):
			opts[key]=numbers[key]
			locked.append("%s %d"%[P.COUNT_LABELS[key],opts[key]])
	var incompatible := P.choice_error(opts)
	if incompatible!="":
		return {"error":incompatible}
	var note := PackedStringArray()
	if locked:
		note.append("从咒语保留「%s」。"%"、".join(locked))
	if overridden:
		note.append("冲突时采用手选的「%s」。"%"、".join(overridden))
	return {"options":opts,"note":"\n".join(note)}

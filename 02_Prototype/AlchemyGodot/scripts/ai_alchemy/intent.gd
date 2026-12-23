extends RefCounted
## 只把咒语中明确点名的单一形态和附效转成生成条件。不猜测多义、否定或比较句。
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
	var detected := {"shape":named_form(text),"status":_named(text,STATUSES)}
	for key: String in detected:
		var name: String = detected[key]
		if name.is_empty():
			continue
		if opts.get(key,"")=="":
			opts[key] = name
			locked.append(P.names(key)[name])
		elif opts[key]!=name:
			overridden.append(P.names(key)[opts[key]])
	var incompatible := P.conflict(opts.get("shape",""),opts)
	if incompatible!="":
		return {"error":incompatible}
	var note := PackedStringArray()
	if locked:
		note.append("从咒语保留「%s」。"%"、".join(locked))
	if overridden:
		note.append("冲突时采用手选的「%s」。"%"、".join(overridden))
	return {"options":opts,"note":"\n".join(note)}

extends Node
## 玩家可按需指定额外条件。没有指定的项交给模型。与编译器共用同一张词表。
signal applied(extra: Dictionary)
const UI := preload("res://scripts/ai_alchemy/book/widgets.gd")
const F := UI.F
const P := preload("res://scripts/ai_alchemy/protocol.gd")
const ART := preload("res://scripts/ai_alchemy/art/spell_art.gd")
const TIPS := {
	"aim":"为定向技能选择第一个目标，连锁随后优先跳向新目标。",
	"finish":"命中后使用总威力的四分之一。每招至多派生一次。",
	"motif":"决定书页徽记、法阵印花和弹体的中心图案。",
	"trail":"影响飞行路线的笔触与粒子，实际路径仍以碰撞为准。",
	"palette":"改变同属性的高光和底色。不改变威力与冷却。"
}
var win: Window
var selectors := {}
var samples: Array[TextureRect] = []
var _choice := {}
var _notice: Label

func _ready() -> void:
	name = "Modifiers"

func open(choice: Dictionary) -> void:
	_choice = choice.duplicate()
	if not win:
		win = UI.modal(self,"Preferences","偏好 · 选敌与绘制",Vector2i(720,545))
		UI.label(win,"Title","希望魔法书保留的细节",Rect2(29,15,420,34),21,F.HONEY,true)
		UI.label(win,"Guide","标为「随咒语」的细节由模型设计。预览仅演示纹样。",Rect2(30,48,630,30),16,F.MUTED)
		var i := 0
		for key: String in P.EXTRA:
			var y := 90 + i*57
			var option := UI.option(win,key,P.EXTRA[key],Rect2(30,y,212,42),P.names(key))
			option.item_selected.connect(func(_index: int): _refresh())
			selectors[key]=option
			var tip := UI.label(win,key+"Tip",TIPS[key],Rect2(260,y-2,425,46),16,F.PAPER)
			tip.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
			i+=1
		for j in 3:
			var stamp := TextureRect.new()
			stamp.texture_filter=CanvasItem.TEXTURE_FILTER_NEAREST
			stamp.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
			UI.place(win,stamp,"Stamp%d"%j,Rect2(33+j*65,392,53,53))
			samples.append(stamp)
		_notice=UI.label(win,"Notice","",Rect2(250,373,436,83),16,F.MINT)
		_notice.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
		UI.button(win,"Cancel","取消",Rect2(30,476,132,44),win.hide,F.INK,F.PAPER)
		UI.button(win,"Clear","全部随咒语",Rect2(176,476,183,44),_clear,F.COPPER,F.PAPER)
		UI.button(win,"Apply","应用于下次炼制",Rect2(373,476,317,44),_apply,UI.TEAL,F.PAPER)
	for key in selectors:
		UI.choose(selectors[key],_choice.get(key,""))
	_refresh()
	win.popup_centered()

func _clear() -> void:
	for button: OptionButton in selectors.values():
		button.select(0)
	_refresh()

func _settings() -> Dictionary:
	var changed := {}
	for key in selectors:
		var value: String=UI.pick(selectors[key])
		if value!="":
			changed[key]=value
	return changed

func _refresh() -> void:
	var hint := _choice.duplicate()
	for key in P.EXTRA:
		hint.erase(key)
	var extra := _settings()
	hint.merge(extra,true)
	var error := P.choice_error(hint)
	_notice.text = error if error else ("已指定 %d 项。可随时改回「随咒语」。\n仅支持书中列出的有限攻击、控制与治疗。"%extra.size())
	_notice.add_theme_color_override("font_color",F.HONEY if error else F.MINT)
	win.get_node("Apply").disabled=not error.is_empty()
	for j in samples.size():
		var sample := hint.duplicate()
		sample.shape=hint.shape if hint.shape else ["bolt","sigil","fan"][j]
		sample.seed=j+37
		sample.motif=extra.get("motif",P.MOTIFS[j])
		sample.trail=extra.get("trail",P.TRAILS[j])
		sample.palette=extra.get("palette",P.PALETTES[j])
		samples[j].texture=ART.icon(sample)

func _apply() -> void:
	win.hide()
	applied.emit(_settings())

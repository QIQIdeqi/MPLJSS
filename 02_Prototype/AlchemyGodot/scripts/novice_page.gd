extends ColorRect

const KEYS = preload("res://scripts/settings/controls.gd")
const ICON = preload("res://scripts/hd2d/spell_icons.gd")
const ART = preload("res://scripts/hd2d/alchemy_art.gd")
const SK = preload("res://scripts/skills/quality_skill_catalog.gd")
const FOLIO=preload("res://scripts/hd2d/folio.gd")
const GOLD := "884117"
const PAPER := "442417"
const MINT := "176257"
var book := Panel.new()
var host
var mode := ""
var primary: Button
var tip: Label
var recipe := ""
var step := 0
var choices := []
var resolved := false

func _ready():
	name = "NovicePage"
	process_mode = Node.PROCESS_MODE_ALWAYS
	FOLIO.veil(self)
	color.a=0.68
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	add_child(book)
	book.size = Vector2(800,452)
	book.pivot_offset = book.size/2
	book.add_theme_stylebox_override("panel",box("48271b","ca9048",2))
	resized.connect(fit)
	fit()

func fit():
	var scale_by := minf(1.0,minf((size.x-24)/800,(size.y-24)/452))
	book.scale = Vector2.ONE * scale_by
	book.position = (size-book.size)/2

func box(bg:String,edge:String,w:=1):
	var s:=StyleBoxFlat.new()
	s.bg_color=Color(bg)
	s.border_color=Color(edge)
	s.set_border_width_all(w)
	s.set_corner_radius_all(7)
	s.shadow_size=5
	s.shadow_color=Color("00000042")
	return s

func text_at(copy:String,y:int,px:int,tint:=PAPER,x:=24,w:=752,h:=36) -> Label:
	var l:=Label.new()
	book.add_child(l)
	l.position=Vector2(x,y)
	l.size=Vector2(w,h)
	l.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment=VERTICAL_ALIGNMENT_CENTER
	l.mouse_filter=MOUSE_FILTER_IGNORE
	l.add_theme_font_size_override("font_size",px)
	l.add_theme_color_override("font_color",Color(tint))
	if px>=19: l.add_theme_font_override("font",FOLIO.display_font())
	l.text=copy
	return l

func image_at(texture:Texture2D,x:int,y:int,extent:=74) -> TextureRect:
	var icon:=ART.icon(texture,extent)
	book.add_child(icon)
	icon.position=Vector2(x-extent/2,y)
	icon.size=Vector2.ONE*extent
	icon.mouse_filter=MOUSE_FILTER_IGNORE
	return icon

func button(key:String,copy:String,x:int,y:int,w:int,action:Callable,main:=false) -> Button:
	var b:=Button.new()
	b.name=key
	book.add_child(b)
	b.size=Vector2(w,52)
	b.position=Vector2(x,y)
	b.text=copy
	b.add_theme_font_size_override("font_size",19 if main else 16)
	b.add_theme_color_override("font_color",Color("fff2cd" if main else "633619"))
	b.add_theme_stylebox_override("normal",box("78401c" if main else "f5dfb9","cc934c" if main else "a66f39",2 if main else 1))
	b.add_theme_stylebox_override("hover",box("98531e","f5bc61",2))
	b.add_theme_stylebox_override("focus",box("00000000","ffc05d",2))
	b.mouse_default_cursor_shape=CURSOR_POINTING_HAND
	b.pressed.connect(action)
	if main:
		primary=b
		b.grab_focus()
		var arrow:=text_at("✦",y+8,22,GOLD,x-33,30)
		var t:=arrow.create_tween().set_loops().set_trans(Tween.TRANS_SINE)
		t.tween_property(arrow,"position:x",float(x-26),0.5)
		t.tween_property(arrow,"position:x",float(x-33),0.5)
	return b

func begin(owner_node,kind:String,kicker:String,title:String):
	host=owner_node
	mode=kind
	for child in book.get_children():
		book.remove_child(child)
		child.queue_free()
	show()
	fit()
	var paper:=TextureRect.new()
	paper.texture=preload("res://picture_books/prologue/paper/blank-paper.png")
	paper.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
	paper.position=Vector2(7,7)
	paper.size=Vector2(786,438)
	paper.mouse_filter=MOUSE_FILTER_IGNORE
	book.add_child(paper)
	var frame:=Panel.new()
	frame.add_theme_stylebox_override("panel",box("00000000","af793da8",1))
	frame.position=Vector2(13,13)
	frame.size=Vector2(774,426)
	frame.mouse_filter=MOUSE_FILTER_IGNORE
	book.add_child(frame)
	for x in [22,778]:
		for y in [22,430]:
			text_at("❖",y-13,18,GOLD,x-13,26,26)
	if kind in ["inspect","harvest","mix"]:
		var face:=AtlasTexture.new()
		face.atlas=preload("res://art/ui/workshop/chant.png")
		face.region=Rect2(34,0,92,112)
		var hero:=image_at(face,68,23,82)
		hero.pivot_offset=hero.size/2
		hero.create_tween().tween_property(hero,"scale",Vector2.ONE,0.36).from(Vector2.ONE*0.8).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	else:
		image_at(ART.instrument("book" if kind=="brew" else "bag"),66,35,55)
	image_at(ICON.glyph(recipe) if kind=="brew" else (ART.instrument("pot") if kind=="mix" else ART.instrument("laurel")),734,35,55)
	text_at("◆    "+kicker+"    ◆",18,16,GOLD)
	text_at(title,55,29,PAPER,10,780,46)
	var line:=ColorRect.new()
	book.add_child(line)
	line.color=Color("ad956565")
	line.position=Vector2(78,112)
	line.size=Vector2(644,1)
	if kind!="brew" or step==0:
		book.modulate.a=0
		var open:=book.create_tween().set_parallel()
		open.tween_property(book,"modulate:a",1.0,0.18)
		open.tween_property(book,"position:y",book.position.y,0.26).from(book.position.y+16).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	else: book.modulate.a=1

func departure(entry):
	var ids:Array=entry.skill_page.draft
	var stock:Dictionary=entry.profile.quality_skill_stock()
	var again:bool=entry.profile.save.get_value("trial","foraged",false)
	begin(entry,"entry","东侧雾门   /   格雷弗德外围","击败腐化之源" if again else "替村民找雾苔与露水")
	entry.panel.hide()
	var icon:=TextureRect.new()
	book.add_child(icon)
	icon.texture=entry.preview.texture
	icon.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode=TextureRect.STRETCH_KEEP_ASPECT_COVERED
	icon.position=Vector2(38,131)
	icon.size=Vector2(278,162)
	text_at("普攻  ·  魔法弹自动发射，不耗库存",127,17,MINT,319,450)
	var names:=PackedStringArray()
	for id in ids: names.append(SK.title(id))
	if not ids.is_empty():
		image_at(ICON.glyph(ids[0]),384,176,62)
	text_at("只用普攻" if ids.is_empty() else "已带  "+"、".join(names),177,19 if ids.size()<4 else 14,GOLD,413 if not ids.is_empty() else 320,342 if not ids.is_empty() else 446)
	var use:String={"sk_fire_oil":"边跑边铺油，把追兵引上火路","sk_mist_flask":"绕雾边走，让追兵留在雾里","sk_soul_needle":"魂针自动追击，命中有机会回血"}.get(ids[0] if ids else "","药剂入场后自动施放" if ids else "没有药也能出发")
	text_at(use if ids.size()<=1 else "带上的药剂会各自自动施放",213,15,PAPER,411,346)
	var stock_line:="工房成药  ·  可以入库，出发时每种用 1 瓶"
	if entry.profile.save.get_value("trial","seal",false):
		stock_line="工房成药  ·  每种用 1 瓶，封签共挡 18 点伤害" if ids else "工房成药  ·  带上至少 1 瓶，封签可挡 18 点伤害"
	text_at(stock_line,240,15,GOLD,316,450,25)
	text_at("野外调和  ·  不扣库存，回村后消散",265,15,MINT,316,450,25)
	var extra:=""
	for id in ["sk_thunder_salt","sk_mist_flask","sk_soul_needle","sk_fire_oil"]:
		if stock.get(id,0)>0 and id not in ids and ids.size()<5:
			extra=id
			break
	tip=text_at("击败格雷弗德外围首领后开放其他目的地。",297,15,GOLD)
	button("Back","返回村庄",40,350,164,entry._cancel)
	var needs_bottle:bool=again and ids.is_empty() and extra!=""
	var recommend:bool=needs_bottle or (again and ids==["sk_mist_flask"] and extra in ["sk_soul_needle","sk_fire_oil"])
	if again and ids==["sk_mist_flask"] and extra=="":
		tip.text="迷雾瓶能困住追兵。出门调和魂针，追击时还有机会回血。"
	if again and ids==["sk_mist_flask"] and extra=="sk_soul_needle":
		tip.text="迷雾瓶减速，魂针持续追击，还有机会回血。"
	if not ids.is_empty() and extra=="sk_fire_oil": tip.text="加带火油后可用雾减速，再把敌人引到油迹上。" if ids.has("sk_mist_flask") else "加带火油后，移动时可铺油攻击追兵。"
	if needs_bottle: tip.text="上次带的药已用完。带上一瓶，或只用魔法弹出发。"
	if again and ids.is_empty() and extra=="" and entry.profile.save.get_value("trial","retry",false):
		var left:=int(entry.profile.save.get_value("trial","last_boss_left",0))
		tip.text=("上次首领剩 %d%%。"%left if left else "")+"空手出门按 %s，选凝露回血或蒸爆追伤。"%KEYS.label("alchemy")
	if again and extra!="":
		button("Equip",("带上" if needs_bottle else "加带")+SK.title(extra),228,350,212,func():
			var plan:=ids.duplicate()
			plan.append(extra)
			entry.skill_page._apply(plan)
			departure(entry),recommend)
	elif again:
		button("Manage","调整携带",228,350,212,func():
			hide()
			entry.panel.show()
			entry._show_skills(true))
	button("Depart","仅普攻出发" if needs_bottle else "确认出发   →",482,350,272,entry._depart,not recommend)
	var route_tip:="先认雾苔，再找硝霜。调和试剂后，就能看见露珠。"
	if again:
		route_tip="查验雾泉 → 寻找黑雾 → 在三处渗漏点取样，定位首领门。"
		if entry.profile.save.get_value("trial","retry",false):
			route_tip="已记下雾痕，无需重新调查。按 %s 调和，门前可封存回春露。"%KEYS.label("alchemy")
	text_at(route_tip,401,14,"654125")

func distill(bench,id:String):
	recipe=id
	var mist:=id=="sk_mist_flask"
	var forecast:Dictionary=preload("res://scripts/alchemy/quality_workshop.gd").preview(bench.profile,id)
	var parts:=[forecast.main,forecast.aux]
	var names:=[]
	for material in parts: names.append(preload("res://data/materials/material_data.gd").name_of(material))
	var units:=[forecast.main_units,forecast.aux_units]
	step=2-bench.selected_materials.count("")
	begin(bench,"brew","工房封瓶   ·   "+["备料","添药","起火"][step],"炼一瓶"+SK.title(id))
	bench.panel.hide()
	for i in 3:
		var x:=182+218*i
		var tex:Texture2D=ART.ingredient(parts[i]) if i<2 else preload("res://art/hd2d/ui/cauldron.png")
		var sprite=image_at(tex,x,140)
		text_at(names[i] if i<2 else "炼金锅",218,20,GOLD if step==i else PAPER,x-90,180)
		text_at(("已放入" if step>i else ("本次放入 %d 份"%units[i] if step==i else "下一味")) if i<2 else ("首次教学必成" if forecast.teaching else "成功率 %d%%"%forecast.rate),252,15,MINT if step>=i else "785538",x-90,180)
		if step==i:
			var touch:=Button.new()
			touch.add_theme_stylebox_override("hover",box("ffcd5722","ad692c77",2))
			touch.name="BrewTarget"
			touch.flat=true
			touch.focus_mode=FOCUS_NONE
			touch.position=Vector2(x-76,126)
			touch.size=Vector2(152,159)
			touch.mouse_default_cursor_shape=CURSOR_POINTING_HAND
			touch.pressed.connect(func(): primary.pressed.emit())
			book.add_child(touch)
			glints(Vector2(x,168),true)
			var t:=sprite.create_tween().set_loops().set_trans(Tween.TRANS_SINE)
			t.tween_property(sprite,"position:y",132.0,0.52)
			t.tween_property(sprite,"position:y",140.0,0.52)
		elif i>step: sprite.modulate.a=0.57
		else: sprite.modulate.a=0.39
		if i<2: text_at("＋" if i==0 else "→",162,28,GOLD,x+78,62)
	if step>0:
		var mote:=image_at(ART.ingredient(parts[step-1]),182+218*(step-1),149,48)
		mote.pivot_offset=mote.size/2
		var flight:=mote.create_tween().set_parallel()
		flight.tween_property(mote,"position:x",594.0,0.34)
		flight.tween_property(mote,"position:y",96.0,0.15).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
		flight.tween_property(mote,"position:y",160.0,0.19).set_delay(0.15).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		flight.tween_property(mote,"scale",Vector2.ZERO,0.16).set_delay(0.2)
		flight.chain().tween_callback(func(): glints(Vector2(618,162),false); mote.queue_free())
	var lines:=["点一下"+names[0]+"，先让锅底热起来。","再添"+names[1]+"。瞧，锅里冒泡了！","点炼金锅开炉。跟着手势试试，或按空格跳过加成。"]
	tip=text_at(lines[step],291,17,PAPER)
	button("Exit","返回村庄",40,350,165,bench.close)
	button("Full","自由炼制",224,350,165,func(): recipe=""; hide(); bench.panel.show())
	button("Next","放入"+names[step] if step<2 else "开炉   →",464,350,288,func():
		if step<2:
			bench._select_material(parts[step])
			distill(bench,id)
		else:
			hide()
			bench.panel.show()
			bench._brew(),true)
	var purpose:="成药入库可留到下次。交药后带成药出战，封签可挡 18 点伤害。" if mist else "火油铺出火路，配合迷雾瓶把追兵留在火里。"
	if id=="sk_thunder_salt":
		purpose="雷盐优先攻击精英和首领。"+("收好后出药屋，去广场报告水情。" if bench.field._water_due() else "带去外围或商路，配迷雾可引发雷雾。")
	text_at(purpose,401,14,"654125")

func harvest(g,first:=true):
	if not first:
		begin(g,"harvest","旧商路   /   撤离" if g.road else "格雷弗德外围   /   撤离","现在结束这次探险吗？")
		get_tree().paused=true
		image_at(ART.instrument("bag"),400,140)
		text_at("撤离保留金币和已拾材料，等级、符文与野外调和会重置。",224,18,PAPER)
		var note:="留在这里也能调和、追踪首领。"
		if g.road and not g._road_sampled(): note="废车只有铜屑。要定位首领门，去断层石堆取样。"
		elif g.road:
			note="继续追查可进首领门，石粉会将入场生命补到至少 65%。" if g.field.portal_ready else "继续追查 · 石样感应 %d / %d，退出后本局事件进度清零。"%[g.field.boss_gate_progress.completed.size(),g.field.road_goal()]
		text_at(note,274,17,MINT)
		button("GoHome","结束探险",55,350,200,func(): resolve(true))
		button("Explore","继续追查",433,350,308,func(): resolve(false),true)
		return
	begin(g,"harvest","格雷弗德外围   /   3 份已收齐","药材齐了！回村交药吗？")
	get_tree().paused=true
	image_at(ART.ingredient("mist_moss"),342,136)
	image_at(ART.ingredient("dew"),458,136)
	glints(Vector2(400,165),false)
	text_at("药包已扎好，回村交给广场上的村民。" if g.field._bundle_due() else "可补充迷雾瓶，另有火粉 ×2 和硝霜 ×1 就能炼火油",221,21,GOLD)
	text_at("返村保留金币和材料。等级、符文、野外调和会重置。",268,16,PAPER)
	text_at("继续探索可沿黑雾调查渗漏点，定位首领门。",301,15,MINT)
	button("Explore","继续探索",55,350,200,func(): resolve(false))
	button("GoHome","带药回村   →",433,350,308,func(): resolve(true),true)
	text_at("探索中按 %s 可再次打开回村选项。"%KEYS.label("herb_return"),401,14,"654125")

func resolve(home:bool):
	if resolved or not visible: return
	resolved=true
	hide()
	get_tree().paused=false
	if home:
		host.field.leave_run.call_deferred()
	else:
		host.field.show_pickup_notice("完成区域事件，寻找首领门。" if host.revisit or host.road else host.hunt_tip())
	queue_free()

func _input(event):
	if not visible or mode not in ["harvest","mix","inspect"]: return
	if mode in ["mix","inspect"]:
		if event.is_action_pressed("ui_cancel") or event.is_action_pressed("alchemy"):
			get_viewport().set_input_as_handled()
			close_mix()
		return
	if event.is_action_pressed("ui_cancel") or event.is_action_pressed("interact"):
		get_viewport().set_input_as_handled()
		if event.is_action_pressed("ui_cancel"): resolve(false)


func glints(at:Vector2,loop:bool):
	for i in 6:
		var a:=i*TAU/6.0
		var pos:=at+Vector2(cos(a)*51,sin(a)*26)
		var star:=text_at("✦",int(pos.y)-9,14 if i%2 else 19,"aa5616",int(pos.x)-9,18,18)
		star.pivot_offset=Vector2(9,9)
		star.scale=Vector2.ZERO
		var t:=star.create_tween()
		if loop: t.set_loops()
		t.tween_interval(i*0.085)
		t.tween_property(star,"scale",Vector2.ONE,0.23)
		t.parallel().tween_property(star,"position:y",pos.y-25,0.6).from(pos.y-9)
		t.parallel().tween_property(star,"scale",Vector2.ZERO,0.3).set_delay(0.28)

const METHODS := {
	"sk_fire_oil":["火油 · 铺路","拖出火路，把追兵引上去。","配迷雾瓶，减速后再烧。"],
	"sk_soul_needle":["魂针 · 追击","每两秒追击近敌，有机会回血。","贴着射程边缘绕行，持续打首领。"],
	"sk_mist_flask":["迷雾瓶 · 控场","在怪群中投雾，造成伤害并减速。","绕着雾跑，把追兵留在火路里。"],
	"sk_brittle_mark":["脆化刻印 · 易伤","使敌人短暂易伤，本身不造成伤害。","搭配魂针和普攻，趁机连续命中。"],
	"sk_magnesium_ribbon":["镁带 · 扫荡","甩出弧形镁带，扫过前方怪群。","把追兵引到同一侧再转身。"]
}

func _pairing(id:String, active:Array) -> String:
	var pair := preload("res://scripts/trial_battle.gd").pair_hint(id,active)
	if not pair.is_empty(): return pair
	if id=="sk_mist_flask" and "sk_fire_oil" not in active:
		return "让追兵留在雾里，给魔法弹争取时间。"
	if id=="sk_fire_oil" and "sk_mist_flask" not in active:
		return "沿弧线跑，把追兵带回火路。"
	if id=="sk_soul_needle" and "sk_mist_flask" in active:
		return "绕雾边跑，让魂针追击减速的敌人。"
	if id=="sk_brittle_mark" and "sk_soul_needle" not in active:
		return "刻印亮起时，让魔法弹接连命中。"
	return METHODS[id][2]

func mix(g):
	var options:Array=g.mix_options()
	var battle=g.field.quality_battle
	var names:=PackedStringArray(["魔法弹"])
	for id in battle.active: names.append(SK.title(id))
	begin(g,"mix","野外调和   /   仅本次探险",("用硝霜试剂找露水" if g.first_trip else "用余料调一招") if options else "这次的搭配")
	get_tree().paused=true
	text_at("已带  ·  "+"  +  ".join(names),113,17,GOLD)
	if options:
		for i in options.size():
			var id:String=options[i]
			var x:int=217+366*i
			image_at(ICON.glyph(id),x,155,66)
			text_at(METHODS[id][0],217,20,PAPER,x-168,336)
			text_at(METHODS[id][1],252,16,PAPER,x-170,340)
			text_at(_pairing(id,battle.active),279,15,MINT,x-170,340)
			button("Mix"+str(i),"调和"+SK.title(id),x-137,329,274,choose_mix.bind(id),i==0)
		if g.errand and not g.first_trip and battle.active.is_empty() and g.field.save.get_value("trial","retry",false):
			button("RetryHeal","一键调两招 · 魂针＋迷雾回血",64,386,306,quick_mix.bind("sk_soul_needle")).size.y=39
			button("RetryOil","一键调两招 · 火油＋迷雾蒸爆",430,386,306,quick_mix.bind("sk_fire_oil")).size.y=39
		else:
			text_at("临时药剂不扣库存，回村消散。"+preload("res://scripts/trial_battle.gd").mix_rule(battle.gate_brew=="boil"),393,15,GOLD)
	else:
		image_at(preload("res://art/hd2d/ui/cauldron.png"),400,159,80)
		var pairs:=preload("res://scripts/trial_battle.gd").pair_summary(battle.active)
		if pairs!="":
			text_at(pairs+" · "+preload("res://scripts/trial_battle.gd").mix_rule(battle.gate_brew=="boil"),391,15,GOLD)
		var more:bool=battle.field_mix.size()==1 and battle.active.size()<4
		if g.patrol:
			text_at("在哨点寻找小队的踪迹，再击退围堵的魔物。",246,18,PAPER)
			text_at("第一处调查结束后，还可调和第二招。" if more else "招式已备好。",286,16,MINT)
			button("Close","继续寻找",260,350,280,close_mix,true)
			return
		if g.revisit or g.road:
			text_at("采一份样本或完成事件，就能再调一招。" if more else "本次调和已满，招式可带入首领战。",246,18,PAPER)
			text_at("首领门已开，靠近后决定是否进入。" if g.field.portal_ready else ("带着新石样，完成 %d 处事件定位首领门。"%g.field.road_goal() if g.road else "完成两个不同区域的事件，首领门就会显形。"),286,16,MINT)
			button("Close","继续探索",260,350,280,close_mix,true)
			return
		text_at("完成一次区域事件，或升到 3 级，就可以再调和一次。" if more else ("烈沸液已生效，双药反应间隔 3 秒。" if battle.gate_brew=="boil" else "调和会带进首领战。反应后等 5 秒可再次触发。"),246,18,PAPER)
		text_at("靠近首领门再决定是否挑战。" if g.field.portal_ready else g.hunt_tip(),286,16,MINT)
		button("Close","继续探索",260,350,280,close_mix,true)

func quick_mix(id:String):
	if resolved or not host.errand or host.first_trip or not host.field.quality_battle.active.is_empty() or not host.field.save.get_value("trial","retry",false): return
	if id not in ["sk_soul_needle","sk_fire_oil"] or not host.add_sample(id): return
	choose_mix("sk_mist_flask",true)

func choose_mix(id:String, paired:=false):
	if resolved or not host.add_sample(id): return
	resolved=true
	begin(host,"mix","野外调和","两招已调好  ·  仅本次探险" if paired else "已加入  ·  "+SK.title(id))
	image_at(ICON.glyph(id),400,156,94)
	glints(Vector2(400,196),false)
	text_at(_pairing(id,host.field.quality_battle.active),263,19,MINT)
	var note:String
	if host.first_trip:
		note="试剂起反应了！去找叶尖挂着露珠的雾苔。"
	elif host.field.portal_ready:
		note="雾门已显形。可以先试试搭配，再决定是否挑战。"
	elif host.mix_available():
		note="按 %s 可立即调和第二招。"%KEYS.label("alchemy")
	elif host.patrol:
		note="继续查验巡逻标记，清出通往小队的路。"
	elif host.road:
		note="找断层石堆取样，或完成事件，就能再调一招。" if host.field.quality_battle.field_mix.size()==1 and host.field.quality_battle.active.size()<4 else "把追兵引离蛛丝，找区域事件探查首领门。"
	elif host.revisit:
		note="采样或完成事件，再调一招。" if host.field.quality_battle.field_mix.size()==1 and host.field.quality_battle.active.size()<4 else "完成两个不同区域的事件，首领门就会显形。"
	elif host.field.quality_battle.field_mix.size()>=2:
		note=host.hunt_tip()
	elif host.field.quality_battle.active.size()>=4:
		note=host.hunt_tip()
	else:
		note="完成事件或升到 3 级，可以调和第二招。"
	if paired:
		note="让两招在 4 秒内命中同一目标。"+("靠近首领门，可封存回春露。" if host.errand else "带满五种成药后，双药反应会改为五槽共鸣。")
	text_at(note,298,16,PAPER)
	button("Close","试试新搭配",260,350,280,close_mix,true)

func close_mix():
	hide()
	get_tree().paused=false
	queue_free()

func spring(g):
	begin(g,"mix","格雷弗德外围   /   雾泉 · 本趟限选一次","泉眼里浮着一圈黑斑")
	get_tree().paused=true
	var battle=g.field.quality_battle
	var paired:=preload("res://scripts/trial_battle.gd").can_react(battle.active)
	text_at("黑斑遇热翻涌，碰到苔叶却沉了底。要把它留在哪儿？",116,16,PAPER)
	var jars:=["雾苔过滤","蒸馏带走","催化双药"]
	var uses:=["本趟多抵挡 16 点伤害","露水、雾苔各带回一份","反应伤害提高 50%" if paired else "先配出双药反应"]
	for i in 3:
		var x:=152+i*248
		image_at(ART.ingredient(["mist_moss","dew","fire_powder"][i]),x,157,75)
		glints(Vector2(x,195),true)
		text_at(uses[i],250,15,MINT,x-119,238)
		var b=button("Water"+str(i),jars[i],x-105,305,210,_treat.bind(["clear","pure","spark"][i]),i==0)
		b.disabled=i==2 and not paired
	text_at("取样后，双药反应可封住再战时的第二轮扇弹。Esc 暂离。",391,15,GOLD)

func _treat(method:String):
	if resolved or not host.treat_water(method): return
	resolved=true
	begin(host,"mix","野外手记   /   雾泉","黑斑散了，石缝却还在冒泡")
	image_at(ART.ingredient("dew"),400,136,95)
	glints(Vector2(400,186),true)
	text_at({"clear":"滤出的苔膜贴上袖口。本次探险多抵挡 16 点伤害。","pure":"瓶底留下露水与雾苔。带回工房，刚好能炼迷雾瓶。","spark":"黑沫渗入药锅。本次探险双药的额外伤害提高 50%。"}[method],245,17,MINT)
	var hint:="雾泉已查验。本趟可继续探索，完成区域事件开启首领门。"
	if host.field.portal_ready:
		hint="雾泉已查验。首领门已开，可前往挑战。"
	elif host.errand:
		hint=host.hunt_tip()
	if host.field._water_due():
		hint="按 %s 撤离，回广场告诉村民。也可先继续探索。"%KEYS.label("herb_return")
	text_at(hint,284,16,PAPER)
	button("Close","收好硝霜",260,350,280,close_mix,true)

func gate_brew(g):
	begin(g,"mix","药屋手记   /   这一趟只能取一次","门上的雾，凝成了一滴露水")
	get_tree().paused=true
	var missing:float=maxf(0.0,g.field.max_health()-g.field.hp)
	var paired:=preload("res://scripts/trial_battle.gd").can_react(g.field.quality_battle.active)
	var reserve:bool=missing<=0 and g.field.save.get_value("trial","retry",false)
	text_at("选一剂带进首领战 · 按 Esc 暂不取用" if paired and int(g.field.save.get_value("trial","mist_losses",0))>=2 else ("封存一滴防身，还是催化双药？" if reserve else "现在喝下回春露，还是留给药锅催化？"),121,17,GOLD)
	for i in 2:
		var x:=217+366*i
		image_at(ART.ingredient("dew" if i==0 else "fire_powder"),x,155,86)
		glints(Vector2(x,197),false)
		text_at("回春露" if i==0 else "烈沸液",243,21,PAPER,x-166,332)
		text_at(("首领战缺 24 生命时自动回复 24" if reserve else ("现在恢复最多 24 点生命" if missing>0 else "生命已满")) if i==0 else ("8 秒内命中可反应，间隔缩至 3 秒" if paired else "尚未配成双药反应"),278,16,MINT,x-177,354)
	var drink=button("Dew","封存回春露" if reserve else "喝下回春露",80,329,274,_finish_gate_brew.bind("reserve" if reserve else "dew"),reserve or missing>=18 or not paired)
	drink.disabled=missing<=0 and not reserve
	var boil=button("Boil","催化这一锅",446,329,274,_finish_gate_brew.bind("boil"),paired and missing<18 and not reserve)
	boil.disabled=not paired
	if paired and int(g.field.save.get_value("trial","mist_losses",0))>=2:
		button("Ward","凝甲露 · 双药反应使下次受伤减少 14 点，不叠加",135,389,530,_finish_gate_brew.bind("ward")).size.y=38
	else:
		text_at("可反应的两招要击中同一敌人。按 Esc 暂不取用。",393,15,GOLD)

func _finish_gate_brew(kind:String):
	var f=host.field
	if resolved or not f.quality_battle.gate_brew.is_empty():return
	if kind=="reserve" and (f.hp<f.max_health() or not f.save.get_value("trial","retry",false)):return
	if kind=="dew" and f.hp>=f.max_health():return
	if kind=="ward" and int(f.save.get_value("trial","mist_losses",0))<2:return
	if kind in ["ward","boil"] and not preload("res://scripts/trial_battle.gd").can_react(f.quality_battle.active):return
	resolved=true
	f.quality_battle.gate_brew=kind
	if kind=="dew": f.heal_player(24.0)
	f.record_greyford("gate_brew",{"kind":kind,"hp":f.hp})
	close_mix()
	f._queue_quality_checkpoint()
	f.request_boss_gate()

func inspect_leaf(g):
	begin(g,"inspect","药屋手记   /   循雾寻露","哪一滴能入药？")
	get_tree().paused=true
	var order:=["gel_bead","dew","poison_sac"]
	var shift:=absi(int(g.field.terrain_seed)%3)
	for i in 3:
		var id:String=order[(i+shift)%3]
		var x:=176+i*224
		var drop=image_at(ART.ingredient(id),x,147,82)
		var float_up:=drop.create_tween().set_loops().set_trans(Tween.TRANS_SINE)
		float_up.tween_property(drop,"position:y",137.0,0.52+i*0.09)
		float_up.tween_property(drop,"position:y",147.0,0.52+i*0.09)
		var b:=button("Sample"+str(i),["左边这滴","中间这滴","右边这滴"][i],x-91,273,182,identify.bind(id))
		b.set_meta("sample",id)
		var touch:=Button.new()
		touch.flat=true
		touch.focus_mode=FOCUS_NONE
		touch.mouse_default_cursor_shape=CURSOR_POINTING_HAND
		touch.size=Vector2(138,112)
		touch.position=Vector2(x-69,126)
		touch.pressed.connect(identify.bind(id))
		book.add_child(touch)
		if i==1: b.grab_focus()
	tip=text_at("手记上写着，真正的露水泛着蓝光，尖尖的像一滴泪。",346,18,MINT)
	text_at("点一滴试试。认错也不会损失药材。",393,15,GOLD)

func identify(id:String):
	if mode!="inspect": return
	if id!="dew":
		tip.text="这是胶珠，圆滚滚的。再找找蓝色的水滴。" if id=="gel_bead" else "这是腐囊！幸好还没下锅。看看那滴蓝色的。"
		return
	host.finish_dew()
	harvest(host)

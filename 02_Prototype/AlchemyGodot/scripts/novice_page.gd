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
	image_at(ART.ingredient("mist_moss"),296,136)
	image_at(ART.ingredient("nitrate_frost"),400,136)
	image_at(ART.ingredient("dew"),504,136)
	glints(Vector2(400,165),false)
	text_at("药包已扎好，回村交给广场上的村民。" if g.field._bundle_due() else "可补充迷雾瓶，另有火粉 ×2 和硝霜 ×1 就能炼出火焰足迹",221,21,GOLD)
	text_at("返村保留金币和材料。等级、符文、野外调和会重置。",268,16,PAPER)
	text_at("继续探索可朝任意方向走，出现标记后调查渗漏点。",301,15,MINT)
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

const REPLAY=preload("res://scripts/run/road_rematch.gd")
var retry_keys:=["reserve"]

func manor_rematch(field,gate:Dictionary):
	begin(field,"retry","莉莉塔的手记   /   废弃粮仓 · 第 %d 战"%(int(field.incoming_run.get("manor_attempt",0))+1),"庄园主还剩 %s 生命"%field.boss.health_label())
	get_tree().paused=true
	var turns:int=field.boss.manor.rent_turned
	var tally:="绿穗反噬 %d"%roundi(field.boss.manor.returned_damage) if turns>0 else "先清身边的稻草人"
	if turns==0 and int(field.incoming_run.get("manor_attempt",0))>0:
		tally="别追远，喘息时靠近庄园主增伤 50%"
	text_at(tally+"   ·   "+field._manor_tip(),118,16,PAPER)
	var ground:String=field.quality_battle.ground_result(gate.quality_battle)
	var recap:="从粮仓门口再战 · 双方回满生命，保留入门时的等级、符文和样本"
	if not ground.is_empty():
		recap="本战"+ground+"  ·  门口再战，双方回满，保留等级、符文和样本"
	text_at(recap,151,16,MINT)
	retry_keys=REPLAY.manor_options(field)
	var choices:={
		"reserve":["dew","回春露","缺 24 生命时自动回复 24"],
		"boil":["fire_powder","烈沸液","双药限时 8 秒，间隔缩至 3 秒"],
		"ward":["mist_moss","凝甲露","双药触发后抵挡一击，最多 14"]}
	var extra:Array=[]
	if "mix" in retry_keys:
		extra=REPLAY.trial_mix(gate.quality_battle)
		var react:String=preload("res://scripts/trial_battle.gd").pair_summary(field.quality_battle.active+extra)
		var outcome:String="凝露回 4 点生命" if react=="凝露" else react+"增伤"
		choices.mix=["dew","临时补药","补"+SK.title(extra[0])+("和"+SK.title(extra[1]) if extra.size()==2 else "")+" · "+outcome]
	var span:=mini(320,720/retry_keys.size())
	for i in retry_keys.size():
		var kind:String=retry_keys[i]
		var item:Array=choices[kind]
		var x:=400+span*i-span*(retry_keys.size()-1)/2
		image_at(ICON.glyph(extra[0]) if kind=="mix" else ART.ingredient(item[0]),x,192,58)
		text_at(item[2],249,16,MINT,x-span/2,span,30)
		var btn=button("RetryMix" if kind=="mix" else ["RetryDew","RetryHeat","RetryWard"][i],"%d    %s再战"%[i+1,item[1]],x-span/2+14,286,span-28,_retry.bind(kind),i==0)
		btn.add_theme_color_override("font_hover_color",Color.WHITE)
	var hint:="补药代替回春露，不扣库存，回村后消散。失败这场的掉落不叠加。" if not extra.is_empty() else "再战不扣库存，失败这场的掉落不叠加。想换招式可先回村。"
	if int(gate.get("level",field.level))<3:
		hint="临时补药能配成双药，不扣库存。再战仍是 %d 级，回村重出可先升到 3 级。"%field.level if not extra.is_empty() else "再战仍是 %d 级，不扣库存。也可回村换药，下趟先升到 3 级再进门。"%field.level
	tip=text_at(hint,341,15,PAPER)
	button("RetryHome","结算回村   ·   %d 金"%field.coins,270,376,260,_retry.bind("home")).add_theme_color_override("font_hover_color",Color.WHITE)
	print("MANOR_CHOICE left=",field.boss.health_percent()," run=",gate.run_id," choices=",retry_keys)

func rematch(field,gate:Dictionary):
	var left:float=field.boss.health_percent()
	begin(field,"retry","莉莉塔的手记   /   旧商路 · 第 %d 战"%(int(field.incoming_run.get("road_attempt",0))+1),"%s还剩 %s 生命"%[field.boss.display_name,field.boss.health_label()])
	get_tree().paused=true
	var stone:bool=preload("res://scripts/alchemy/quality_gathering.gd").stone_collected(gate.get("gathering",{}).get("sites",[]))
	var uses:int=field.quality_battle.film_used
	var note:="横移躲开扇面，看到落网圈就离开。" if left>25 else "只差一点。留一次闪避给落网圈。"
	var build=field.quality_battle
	var pairs:=maxi(0,build.pair_hits-int(gate.quality_battle.get("pair_hits",0)))
	var beats:=maxi(0,build.beat-int(gate.quality_battle.get("beat",0)))
	var tally:="共鸣 %d 次"%beats if build.active.size()>=5 else "反应 %d 次"%pairs
	if build.active.size()<5 and pairs==0 and preload("res://scripts/trial_battle.gd").can_react(build.active):
		note="让两种药在 4 秒内击中首领。"
		if build.runes.rank("sk_mist_flask","follow")>0:
			note="雾跟着你走。趁首领停下，带雾靠近。"
	elif build.active.size()>=5 and beats==0:
		note="避开蛛网，撑到共鸣亮起再压上去。"
	text_at(tally+" · "+build.film_label()+" %d 次   ·   "%uses+note,117,16,PAPER)
	text_at("保留入门时的招式和等级，双方满血再战"+("  ·  石样减免 35% 首领伤害" if stone else ""),150,16,MINT)
	var change:=REPLAY.can_change_coat(gate)
	var cx:=225 if change else 400
	image_at(ART.ingredient("dew"),cx,193,58)
	text_at("缺 24 生命时自动回复 24 点，仅一次",249,16,MINT,cx-158,316,28)
	var keep:="保留镀层" if change else "保留焰镀 ×3"
	button("RetryDew","1    回春露再战 · "+keep if stone else "1    回春露再战",cx-144,287,288,_retry.bind("reserve"),true)
	if change:
		retry_keys.append("ember")
		var count:=clampi(int(gate.quality_battle.get("film_charges",0))+1,2,3)
		image_at(ART.ingredient("fire_powder"),575,193,58)
		text_at("焰镀 ×%d   ·   护膜 +8，伤害 +18"%count,249,16,GOLD,405,340,28)
		var fire=button("RetryHeat","2    加一层焰镀再战" if gate.quality_battle.get("film_tone",-1)==1 else "2    换成焰镀再战",431,287,288,_retry.bind("ember"))
		fire.add_theme_color_override("font_hover_color",Color.WHITE)
	tip=text_at("再战不扣库存。回村可换药，下次取新石样、完成 1 处事件就能再进门。",341,15,PAPER)
	button("RetryHome","结算回村   ·   %d 金"%field.coins,270,376,260,_retry.bind("home")).add_theme_color_override("font_hover_color",Color.WHITE)
	print("ROAD_CHOICE left=",left," coats=",uses," run=",gate.run_id)

func _retry(choice:String):
	if is_instance_valid(host) and mode=="retry" and book.modulate.a>0.98:
		host.choose_road_retry.call_deferred(choice)

func _input(event):
	if visible and mode=="retry":
		if event is InputEventKey and event.pressed and not event.echo:
			if event.keycode>=KEY_1 and event.keycode<KEY_1+retry_keys.size():
				_retry(retry_keys[event.keycode-KEY_1])
			elif event.is_action_pressed("ui_cancel"): book.get_node("RetryHome").grab_focus()
			elif event.is_action_pressed("interact"):
				var focused=get_viewport().gui_get_focus_owner()
				if focused is Button and focused.get_parent()==book: focused.pressed.emit()
			else: return
			get_viewport().set_input_as_handled()
		return
	if visible and mode=="assay":
		if event.is_action_pressed("ui_cancel"):
			get_viewport().set_input_as_handled()
			if not resolved: close_mix()
		elif event.is_action_pressed("interact") and not event.is_echo():
			get_viewport().set_input_as_handled()
			# A second F during the page turn must not silently skip a discovery.
			if book.modulate.a>=0.99: _use_drop(-1)
		elif event is InputEventKey and event.pressed and not event.echo and event.keycode in [KEY_1,KEY_2]:
			get_viewport().set_input_as_handled()
			if book.modulate.a>=0.99: _use_drop(0 if event.keycode==KEY_1 else 1)
		return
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
	"sk_fire_oil":["铺路","配迷雾瓶，让追兵在火里多待一会儿。"],
	"sk_soul_needle":["追击","贴着射程边缘绕行，持续打首领。"],
	"sk_mist_flask":["减速","绕着雾跑，把追兵留在火路里。"],
	"sk_brittle_mark":["易伤","搭配魂针和普攻，趁机连续命中。"],
	"sk_magnesium_ribbon":["横扫","把追兵引到一侧，一次多打几只。"]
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
		return "趁敌人脆弱时，让魔法弹接连命中。"
	return METHODS[id][1]

func mix(g):
	var options:Array=g.mix_options()
	var battle=g.field.quality_battle
	var names:=PackedStringArray(["魔法弹"])
	for id in battle.active: names.append(SK.title(id))
	var quick:=can_quick_mix(g)
	var prompt:="下方可一键调两招 · 不扣库存" if quick else ("任选一招，也可直接找露水" if g.first_trip else "用余料调一招")
	var first_dose:bool=g.errand and not g.first_trip and battle.active.is_empty() and not quick
	if first_dose: prompt="先调一招，再试试搭配"
	if g.errand and options and battle.field_mix.size()==1: prompt="再调一招 · 看看能配出什么"
	if battle.root_partner() in options and not quick:
		prompt="迷雾瓶让霜阵多冻 1 秒" if battle.root_tone=="trace" else "火焰足迹让火线追击再加 6"
	begin(g,"mix","野外调和   /   仅本次探险",prompt if options else "这次的搭配")
	get_tree().paused=true
	text_at("已带  ·  "+"  +  ".join(names),113,17,GOLD)
	if options:
		for i in options.size():
			var id:String=options[i]
			var x:int=217+366*i
			image_at(ICON.glyph(id),x,155,66)
			text_at(SK.title(id)+" · "+METHODS[id][0],217,20,PAPER,x-168,336)
			text_at(SK.TUNING[id].description,252,16,PAPER,x-170,340)
			var effect:=_pairing(id,battle.active)
			if first_dose:
				effect="再配迷雾瓶 · 凝露回 4 点生命" if id=="sk_soul_needle" else "再配迷雾瓶 · 蒸爆追加 18 伤害"
			if id==battle.root_partner() and preload("res://scripts/trial_battle.gd").can_react(battle.active+[id]):
				effect="双药反应后，冷滴可再冻一批" if battle.root_tone=="trace" else "双药反应后，热滴可再烧一批"
			text_at(effect,279,15,MINT,x-170,340)
			button("Mix"+str(i),"调和"+SK.title(id),x-137,329,274,choose_mix.bind(id),i==0)
		if quick:
			button("RetryHeal","一键调两招 · 魂针＋迷雾回血",64,386,306,quick_mix.bind("sk_soul_needle")).size.y=39
			button("RetryOil","火焰足迹＋迷雾瓶 · 蒸爆",430,386,306,quick_mix.bind("sk_fire_oil")).size.y=39
		elif first_dose:
			var when:="选好后" if g.second_mix_ready() else "完成一次区域事件或升到 3 级后"
			text_at("%s，再按 %s 配第二招。临时药不扣库存，回村消散。"%[when,KEYS.label("alchemy")],393,15,GOLD)
		elif g.first_trip:
			text_at("临时药不扣库存，回村消散。采齐药材后，可带回村交给广场的村民。",393,15,GOLD)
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
		if g.tracking:
			text_at("采一份样本或完成事件，还能再调一招。" if more else ("已带满五招，五槽共鸣替代双药反应。" if battle.active.size()==5 else "本次调和已满，招式可带入首领战。"),246,18,PAPER)
			text_at("首领门已开，靠近后决定是否进入。" if g.field.portal_ready else "前往还没记过的区域。完成事件，收集首领线索。",286,16,MINT)
			button("Close","继续探索",260,350,280,close_mix,true)
			return
		if g.revisit or g.road:
			text_at("采一份样本或完成事件，就能再调一招。" if more else "本次调和已满，招式可带入首领战。",246,18,PAPER)
			text_at("首领门已开，靠近后决定是否进入。" if g.field.portal_ready else ("带着新石样，在 %d 个区域各完成一次事件。"%g.field.road_goal() if g.road else "完成两个不同区域的事件，首领门就会显形。"),286,16,MINT)
			button("Close","继续探索",260,350,280,close_mix,true)
			return
		text_at("完成一次区域事件，或升到 3 级，就可以再调和一次。" if more else ("烈沸液已生效，双药反应间隔 3 秒。" if battle.gate_brew=="boil" else "调和会带进首领战。反应后等 5 秒可再次触发。"),246,18,PAPER)
		text_at("靠近首领门再决定是否挑战。" if g.field.portal_ready else g.hunt_tip(),286,16,MINT)
		button("Close","继续探索",260,350,280,close_mix,true)

static func can_quick_mix(g) -> bool:
	return g.errand and not g.first_trip and g.field.quality_battle.active.is_empty() and (g.field.save.get_value("trial","retry",false) or (g.field.get("portal_ready") and g.second_mix_ready()))

func quick_mix(id:String):
	if resolved or not can_quick_mix(host): return
	if id not in ["sk_soul_needle","sk_fire_oil"] or not host.add_sample(id): return
	choose_mix("sk_mist_flask",true)

func choose_mix(id:String, paired:=false):
	if resolved or not host.add_sample(id): return
	resolved=true
	var effect:=_pairing(id,host.field.quality_battle.active)
	host.field.show_pickup_notice(("双药已备好" if paired else SK.title(id)+"已加入")+" · "+effect)
	close_mix()

func close_mix():
	hide()
	get_tree().paused=false
	queue_free()

func spring(g):
	begin(g,"mix","格雷弗德外围   /   雾泉 · 本趟限选一次","泉眼里浮着一圈黑斑")
	get_tree().paused=true
	var battle=g.field.quality_battle
	var paired:=preload("res://scripts/trial_battle.gd").can_react(battle.active)
	var full:bool=battle.active.size()>=5
	text_at("黑斑遇热翻涌，碰到苔叶却沉了底。要把它留在哪儿？",116,16,PAPER)
	var jars:=["雾苔过滤","蒸馏带走","催化双药"]
	var uses:=["本趟多抵挡 16 点伤害","露水、雾苔各带回一份","反应伤害提高 50%" if paired else ("五槽已转为共鸣" if full else "先配出双药反应")]
	for i in 3:
		var x:=152+i*248
		image_at(ART.ingredient(["mist_moss","dew","fire_powder"][i]),x,157,75)
		glints(Vector2(x,195),true)
		text_at(uses[i],250,15,MINT,x-119,238)
		var b=button("Water"+str(i),jars[i],x-105,305,210,_treat.bind(["clear","pure","spark"][i]),i==0)
		b.disabled=i==2 and not paired
	var advice:="取样后，在首领战触发双药反应，可打断一次封垄。"
	if g.revisit: advice="取样后，双药反应可打断下次封垄。"
	if not paired: advice="五槽已转为共鸣。可选过滤防身或蒸馏带回村。" if full else "可选过滤防身或蒸馏带回村。配出双药后还能打断封垄。"
	text_at(advice+"Esc 暂离。",391,15,GOLD)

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
	button("Close","收好水样",260,350,280,close_mix,true)

func gate_brew(g):
	begin(g,"mix","药屋手记   /   这一趟只能取一次","门上的雾，凝成了一滴露水")
	get_tree().paused=true
	var missing:float=maxf(0.0,g.field.max_health()-g.field.hp)
	var paired:=preload("res://scripts/trial_battle.gd").can_react(g.field.quality_battle.active)
	var ward:=preload("res://scripts/trial_battle.gd").ward_at_gate(g.field)
	var reserve:bool=missing<=0.0
	var full:bool=g.field.quality_battle.active.size()>=5
	var title:="封存回春露，还是催化双药？" if reserve else "喝下回春露，还是催化双药？"
	if not paired: title="封存一滴露水，进门后自动疗伤。" if reserve else "有伤在身，喝下回春露再进门。"
	elif ward: title="三选一 · 回春露回血，烈沸液催化，凝甲露挡伤"
	text_at(title,121,17,GOLD)
	for i in 2:
		var x:=217+366*i
		image_at(ART.ingredient("dew" if i==0 else "fire_powder"),x,155,86)
		glints(Vector2(x,197),false)
		text_at("回春露" if i==0 else "烈沸液",243,21,PAPER,x-166,332)
		text_at(("首领战缺 24 生命时自动回复 24" if reserve else ("现在恢复最多 24 点生命" if missing>0 else "生命已满")) if i==0 else ("8 秒内命中可反应，间隔缩至 3 秒" if paired else ("五槽共鸣 · 烈沸液只催化双药" if full else "尚未配成双药反应")),278,16,MINT,x-177,354)
	var drink=button("Dew","封存回春露" if reserve else "喝下回春露",80,329,274,_finish_gate_brew.bind("reserve" if reserve else "dew"),reserve or missing>=18 or not paired)
	drink.disabled=missing<=0 and not reserve
	var boil=button("Boil","催化这一锅",446,329,274,_finish_gate_brew.bind("boil"),paired and missing<18 and not reserve)
	boil.disabled=not paired
	if ward:
		button("Ward","凝甲露 · 触发双药后，下次受伤最多减 14，不叠加",135,389,530,_finish_gate_brew.bind("ward")).size.y=38
	else:
		var foot:="五槽共鸣照常生效。" if full else ("两招命中同一敌人触发双药。" if paired else "这趟也可以只用回春露。")
		text_at(foot+"按 Esc 暂不取用。",393,15,GOLD)

func _finish_gate_brew(kind:String):
	var f=host.field
	if resolved or not f.quality_battle.gate_brew.is_empty():return
	if kind not in ["reserve","dew","boil","ward"]:return
	if kind=="reserve" and f.hp<f.max_health():return
	if kind=="dew" and f.hp>=f.max_health():return
	if kind=="ward" and not preload("res://scripts/trial_battle.gd").ward_at_gate(f):return
	if kind=="boil" and not preload("res://scripts/trial_battle.gd").can_react(f.quality_battle.active):return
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
	close_mix()

var assay_id:=-1
var dish

func drop_test(ev,site:Array,options:Array):
	assay_id=ev.next_instance
	var root:bool=options[0].site=="seep"
	var terrain:bool=options[0].site in ["rut","bloom"]
	var mapped:=root or terrain
	var stone:bool=ev.field.level_id==&"trade_road_02" and ev.field.quality_gathering._road_sampled()
	begin(ev,"assay","莉莉塔的手记   /   野外滴试",site[0])
	get_tree().paused=true
	text_at("第一株自己选。先采哪边，粮仓哪边就长出霜阵或火线。" if root else site[1],115,17,PAPER)
	dish=preload("res://scripts/world_events/drop_dish.gd").new()
	dish.position=Vector2(340,162)
	dish.size=Vector2(120,120)
	book.add_child(dish)
	if mapped and ev.uses_streamed_objectives():
		var points:Array=ev._mechanic_sites()
		dish.set_roots(points,ev.center,ev.Assay.farthest(points,ev.field.player.position))
	if dish.marks.is_empty(): image_at(ART.ingredient(site[2]),400,191,62)
	var caption:String={"seep":"白根分布","rut":"车辙分布","bloom":"夜灯花分布"}.get(options[0].site,"")
	text_at(caption if not dish.marks.is_empty() else ("石粉回镀" if stone else "现场取材"),281,16,MINT)
	text_at("不消耗库存",305,14,PAPER)
	for i in 2:
		var x:=181+438*i
		var o:Dictionary=options[i]
		var edge:=MINT if i==0 else GOLD
		var card:=Panel.new()
		book.add_child(card)
		card.position=Vector2(x-139,161)
		card.size=Vector2(278,202 if stone or mapped else 188)
		card.mouse_filter=MOUSE_FILTER_IGNORE
		card.add_theme_stylebox_override("panel",box("fff3d466",edge+"70",1))
		image_at(ART.ingredient("dew" if i==0 else "fire_powder"),x,164 if mapped else 168,42 if mapped else 58)
		var flask:="迷雾瓶" if i==0 else "火焰足迹"
		var bonus:=flask+"在身 · 护膜 +8" if o.boost else "带"+flask+"可额外获得 8 点护膜"
		if ev.field.save.has_section_key("field_assays",o.site+str(i)):
			text_at("已收录",171,13,edge,x+54,76,26)
		if root:
			text_at("两处各 3 秒 · 共站 7 秒" if i==0 else "三处各 1 秒 · 共站 4 秒",205,16,PAPER,x-138,276,24)
			text_at("站稳取样时减伤一半" if i==0 else "每次采完，疾行 2.5 秒",227,15,edge,x-137,274,24)
			text_at("粮仓 · 首批稻草人冰封 3 秒" if i==0 else "粮仓 · 首批稻草人失去 35% 生命",329,15,edge,x-139,278,28)
		elif terrain:
			text_at(ev.Assay.steps(o,ev.uses_streamed_objectives()),204,15,PAPER,x-138,276,24)
			text_at(ev.Assay.terrain_hint(o),227,14,edge,x-138,276,24)
		else:
			text_at(ev.Assay.steps(o,ev.uses_streamed_objectives()),222,15,PAPER,x-138,276,28)
		if stone:
			bonus="当场 · "+flask+"护膜 +8" if o.boost else "当场 · 带"+flask+"可得 8 点护膜"
		if mapped:
			var power:=("入阵冻 %d 秒"%(3 if o.boost else 2)) if i==0 else ("过线再打 +%d"%(18 if o.boost else 12))
			bonus=power+(" · 护膜 +8" if o.boost else (" · 迷雾瓶可冻 3 秒" if i==0 else " · 火焰足迹可达 +18"))
		text_at(bonus,248,14,edge,x-137,274,26)
		if stone:
			text_at("首领战 · 冰镀护膜 +12" if i==0 else "首领战 · 焰镀护膜 +8，伤害 +18",331,14,edge,x-139,278,28)
		elif terrain and not o.boost:
			text_at(("迷雾瓶" if i==0 else "火焰足迹")+"可额外获得 8 点护膜",331,14,edge,x-139,278,28)
		var btn=button("Drop"+str(i),"%d   %s"%[i+1,o.title],x-118,279 if mapped else 282,236,_use_drop.bind(i))
		btn.add_theme_stylebox_override("normal",box("185a51" if i==0 else "923e19","d4a85b",2))
		btn.add_theme_color_override("font_color",Color("fff4d9"))
		btn.add_theme_color_override("font_hover_color",Color.WHITE)
		btn.mouse_entered.connect(dish.preview.bind(i))
		btn.focus_entered.connect(dish.preview.bind(i))
		if i==0: btn.grab_focus()
	button("NoDrop",("不用滴试" if root else "直接行动")+"  ["+KEYS.label("interact")+"]",270,365,260,_use_drop.bind(-1))
	if stone:
		text_at("以最后一次滴试为准",372,14,MINT,20,250)
		text_at("完成后可用 %d 次  ·  "%mini(3,maxi(2,ev.field.quality_battle.film_charges+1))+ev.field.quality_battle.film_trigger(),412,14,PAPER,40,720,22)
	elif root:
		text_at("含回中央取样架停 1 秒",371,15,MINT,30,228)
		text_at("冷滴配迷雾瓶，热滴配火焰足迹。进粮仓触发双药反应或五槽共鸣，可再影响一批。",415,14,PAPER,44,712,20)
	else:
		text_at("首次完成得样本",371,15,MINT,36,220)
		if terrain: text_at("冷滴自动完成雪花标记处。热滴要跑三处，顺序自定。",415,15,PAPER,44,712,20)
	text_at("Esc  暂时离开",371,15,GOLD,556,196)

func _use_drop(slot:int):
	if resolved: return
	resolved=true
	if slot>=0 and dish.motion:
		dish.preview(slot)
		var tw=create_tween()
		tw.tween_property(dish,"scale",Vector2.ONE*1.09,0.15).set_trans(Tween.TRANS_SINE)
		dish.pivot_offset=dish.size/2
		tw.tween_property(dish,"scale",Vector2.ONE,0.18)
		await tw.finished
	if is_instance_valid(host.field) and not host.field.ended:
		host.choose_assay(assay_id,slot)
	close_mix()

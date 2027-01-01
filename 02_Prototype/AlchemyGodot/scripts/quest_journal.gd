extends CanvasLayer

const Assay=preload("res://scripts/world_events/assay.gd")
const Keys=preload("res://scripts/settings/controls.gd")
const Pairs=preload("res://scripts/trial_battle.gd")
const STYLE := preload("res://scripts/hd2d/town_style.gd")
const UI := preload("res://scripts/hd2d/regions/entry_folio.gd")
const ART := preload("res://scripts/hd2d/alchemy_art.gd")
const F := UI.F
const INPUT_LINE := preload("res://scripts/hd2d/input_line.gd")
const REGIONS := ["格雷弗德外围","巡逻小路","旧商路 · 蛛巢","旧商路 · 药箱","旧商路 · 车辙","旧商路 · 断桥","贵族庄园"]

class Album extends ColorRect:
	var book := Control.new()

var page:Album
var field
var reading:=false
var _selected := 0
var _details := false

func _ready():
	name="QuestJournal"
	layer=85
	process_mode=Node.PROCESS_MODE_ALWAYS
	field=get_parent()

func _exit_tree():
	if reading: get_tree().paused=false

func _input(event):
	if not event is InputEventKey or not event.pressed: return
	if reading:
		get_viewport().set_input_as_handled()
		if event.echo: return
		if Keys.pressed(event,"journal"):
			close()
		elif event.is_action_pressed("ui_cancel"):
			if _details: _album()
			else: close()
		elif event.keycode in [KEY_UP, KEY_DOWN]:
			_select(wrapi(_selected + (1 if event.keycode==KEY_DOWN else -1), 0, Assay.SITES.size()))
		elif event.keycode in [KEY_TAB, KEY_LEFT, KEY_RIGHT]:
			var notes:=page.book.find_children("Note*", "Button", false, false)
			if page.book.has_node("CurrentQuest"):
				notes.append(page.book.get_node("CurrentQuest"))
			if not notes.is_empty():
				var direction:=-1 if event.keycode==KEY_LEFT or event.shift_pressed else 1
				notes[wrapi(notes.find(get_viewport().gui_get_focus_owner())+direction,0,notes.size())].grab_focus()
		elif event.is_action_pressed("ui_accept"):
			var button := get_viewport().gui_get_focus_owner() as Button
			if button and page.book.is_ancestor_of(button): button.pressed.emit()
		return
	if event.echo or not Keys.pressed(event,"journal") or get_tree().paused: return
	if not field.stage_active or not field.startup_complete or field.ended or get_tree().current_scene!=field: return
	if field.combat:
		var hud=field.get_node_or_null("Interface/CombatHUD")
		if field.world_controls_blocked() or field._story_queue_overlay_open() or (hud and not hud.panel.is_empty()): return
	elif field.quest_ui_suppressed() or field.has_node("StarterChoice"): return
	get_viewport().set_input_as_handled()
	open()

func close():
	if not reading: return
	reading=false
	page.hide()
	get_tree().paused=false

# Keep the assay index and its keyboard focus. The header links to the live objective.
func open():
	if not page:
		page=Album.new()
		add_child(page)
		page.name="AssayIndex"
		page.color=Color("#16111ae8")
		page.material = F.IMPRINT
		page.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		page.add_child(page.book)
		page.resized.connect(_fit)
		page.book.draw.connect(_draw_album)
		_fit()
	reading=true
	get_tree().paused=true
	page.show()
	_album()

func _fit():
	STYLE.fit(page.book,page.size)

func _select(index:int):
	_selected=index
	_album()

func _found(index:int, slot:int) -> bool:
	return field.save.has_section_key(Assay.NOTES,Assay.SITES.keys()[index]+str(slot))

func _draw_album():
	var book:=page.book
	var reading_task:=book.has_node("QuestProgress")
	STYLE.heading(book,"任务手记" if reading_task else "滴试图鉴")
	STYLE.rail(book,352)
	if not reading_task:
		STYLE.shade(book,Rect2(42,168+_selected*57,275,46),Color("#d6a66d48"),Color.TRANSPARENT)
		book.draw_rect(Rect2(42,168+_selected*57,3,46),STYLE.GOLD)
	book.draw_line(Vector2(414,225),Vector2(1190,225),STYLE.LINE)
	if not _details:
		for slot in 2:
			var found:=_found(_selected,slot)
			var center:=Vector2(605+slot*370,383)
			var tex:=ART.ingredient(Assay.SITES.values()[_selected][2]) if found else ART.instrument("sealed")
			STYLE.ring(book,center,95,F.MINT if slot==0 and found else F.GOLD,found)
			book.draw_texture_rect(tex,Rect2(center-Vector2(42,42),Vector2(84,84)),false,Color.WHITE if found else STYLE.SOFT)
	F.keys(book,["↑↓|切换地点","Esc|返回图鉴"] if _details else ["↑↓|切换地点","Tab|切换选项","Enter|查看","Esc|关闭图鉴"])

func _layout():
	var book:=page.book
	for child in book.get_children():
		book.remove_child(child)
		child.queue_free()
	book.queue_redraw()
	UI.label(book,Rect2(44,100,250,40),"野外滴试",20)
	for i in Assay.SITES.size():
		var known:=_found(i,0) or _found(i,1)
		var title:String=Assay.SITES.values()[i][0] if known else REGIONS[i]
		var b:=UI.button(book,Rect2(60,168+i*57,266,46),("◆   " if known else "◇   ")+title,17)
		b.alignment=HORIZONTAL_ALIGNMENT_LEFT
		b.add_theme_color_override("font_color",STYLE.GOLD if i==_selected else (STYLE.IVORY if known else STYLE.SOFT))
		b.pressed.connect(_select.bind(i))

func _album():
	_details=false
	_layout()
	var book:=page.book
	var key:String=Assay.SITES.keys()[_selected]
	var data:Array=Assay.SITES[key]
	var count:=int(_found(_selected,0))+int(_found(_selected,1))
	UI.label(book,Rect2(414,110,550,48),data[0] if count else REGIONS[_selected],27)
	UI.label(book,Rect2(1050,110,155,48),"已记录  %d / 2"%count,17,F.GOLD,true)
	UI.label(book,Rect2(414,164,776,46),data[1] if count else "完成当地的野外滴试，即可记录配方。",17,STYLE.SOFT)
	var has_focus:=false
	for slot in 2:
		var x:=605+slot*370
		var found:=_found(_selected,slot)
		var o:=Assay.option(key,slot,[])
		UI.label(book,Rect2(x-162,499,324,46),o.title if found else "尚未记录",20,(F.MINT if slot==0 else F.GOLD) if found else STYLE.SOFT,true)
		if found:
			var button:=UI.button(book,Rect2(x-94,570,188,48),"查看记录")
			button.name="Note"+str(_selected)+str(slot)
			F.action(button,true,18)
			button.pressed.connect(_read_note.bind(data,o))
			if not has_focus:
				button.grab_focus()
				has_focus=true
	var task:Dictionary=_field_task() if field.combat else field._town_task_definition()
	if not task.is_empty():
		var title:="任务详情  ›  "+str(task.get("title",""))
		var objective:=UI.button(book,Rect2(216,12,1024,46),title,17)
		objective.name="CurrentQuest"
		objective.clip_text=true
		objective.tooltip_text="查看任务进度和炼金建议"
		F.action(objective,false,17)
		objective.pressed.connect(_read_task.bind(task))
		if not has_focus: objective.grab_focus()

func _read_task(task:Dictionary):
	_details=true
	_layout()
	UI.label(page.book,Rect2(414,110,776,48),str(task.get("title","当前任务")),27,F.GOLD)
	var progress:=UI.label(page.book,Rect2(414,165,776,45),_record(),17,STYLE.SOFT)
	progress.name="QuestProgress"
	var description:=str(task.get("description",""))
	if task.has("detail"): description+="\n"+str(task.detail)
	line(description,240,20,64,F.PAPER)
	var tip:=str(task.get("next",""))
	if tip.is_empty() and not field.combat: tip=_next(str(task.get("id","")))
	line(tip,305,18,68,F.MINT)
	var recipe:=_formula()
	line(recipe[0],392,19,56,F.GOLD)
	line(recipe[1],452,17,82,F.PAPER)
	_back_button()

func _read_note(data:Array,o:Dictionary):
	_details=true
	_layout()
	UI.label(page.book,Rect2(414,110,590,48),o.title,27,F.GOLD)
	UI.label(page.book,Rect2(414,165,760,45),data[0],19)
	line(Assay.terrain_hint(o) if o.site in ["rut","bloom"] else data[1],243,17,58,F.PAPER)
	var method:String=Assay.steps(o,true)
	if o.site=="seep": method+="，最后回中央取样架站稳 1 秒"
	line(method,305,20,68,F.MINT)
	var benefit:="带上%s，滴试时额外获得 8 点护膜。"%("迷雾瓶" if o.choice==0 else "火墙")
	if o.site=="seep": benefit="带%s滴试得 8 点护膜。带它进粮仓，触发双药或五槽共鸣，可再影响一批。"%("迷雾瓶" if o.choice==0 else "火墙")
	if o.site in ["rut","bloom"]:
		benefit="引敌入阵冻 2 秒，迷雾瓶可冻 3 秒并得 8 点护膜。" if o.choice==0 else "过线追击 +12，火墙可达 +18 并得 8 点护膜。"
	line(benefit,379,17,68,F.GOLD)
	if o.site=="seep":
		line("首株定霜阵方向。引敌入阵冻 2 秒，带迷雾瓶冻 3 秒。首批稻草人另冻 3 秒。" if o.choice==0 else "首株定火线方向。敌人过线再打 +12，带火墙 +18。首批稻草人失去 35% 生命。",458,17,76,F.MINT)
	if o.site in ["silk","chest","rut","bridge"]:
		line("先取石样，再完成滴试。首领战获得"+("冰镀，每次护膜 +12。" if o.choice==0 else "焰镀，每次护膜 +8、伤害 +18。"),458,17,76,F.MINT)
	_back_button()

func _back_button():
	var button:=UI.button(page.book,Rect2(414,570,188,48),"返回图鉴")
	button.name="BackToAlbum"
	F.action(button,true,18)
	button.pressed.connect(_album)
	button.grab_focus()

func line(copy:String,y:int,px:int,h:int,tint:Color):
	var label := INPUT_LINE.new()
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_size_override("font_size",px)
	label.add_theme_color_override("font_color",tint)
	label.add_theme_constant_override("line_spacing",4)
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	UI.put(page.book,label,Rect2(414,y,776,h))
	label.set_copy(copy)

func _record() -> String:
	var entries:=PackedStringArray()
	if not field.town_done(&"V04"):
		for step in [["V01","探访药屋"],["V02","询问村民"],["c01_cleared","近郊异变"],["V03","报告队长"],["V04","检查药台"]]:
			entries.append(("◆ " if field.town_done(StringName(step[0])) else "◇ ")+step[1])
	elif not field.town_done(&"V05"):
		for step in [["V04","唤醒旧书"],["c02_cleared","救回小队"],["V05","药屋前对话"]]:
			entries.append(("◆ " if field.town_done(StringName(step[0])) else "◇ ")+step[1])
	elif field.save.get_value("trial","clear_trade_road_02",false):
		for step in [["trade_road_02","旧商路"],["manor_03","贵族庄园"],["pilgrimage_04","朝圣路"],["capital_05","王都下城"]]:
			entries.append(("◆ " if field.save.get_value("trial","clear_"+step[0],false) else "◇ ")+step[1])
	else:
		for item in [["reported","报告水情"],["road_sample","取得石样"],["road_report","出示石样"],["clear_trade_road_02","商路首领"]]:
			var done:bool=field.save.get_value("trial",item[0],false)
			if item[0]=="road_sample" and field.carrying_road_sample(): done=true
			entries.append(("◆ " if done else "◇ ")+item[1])
	return "    ".join(entries)

func _next(id:String) -> String:
	match id:
		"V01","V02","V03","V04","V05","herb_delivery","spring_report","road_report": return "跟随菱形标记，到目标身旁按 {key:interact} 交互。"
		"salt": return "选「技能炼金」，变剂槽留空。炼成火球后可选「加入下次出战」，再去高台雾门。"
		"salt_supply": return "需要火粉和露水。在工房选已有的材料，点缺少的搭配材料追踪来源。"
		"town_c01_gate":
			if field.save.get_value("trial","retry",false):
				return "进外围约 8 秒后首领门会出现。不必重查白根，可先调和。"
			if field.save.get_value("trial","foraged",false):
				return "在外围找冒黑雾的取样架，调查白根。首领门出现后可先整备再挑战。"
			return Pairs.missing_herbs(field.save)+"。野外调和可跳过，采齐后按 {key:herb_return} 返村。"
		"town_c02_gate": return "雾门选巡逻小路，追查哨点。可试火球配迷雾瓶。"
		"road_lead": return "取样后可按 {key:herb_return} 撤离。也可以直接挑战首领，不必来回跑。"
		"road_retry": return "带新石样进门，生命至少恢复到 65%，护膜减免 35% 首领伤害。"
		"spring": return "进格雷弗德外围后看雾泉方位，处理泉水后回广场找村民。"
	return "到高台雾门按 {key:interact} 选关。可以另选目的地。"

func _in_granary() -> bool:
	return field.combat and is_instance_valid(field.boss) and field.boss.manor != null

func _field_task() -> Dictionary:
	if _in_granary():
		return {"title":"击败庄园主","description":"先清身边的稻草人。按 {key:dodge} 闪出扇面，趁喘息靠近庄园主，增伤 50%。","next":"五槽共鸣染绿三份租粮，收租时反噬首领。" if field.quality_battle and field.quality_battle.active.size()==5 else ("双药反应染绿两份租粮，收租时反噬首领。" if field.quality_battle and Pairs.can_react(field.quality_battle.active) else "金穗会被收成护盾。先打稻草人，胜利后进回村门。")}
	var g=field.quality_gathering
	if g and g.patrol:
		if field.town_done(&"c02_cleared"):
			return {"title":"重走巡逻小路","description":"\n".join(g.route.marked_text.split("\n").slice(0,2)),"next":"给哨兵换药，查验路标，再去林间扫清伏兵。"}
		return {"title":"队长和小队在哪儿？","description":"\n".join(g.route.marked_text.split("\n").slice(0,2)),"next":"先找哨兵，查验三处路标。赶到呼救处击退魔物，救出队长。"}
	if field.level_id==&"trade_road_02_boss" and field.quality_battle and field.quality_battle.film_charges>0:
		var extra:="再战护膜另减伤 35%。" if field.road_shielded() else ""
		return {"title":"%s · 剩 %d 次"%[field.quality_battle.film_label(),field.quality_battle.film_charges],"description":field.quality_battle.film_trigger()+"。"+field.quality_battle.film_effect()+"。","next":extra+"横向躲扇面，提前走出落网圈。"}
	if field.road_shielded():
		return {"title":"石粉护膜生效","description":"首领伤害降低 35%。横移躲开扇面蛛丝，提前走出落网圈。","next":"护膜仅持续到这次战斗结束。"}
	if field.level_id==&"manor_03_boss":
		return {"title":"击败赤斑菇","description":"每隔一轮，一颗孢子会盯上你的落脚处。看见脚下的圈就走开。","next":"从孢子圈之间的缺口绕回去，预警固定后不会追你。"}
	if field.stage_is_boss:
		return {"title":"击败首领","description":"留意蓄力和地面预警，按 {key:dodge} 闪避。","next":"胜利后走进回村门结算。"}
	if field.portal_ready:
		if g and g.errand and Pairs.ward_at_gate(field):
			return {"title":"首领门已现身","description":"靠近蓝门按 {key:interact}，点「取雾露」可选凝甲露。","next":"触发双药反应后，下一击最多抵挡 14。也可继续探索。"}
		return {"title":"首领门已现身","description":"跟随门的标记，靠近后按 {key:interact} 查看挑战选项。","next":"也可以先留在这里提升等级，准备好再进门。"}
	var progress:int=field.boss_gate_progress.completed.size() if field.boss_gate_progress else 0
	var route:="按 {key:world_map} 查看地图，寻找不同区域的事件。"
	var follow:="已调查 %d 区，每区只计一次。第 2 区起有机会开门，第 5 区必开。"%progress
	if g and g.route.visible and not g.route.text.is_empty():
		route="\n".join(g.route.marked_text.split("\n").slice(0,2))
	if g and g.guided_departure() and not g.first_trip:
		return {"title":"回村交药" if g.errand else "野外探索","description":route,"next":g.hunt_tip()}
	if g and g.errand:
		return {"title":"替村民采药" if g.first_trip else "追查近郊异变","description":route,"next":"采齐后回村找广场村民。" if g.first_trip else g.hunt_tip()}
	if g and g.revisit:
		follow="查验雾泉后回广场告知村民。" if not field.save.get_value("trial","reported",false) else "可自由取材，或在两个不同区域各完成一个事件再战首领。"
	if g and g.road:
		if g._road_sampled():
			route=g.route.marked_text.get_slice("\n",0) if g.route.visible else route
			follow="按 {key:world_map} 查看地图。每区只计一次，带石样进门至少 65% 生命。按 {key:herb_return} 撤离。"
		else:
			follow="取样后在 %d 个区域各完成一次事件。不取样则需 2–5 区。"%field.road_goal()
	if field.level_id in [&"greyford_wilds",&"greyford_wilds_lab"]: follow="从任意首领门进入废弃粮仓，击败庄园主即可结算。"
	return {"title":"商路调查" if g and g.road else "野外探索","description":route,"next":follow}

func _formula() -> Array:
	var stock:Dictionary=field.profile_store.quality_skill_stock()
	var build=field.quality_battle
	if not field.combat or not build:
		if not field.town_done(&"V02"): return ["药屋札记","先打听妈妈的下落。手记会随你的发现更新。"]
		if not field.town_done(&"c01_cleared"):
			if field.save.get_value("trial","seal",false):
				var plan:Array=field.profile_store.quality_loadout()
				if not plan.is_empty():
					return ["已预选 %d 瓶 · 封签护身"%plan.size(),"雾门可换药，确认出战才消耗。带药进入外围可挡 18 点伤害。"]
				if field.first_mist_available():
					return ["药包的回礼 · 封签","按 {key:alchemy} 选技能炼金，露水配雾苔炼迷雾瓶。带进外围可挡 18 点伤害。\n野外再调魂针，两招先后命中同一目标就能回血。"]
				if not stock.is_empty():
					return ["药包的回礼 · 封签","在高台雾门选一瓶成药，进入外围可挡 18 点伤害。"]
				return ["空手也能出发","进外围按 {key:alchemy} 免费调和，临时药剂回村消散。"]
			return ["药屋与野外","工房的成药能带出村。野外调和只在本次探险有效。"]
		return ["工房存药  ·  %d 种可带出村"%stock.size(),"工房制药，雾门装配。迷雾瓶和火墙能触发蒸爆。\n带三至四种留第一槽，五种留前两槽。完成事件或进首领战后结算返还。"]
	var gathering=field.quality_gathering
	if gathering and gathering.first_trip and gathering.sites.size()>1 and not gathering.sites[1].get("harvested",false):
		return ["莉莉塔的采药笔记","湿地里有雾苔，白霜矿皮下有硝霜。击退矿旁魔物或完成一次事件就能采矿。"]
	if build.root_tone!="" and field.level_id==&"greyford_01":
		var tip:="触发共鸣或双药反应，下一批也会中招。" if build.root_primed() else "带%s触发双药反应或五槽共鸣，可再生效一批。"%preload("res://scripts/skills/quality_skill_catalog.gd").title(build.root_partner())
		if not build.recipe.is_empty(): tip=str(build.recipe.label)+" · "+tip
		elif Pairs.can_react(build.active): tip=Pairs.pair_summary(build.active)+" · "+tip
		if build.root_area()!="": tip=build.ground_tip()+"。\n"+tip
		return [build.root_effect(),tip]
	if not build.recipe.is_empty():
		return ["五槽共鸣  ·  "+str(build.recipe.label),"完成事件或进入首领战，结算返还前两槽。"+str(build.recipe.description)]
	if not field.trial_battle: return ["自由编排","在雾门带齐五种不同的药，开启共鸣。"]
	var combos:=Pairs.pair_summary(build.active)
	var detail:=Pairs.mix_rule(build.gate_brew=="boil") if combos else "迷雾瓶配火墙能蒸爆，配魂针能回血。野外调和只在本次探险有效，最多补到四槽。"
	if combos and not "、" in combos:
		detail=Pairs.pair_summary(build.active,true)+"。"+detail
	if build.active.size()>=4: detail+="\n在雾门带满五种药，五槽共鸣会替代双药反应。"
	return [("双药  ·  %s  /  已触发 %d 次"%[combos,build.pair_hits]) if combos else "野外调和 · 试一对能反应的药",detail]

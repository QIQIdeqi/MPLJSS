extends CanvasLayer

const Assay=preload("res://scripts/world_events/assay.gd")
const Keys=preload("res://scripts/settings/controls.gd")
const Pairs=preload("res://scripts/trial_battle.gd")
const Page=preload("res://scripts/novice_page.gd")
var page:Page
var field
var reading:=false
var replay:Control

func _ready():
	name="QuestJournal"
	layer=85
	process_mode=Node.PROCESS_MODE_ALWAYS
	field=get_parent()

func _exit_tree():
	if reading: get_tree().paused=false

func _input(event):
	if is_instance_valid(replay) or not event is InputEventKey or not event.pressed: return
	if reading:
		get_viewport().set_input_as_handled()
		if not event.echo and (Keys.pressed(event,"journal") or event.is_action_pressed("ui_cancel")):
			close()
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
	if not reading or is_instance_valid(replay): return
	reading=false
	page.hide()
	get_tree().paused=false

func open():
	if not page:
		page=Page.new()
		add_child(page)
		page.name="QuestPage"
		page.set_process_input(false)
	reading=true
	get_tree().paused=true
	var region:StringName=&"greyford_wilds" if field.level_id==&"greyford_wilds_lab" else field.level_id
	var place:String="废弃粮仓" if _in_granary() else field.level_catalog.find_level(region).display_name
	var task:Dictionary=field._town_task_definition() if not field.combat else _field_task()
	page.begin(self,"journal","莉莉塔的手记   /   "+place,task.get("title","自由探索"))
	line(task.get("description","可从高台雾门出发。"),127,20,56,page.PAPER)
	line(task.get("next",_next(task.get("id",""))),184,16,42,page.MINT)
	line(_record(),230,16,30,page.GOLD)
	var tip:=_formula()
	line(tip[0],270,20,34,page.MINT)
	line(tip[1],303,16,50,page.PAPER)
	if not field.combat and field.story_plan:
		page.button("ReadBook","重读序章",64,368,193,_read_book)
	page.button("CloseJournal","合上手记   ["+Keys.label("journal")+"]",282,368,236,close,true)
	if field.save.has_section(Assay.NOTES):
		page.button("FieldNotes","滴试图鉴  %d/%d"%[field.save.get_section_keys(Assay.NOTES).size(),Assay.SITES.size()*2],542,368,192,_album)

# Read the production book in-place. This overlay has no story completion
# callback and cannot start a second village, grant rewards or write a save.
func _read_book():
	if field.combat or not reading or not field.story_plan or is_instance_valid(replay): return
	var path:String=field.story_plan.book_path(field.story_plan.STARTUP_BOOK_ID)
	if not ResourceLoader.exists(path): return
	var book:=load(path)
	if not book or not book.validate().is_empty(): return
	replay=load("res://scenes/story/prologue.tscn").instantiate()
	replay.book=book
	replay.process_mode=Node.PROCESS_MODE_ALWAYS
	replay.completed.connect(_book_closed,CONNECT_ONE_SHOT)
	replay.back_requested.connect(_book_closed,CONNECT_ONE_SHOT)
	page.hide()
	add_child(replay)

func _book_closed():
	if not is_instance_valid(replay): return
	replay.hide()
	replay.queue_free()
	replay=null
	page.show()
	var button=page.book.get_node_or_null("ReadBook")
	if button: button.grab_focus()

func _album():
	page.begin(self,"journal","莉莉塔的手记   /   野外滴试","我试过的配方")
	var i:=0
	var regions:=["格雷弗德外围","巡逻小路","旧商路 · 蛛巢","旧商路 · 药箱","旧商路 · 车辙","旧商路 · 断桥","贵族庄园"]
	for key in Assay.SITES:
		var data:Array=Assay.SITES[key]
		var y:=124+i*33
		var known:=false
		for slot in 2:
			var found:bool=field.save.has_section_key(Assay.NOTES,key+str(slot))
			known=known or found
			if found:
				var o:=Assay.option(key,slot,[])
				var btn:=page.button("Note"+str(i)+str(slot),"◆ "+o.title,264+slot*230,y,224,_read_note.bind(data,o))
				btn.size.y=30
				btn.add_theme_font_size_override("font_size",15)
			elif slot==1 or field.save.has_section_key(Assay.NOTES,key+"1"):
				var hint:String=regions[i]
				if known or slot==0:
					hint="回外围找取样架" if key=="seep" else ("重走巡逻小路" if key=="scout" else "再访"+regions[i])
				page.text_at("◇ "+hint,y,15,page.GOLD,254+slot*230,226,30)
		page.image_at(Page.ART.ingredient(data[2]) if known else Page.ART.instrument("sealed"),68,y,30)
		page.text_at(data[0] if known else "待发现",y,16,page.PAPER,92,163,30)
		if not known: page.text_at("····················",y,15,page.GOLD,254,226,30)
		i+=1
	page.button("BackToTask","返回任务",284,368,232,open,true)

func _read_note(data:Array,o:Dictionary):
	page.begin(self,"journal","野外滴试   /   "+data[0],o.title)
	page.image_at(Page.ART.ingredient(o.sample),400,126,80)
	line(Assay.terrain_hint(o) if o.site in ["rut","bloom"] else data[1],210,17,42,page.PAPER)
	var method:String=Assay.steps(o,true)
	if o.site=="seep": method+="，最后回中央取样架站稳 1 秒"
	line(method,256,19 if o.site=="seep" else 21,36,page.MINT)
	var benefit:="带上%s，滴试时额外获得 8 点护膜。"%("迷雾瓶" if o.choice==0 else "火墙")
	if o.site=="seep": benefit="带%s滴试得 8 点护膜。带它进粮仓，触发双药或五槽共鸣，可再影响一批。"%("迷雾瓶" if o.choice==0 else "火墙")
	if o.site in ["rut","bloom"]:
		benefit="引敌入阵冻 2 秒，迷雾瓶可冻 3 秒并得 8 点护膜。" if o.choice==0 else "过线追击 +12，火墙可达 +18 并得 8 点护膜。"
	line(benefit,295,16,32,page.GOLD)
	if o.site=="seep":
		line("首株定霜阵方向。引敌入阵冻 2 秒，带迷雾瓶冻 3 秒。首批稻草人另冻 3 秒。" if o.choice==0 else "首株定火线方向。敌人过线再打 +12，带火墙 +18。首批稻草人失去 35% 生命。",327,15,30,page.MINT)
	if o.site in ["silk","chest","rut","bridge"]:
		line("先取石样，再完成滴试。首领战获得"+("冰镀，每次护膜 +12。" if o.choice==0 else "焰镀，每次护膜 +8、伤害 +18。"),327,15,30,page.MINT)
	page.button("BackToAlbum","返回图鉴",284,368,232,_album,true)

func line(copy:String,y:int,px:int,h:int,tint:Color):
	var label:=page.text_at(copy,y,px,tint,42,716,h)
	label.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	label.max_lines_visible=2
	label.text_overrun_behavior=TextServer.OVERRUN_TRIM_ELLIPSIS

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
		"V01","V02","V03","V04","V05","herb_delivery","spring_report","road_report": return "跟随菱形标记，到目标身旁按 %s 交互。"%Keys.label("interact")
		"salt","salt_supply": return "工房制成的药能带出村。野外调和的药只在当局有效。"
		"town_c01_gate":
			if field.save.get_value("trial","retry",false):
				return "进外围约 8 秒后首领门会出现。不必重查渗漏点，可先调和。"
			if field.save.get_value("trial","foraged",false):
				return "朝任意方向步行，出现标记后调查渗漏点，找到首领门。"
			return Pairs.missing_herbs(field.save)+"。野外调和可跳过，采齐后按 %s 返村。"%Keys.label("herb_return")
		"town_c02_gate": return "雾门选巡逻小路，追查哨点。可试火球配迷雾瓶。"
		"road_lead": return "取样后可按 %s 撤离。也可以直接挑战首领，不必来回跑。"%Keys.label("herb_return")
		"road_retry": return "带新石样进门，生命至少恢复到 65%，护膜减免 35% 首领伤害。"
		"spring": return "进格雷弗德外围后看雾泉方位，处理泉水后回广场找村民。"
	return "到高台雾门按 %s 选关。可以另选目的地。"%Keys.label("interact")

func _in_granary() -> bool:
	return field.combat and is_instance_valid(field.boss) and field.boss.manor != null

func _field_task() -> Dictionary:
	if _in_granary():
		return {"title":"击败庄园主","description":"先清身边的稻草人。按 %s 闪出扇面，趁喘息靠近庄园主，增伤 50%%。"%Keys.label("dodge"),"next":"五槽共鸣染绿三份租粮，收租时反噬首领。" if field.quality_battle and field.quality_battle.active.size()==5 else ("双药反应染绿两份租粮，收租时反噬首领。" if field.quality_battle and Pairs.can_react(field.quality_battle.active) else "金穗会被收成护盾。先打稻草人，胜利后进回村门。")}
	var g=field.quality_gathering
	if g and g.patrol:
		if field.town_done(&"c02_cleared"):
			return {"title":"重走巡逻小路","description":" · ".join(g.route.text.split("\n").slice(0,2)),"next":"给哨兵换药，查验路标，再去林间扫清伏兵。"}
		return {"title":"队长和小队在哪儿？","description":" · ".join(g.route.text.split("\n").slice(0,2)),"next":"先找哨兵，查验三处路标。赶到呼救处击退魔物，救出队长。"}
	if field.level_id==&"trade_road_02_boss" and field.quality_battle and field.quality_battle.film_charges>0:
		var extra:="再战护膜另减伤 35%。" if field.road_shielded() else ""
		return {"title":"%s · 剩 %d 次"%[field.quality_battle.film_label(),field.quality_battle.film_charges],"description":field.quality_battle.film_trigger()+"。"+field.quality_battle.film_effect()+"。","next":extra+"横向躲扇面，提前走出落网圈。"}
	if field.road_shielded():
		return {"title":"石粉护膜生效","description":"首领伤害降低 35%。横移躲开扇面蛛丝，提前走出落网圈。","next":"护膜仅持续到这次战斗结束。"}
	if field.level_id==&"manor_03_boss":
		return {"title":"击败赤斑菇","description":"每隔一轮，一颗孢子会盯上你的落脚处。看见脚下的圈就走开。","next":"从孢子圈之间的缺口绕回去，预警固定后不会追你。"}
	if field.stage_is_boss:
		return {"title":"击败首领","description":"留意蓄力和地面预警，按 %s 闪避。"%Keys.label("dodge"),"next":"胜利后走进回村门结算。"}
	if field.portal_ready:
		if g and g.errand and Pairs.ward_at_gate(field):
			return {"title":"首领门已现身","description":"靠近蓝门按 %s，点「取雾露」可选凝甲露。"%Keys.label("interact"),"next":"触发双药反应后，下一击最多抵挡 14。也可继续探索。"}
		return {"title":"首领门已现身","description":"跟随门的标记，靠近后按 %s 查看挑战选项。"%Keys.label("interact"),"next":"也可以先留在这里提升等级，准备好再进门。"}
	var progress:int=field.boss_gate_progress.completed.size() if field.boss_gate_progress else 0
	var route:="按 %s 查看地图，寻找不同区域的事件。"%Keys.label("world_map")
	var follow:="已调查 %d 区，每区只计一次。第 2 区起有机会开门，第 5 区必开。"%progress
	if g and g.route.visible and not g.route.text.is_empty():
		route=" · ".join(g.route.text.split("\n").slice(0,2))
	if g and g.guided_departure() and not g.first_trip:
		return {"title":"回村交药" if g.errand else "野外探索","description":route,"next":g.hunt_tip()}
	if g and g.errand:
		return {"title":"替村民采药" if g.first_trip else "追查近郊异变","description":route,"next":"采齐后回村找广场村民。" if g.first_trip else g.hunt_tip()}
	if g and g.revisit:
		follow="查验雾泉后回广场告知村民。" if not field.save.get_value("trial","reported",false) else "可自由取材，或在两个不同区域各完成一个事件再战首领。"
	if g and g.road:
		if g._road_sampled():
			route=g.route.text.get_slice("\n",0) if g.route.visible else route
			follow="按 %s 查看地图。每区只计一次，带石样进门至少 65%% 生命。%s 撤离。"%[Keys.label("world_map"),Keys.label("herb_return")]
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
					return ["药包的回礼 · 封签","按 %s 用露水和雾苔炼迷雾瓶，带进外围可挡 18 点伤害。\n野外再调魂针，两招先后命中同一目标就能回血。"%Keys.label("alchemy")]
				if not stock.is_empty():
					return ["药包的回礼 · 封签","在高台雾门选一瓶成药，进入外围可挡 18 点伤害。"]
				return ["空手也能出发","进外围按 %s 免费调和，临时药剂回村消散。"%Keys.label("alchemy")]
			return ["药屋与野外","工房的成药能带出村。野外调和只在本次探险有效。"]
		return ["工房存药  ·  %d 种可带出村"%stock.size(),"工房制药，雾门装配。迷雾瓶和火墙能触发蒸爆。\n带三至四种留第一槽，五种留前两槽。完成事件或进首领战后结算返还。"]
	var gathering=field.quality_gathering
	if gathering and gathering.first_trip and not gathering.sites[1].get("harvested",false):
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

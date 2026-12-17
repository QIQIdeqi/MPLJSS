extends CanvasLayer

const Keys=preload("res://scripts/settings/controls.gd")
const Pairs=preload("res://scripts/trial_battle.gd")
const Page=preload("res://scripts/novice_page.gd")
var page:Page
var field
var reading:=false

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
	if not reading: return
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
	var place:String=field.level_catalog.find_level(field.level_id).display_name
	var task:Dictionary=field._town_task_definition() if not field.combat else _field_task()
	page.begin(self,"journal","莉莉塔的手记   /   "+place,task.get("title","自由探索"))
	line(task.get("description","可从东侧雾门出发。"),127,20,56,page.PAPER)
	line(task.get("next",_next(task.get("id",""))),184,16,42,page.MINT)
	line(_record(),230,16,30,page.GOLD)
	var tip:=_formula()
	line(tip[0],270,20,34,page.MINT)
	line(tip[1],303,16,50,page.PAPER)
	page.button("CloseJournal","合上手记   ["+Keys.label("journal")+"]",282,368,236,close,true)

func line(copy:String,y:int,px:int,h:int,tint:String):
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
			if item[0]=="road_sample" and field.quality_gathering and field.quality_gathering.road and field.quality_gathering._road_sampled(): done=true
			entries.append(("◆ " if done else "◇ ")+item[1])
	return "    ".join(entries)

func _next(id:String) -> String:
	match id:
		"V01","V02","V03","V04","V05","herb_delivery","spring_report","road_report": return "跟随菱形标记，到目标身旁按 %s 交互。"%Keys.label("interact")
		"salt","salt_supply": return "工房制成的药能带出村。野外调和的药只在当局有效。"
		"town_c02_gate": return "去雾门选巡逻小路。用雷盐配迷雾瓶，追查哨点的记号。"
		"road_lead": return "取样后可按 %s 撤离。也可以直接挑战首领，不必来回跑。"%Keys.label("herb_return")
		"road_retry": return "带新石样进门，生命至少恢复到 65%，护膜减免 35% 首领伤害。"
		"spring": return "进格雷弗德外围后看雾泉方位，处理泉水后回广场找村民。"
	return "到东侧雾门按 %s 选关。可以另选目的地。"%Keys.label("interact")

func _field_task() -> Dictionary:
	var g=field.quality_gathering
	if g and g.patrol:
		return {"title":"队长和小队在哪儿？","description":" · ".join(g.route.text.split("\n").slice(0,2)),"next":"先找哨兵，查验三处路标。赶到呼救处击退魔物，救出队长。"}
	if field.road_shielded():
		return {"title":"石粉护膜生效","description":"首领伤害降低 35%。横移躲开扇面蛛丝，提前走出落网圈。","next":"护膜仅持续到这次战斗结束。"}
	if field.stage_is_boss:
		return {"title":"击败首领","description":"留意蓄力和地面预警，按 %s 闪避。"%Keys.label("dodge"),"next":"胜利后走进回村门结算。"}
	if field.portal_ready:
		return {"title":"首领门已现身","description":"跟随门的标记，靠近后按 %s 查看挑战选项。"%Keys.label("interact"),"next":"也可以先留在这里提升等级，准备好再进门。"}
	var progress:int=field.boss_gate_progress.completed.size() if field.boss_gate_progress else 0
	var route:="按 %s 查看地图，寻找不同区域的事件。"%Keys.label("world_map")
	var follow:="本局完成 %d 次区域事件。第 2 次起有机会开门，第 5 次必开。"%progress
	if g and g.route.visible and not g.route.text.is_empty():
		route=" · ".join(g.route.text.split("\n").slice(0,2))
	if g and g.errand:
		return {"title":"替村民采药" if g.first_trip else "追查近郊异变","description":route,"next":"采齐后回村找广场村民。" if g.first_trip else g.hunt_tip()}
	if g and g.revisit:
		follow="查验雾泉后回广场告知村民。" if not field.save.get_value("trial","reported",false) else "可自由取材或完成两处区域事件再战首领。"
	if g and g.road:
		if g._road_sampled():
			route=g.route.text.get_slice("\n",0) if g.route.visible else route
			follow="按 %s 查看地图。带石样进门，生命至少恢复到 65%%。按 %s 撤离。"%[Keys.label("world_map"),Keys.label("herb_return")]
		else:
			follow="取样后本局只需完成 %d 处事件。没有样本则需 2–5 处。"%field.road_goal()
	if field.level_id==&"greyford_wilds": follow="自由探索，击败任意首领即可结算。"
	return {"title":"商路调查" if g and g.road else "野外探索","description":route,"next":follow}

func _formula() -> Array:
	var stock:Dictionary=field.profile_store.quality_skill_stock()
	var build=field.quality_battle
	if not field.combat or not build:
		if not field.town_done(&"V02"): return ["药屋札记","先打听妈妈的下落。手记会随你的发现更新。"]
		if not field.town_done(&"c01_cleared"): return ["药屋与野外","工房的成药能带出村。野外调和只在本次探险有效。"]
		return ["工房存药  ·  %d 种可带出村"%stock.size(),"工房制药，雾门装配。迷雾瓶和火油能触发蒸爆。\n带三至四种留第一槽，五种留前两槽。完成事件或进首领战后结算返还。"]
	if not build.recipe.is_empty():
		return ["五槽共鸣  ·  "+str(build.recipe.label),"完成事件或进入首领战，结算返还前两槽。"+str(build.recipe.description)]
	if not field.trial_battle: return ["自由编排","在雾门带齐五种不同的药，开启共鸣。"]
	var combos:=Pairs.pair_summary(build.active)
	var detail:=Pairs.mix_rule(build.gate_brew=="boil") if combos else "试试迷雾瓶配火油。单靠野外调和最多填到四槽。"
	if combos and not "、" in combos:
		detail=Pairs.pair_summary(build.active,true)+"。"+detail
	return [("双药  ·  %s  /  已触发 %d 次"%[combos,build.pair_hits]) if combos else "还没有能反应的药对",detail+"\n在雾门带满五种药，五槽共鸣会替代双药反应。"]

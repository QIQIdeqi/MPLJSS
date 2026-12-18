extends RefCounted
## A field test is optional. Its sample comes from the site, never from workshop stock.
const C=preload("res://scripts/world_events/catalog.gd")
const Pages=preload("res://scripts/novice_page.gd")
const NOTES="field_assays"
const SITES={
	"seep":["黑雾里的白根","白根遇冷会收拢。红色的汁液，却顺着石缝往上爬。","mist_moss","封住远端的根","trace","蒸出显色液","haste"],
	"scout":["哨兵的伤口","哨兵捂着手臂。「先别管我，队长还在林子里！」","nitrate_frost","冷敷，听他指路","trace","点起求援烟","signal"],
	"silk":["会呼吸的蛛网","雾气一碰蛛丝，小蜘蛛就缩回去了。火星却会一路烧向巢心。","poison_sac","用雾藏住气味","thin","顺着蛛丝点火","burn"],
	"chest":["开裂的药箱","箱底有旧胶痕。远处的魔物闻到了漏出的药香。","gel_bead","让胶质重新凝固","glue","烧掉漏出的药液","thin"],
	"rut":["车辙里发亮的粉","车轮沾过同一种矿粉。水能显出车辙，热能让印子自己浮现。","shale_flake","引水追踪车轮","trace","烘出旧车印","haste"],
	"bridge":["断桥下的埋伏","桥边的脚印密得看不清。草丛里，有东西在嗅。","fire_powder","雾里撒下诱饵","thin","点燃桥下干草","scorch"],
	"bloom":["庄园里的夜灯花","手一碰花蕊，它居然模仿起我的心跳。","glow_mycelium","用露水催开花蕾","trace","温养发光的花粉","haste"]
}

static func site(ev) -> String:
	if not is_instance_valid(ev.field): return ""
	var g=ev.field.get("quality_gathering")
	if not g or g.first_trip: return ""
	match ev.field.level_id:
		&"greyford_01":
			if ev.kind==C.Kind.INTERACT and ev._investigation(): return "seep"
		&"patrol_c02":
			if ev.kind==C.Kind.INTERACT: return "scout"
		&"trade_road_02":
			if g.road: return {C.Kind.SECTORS:"silk",C.Kind.DEFEND:"chest",C.Kind.INTERACT:"rut",C.Kind.WAVES:"bridge"}.get(ev.kind,"")
		&"manor_03":
			if ev.kind==C.Kind.INTERACT and g.tracking: return "bloom"
	return ""

static func option(key:String,index:int,active:Array) -> Dictionary:
	if not SITES.has(key) or index not in [0,1]: return {}
	var data:Array=SITES[key]
	var action:String=data[4+index*2]
	var boost:=("sk_mist_flask" if index==0 else "sk_fire_oil") in active
	var detail:=""
	match action:
		"trace": detail={"seep":"封住最远的渗漏点，再查两处","scout":"哨兵认出一处路标，再找两处","rut":"显出最远的车印，再比对两处","bloom":"催开最远的一朵，再给两朵授粉"}[key]
		"haste": detail="三处都要查，每处站稳只需 1 秒"
		"signal": detail="查完路标，找呼救处的路程减半"
		"thin": detail="每组少来 2 名敌人"
		"burn": detail="烧掉最远的蛛巢，剩下两处"
		"glue": detail="药箱受到的伤害再减半"
		"scorch": detail="两波伏兵的生命降低 40%"
	return {"site":key,"choice":index,"action":action,"title":data[3+index*2],"detail":detail,"boost":boost,"sample":data[2]}

static func inspect(ev) -> bool:
	var key:=site(ev)
	if key.is_empty() or key in ev.tried_sites or ev.field.get_tree().paused: return false
	var ui=ev.field.get_node_or_null("Interface")
	if not ui or ui.has_node("NovicePage"): return false
	var page=Pages.new()
	ui.add_child(page)
	var offers:=[]
	for i in 2: offers.append(option(key,i,ev.field.quality_battle.active))
	page.drop_test(ev,SITES[key],offers)
	return true

static func apply(ev) -> void:
	var a:Dictionary=ev.assay
	if a.is_empty(): return
	match a.action:
		"trace","burn":
			var far:=0
			for i in ev.targets.size():
				if ev.targets[i].distance_squared_to(ev.field.player.position)>ev.targets[far].distance_squared_to(ev.field.player.position): far=i
			ev.done[far]=true
			if a.action=="burn": ev.armed[far]=true
			ev.field.burst(ev.targets[far],Color("ffb051") if a.action=="burn" else Color("70f3e4"))
		"thin":
			var part:String={C.Kind.SECTORS:"sector",C.Kind.WAVES:"first_wave",C.Kind.DEFEND:"raider"}[ev.kind]
			ev.pressure_budget[part]=maxi(1,int(ev.pressure_budget[part])-2)
	if a.boost: ev.field.quality_battle.assay_ward+=8.0
	ev.field.burst(ev.center,Color("71efe5") if a.choice==0 else Color("ff994a"))
	ev.field.show_pickup_notice(a.detail+(" · 药剂呼应，滴试护膜 +8" if a.boost else ""))
	print("FIELD_ASSAY ",a.site," ",a.action," boosted=",a.boost)

static func collect(ev) -> void:
	var a:Dictionary=ev.assay
	if a.is_empty(): return
	var id:String=a.site+str(a.choice)
	if a.action=="signal": ev.signal_lit=true
	if ev.field.level_id==&"trade_road_02" and ev.field.quality_gathering._road_sampled():
		ev.field.quality_battle.infuse_stone(a.choice)
		ev.result+=" · %s ×%d"%[ev.field.quality_battle.film_label(),ev.field.quality_battle.film_charges]
	if ev.field.save.has_section_key(NOTES,id): return
	ev.field.save.set_value(NOTES,id,true)
	ev.field.run_manager.collect_material(a.sample,1)
	ev.field._queue_quality_checkpoint()
	ev.field.show_pickup_notice(preload("res://scripts/settings/controls.gd").label("journal")+" 滴试图鉴 · "+a.title+"  /  首次取得"+preload("res://data/materials/material_data.gd").name_of(a.sample)+" ×1")
	print("FIELD_NOTE ",id)

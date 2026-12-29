extends RefCounted
## A field test is optional. Its sample comes from the site, never from workshop stock.
const C=preload("res://scripts/world_events/catalog.gd")
const Pages=preload("res://scripts/novice_page.gd")
const NOTES="field_assays"
const SITES={
	"seep":["黑雾里的白根","白根遇冷会收拢。红色的汁液，却顺着石缝往上爬。","mist_moss","冷滴 · 封住远根","trace","热滴 · 让根显色","haste"],
	"scout":["哨兵的伤口","哨兵捂着手臂。","nitrate_frost","冷敷，听他指路","trace","点起求援烟","signal"],
	"silk":["会呼吸的蛛网","雾气一碰蛛丝，小蜘蛛就缩回去了。火星却会一路烧向巢心。","poison_sac","用雾藏住气味","thin","顺着蛛丝点火","burn"],
	"chest":["开裂的药箱","箱底有旧胶痕。远处的魔物闻到了漏出的药香。","gel_bead","让胶质重新凝固","glue","烧掉漏出的药液","thin"],
	"rut":["车辙里发亮的粉","一滴露水，车印里结出冰晶。要是撒点火粉，火会沿着车轮滚多远？","shale_flake","冷滴 · 冻住车辙","trace","热滴 · 点燃车辙","haste"],
	"bridge":["断桥下的埋伏","桥边的脚印密得看不清。草丛里，有东西在嗅。","fire_powder","雾里撒下诱饵","thin","点燃桥下干草","scorch"],
	"bloom":["庄园里的夜灯花","手一碰花蕊，它居然模仿起我的心跳。","glow_mycelium","冷滴 · 结霜留香","trace","热滴 · 花火接力","haste"]
}

static func site(ev) -> String:
	if not is_instance_valid(ev.field): return ""
	var g=ev.field.get("quality_gathering")
	if not g or g.first_trip: return ""
	match ev.field.level_id:
		&"greyford_01":
			# A return trip keeps the mixed event pool. Any streamed sampling rack
			# can take a white root, even if the quick boss gate is already open.
			if ev.kind==C.Kind.INTERACT and (ev._investigation() or (ev.uses_streamed_objectives() and (g.errand or g.revisit))):
				return "seep"
		&"patrol_c02":
			if ev.kind==C.Kind.INTERACT: return "scout"
		&"trade_road_02":
			if g.road: return {C.Kind.SECTORS:"silk",C.Kind.DEFEND:"chest",C.Kind.INTERACT:"rut",C.Kind.WAVES:"bridge"}.get(ev.kind,"")
		&"manor_03":
			if ev.kind==C.Kind.INTERACT and g.tracking: return "bloom"
	return ""

static func farthest(points:Array,here:Vector2) -> int:
	var far:=-1
	for i in points.size():
		if far<0 or points[i].distance_squared_to(here)>points[far].distance_squared_to(here): far=i
	return far

static func option(key:String,index:int,active:Array) -> Dictionary:
	if not SITES.has(key) or index not in [0,1]: return {}
	var data:Array=SITES[key]
	var action:String=data[4+index*2]
	var boost:=("sk_mist_flask" if index==0 else "sk_firewall") in active
	var detail:=""
	match action:
		"trace": detail={"seep":"少走一处 · 两处各站 3 秒","scout":"哨兵认出一处路标，再找两处","rut":"显出最远的车印，再比对两处","bloom":"催开最远的一朵，再给两朵授粉"}[key]
		"haste": detail="沿橙色根脉跑 · 三处各站 1 秒" if key=="seep" else "三处都要查，每处站稳只需 1 秒"
		"signal": detail="查完路标，走一半就会出现呼救标记"
		"thin": detail="每组少来 2 名敌人"
		"burn": detail="烧掉最远的蛛巢，剩下两处"
		"glue": detail="药箱受到的伤害再减半"
		"scorch": detail="两波伏兵的生命降低 40%"
	return {"site":key,"choice":index,"action":action,"title":data[3+index*2],"detail":detail,"boost":boost,"sample":data[2]}

# Only streamed encounters require a hand-in after the last field point.
static func steps(o:Dictionary,streamed:bool) -> String:
	if not streamed or o.site not in ["rut","bloom"]: return o.detail
	var place:="药箱" if o.site=="rut" else "种植盆"
	var s:=1 if o.action=="haste" else 3
	return "%s处各 %d 秒，再回%s %d 秒"%["三" if o.action=="haste" else "两",s,place,s]

static func terrain_hint(o:Dictionary) -> String:
	if o.site=="rut":
		return "车印结霜 · 站稳比对时减伤一半" if o.choice==0 else "踏上火辙，移速 +30%"
	if o.site=="bloom":
		return "霜阵留在授过粉的花下" if o.choice==0 else "授粉后火线接到下一朵，疾行 2.5 秒"
	return ""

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
			var far:=farthest(ev.targets,ev.field.player.position)
			if far<0: return
			a["resolved_target"]=far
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
	if a.site=="seep" and ev.all_finished() and not ev.done.is_empty():
		var kit=ev.field.quality_battle
		kit.root_tone=a.action
		kit.root_axis=a.get("axis",Vector2.ZERO)
		var report:String=kit.root_effect()
		ev.result+=" · "+report+(" · "+kit.root_area() if kit.root_area()!="" else "")
		ev.field._queue_quality_checkpoint()
		print("WHITE_ROOT_BOTTLED ",kit.root_tone," ",report)
		if ev.field.save.has_section_key(NOTES,id):
			ev.field.show_pickup_notice("白根已装瓶 · "+report)
	if ev.field.level_id==&"trade_road_02" and ev.field.quality_gathering._road_sampled():
		ev.field.quality_battle.infuse_stone(a.choice)
		ev.result+=" · %s ×%d"%[ev.field.quality_battle.film_label(),ev.field.quality_battle.film_charges]
	if ev.field.save.has_section_key(NOTES,id): return
	ev.field.save.set_value(NOTES,id,true)
	ev.field.run_manager.collect_material(a.sample,1)
	ev.field._queue_quality_checkpoint()
	ev.field.show_pickup_notice(preload("res://scripts/settings/controls.gd").label("journal")+" 滴试图鉴 · "+a.title+"  /  首次取得"+preload("res://data/materials/material_data.gd").name_of(a.sample)+" ×1")
	print("FIELD_NOTE ",id)

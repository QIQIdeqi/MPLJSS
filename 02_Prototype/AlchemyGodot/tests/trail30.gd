extends SceneTree
const Runtime=preload("res://scripts/world_events/runtime.gd")
const Gathering=preload("res://scripts/alchemy/quality_gathering.gd")
var failed:=0

class Actor extends Node2D:
	var dodge:=0.0
	var forced_motion:=false

class Context extends Node2D:
	var level_id:=&"trade_road_02"
	var quality_gathering
	var world_events
	var save:=ConfigFile.new()
	var player:=Actor.new()
	var level:=1
	var pickups:=[]
	var xp:=2
	func xp_needed():return 5
	var quality_battle:={"spring":"","field_mix":["a","b"]}
	var boss_gate_progress:={"completed":{}}
	var waiting:=false
	var portal_ready:=false
	func _rune_reward_due():return waiting
	func burst(_point,_color):pass
	func show_pickup_notice(_notice):pass

func check(ok:bool,what:String):
	if not ok:
		push_error(what)
		failed+=1

func _initialize():
	var field=Context.new()
	var g=Gathering.new()
	var ev=Runtime.new()
	g.field=field
	field.world_events=ev
	ev.field=field
	field.quality_gathering=g
	field.add_child(field.player)
	field.add_child(g)
	ev.kind=ev.C.Kind.DEFEND
	ev.state=ev.State.ACTIVE
	g.road=true
	g.sites=[{},{}]
	for i in 10:ev.hit_objective(10.0,Vector2.ZERO)
	var after=ev.objective_hp
	check(is_equal_approx(after,68.5),"road reduction")
	check(not ev.interact(),"no stone")
	g.sites[1].harvested=true
	check(not ev.interact(),"copper is not a sample")
	g.sites[0].harvested=true
	ev.center=Vector2(200,0)
	check(not ev.interact() and ev.field_step(Vector2.ZERO,"F").has("offset"),"range")
	ev.center=Vector2.ZERO
	check(ev.interact() and is_equal_approx(ev.objective_hp,98.5),"patch")
	for i in 10:ev.hit_objective(10.0,Vector2.ZERO)
	check(not ev.interact() and is_equal_approx(ev.objective_hp,67.0),"one repair")
	check(g._road_sampled(),"stone preserved")
	print("ROAD_DEFENSE input=200 old=",100-200*ev.Pressure.RAIDER_STRIKE_SCALE," road=",100-200*ev._defense_damage_scale()," patched=",ev.objective_hp)
	ev.armed.assign([true,true,false])
	ev.done.assign([true,false,false])
	check(ev._road_guard()==1,"do not pull another pack while guarding")
	ev.done[1]=true
	check(ev._road_guard()==-1,"allow next pack after clear")
	ev.done[1]=false
	field.level_id=&"pilgrimage_04"
	check(ev._road_guard()==-1,"outside road")
	check(is_equal_approx(ev._defense_damage_scale(),0.42),"other regions")
	field.level_id=&"greyford_01"
	g.road=false
	g.errand=true
	g.sites=[{},{}]
	ev.state=ev.State.NONE
	field.quality_battle.spring="clear"
	var orb=Sprite2D.new()
	orb.position=Vector2(128,0)
	field.pickups=[{"kind":0,"sprite":orb}]
	check(g._orb_hint()=="","ignore gold")
	field.pickups[0].kind=1
	check("右方 4 步" in g._orb_hint() and "2/5" in g._orb_hint(),"point to xp")
	orb.position.x=800
	check(g._orb_hint()=="","no distant distractions")
	orb.free()
	g.hunt_seconds=8.1
	check(g._gate_reason()=="" and ev.peek_next_kind()==ev.C.Kind.INTERACT,"spring + mixing cannot rush")
	g.hunt_seconds=90
	check(g._gate_reason()=="","no idle shortcut")
	field.boss_gate_progress.completed[Vector2i.ZERO]=true
	check(g._gate_reason()=="investigation","joint clues")
	field.waiting=true
	check(g._gate_reason()=="","no interrupt rune")
	field.waiting=false
	field.quality_battle.spring=""
	check(g._gate_reason()=="","a single site without water")
	field.level=3
	check(g._gate_reason()=="investigation","alternate")
	field.boss_gate_progress.completed.clear()
	g.hunt_seconds=150
	ev.state=ev.State.ACTIVE
	check(g._gate_reason()=="","no mid-event gate")
	ev.state=ev.State.NONE
	check(g._gate_reason()=="trail","long route")
	field.level=1
	field.save.set_value("trial","retry",true)
	g.hunt_seconds=8.0
	check(g._gate_reason()=="retry","no repeat investigation")
	g.layer.free()
	g.status.free()
	g.route.free()
	field.free()
	print("TRAIL30 failures=",failed)
	quit(int(failed>0))

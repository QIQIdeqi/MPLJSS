extends SceneTree
const Battle=preload("res://scripts/run/quality_battle.gd")
const Water=preload("res://scripts/alchemy/quality_gathering.gd")
const Pair=preload("res://scripts/trial_battle.gd")
var errors:=0
func expect(ok:bool,reason:String):
	if not ok:
		push_error(reason)
		errors+=1

func _initialize():
	var b=Battle.new()
	var g=Water.new()
	g.field={"quality_battle":b}
	g.errand=true
	g.first_trip=true
	g.sites=[{},{}]
	expect(not g.has_spring(),"No spring on herb tutorial")
	g.first_trip=false
	expect(g.has_spring(),"Next visit")
	g.sites[0].harvested=true
	expect(not g.has_spring(),"Never re-use a harvested site")
	g.sites[0].clear()
	b.spring="pure"
	expect(not g.has_spring(),"Restored spring cannot pay twice")
	b.spring="spark"
	b.seal=11.0
	b.assay_ward=8.0
	var snapshot=b.snapshot()
	b.restore(snapshot,1)
	expect(b.assay_ward==8.0,"Preserve assay ward separately")
	expect(b.spring=="spark" and b.seal==11.0,"Carry effects into arena")
	b.restore({"spring":"invalid","seal":999.0},1)
	expect(b.spring=="" and b.seal==34.0,"Guard corrupt data")
	b.restore({},1)
	expect(b.assay_ward==0.0,"No legacy assay ward")
	expect(b.spring=="" and b.seal==0.0,"Older save defaults")
	expect(not Pair.can_react(["sk_fire_oil"]),"Single bottle")
	expect(Pair.can_react(["sk_mist_flask","sk_thunder_salt"]),"Thunder mist")
	g.route.free()
	g.layer.free()
	g.status.free()
	g.free()
	print("SPRING TEST 9 checks, failures ",errors)
	quit(errors)

extends SceneTree
const Fight=preload("res://scripts/run/quality_battle.gd")
const Retry=preload("res://scripts/run/road_rematch.gd")
var checks:=0
var fails:=0
func expect(ok:bool,label:String):
	checks+=1
	if not ok:
		fails+=1
		push_error(label)

func _initialize():
	var f=Fight.new()
	f.reacted.connect(f.coat_from_stone)
	f.infuse_stone(0)
	for i in 11: expect(f.film_hit()==0 and f.film_charges==2,"no premature fallback")
	f.restore(f.snapshot(),1)
	expect(f.film_hit()==0 and f.assay_ward==12 and f.film_charges==1,"ice and restore")
	f.infuse_stone(1)
	f.reacted.emit()
	expect(f.film_charges==1 and f.assay_ward==20,"hot reaction")
	f.restore(f.snapshot(),1)
	expect(f.film_hit()==18 and f.film_hit()==0,"one heat receipt")
	f.active.assign(["a","b","c","d","e"])
	for i in 14: expect(f.film_hit()==0 and f.film_charges==1,"full roster waits for resonance")
	f.reacted.emit()
	expect(f.film_hit()==18 and f.film_charges==0,"resonance spends last dose")
	f.reacted.emit()
	expect(f.film_hit()==0 and f.assay_ward==28,"empty stays empty")
	f.restore({},1)
	expect(f.film_charges==0 and f.film_tone==-1 and not f.film_used,"compatibility")
	f.infuse_stone(0)
	var gate={"run_id":"single","quality_battle":f.snapshot(),"coins":7,"materials":{"dew":2},"level":3,"hp":55,"gathering":{"sites":[{"harvested":true}]}}
	var original=gate.duplicate(true)
	var first:=Retry.prepare(gate,"ember",76)
	expect(first.road_attempt==1 and first.quality_battle.film_charges==3 and first.quality_battle.film_tone==1,"heat")
	first.quality_battle.film_charges=0
	first.coins=90
	first.materials.dew=80
	first.resume_boss_hp=10
	first.resume_position=Vector2.ONE
	var second:=Retry.prepare(first,"reserve",76)
	expect(second.hp==76 and second.coins==7 and second.materials.dew==2 and second.level==3,"only carry entry balance")
	expect(second.quality_battle.film_tone==0 and second.quality_battle.film_charges==2 and second.quality_battle.gate_brew=="reserve","do not stack retries")
	expect(not second.has("resume_boss_hp") and not second.has("resume_position"),"no weakened boss or wrong position")
	expect(gate==original,"original entry immutable")
	for i in 12: second=Retry.prepare(second,"ember",76)
	expect(second.road_attempt==14 and not second.road_gate.has("road_gate"),"no recursive saves")
	second.run_id="different"
	expect(Retry.prepare(second,"reserve",76).is_empty(),"foreign save rejected")
	gate.gathering.sites[0].harvested=false
	expect(Retry.prepare(gate,"ember",76).is_empty() and not Retry.prepare(gate,"reserve",76).is_empty(),"no free stone")
	gate.run_rewards_saved=true
	expect(Retry.prepare(gate,"reserve",76).is_empty(),"no replay after payout")
	expect(Retry.prepare({},"reserve",76).is_empty(),"no empty manifest")
	print("ROAD213 checks=",checks," failures=",fails)
	quit(1 if fails else 0)

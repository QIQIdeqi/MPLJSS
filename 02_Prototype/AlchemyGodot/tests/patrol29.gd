extends SceneTree
const Workshop=preload("res://scripts/alchemy/workshop_talents.gd")
var failed:=0

func check(ok:bool,label:String):
	if not ok:
		push_error(label)
		failed+=1

func _initialize():
	call_deferred("verify")

func verify():
	var plan=load("res://stories/town_quest_plan.tres")
	check(plan.validate().is_empty(),"plan")
	for id in ["N02","N03","P00"]:
		var path=plan.book_path(id)
		check(path!="" and load(path).validate().is_empty(),id)
	for id in ["first_level","trade_road_02","manor_03","pilgrimage_04","capital_05"]:
		check(load("res://levels/"+id+"_enemies.tres").normal_coin_every==3,id)
	for n in range(2,6):
		for scenario in ["event","boss_loss","empty","stale","victory"]:
			var profile:=ProfileStore.new()
			profile.setup(ConfigFile.new(),"")
			var copies:=["sk_soul_needle","sk_mist_flask","sk_fire_oil","sk_thunder_salt","sk_crystal_spring"].slice(0,n)
			var stock:={}
			for id in copies: stock[id]=1
			profile.save.set_value("quality_skills","stock",stock)
			check(profile.reserve_quality_skills(copies),"reserve")
			var prep=Workshop.prepare_entry(profile,"trade_road_02",copies)
			Workshop.accept_entry(profile,"attempt",copies,prep)
			profile.save.set_value("entry","last_id","old" if scenario=="stale" else "attempt")
			profile.save.set_value("entry","skill_copies",copies)
			var report={"events":int(scenario in ["event","stale"]),"reached_boss":scenario=="boss_loss","boss":scenario=="victory"}
			var expected:={}
			if n>=3 and scenario not in ["empty","stale"]:
				expected[copies[0]]=1
				if n==5: expected[copies[1]]=1
			for attempt in 2:
				Workshop.settle(profile,"attempt",report)
				check(profile.quality_skill_stock()==expected,"reclaim "+str(n)+scenario+str(profile.quality_skill_stock()))
	print("PATROL29 failures=",failed)
	quit(int(failed>0))

extends SceneTree
const Pair = preload("res://scripts/trial_battle.gd")
const Battle = preload("res://scripts/run/quality_battle.gd")
const Gathering = preload("res://scripts/alchemy/quality_gathering.gd")
var failed := 0
func check(ok:bool, label:String):
	if not ok:
		failed+=1
		push_error(label)

func _initialize():
	var battle=Battle.new()
	var g=Gathering.new()
	g.revisit=true
	g.field={"quality_battle":battle,"boss_gate_progress":{"completed":{}}}
	check(g.mix_available(),"empty departure")
	check(not Pair.can_react([Pair.OIL]),"single")
	check(Pair.can_react([Pair.SALT,Pair.MIST]),"salt pair")
	check(not Pair.can_react([Pair.MIST,Pair.SALT,Pair.NEEDLE,Pair.OIL,"sk_brittle_mark"]),"full resonance")
	battle.planned.append(Pair.SALT)
	battle._activate_roster()
	check(g.mix_options().front()==Pair.MIST,"offer salt companion")
	check(battle.prepare_field_sample(Pair.MIST),"sample one")
	check(not g.mix_available(),"no second sample yet")
	g.sites=[{"harvested":true}]
	check(g.mix_available(),"harvest unlock")
	g.sites.clear()
	g.field.boss_gate_progress.completed[Vector2i.ZERO]=true
	check(g.mix_available(),"event unlock")
	check(battle.prepare_field_sample(Pair.OIL) and not g.mix_available(),"two sample cap")
	battle.cycle.reset("mixed-roster")
	battle.gate_brew="reserve"
	battle.pair_counts={"凝露":1}
	battle.pair_hits=1
	battle.pair_heal=3.0
	var saved=battle.snapshot()
	battle.cycle.reset("another-run")
	battle.restore(saved,1)
	check(battle.cycle.snapshot()==saved.cycle,"resonance queue retained")
	check(Pair.MIST in battle.runes.hosts and Pair.OIL in battle.runes.hosts,"field rune targets retained")
	check(battle.pair_heal==3.0 and battle.pair_counts=={"凝露":1},"pair feedback retained")
	saved.erase("cycle")
	battle.restore(saved,1)
	check(battle.recipe.is_empty() and battle.planned==[Pair.SALT],"legacy trial save leaves paid slots intact")
	check(battle.gate_brew=="reserve" and battle.active==[Pair.SALT,Pair.MIST,Pair.OIL],"restore")
	g.layer.free()
	g.status.free()
	g.route.free()
	g.free()
	print("REVISIT CHECKS failed=",failed)
	quit(failed)

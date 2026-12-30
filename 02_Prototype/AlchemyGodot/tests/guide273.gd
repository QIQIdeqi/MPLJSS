extends SceneTree
const Runtime=preload("res://scripts/world_events/runtime.gd")
const Pair=preload("res://scripts/trial_battle.gd")
const Build=preload("res://scripts/run/quality_battle.gd")
var failures:=0
func check(valid:bool,reason:String):
	if not valid:
		push_error(reason)
		failures+=1
	else:print("OK ",reason)
func _initialize():
	var gathering=preload("res://scripts/alchemy/quality_gathering.gd")
	var searching:String=gathering.search_hint(59*32)
	check("任意方向" in searching and "18.9 m" in searching and "黑雾" not in searching,"travel is not a direction to a site")
	check("0.1 m" in gathering.search_hint(0.5),"round up remaining walk")
	check("m 发现" not in gathering.search_hint(-2.0) and "0 m" not in gathering.search_hint(0),"wait for a real site when placement retries")
	var e=Runtime.new()
	e.state=e.State.ACTIVE
	e.targets.assign([Vector2(66,0),Vector2(150,0)])
	e.done.assign([true,false])
	e.armed.assign([false,false])
	e.kind=e.C.Kind.INTERACT
	check(e.closest_pending(Vector2.ZERO,e.targets)==-1,"remote F rejected")
	check(e.field_step(Vector2.ZERO,"X").offset==Vector2(150,0),"guide ignores done target")
	check("按 X" in e.field_step(Vector2(78,0),"X").text,"exact reach and rebind")
	e.interaction={"action":"activate"}
	check("中断" in e.field_step(Vector2.ZERO,"X").text,"channel")
	e.interaction.clear()
	e.kind=e.C.Kind.SECTORS
	e.armed[1]=true
	check("击败" in e.field_step(Vector2.ZERO,"X").text,"sector")
	e.done[1]=true
	check(e.field_step(Vector2.ZERO,"X").is_empty(),"finished")
	e.kind=e.C.Kind.RECOVER
	e.tokens.assign([Vector2(35,0)])
	check("回收" in e.field_step(Vector2.ZERO,"X").text,"recover")
	e.state=e.State.OFFERED
	check(e.field_step(Vector2.ZERO,"X").is_empty(),"unopened")
	check(Pair.pair_summary([Pair.NEEDLE,Pair.MIST])=="凝露","healing pair")
	check(Pair.pair_summary([Pair.SALT,Pair.MIST,Pair.NEEDLE,Pair.OIL]).split("、").size()==4,"four recipes")
	check(Pair.pair_summary([Pair.SALT,Pair.MIST,Pair.NEEDLE,Pair.OIL,"extra"]).is_empty(),"full resonance")
	check(Pair.pair_summary([Pair.SALT,Pair.NEEDLE]).is_empty(),"incompatible")
	var b=Build.new()
	b.pair_hits=2
	b.pair_heal=1.5
	b.pair_counts={"凝露":2}
	b.ward_block=14
	check("实回 1.5" in b.report_lines()[0] and "凝甲抵挡 14" in b.report_lines()[0],"effective heal and ward")
	print("FAILURES ",failures)
	quit(failures)

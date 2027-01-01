extends SceneTree
## The same gameplay identity applies to the ordinary roster, a field dose,
## an introductory pair and a borrowed fifth. A new tint is inventory only.
const B := preload("res://scripts/run/quality_battle.gd")
const T := preload("res://scripts/trial_battle.gd")
const R := preload("res://scripts/run/road_rematch.gd")
const C := preload("res://scripts/skills/quality_skill_catalog.gd")
const P := preload("res://scripts/ai/prayer/plan.gd")
const SKIN := {"name":"浮金","tone":"dawn","charge":"instant","focus":"native","aim":"native","when":"ready","contact":"native"}
const REST := ["sk_fireball_v1","sk_fireball_v2","sk_firewall","sk_condensing_tube"]

class Arena extends Node:
	var profile_store := RefCounted.new()
	var quality_battle
	var stage_is_boss := false
	var hd_view
	var events := []
	func record_greyford(key: String,info: Dictionary) -> void:
		events.append([key,info.name])
	func show_combat_text(_where: Vector2,_text: String,_tone: Color) -> void:
		pass
	func heal_player(amount: float) -> float:
		return amount

var arena := Arena.new()
var rows := {}
var checks := 0
var failures := []

func _initialize() -> void:
	_run.call_deferred()

func check(ok: bool,key: String) -> void:
	checks += 1
	if not ok: failures.append(key)

func _build(action: String, d: Dictionary) -> String:
	var row := P.compile_row(action,P.validate(action,d),C.definition(action))
	check(not row.is_empty(),"compile "+action)
	if row.is_empty(): return ""
	var id := "pr1_"+P.digest([action,d]).left(32)
	row.id=id
	rows[id]=row
	return id

func _battle(ids: Array):
	var b := B.new()
	arena.quality_battle=b
	b.setup(arena,ids)
	return b

func _run() -> void:
	root.add_child(arena)
	var skin := _build(T.SALT,SKIN)
	var mist := _build(T.MIST,SKIN)
	var d := SKIN.duplicate()
	d.focus = "heavy"
	var variant := _build(T.SALT,d)
	C.bind_rows(arena.profile_store,rows)
	var lineup := [skin]+REST
	var encounter = _battle(lineup)
	check(encounter.active==lineup and not encounter.recipe.is_empty(),"five different rules")
	for ids in [lineup,REST+[skin]]:
		check(not B._legal_guest(ids,T.SALT),"cannot borrow a cosmetic twin")
		check(B._legal_guest(ids,T.MIST),"different action remains legal")
		var replay := {"version":B.VERSION,"planned":ids,"temporary_skill":T.SALT}
		check(B.saved_slot_order(replay)==ids,"invalid temporary guest cannot displace planned skill")
		replay.temporary_skill=T.MIST
		check(B.saved_slot_order(replay)==ids.slice(0,4)+[T.MIST],"saved valid fifth returns")
	encounter.catalyst={"type":"wild","source":lineup[4],"target":T.SALT}
	check(not encounter.catalyst_preview().usable,"no invalid offer")
	check(not encounter.use_catalyst() and encounter.active==lineup and not encounter.catalyst.is_empty(),"no invalid exchange or spend")
	check(B._legal_guest([variant]+REST,T.SALT),"different gameplay can coexist")
	var sample = _battle([mist])
	check(not sample.prepare_field_sample(T.MIST),"field sample cannot occupy a duplicate slot")
	check(sample.prepare_field_sample(T.NEEDLE),"different field sample accepted")
	var data := {"version":B.VERSION,"planned":[mist],"field_mix":[T.MIST,T.NEEDLE]}
	check(B.saved_slot_order(data)==[mist,T.NEEDLE],"saved sample list")
	var restored = _battle([mist])
	restored.restore(data,1)
	check(restored.active==[mist,T.NEEDLE],"restored sample list")
	check(R.trial_mix({"planned":[mist]})==[T.NEEDLE],"rematch offers a real partner")
	check(R.trial_mix({"planned":[T.MIST]})==[T.NEEDLE],"ordinary offer unchanged")
	for ids in [[T.SALT,T.MIST],[skin,T.MIST],[T.SALT,mist],[skin,mist]]:
		var b = _battle(ids)
		b.root_tone="trace"
		check(b.root_primed(),"sample synergy")
		check(T.can_react(ids) and T.pair_summary(ids)=="焰雾" and T.pair_hint(ids[0],ids).contains("焰雾"),"pair preview")
		var actor := Node2D.new()
		var enemy := {"body":actor}
		var trial := T.new(null)
		arena.events.clear()
		check(trial.react(arena,enemy,ids[0])==0.0 and trial.react(arena,enemy,ids[1])==18.0,"native pair payout")
		check(trial.react(arena,enemy,ids[0])==0.0 and trial.react(arena,enemy,ids[1])==0.0 \
			and b.pair_hits==1 and arena.events==[["pair","焰雾"]],"shared pair cooldown")
		actor.free()
	check(not T.can_react([variant,T.MIST]) and not T.can_react([skin]+REST),"no new pair on variants or five slots")
	C.bind_rows(arena.profile_store,{})
	arena.free()
	print("PRAYER IDENTITY checks=",checks," failures=",failures)
	quit(0 if failures.is_empty() else 1)

extends SceneTree
## One cast per sample. Count actual damage callbacks, not timer thresholds.
const TABLE := preload("res://scripts/skills/quality_skill_catalog.gd")
const RUNES := preload("res://scripts/skills/quality_runes.gd")
const PAINT := preload("res://scripts/fx/distillery_paint.gd")

var manager := SkillManager.new()
var state: Dictionary
var foes := []
var snaps := []
var hero := Vector2.ZERO
var context := {}
var step := 1.0/60
var checks := 0
var failures := []

func _init() -> void:
	_run.call_deferred()

func play_skill_fx(info: Dictionary) -> void:
	if info.event=="distill": state = info.state
	if info.event=="distill_hit" and info.state.get("thread_snap",false):
		snaps.append(info)

func _damage(foe: Dictionary, amount: float, _time: float, _slow: float, _color: Color) -> float:
	foe.hp -= amount
	foe._hit_counter += 1
	return amount

func _cast(n: int, positions: Array, sizes := []) -> void:
	manager.clear()
	manager.quality_runes = null
	for foe in foes: foe.body.free()
	foes.clear()
	snaps.clear()
	state = {}
	hero = Vector2.ZERO
	for pos in positions:
		var body := Node2D.new()
		root.add_child(body)
		body.position = pos
		foes.append({"body":body,"hp":10000.0,"_hit_counter":0})
	var id := TABLE.from_number(n)
	manager.set_quality_skills([id])
	if not sizes.is_empty():
		var kit := RUNES.new()
		kit.set_hosts([id])
		for i in sizes.size():
			if not kit.relocate(kit._create_item(sizes[i],3),id,i):
				failures.append("%d cannot equip %s" % [n,sizes[i]])
		manager.quality_runes = kit
	context = {"facing":Vector2.RIGHT}
	manager.cast_equipped(step,hero,foes,_damage,context)
	manager.runtime_for(id).cooldown_left = 40.0

func _until(seconds: float) -> void:
	for i in 600:
		if state.finished or state.age>=seconds: return
		manager.cast_equipped(step,hero,foes,_damage,context)
	_check(false,"cast timeout")

func _check(ok: bool, label: String) -> void:
	checks += 1
	if not ok: failures.append("%d @ %d fps %s" % [state.number,roundi(1/step),label])

func _check_pairs() -> void:
	_cast(174,[Vector2(90,0),Vector2(110,70),Vector2(190,0)])
	_check(state.links.size()==2 and not state.braided and state.count==2,"two different enemies")
	foes[0].hp = 0.0
	_until(.66)
	_check(state.links.size()==1 and snaps.size()==1,"losing a link cannot break the other")
	_check(foes[1]._hit_counter==3 and foes[2]._hit_counter==0,"no free late replacement")
	_until(2)
	_check(foes[1]._hit_counter==6 and snaps.size()==2,"independent end")
	var split_damage: float = 10000-foes[1].hp
	_cast(174,[Vector2(110,0)])
	_check(state.braided and state.links.size()==1,"braid on a lone enemy")
	_until(2)
	var braid_damage: float = 10000-foes[0].hp
	_check(state.count==6 and split_damage<braid_damage and braid_damage<split_damage*2,"paired damage budget")

func _check_ends() -> void:
	_cast(171,[Vector2(180,0)])
	_until(.39)
	_check(is_zero_approx(state.links[0].bend),"resting thread is still")
	hero = Vector2(0,24)
	manager.cast_equipped(step,hero,foes,_damage,context)
	_check(absf(state.links[0].bend)>4 and state.links[0].a==hero,"endpoint leads the spring")
	_until(1.03)
	_check(absf(state.links[0].bend)<.10,"spring settles")
	hero = Vector2(-176,0)
	_until(1.3)
	_check(state.finished and snaps.size()==1 and not snaps[0].state.charged,"ordinary break")
	_cast(175,[Vector2(180,0)])
	hero = Vector2(-244,0)
	_until(.71)
	_check(not state.finished and state.links[0].a==Vector2.ZERO and state.count==3,"ground peg")
	_cast(176,[Vector2(78,0)])
	var soft: float = 10000-foes[0].hp
	hero = Vector2(-206,0)
	_until(.33)
	_check(state.tension>.86 and state.heavy and state.count==2,"gold stage at high tension")
	_check(10000-foes[0].hp>soft*2.6,"taut string does more damage")
	hero = Vector2(-260,0)
	_until(.75)
	_check(state.finished and state.count==2,"broken string cannot strike")

func _check_knot() -> void:
	for pair in [[12,8],[78,6],[156,3],[285,2]]:
		_cast(177,[Vector2(pair[0],0)])
		_until(2)
		_check(state.count==pair[1] and foes[0]._hit_counter==pair[1],"travel rate %d" % pair[0])
	_cast(177,[Vector2(200,0)])
	_until(.15)
	var begin: float = state.trip
	hero = Vector2(122,0)
	manager.cast_equipped(step,hero,foes,_damage,context)
	_check(is_equal_approx(state.trip-begin,step*610.0/78.0),"changing length preserves progress")
	_cast(177,[Vector2(56,0)])
	manager.cast_equipped(.68,hero,foes,_damage,context)
	_check(state.count==3,"crossed arrivals during a frame hitch")

func _check_rebound() -> void:
	_cast(178,[Vector2(90,0)])
	_until(.52)
	_check(state.count==1 and snaps.is_empty(),"pluck before snap")
	hero = Vector2(-250,0)
	manager.cast_equipped(step,hero,foes,_damage,context)
	_check(state.count==1 and snaps.size()==1 and snaps[0].state.charged,"snap before heavy contact")
	_until(.83)
	_check(state.count==2 and state.finished,"manual rebound")
	_check(is_equal_approx(10000.0-foes[0].hp,state.runtime.damage()*1.33),"heavy damage once")
	_cast(178,[Vector2(90,0)])
	_until(2)
	_check(state.count==2 and snaps.size()==1 and state.finished,"automatic rebound")
	_cast(178,[Vector2(90,0)])
	context.clip_segment = func(a: Vector2,_b: Vector2): return a
	_until(.65)
	_check(state.count==1 and snaps.size()==1 and not snaps[0].state.charged,"no damage behind a wall")
	_cast(178,[Vector2(90,0)])
	hero = Vector2(-250,0)
	_until(.09)
	foes[0].body.free()
	_until(.48)
	_check(state.count==1 and state.finished,"no stale hit on a dead target")
	foes.clear()

func _check_beats() -> void:
	_cast(172,[Vector2(72,0)])
	_until(2)
	_check(state.count==9,"close sash")
	_cast(172,[Vector2(172,0)])
	_until(2)
	_check(state.count==6,"far sash")
	_cast(173,[Vector2(120,0)])
	_until(2)
	_check(state.count==3,"three pearls")
	_cast(179,[Vector2(115,0)])
	context.facing = Vector2.UP
	context.moving = true
	_until(.20)
	_check(state.count==2,"turn advances second beat")
	_until(2)
	_check(state.count==6,"turn cannot create an extra beat")
	_cast(180,[Vector2(180,0),Vector2(222,42)])
	foes[1].body.position = Vector2(93,5)
	_until(2)
	_check(foes[0]._hit_counter==6 and foes[1]._hit_counter==2,"two resonance sweeps")

func _check_sizes() -> void:
	for n in range(171,181):
		var positions := [Vector2(120,0),Vector2(180,56),Vector2(211,0)]
		_cast(n,positions)
		var width: float = state.width
		var cooldown: float = state.runtime.cooldown_total
		_until(2)
		var hits: int = state.count
		var damage: float = 10000.0 - foes[0].hp
		for sizes in [["enlarge"],["shrink"],["enlarge","shrink"]]:
			_cast(n,positions,sizes)
			var scale := (1.55 if "enlarge" in sizes else 1.0)*(.60 if "shrink" in sizes else 1.0)
			var velocity := (.45 if "enlarge" in sizes else 1.0)*(1.40 if "shrink" in sizes else 1.0)
			_check(is_equal_approx(state.width,width*scale),"line width %s" % [sizes])
			_check(is_equal_approx(state.age,step*velocity) and is_equal_approx(state.runtime.cooldown_total,cooldown),
				"silk velocity does not rescale cooldown %s" % [sizes])
			foes[2].body.position = Vector2(0,48)
			_until(.25)
			_check(is_same(state.links[0].enemy,foes[0]) and (n!=174 or is_same(state.links[1].enemy,foes[1])),
				"hold original endpoints %s" % [sizes])
			_until(2)
			_check(state.finished and state.count==hits and foes[2]._hit_counter==0 and is_equal_approx(10000.0-foes[0].hp,damage),
				"same beats and total damage %s" % [sizes])
			_check(not snaps.is_empty() and is_equal_approx(snaps[0].state.body_scale,scale)
				and is_equal_approx(snaps[0].state.velocity_scale,velocity),"snap inherits shape %s" % [sizes])
	for sizes in [["enlarge"],["shrink"]]:
		_cast(180,[Vector2(180,0),Vector2(270,0)],sizes)
		foes[1].body.position = Vector2(90,21 if sizes[0]=="enlarge" else 17)
		_until(2)
		_check(foes[1]._hit_counter==(2 if sizes[0]=="enlarge" else 0),"resonant sweep matches width")
		_cast(177,[Vector2(195.2,0)],sizes)
		_until(2)
		_check(state.count==3 and is_equal_approx(state.trip,5.0),"last knot lands exactly at timeout")
		_cast(180,[Vector2(180,0),Vector2(240,0),Vector2(270,0)],sizes+["area_up"])
		var edge := 9.0 + 10.0 * 1.8 * (1.55 if sizes[0]=="enlarge" else .60)
		foes[1].body.position = Vector2(90,edge-.5)
		foes[2].body.position = Vector2(90,edge+.5)
		_until(2)
		_check(foes[1]._hit_counter==2 and foes[2]._hit_counter==0,"shape and area multiply once per sweep")

func _run() -> void:
	manager.setup(&"",self)
	for fps in [30,60,120]:
		step = 1.0/fps
		_check_pairs()
		_check_ends()
		_check_knot()
		_check_rebound()
		_check_beats()
		_check_sizes()
	manager.clear()
	for foe in foes: foe.body.free()
	print("DISTILLERY_THREAD checks=",checks," failures=",failures)
	quit(0 if failures.is_empty() else 1)

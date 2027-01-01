extends SceneTree
const F := preload("res://tests/ai_prayer/fixture.gd")
const MANAGER := preload("res://scripts/skills/skill_manager.gd")
var profile_store: ProfileStore
var counts := {}
var faults := 0
var checks := 0
var peak := 0
var event_shares := {}
var source_power := 0.0

func _initialize() -> void:
	call_deferred("_run")

func play_skill_fx(_data: Dictionary) -> void:
	pass

func hit(e: Dictionary, amount: float, _duration: float, _speed: float, _color: Color) -> float:
	e.hp -= amount
	counts[e.idx] = counts.get(e.idx,0)+1
	peak = maxi(peak,counts[e.idx])
	var shares: Array = event_shares.get_or_add(e.idx,[])
	shares.append(roundi(100*amount/source_power))
	return amount

func _sample(id: String, hz: int) -> int:
	peak = 0
	counts.clear()
	event_shares.clear()
	var actors := []
	for x in [54,92,138,202,278]:
		for y in [0,-42,42,-76,76]:
			var body := Node2D.new()
			root.add_child(body)
			body.position = Vector2(x,y)
			actors.append({"body":body,"hp":10000.0,"idx":actors.size(),"_hit_counter":0})
	var manager := MANAGER.new()
	manager.setup(&"",self)
	manager.set_quality_skills([id])
	var runtime := manager.runtime_for(id)
	source_power = runtime.damage()
	for frame in hz*4:
		var at := Vector2(minf(54.0*frame/hz,72),0)
		manager.cast_equipped(1.0/hz,at,actors,hit,{"facing":Vector2.RIGHT,"moving":true})
		if frame==0:
			runtime.cooldown_left = 50.0
		if manager.active.is_empty():
			break
	if id.begins_with("pr1_"):
		for target in event_shares:
			var hits: Array = event_shares[target]
			checks += 1
			if hits.count(70)>1 or hits.count(51)>1 or hits.size()!=hits.count(70)+hits.count(51):
				faults += 1
	checks += 1
	if not manager.active.is_empty():
		faults += 1
	manager.clear()
	for actor in actors:
		actor.body.free()
	return peak

func _run() -> void:
	profile_store = F.stocked()
	var def := F.DESIGN.duplicate()
	def.when = "ready"
	var src := F.CATALOG.from_number(70)
	var row := F.PLAN.compile_row(src,def,F.CATALOG.definition(src))
	var id := "pr1_"+F.PLAN.digest(["wave",def]).left(32)
	row.id = id
	F.CATALOG.bind_rows(profile_store,{id:row})
	for hz in [30,60,120]:
		var native := _sample(src,hz)
		var controlled := _sample(id,hz)
		var repeat := _sample(src,hz)
		print("WAVE hz=",hz," native=",native," priced=",controlled," native_after=",repeat)
		checks += 2
		if native!=repeat or controlled!=2:
			faults += 1
	print("WAVE checks=",checks," faults=",faults)
	quit(0 if faults==0 else 1)

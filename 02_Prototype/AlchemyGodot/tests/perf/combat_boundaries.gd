extends SceneTree
## Invariants for combat fast paths. No file, graphics or network dependencies.
const SPACE := preload("res://scripts/expedition_rebuild/grid_space.gd")
const SURFACE := preload("res://scripts/expedition_rebuild/terrain_surface_v5.gd")
const TARGETS := preload("res://scripts/ai_alchemy/combat/targets.gd")
const FX := preload("res://scripts/ai_alchemy/art/spell_fx.gd")
const ART := preload("res://scripts/ai_alchemy/art/spell_art.gd")
var checks := 0
var failures := 0

class Actor extends Node2D:
	var life_id := 77

class Arena:
	var enemies: Array[Dictionary] = []
	func _clip_combo_segment(a: Vector2, b: Vector2) -> Vector2:
		return a if b.x > 124.0 else b
	func ground_effect_reaches(_a: Vector2, b: Vector2) -> bool:
		return b.y < 128.0
	func _clip_skill_width(_a: Vector2, b: Vector2, _width: float) -> Vector2:
		return b if b.x >= -50.0 else Vector2.ZERO

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		if failures < 8:
			push_error(label)
		failures += 1

func _initialize() -> void:
	if not "--migration-test" in OS.get_cmdline_user_args():
		quit(2)
		return
	run.call_deferred()

func run() -> void:
	test_ground()
	test_targets()
	test_effects()
	print("COMBAT_BOUNDARIES checks=",checks," failures=",failures)
	quit(1 if failures else 0)

func test_ground() -> void:
	var rnd := RandomNumberGenerator.new()
	rnd.seed = 26
	var size := Vector2i(12,12)
	var cells := PackedByteArray()
	cells.resize(size.x*size.y)
	var space := SPACE.new()
	for offset in [Vector2.ZERO,Vector2(-288,-288),Vector2(-288,0),Vector2(2499840,-2499840)]:
		space.setup({"grid":{"open":cells,"origin":offset,"size":size,"cell_size":24.0}})
		for mode in 3:
			for i in cells.size():
				cells[i] = int(mode == 0 or (mode == 1 and i%12 != 5) or (mode == 2 and rnd.randf() > 0.21))
			for i in 2000:
				var a: Vector2 = offset + Vector2(rnd.randf_range(-1,289),rnd.randf_range(-1,289))
				var b: Vector2 = offset + Vector2(rnd.randf_range(-1,289),rnd.randf_range(-1,289))
				if i%5 == 0:
					a.x = offset.x + float(i%13)*24.0
					b.y = offset.y + float(i%13)*24.0
				if i%11 == 0:
					b = a + Vector2(0.23,0.19) # old last-good 0.1 squared tolerance
				if i%13 == 0:
					b.x = -3.5e-7 if offset.x == -288 else a.x
				var expected := space.clip(a,b,0.0).distance_squared_to(b) <= 0.1
				check(space.segment_clear(a,b,0.0) == expected,"segment %s -> %s" % [a,b])
	var grid := {"origin":Vector2.ZERO,"size":Vector2i(2,2),"cell_size":24.0,
		"height_px":PackedFloat32Array([0,18,19,32]),"height_tags":PackedByteArray([3,0,0,0])}
	# A cliff clamps only neighbours more than 18px from the containing cell.
	var point := Vector2(18,18)
	check(SURFACE.sample_grid(grid,point)==3.375,"cliff threshold")
	check(SURFACE.sample_grid(grid,point,false)==8.9375,"continuous height")
	grid.height_tags[0]=0
	check(SURFACE.sample_grid(grid,point)==8.9375,"live tag edit")
	grid.height_px[0]=16.0
	check(SURFACE.sample_grid(grid,point)==17.9375,"live height edit")
	check(SURFACE.sample_grid(grid,Vector2(-12,-30))==16.0,"border clamp")
	check(SURFACE.sample_grid(grid,Vector2.INF)==0.0,"invalid height query")

func test_targets() -> void:
	var field := Arena.new()
	for i in 310:
		var b := Node2D.new()
		root.add_child(b)
		b.position = Vector2(50,0)
		field.enemies.append({"body":b,"hp":50.0})
	var first := TARGETS.token(field.enemies[0])
	var center := Vector2.ZERO
	var snapshot := []
	# The 65th actor is in the annulus, but the first 64 also consume the scan pool.
	field.enemies[64].body.position = Vector2(120,0)
	TARGETS.fill_sweep(snapshot,field,center,120,true,{},5)
	check(snapshot.is_empty(),"orbit kept original 64-candidate cap")
	var swept := {}
	for i in 64:
		swept[TARGETS.token(field.enemies[i]).id]=true
	TARGETS.fill_sweep(snapshot,field,center,120,false,swept,5)
	check(snapshot.is_empty(),"swept actors still consume pool")
	check(TARGETS.choose(field,center,160,"nearest").id==first.id,"first wins equal scores")
	check(TARGETS.choose(field,center,160,"cluster").id==first.id,"cluster tie")
	check(TARGETS.choose(field,center,160,"nearest",{},5,"",{},{first.id:true}).body==field.enemies[1].body,"claim affects score")
	var rnd := RandomNumberGenerator.new()
	rnd.seed = 77
	for j in 60:
		swept.clear()
		for e in field.enemies:
			e.body.position = Vector2(rnd.randf_range(-144,144),rnd.randf_range(-144,144))
			e.hp = 0.0 if rnd.randi()%13==0 else 50.0
			e.invulnerable = rnd.randi()%11==0
			if rnd.randi()%4==0:
				swept[TARGETS.token(e).id] = true
		for orbit in [false,true]:
			var radius := 100.0
			var remaining := 1+j%5
			var expected := []
			for t in TARGETS.area(field,center,radius+(24 if orbit else 0),64):
				if swept.has(t.id) or (orbit and absf(center.distance_to(t.body.position)-radius)>24.0):
					continue
				expected.append(t.id)
				if expected.size()==remaining:
					break
			TARGETS.fill_sweep(snapshot,field,center,radius,orbit,swept,remaining)
			check(expected==snapshot.map(func(t): return t.id),"ordered sweep")
	for i in field.enemies.size():
		field.enemies[i].hp = float(i>=300)
		field.enemies[i].invulnerable = false
	check(TARGETS.choose(field,center,300,"weakest").is_empty(),"300 scan cap")
	for e in field.enemies:
		e.body.free()

func test_effects() -> void:
	var fx := FX.new()
	root.add_child(fx)
	fx.setup(null)
	var actor := Actor.new()
	root.add_child(actor)
	var data := {"family":"star","palette":"dawn","trail":"helix","motif":"petal","shape":"chain","seed":37,"status":"burn"}
	var shot := {"_pool_generation":7,"pos":Vector2(16,4)}
	fx.emit_event(data,"flight",Vector2.ZERO,Vector2(70,0),2.0,10,{"actor":actor,"state":shot})
	var m := fx._live[0]
	var original_style := m.style
	check(m.life==77 and m.generation==7 and m.follows and m.path.size()==1,"attached mark")
	actor.life_id+=1
	fx.advance(0.01)
	check(fx.active_count()==0 and shot.pos==Vector2(16,4),"old life retired, projectile preserved")
	data.seed=333
	fx.emit_event(data,"heal",Vector2(1,2),Vector2(2,3),0.5)
	check(fx._live[0]==m and m.actor==null and not m.follows and m.life == -1,"recycled mark has no actor")
	check(m.state.is_empty() and m.generation == -1 and m.time==0 and m.path.is_empty(),"old path and shot reset")
	check(m.style.seed==333 and original_style.seed==37,"mutable preview gets a fresh style")
	fx.emit_event(data,"return",Vector2(1,2),Vector2(2,3),1.0,20,{"state":shot})
	check(fx._live[1].style==m.style,"shared palette")
	shot._pool_generation+=1
	fx.advance(0.05)
	check(fx._live==[m] and m.alive(),"recycled shot retires only previous flight")
	fx.advance(0.5)
	check(fx._live.is_empty(),"natural lifetime")
	for i in 100:
		data.seed=i
		for j in 10:
			fx.emit_event(data,"cast",Vector2.ZERO,Vector2(j,0),0.1)
		fx.advance(0.11)
		check(fx._idle.size()<=FX.LIMIT and fx._styles.size()<=ART.LIMIT,"bounded per scene")
	fx.clear()
	check(fx._live.is_empty() and fx._idle.is_empty() and fx._styles.is_empty(),"clear releases references")
	actor.free()
	fx.free()

extends SceneTree

const PRESSURE := preload("res://scripts/expedition_rebuild/sweep_pressure_v5.gd")
const ENEMY := preload("res://scripts/field_enemy.gd")
var failures := 0
var checks := 0


func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(message)


func group(p: PRESSURE, at: float, batch: int, kills: int = 4) -> void:
	for i in 4:
		var enemy := {"ambient_batch":batch, "hp":10.0, "max_hp":10.0}
		p.hit(enemy, 10.0 if i >= 4 - kills else 3.0, at)
		if i < 4 - kills:
			enemy.hp = 7.0
			p.hit(enemy, 7.0, at + 0.1)


func sweep(p: PRESSURE, start: float, kills: int = 4) -> void:
	for i in 3:
		group(p, start + i * 4.0, i, kills)


func check_birth_stats(p: PRESSURE) -> void:
	var body := ENEMY.new()
	var boosted := {"hp":12.5, "max_hp":12.5, "body":body}
	p.apply_at_birth(boosted)
	check(boosted.hp==25.0 and boosted.max_hp==25.0 and boosted._first_hit_cap==12.5,"one normal HP bar per hit")
	check(is_equal_approx(ENEMY.DAMAGE * body.attack_damage_multiplier(), 10.8), "ordinary contact and melee +20%")
	body.configure_difficulty(1.8, 1.0)
	var shots: Array[float] = []
	body._emit_stone(func(_at: Vector2, _aim: Vector2, _kind: int, factor: float): shots.append(factor))
	check(shots.size()==1 and is_equal_approx(shots[0], 2.16), "stone retains +20% even at terrain cap")
	boosted.erase("_first_hit_cap")
	p.apply_at_birth(boosted)
	check(boosted.hp==25.0 and not boosted.has("_first_hit_cap"),"first hit cannot be restored by reapplying")
	body.free()
	var calf := ENEMY.new()
	calf.configure_difficulty(1.4, 1.0)
	for base in [100.0, 372.5]:
		var elite := {"hp":base, "max_hp":base, "body":calf}
		p.apply_elite_at_birth(elite)
		p.apply_elite_at_birth(elite)
		check(elite.hp==base+50.0 and elite.max_hp==elite.hp, "elite +50 once, after scaling")
		check(not elite.has("_first_hit_cap") and is_equal_approx(calf.attack_damage_multiplier(), 1.4), "elite has no attack boost or first-hit cap")
	var boss := {"boss":true, "hp":300.0}
	p.apply_elite_at_birth(boss)
	p.apply_at_birth(boss)
	check(boss.hp==300.0,"boss remains unchanged")
	calf.free()


func _initialize() -> void:
	var p := PRESSURE.new()
	var chipped := {"hp":10.0, "max_hp":10.0, "ambient_batch":0}
	p.hit(chipped, 1.0, 0.0, true)
	chipped.hp -= 1.0
	p.hit(chipped, 1.0, 0.2, true)
	chipped.hp -= 1.0
	check(p.snapshot().samples.is_empty() and not chipped.has("_sweep_sampled"), "repeated auto attacks preserve skill sample")
	p.hit(chipped, 8.0, 0.5)
	check(p.snapshot().samples.size()==1 and not p.snapshot().samples[0].lethal, "chip-assisted kill below full HP cannot qualify")
	chipped = {"hp":10.0, "max_hp":10.0, "ambient_batch":0}
	p.hit(chipped, 2.0, 0.6, true)
	chipped.hp = 8.0
	p.hit(chipped, 10.0, 0.7)
	check(p.snapshot().samples[1].lethal, "a skill strong enough to kill at full HP still counts")
	p.restore({})
	for i in 20:
		p.hit({"hp":10.0}, 10.0, i)
		p.hit({"hp":1.0, "max_hp":10.0, "ambient_batch":i % 4}, 1.0, i)
		p.hit({"hp":10.0, "ambient_batch":i % 4}, 0.0, i)
	check(p.snapshot().samples.is_empty(), "non-ambient, damaged and zero-damage targets excluded")
	for i in 8:
		group(p, 20.0, i % 4)
	check(p.activate_at < 0.0,"one screen clear is not sustained")
	group(p,29.0,1)
	check(p.activate_at < 0.0,"two spikes cannot activate")
	p.restore({})
	for i in 4:
		group(p,i*4.0,0)
	check(p.activate_at < 0.0,"one batch cannot activate")
	p.restore({})
	group(p,0.0,0)
	group(p,15.0,1)
	group(p,19.0,2)
	check(p.activate_at < 0.0,"stale samples expire")
	p.restore({})
	sweep(p,0.0,2)
	check(p.activate_at < 0.0 and p.snapshot().samples.size()==12,"only first hits count and 50% is insufficient")
	p.pause_sampling(true)
	sweep(p,20.0)
	check(not p.locked and p.snapshot().samples.is_empty(),"no activation from events or pressure")
	p.pause_sampling(false)
	group(p,40.0,0,3)
	group(p,44.0,1,3)
	var saved := p.snapshot()
	group(p,48.0,2,3)
	check(not p.locked and p.activate_at == 78.0 and p.snapshot().samples.is_empty(),"qualifying series schedules 30s delay")
	p.restore(saved)
	check(not p.locked and p.snapshot().samples.size()==8,"independent copy of partial window")
	group(p,48.0,2,3)
	check(p.activate_at == 78.0,"partial window resumes")
	p.pause_sampling(true)
	sweep(p,55.0)
	check(not p.activate_if_due(77.99) and not p.locked and p.activate_at == 78.0,"delay survives events and further hits")
	var pending := p.snapshot()
	p = PRESSURE.new()
	p.restore(pending)
	check(not p.activate_if_due(77.999) and p.activate_if_due(78.0) and p.locked, "countdown survives checkpoint and activates without another hit")
	check(not p.activate_if_due(108.0), "activation runs only once")
	for i in 10:
		p.pause_sampling(i%2==0)
		sweep(p,120.0*i,0 if i<5 else 4)
		check(p.locked and p.snapshot().samples.is_empty(),"no further steps or decay")
	check_birth_stats(p)
	var restored := PRESSURE.new()
	restored.restore(p.snapshot())
	check(restored.locked,"persistent through save")
	for rank in [1,2,3,4,5]:
		restored.restore({"rank":rank,"samples":saved.samples,"idle":100.0})
		check(restored.locked and restored.snapshot().samples.is_empty(),"old positive rank migrates to a single locked state")
	restored.restore({"rank":0})
	check(not restored.locked,"old neutral save stays neutral")
	restored.restore({})
	var ordinary := {"hp":12.5,"max_hp":12.5}
	restored.apply_at_birth(ordinary)
	check(not restored.locked and ordinary.hp==12.5 and not ordinary.has("_first_hit_cap"),"new expedition starts without boost")
	var calf := {"hp":100.0, "max_hp":100.0}
	restored.apply_elite_at_birth(calf)
	check(calf.hp==100.0 and calf.max_hp==100.0, "elite before lock unchanged")
	# 9/15 including a finishing one-shot, spanning 3 batches. Earlier
	# observations never meet both the minimum span and lethal percentage.
	group(restored,0.0,0,2)
	group(restored,4.0,1,2)
	group(restored,5.0,1,3)
	for i in 3:
		restored.hit({"ambient_batch":2, "hp":10.0}, 3.0 if i==0 else 10.0, 8.0)
	check(restored.activate_at == 38.0 and not restored.locked,"60% inclusive")
	print("sweep pressure: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)

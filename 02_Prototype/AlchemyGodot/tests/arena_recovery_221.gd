extends "res://tests/five_region_encounters_smoke.gd"
## Collision and warning fixtures, without changing any player's progression.
var hits:=0
func hit(_amount:float,_aim:Vector2)->bool:
	hits+=1
	return true
func burst(_at:Vector2,_c:Color): pass

func run()->void:
	if not "--migration-test" in OS.get_cmdline_user_args():
		quit(2)
		return
	var actors:=Node2D.new()
	root.add_child(actors)
	var mushroom:=BOSS.new()
	root.add_child(mushroom)
	mushroom.setup(actors,false,BOSS.BOUNDS,2,"赤斑菇")
	mushroom.preparation=0
	var bait:=CharacterBody2D.new()
	bait.position=mushroom.travel_bounds.get_center()
	actors.add_child(bait)
	var middle:=bait.position
	var marked:=0
	var safe:=0
	for turn in 6:
		mushroom.target=middle
		mushroom.fire()
		var covered:=false
		for zone in mushroom.zones:
			if middle.distance_to(zone.position)<=zone.radius: covered=true
		check(mushroom.zones.size()==5 and covered==(turn%2==1),"spore center alternates, count remains five")
		if covered: marked+=1
		if not covered: safe+=1
		mushroom.zones.clear()
	print("SPORE center_exposed=",marked," center_safe=",safe)
	mushroom.wave=1
	mushroom.phase=BOSS.Phase.AIM_FAN
	mushroom.elapsed=0.0
	for i in 61: mushroom.advance(1.0/60,bait,hit,burst)
	check(mushroom.locked and mushroom.target.is_equal_approx(middle),"cast locked before release")
	for i in 16:
		bait.move_and_collide(Vector2(2,0))
		mushroom.advance(1.0/60,bait,hit,burst)
	check(mushroom.zones.any(func(z):return z.position.is_equal_approx(middle) and z.warning==1.15),"marked circle stays where warning started")
	for i in 58: mushroom.advance(1.0/60,bait,hit,burst)
	check(hits==0,"warning cannot hurt")
	for i in 15: mushroom.advance(1.0/60,bait,hit,burst)
	check(hits==1,"staying in the second warning is no longer safe")
	for i in 40: bait.move_and_collide(Vector2(0,5))
	for i in 98: mushroom.advance(1.0/60,bait,hit,burst)
	check(hits==1,"walking out avoids all further payments")
	mushroom.sound.stop()
	mushroom.sound.stream=null
	mushroom.free()
	actors.free()
	await process_frame
	actors=Node2D.new()
	root.add_child(actors)
	var king:=BOSS.new()
	root.add_child(king)
	king.setup(actors,true,BOSS.BOUNDS,4,"国王")
	king.preparation=0.0
	var from:=king.body.position
	# Fence shape and relative contact point measured on the seed-168 capital layout.
	var wall:=StaticBody2D.new()
	var collider:=CollisionShape2D.new()
	collider.shape=RectangleShape2D.new()
	collider.shape.size=Vector2(71.22842,18.85458)
	wall.add_child(collider)
	wall.position=from+Vector2(37.0625,-31.4648)
	actors.add_child(wall)
	king.travel_bounds=Rect2(from-Vector2(20.08,436.46),Vector2(1120,550))
	var target:=CharacterBody2D.new()
	target.position=from+Vector2(628.92,-117.46)
	actors.add_child(target)
	await physics_frame
	await physics_frame
	hits=0
	king.phase=BOSS.Phase.DASH
	king.aim=Vector2(0.492922,-0.870073)
	king.dash_remaining=king.attack_distance()
	king.advance(1.0/60,target,hit,burst)
	var first:=king.body.position.distance_to(from)
	check(first<0.5 and king.phase==BOSS.Phase.RECOVER,"reproduces a near-zero dash at the fence")
	var peak:=0.0
	var clear:=true
	var bounds:=Rect2(wall.position-collider.shape.size*.5,collider.shape.size)
	for i in 58:
		var before:=king.body.position
		king.advance(1.0/60,target,hit,burst)
		var at:=king.body.position
		peak=maxf(peak,at.distance_to(before))
		clear=clear and king.travel_bounds.has_point(at) and at.distance_to(at.clamp(bounds.position,bounds.end))>=king.RADIUS-0.1
	var gap:=king.body.position.distance_to(from)
	check(clear and peak<=2.68 and gap>55 and hits==0,"actual collision-safe recovery, no blink, no hit")
	king.next_dash=true
	king.start_attack()
	var before:=king.body.position
	for i in 79: king.advance(1.0/60,target,hit,burst)
	var after:=king.body.position.distance_to(before)
	check(after>88 and king.phase==BOSS.Phase.DASH,"following telegraphed dash can leave the corner")
	print("KING initial=",first," recovery=",gap," max_step=",peak," clear=",clear," following=",after," hits=",hits)
	wall.free()
	king.travel_bounds=Rect2(king.body.position-Vector2(360,0),Vector2(1120,550))
	var edge:=king.body.position
	var runner:=CharacterBody2D.new()
	runner.position=edge-Vector2(148.74,0.42)
	actors.add_child(runner)
	king.next_dash=true
	king.start_attack()
	for i in 39: king.advance(1.0/60,runner,hit,burst)
	var warning:=king.aim
	check(king.locked and warning.is_equal_approx(Vector2.LEFT),"aim projected onto upper edge before telegraph locks")
	for i in 42:
		runner.move_and_collide(Vector2(0,3))
		king.advance(1.0/60,runner,hit,burst)
	var travel:=king.body.position.distance_to(edge)
	check(travel>112.0 and king.aim==warning and is_equal_approx(king.body.position.y,edge.y),"no edge cancellation or steering after lock")
	print("RIM aim=",warning," distance=",travel," y_displacement=",king.body.position.y-edge.y)
	# Edge cases from playtest E: a player can walk ~36 px beyond the southern limit.
	for outward:Vector2 in [Vector2.DOWN,Vector2.RIGHT,Vector2.LEFT]:
		edge=king.body.position
		var size:=Vector2(1120,1100)
		king.travel_bounds=Rect2(edge-(Vector2.ONE+outward)*size*0.5,size)
		var tangent:=outward.orthogonal()
		runner.position=edge+tangent*103.0+outward*36.0
		king.next_dash=true
		king.start_attack()
		for i in 39: king.advance(1.0/60,runner,hit,burst)
		check(king.locked and king.aim.is_equal_approx(tangent),"king locks along edge "+str(outward))
		for i in 42:
			runner.move_and_collide(-outward*3.0)
			king.advance(1.0/60,runner,hit,burst)
		var stride:=king.body.position-edge
		check(stride.dot(tangent)>112.0 and absf(stride.dot(outward))<0.1 and king.aim.is_equal_approx(tangent),
			"no edge cancellation after lock "+str(outward))
		print("RIM side=",outward," aim=",king.aim," stride=",stride)
	king.sound.stop()
	king.sound.stream=null
	king.free()
	actors.free()
	await process_frame
	await create_timer(.25).timeout
	OS.delay_msec(100)
	print("ARENA_221 checks=",checks," failures=",failures.size())
	quit(int(not failures.is_empty()))

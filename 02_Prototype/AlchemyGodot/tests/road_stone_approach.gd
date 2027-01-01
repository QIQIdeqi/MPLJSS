extends SceneTree
## Real C02 collision and movement. Seed 5 used to place the first stone at
## this cliff corner. Exercise both a fresh placement and an old saved site.
const OLD_SITE := Vector2(837.9788,1286.679)
const ACROSS := OLD_SITE - Vector2(170,0)
var failed := 0

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, label: String) -> void:
	print("STONE ", "OK " if ok else "FAIL ", label)
	if not ok:
		failed += 1
		push_error(label)

func move(axis: Vector2) -> void:
	for key in ["move_right","move_left","move_down","move_up"]:
		Input.action_release(key)
	if axis.x != 0: Input.action_press("move_right" if axis.x > 0 else "move_left",absf(axis.x))
	if axis.y != 0: Input.action_press("move_down" if axis.y > 0 else "move_up",absf(axis.y))

func run() -> void:
	if not OS.get_cmdline_user_args().has("--migration-test"):
		quit(2)
		return
	var f = load("res://scenes/levels/trade_road_02.tscn").instantiate()
	f.save_path = "user://stone_%d.cfg" % OS.get_process_id()
	f.field_seed = 5
	f.save.set_value("trial","starter","mist")
	f.save.set_value("trial","foraged",true)
	root.add_child(f)
	current_scene = f
	for i in 80:
		await physics_frame
		if f._chunk_nav.has(Vector2i.ZERO) and f.quality_gathering.sites[0].has("position"): break
	var g = f.quality_gathering
	var hero = f.player
	var site: Dictionary = g.sites[0]
	var space = f._chunk_space[f.chunk_at(hero.position)]
	check(space.clear_at(site.position,g.REACH) and f._gate_walk_clear(hero.position,site.position),"fresh site has open approach and room around it")
	site.position = OLD_SITE
	hero.position = Vector2(799.795,1324.863)
	g._physics_process(0.01)
	var press := InputEventAction.new()
	press.action = "interact"
	press.pressed = true
	check(hero.position.distance_to(OLD_SITE) < g.REACH and not f._gate_walk_clear(hero.position,OLD_SITE),"reproduce blocked corner in interaction range")
	check("取断层石样" not in g.route.text and "采集" not in g.labels[0].text,"HUD and marker do not offer a blocked pickup")
	g._input(press)
	check(not g._road_sampled(),"interact cannot bypass the corner")
	hero.position = ACROSS
	g._physics_process(0.01)
	check("绕行" in g.route.text and not g.route._targets.is_empty() and f._gate_walk_clear(ACROSS,g.route._targets[0]),"compass points around the cliff")
	move(Vector2.RIGHT)
	for i in 12: await physics_frame
	move(Vector2.ZERO)
	print("STONE after walking ",hero.position, " route ",g.route.text)
	check(absf(hero.position.x - 706.0) < 0.1,"normal walking stops one foot radius before the rock at x=720")
	var dash_id: int = hero.dash_use_id
	Input.action_press("dodge")
	await physics_frame
	Input.action_release("dodge")
	var safe := true
	for i in 14:
		await physics_frame
		safe = safe and hero.position.x <= 706.1 and space.clear_at(hero.position,13.9)
	print("STONE after dodge ",hero.position, " route ",g.route.text)
	check(hero.dash_use_id > dash_id and safe,"a real dodge spends a charge without crossing the cliff")
	for i in 100:
		if "取断层石样" in g.route.text or g.route._targets.is_empty(): break
		if i % 10 == 0: print("STONE follow ", hero.position," -> ", g.route._targets[0])
		move(hero.position.direction_to(g.route._targets[0]))
		await physics_frame
		safe = safe and space.clear_at(hero.position,13.9)
	move(Vector2.ZERO)
	print("STONE final ",hero.position, " route ",g.route.text)
	check(safe and "取断层石样" in g.route.text and "采集" in g.labels[0].text and site.position == OLD_SITE,"following the compass reaches the original site on foot")
	g._input(press)
	check(g._road_sampled(),"the old stone is collectible from the walkable side")
	current_scene = null
	f.free()
	quit(1 if failed else 0)

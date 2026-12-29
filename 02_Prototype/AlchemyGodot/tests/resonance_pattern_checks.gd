extends SceneTree

## Real training actors, isolated automatic reaction clock, no normal casts.
const STAGE := "res://scenes/skill_test_stage.tscn"
const CONTOUR := preload("res://scripts/run/resonance_contour.gd")
const RULES := preload("res://scripts/run/quality_reactions.gd")
const CATALOG := preload("res://scripts/skills/quality_skill_catalog.gd")
const FULL := 1000.0
const BOSS := {
	"star_32":1.24, "tide_32":1.24, "crystal_32":1.20, "aether_32":1.00,
	"star_311":1.16, "tide_311":1.12, "crystal_311":1.20, "aether_311":0.92,
	"star_221":1.36, "tide_221":1.30, "crystal_221":1.38, "aether_221":1.08
}
var stage
var battle
var checks := 0
var failures := 0

func _initialize() -> void:
	run.call_deferred()

func verify(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("PATTERN_FAIL ", label)

func near(actual: float, expected: float, label: String) -> void:
	verify(absf(actual - expected) < 0.002, "%s actual=%.5f expected=%.5f" % [label,actual,expected])

func run() -> void:
	seed(17122026)
	stage = load(STAGE).instantiate()
	root.add_child(stage)
	current_scene = stage
	await process_frame
	stage.set_physics_process(false)
	stage.crit_chance = 0.0
	check_contours()
	check_boss()
	check_relay()
	check_domain()
	check_joint()
	print("RESONANCE_PATTERNS checks=%d failures=%d" % [checks, failures])
	battle = null
	stage.queue_free()
	await process_frame
	quit(1 if failures else 0)

func layout(key: String, offsets: Array, ids: Array = []) -> void:
	stage.test_dummy_count = offsets.size()
	verify(stage.configure_quality_test(stage.BUILD_PRESETS[key] if ids.is_empty() else ids, []), key+" load")
	# Aid presets deliberately start at half health in the interactive arena.
	stage.hp = stage.max_health()
	battle = stage.quality_battle
	verify(battle.recipe.kind == key, key+" expected lead and composition")
	var manager: SkillManager = stage.test_skills()
	manager.quality_context = stage.skill_action_context()
	manager.quality_enemies = stage.enemies
	manager.quality_origin = stage.player.position
	for i in offsets.size():
		var e: Dictionary = stage.enemies[i]
		e.max_hp = FULL
		e.hp = FULL
		e.anchored = false
		e.body.position = stage.player.position + offsets[i]

func fire(mode: int = 0) -> float:
	verify(battle.charge_practice(mode), "practice launch")
	verify(battle.last.get("strong",false) == (mode == 1), "manual strength")
	return battle.last.budget

func taken(index := 0) -> float:
	return FULL - float(stage.enemies[index].hp)

func check_boss() -> void:
	for key: String in BOSS:
		for mode in 2:
			layout(key, [Vector2(104,0)])
			var boss: Dictionary = stage.enemies[0]
			boss.boss = true
			var pos: Vector2 = boss.body.position
			var player: Vector2 = stage.player.position
			var d := fire(mode) * 0.65
			battle.advance(8.0, true)
			near(taken(), d * BOSS[key] * (4.0/3.0 if mode else 1.0), "%s/%d boss" % [key,mode])
			verify(pos == boss.body.position and float(boss.get("freeze_left",0)) == 0.0, key+" boss immune")
			verify(player == stage.player.position, key+" no forced movement")
			verify(battle.window_left == 0.0 and battle.beat == 1, key+" fast-forward closes exactly one window")
			verify(not boss.has("family_burn_left"), key+" no incidental family burn")

func check_relay() -> void:
	layout("star_32", [Vector2(100,0),Vector2(120,0),Vector2(140,0)])
	var d := fire(1)
	for i in 3:
		near(taken(i), 0.14 * d, "each opener assigned once")
	battle.advance(0.74,true)
	near(taken(),0.14*d,"relay windup")
	battle.advance(0.02,true)
	for i in 3:
		near(taken(i),0.62*d,"three overlapping detonations merge")
	battle.advance(5.63,true)
	near(taken(),1.24*d,"two rounds, before strong extra")
	battle.advance(0.02,true)
	near(taken(),(1.24+0.14*2/3)*d,"extra opener at 6.4")
	battle.advance(0.75,true)
	near(taken(),1.24*d*4/3,"extra close at 7.15")
	layout("star_32",[Vector2(80,0),Vector2(170,0),Vector2(270,0)])
	stage.enemies[1].invulnerable = true
	stage.enemies[2].invulnerable = true
	d = fire()
	stage.enemies[0].invulnerable = true
	stage.enemies[1].invulnerable = false
	battle.advance(0.76,true)
	near(taken(0),0.14*d,"lost target takes opening only")
	near(taken(1),0.48*d,"replacement takes closing only")
	near(taken(2),0.0,"untargetable neighbor unaffected")
	layout("aether_32",[Vector2(94,0)])
	d = fire()
	battle.advance(0.3,true)
	var state: Dictionary = battle.snapshot()
	battle.restore(state,1)
	near(taken(),0.22*d,"restore cannot replay opening")
	stage.enemies[0].invulnerable = true
	battle.advance(2.0,true)
	near(battle.window_left,5.7,"invulnerability does not freeze the clock")
	stage.enemies[0].invulnerable = false
	battle.advance(0.46,true)
	near(taken(),0.22*d,"a missed relay never replays upon target return")
	battle.advance(2.0,true)
	near(taken(),0.72*d,"the following relay keeps its original schedule")
	verify(battle.effects.shield > 0.0,"overheal makes shield")
	layout("tide_32",[Vector2(75,0),Vector2(105,0),Vector2(135,0)])
	stage.enemies[2].elite = true
	var fixed: Vector2 = stage.enemies[2].body.position
	fire()
	battle.advance(0.76,true)
	verify(stage.enemies[2].body.position == fixed,"elite is not dragged")
	verify(stage.enemies[0].body.position.distance_to(stage.enemies[1].body.position) < 30.0,
		"relay brings ordinary enemies closer")

func check_domain() -> void:
	layout("star_311",[Vector2(285,0)])
	stage.enemies[0].boss = true
	var d := fire(1) * 0.65
	near(taken(),d*0.29*4/3,"distant boss is still hit")
	battle.advance(1.99,true)
	near(taken(),d*0.29*4/3,"no early second pulse")
	battle.advance(0.02,true)
	near(taken(),d*0.29*8/3,"pulse two")
	layout("tide_311",[Vector2(60,0),Vector2(150,0),Vector2(180,0)])
	stage.enemies[2].displacement_immune = true
	var a: Vector2 = stage.enemies[0].body.position
	var b: Vector2 = stage.enemies[1].body.position
	var c: Vector2 = stage.enemies[2].body.position
	d = fire()
	battle.advance(0.25,true)
	var slide := maxf(a.distance_to(stage.enemies[0].body.position),b.distance_to(stage.enemies[1].body.position))
	verify(slide > 0.0 and slide <= 16.01,"current moves at most one tile per second")
	verify(stage.enemies[2].body.position == c,"immune current target untouched")
	for i in 3:
		near(taken(i),d*0.22,"current still sweeps whole domain")
	layout("aether_311",[Vector2(50,0),Vector2(80,0),Vector2(100,0),Vector2(130,0),Vector2(156,0)])
	stage.hp = stage.max_health()-30.0
	var hp: float = stage.hp
	d = fire()
	near(stage.hp-hp, minf(4*0.23*d*0.1,stage.max_health()*0.02),"aether recovery cap")
	near(stage.build_damage,d*0.23*4,"at most four siphon targets")

func check_joint() -> void:
	layout("crystal_221",[Vector2(90,0),Vector2(110,0),Vector2(130,0)])
	stage.enemies[1].freeze_immune = true
	stage.enemies[2].elite = true
	var d := fire(1)
	battle.advance(0.39,true)
	near(taken(),0.0,"no attack before collision")
	battle.advance(0.02,true)
	near(taken(),d*0.62,"one hit on ordinary target")
	near(taken(1),d*0.69,"freeze-immune conversion")
	near(taken(2),d*0.85*0.69,"elite conversion")
	near(stage.enemies[0].get("freeze_left",0.0),0.6,"ordinary freezes")
	near(stage.enemies[1].get("freeze_left",0.0),0.0,"immune not frozen")
	battle.advance(4.0,true)
	stage.enemies[0].freeze_left = 0.0
	battle.advance(0.35,true)
	near(taken(),d*0.62*(2.0+2.0/3.0),"strong finisher at 4.75")
	near(stage.enemies[0].freeze_left,0.0,"finisher does not lock again")
	var ids := ["sk_renewal_flask","sk_fireball","sk_fire_hammer_v1","sk_rolling_stone","sk_quartz_reed"]
	layout("star_221",[Vector2(124,0),Vector2(180,0),Vector2(221,0)],ids)
	d = fire()
	battle.advance(0.41,true)
	near(taken(),d*0.68,"self footprint even at full health")
	near(taken(1),d*0.30,"fire fringe only")
	near(taken(2),0.0,"outside fringe")
	layout("star_221",[Vector2(269,0)],ids)
	d = fire()
	battle.advance(0.41,true)
	near(taken(),d*0.68,"self fallback hits once at range")
	layout("tide_221",[Vector2(90,0),Vector2(140,76),Vector2(180,118)])
	var side_start: Vector2 = stage.enemies[1].body.position
	d = fire()
	battle.advance(0.41,true)
	near(taken(0),d*0.54,"tidal core hit")
	near(taken(1),d*0.54,"tidal side swept in once")
	near(taken(2),0.0,"outside tidal reach")
	near(side_start.distance_to(stage.enemies[1].body.position),64.0,"tidal side moves up to one tile")

static func clip_test(a: Vector2, b: Vector2) -> Vector2:
	return a.move_toward(b,256.0)

func check_contours() -> void:
	var forms := {}
	for id in CATALOG.ids():
		var c := CONTOUR.create(id, Vector2.ZERO, Vector2(96,0), Vector2(160,0), Vector2.ZERO, clip_test, 0)
		var form := RULES.form(id)
		forms[form] = int(forms.get(form,0))+1
		verify(c.form == form and not form.is_empty() and c.radius > 0, id+" valid footprint")
		var p := Vector2(96,0)
		near(CONTOUR.gap(c,p,CONTOUR.axis(c,p)),0.0,id+" includes primary target")
		var far := Vector2(-501,238)
		verify(CONTOUR.gap(c,far,CONTOUR.axis(c,far)) > 64.0, id+" bounded footprint")
		if form == "line":
			near(Vector2(c.start).distance_to(c.end),256.0,id+" clipped by wall")
	verify(forms == {"point":59,"area":41,"line":30,"sweep":20,"chain":10,"self":30,"path":10},"all 200 single hosts")
	var stamp := CONTOUR.create("sk_fire_hammer_v1", Vector2.ZERO, Vector2(96,0), Vector2.INF, Vector2.ZERO, clip_test, 0)
	near(CONTOUR.gap(stamp,Vector2(128,42),CONTOUR.axis(stamp,Vector2(128,42))),0.0,"stamp retains square corners")
	var wave := CONTOUR.create("sk_wave", Vector2.ZERO, Vector2(96,0), Vector2.INF, Vector2.ZERO, clip_test, 0)
	near(wave.angle, deg_to_rad(64.0),"wave sector angle")
	near(wave.radius,320.0,"wave sector length")
	verify(CONTOUR.gap(wave,Vector2(0,85),Vector2.ZERO)>40.0,"wave excludes side targets")

extends SceneTree
const CONTACT := preload("res://scripts/run/combat_contact_feedback.gd")
const ENEMY := preload("res://scripts/field_enemy.gd")
var checks := 0
var failures := 0

func _initialize() -> void:
	run.call_deferred()

func check(ok:bool,s:String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("COMBAT_CONTACT_FAIL ",s)

func run() -> void:
	var f := (load("res://scenes/levels/greyford_01.tscn") as PackedScene).instantiate()
	f.field_seed = 41
	root.add_child(f)
	current_scene = f
	f.set_physics_process(false)
	f.player.set_physics_process(false)
	f.stage_active = true
	var source := ENEMY.new()
	source.setup(ENEMY.Kind.SKELETON,f.player.movement_bounds,null)
	f.actors.add_child(source)
	source.position = f.player.position + Vector2(100,0)
	var contact := f.contact_feedback as CONTACT
	check(is_instance_valid(contact),"receipts use the actual combat CanvasLayer")
	var entry := {"body":source, "hp":100.0, "boss":false, "elite":false, "ordinary_spawn":false}
	f.enemies.append(entry)
	var base:float = f.basic_bolt_damage()
	var feet := source.position
	var normal:float = f.damage_enemy(entry,base)
	check(100.0-entry.hp == normal and contact.contacts.back().grade == CONTACT.Weight.LIGHT,
		"normal hit queued only after real deduction")
	var light_recoil := source.art.position.length()
	check(source.position == feet and light_recoil > 0.0, "Contact moves the art alone")
	var heavy:float = f.damage_enemy(entry,base*3.5)
	check(heavy > normal and contact.contacts.back().grade == CONTACT.Weight.HEAVY,
		"larger hit has a separate contact weight")
	check(source.position == feet and source.art.position.length() > light_recoil, "A heavy hit has stronger visual recoil")
	source.advance_spawn_hold(.16,1.0)
	check(source.position == feet and source.art.position.is_zero_approx(), "Recovered art has no residual displacement")
	var before := contact.contacts.size()
	check(f.damage_enemy(entry,0.0) == 0.0 and contact.contacts.size() == before,"no receipt on zero damage")
	f.player.dodge = .1
	var previous_hp:float = f.hp
	check(not f.hurt(1.0,Vector2.LEFT,source) and f.hp == previous_hp and contact.hurt_left == 0.0,
		"dodge never creates a damage indication")
	f.player.dodge = 0.0
	check(f.hurt(1.0,Vector2.LEFT,source) and f.hp < previous_hp and contact.hurt_heading == Vector2.RIGHT
		and contact.hurt_left > 0.0,"damage cue correctly points toward a real attacker to the right")
	var old_hurt := contact.hurt_left
	check(not f.hurt(1.0,Vector2.UP,null) and contact.hurt_left == old_hurt,"grace window does not create a new receipt")
	contact._process(.35)
	f.hurt_cooldown = 0.0
	f.quality_battle.seal = 5.0
	previous_hp = f.hp
	check(f.hurt(1.0,Vector2.LEFT,source) and f.hp == previous_hp
		and contact.guarded and contact.hurt_heading == Vector2.RIGHT,
		"full mitigation has a distinct guard indication and no health loss")
	f.damage_enemy(entry,999.0)
	check(not f.enemies.has(entry) and contact.contacts.back().grade == CONTACT.Weight.FINISHER,
		"kill accent occurs only on real death")
	for i in 70:
		contact.opponent(Vector2(i*6.0,0),Vector2.ZERO,20.0,2.0,true)
	check(contact.contacts.size() == CONTACT.LIMIT,"dense encounters obey a bounded presentation pool")
	contact._process(.35)
	check(contact.contacts.is_empty() and contact.hurt_left == 0.0, "all presentation entries expire and stop ticking")
	var center: Vector2 = f.get_global_transform_with_canvas().affine_inverse() * f.get_viewport_rect().get_center()
	contact.reset()
	contact.opponent(center,center-Vector2.RIGHT,40,2,false,0.23,false,true)
	check(contact.shake_offset().is_zero_approx(),"Secondary hits do not shake the screen")
	contact.reduced = true
	contact.opponent(center,center-Vector2.RIGHT,40,2,false)
	check(contact.shake_offset().is_zero_approx(),"Reduced flashes disable the new kick")
	contact.reduced = false
	contact.opponent(center,center-Vector2.RIGHT,40,2,false)
	var first_kick := contact.shake_offset()
	contact.opponent(center,center+Vector2.RIGHT,40,2,false,0.23,true)
	check(first_kick.x > 0.0 and first_kick.length() <= 3.0 and first_kick == contact.shake_offset(),"Same-frame impacts cannot stack or flip the camera")
	contact._process(.12)
	check(contact.shake_offset().is_zero_approx(), "Camera is settled before impact fragments disappear")
	f.queue_free()
	await process_frame
	print("COMBAT CONTACT %d/%d" % [checks-failures,checks])
	quit(0 if failures==0 else 1)

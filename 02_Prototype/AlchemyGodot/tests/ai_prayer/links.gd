extends "res://tests/fixed_resonance_effect_flow.gd"
## Bind the resulting *stored* product, not a free combat alias, to a fifth
## slot. Reuse the game's resonance tests, actual hit code and test actors.
const F := preload("res://tests/ai_prayer/fixture.gd")
const B := preload("res://scripts/run/quality_battle.gd")
const R := preload("res://scripts/skills/quality_rune_catalog.gd")
var p
var id: String
var ids: Array

func _initialize() -> void:
	if not "--migration-test" in OS.get_cmdline_user_args():
		quit(2)
		return
	run.call_deferred()

func run() -> void:
	seed(61255)
	var file := F.directory()+"/sockets.cfg"
	p = F.stocked(file)
	var forecast := F.FORGE.forecast_prayer(p,F.BASE,0,1,1,0,"")
	var result := F.FORGE._settle(p,F.BASE,0,1,1,0,"",F.bundle(p,forecast))
	if not result.get("learned",false):
		printerr("No product in controlled preparation")
		quit(1)
		return
	id = result.skill
	var reskin := F.bottle(p,"秋溟","dusk","heavy")
	var variant := F.bottle(p,"长露","plain","quick")
	p = F.reload_profile(file)
	ids = ["sk_fireball_v1","sk_fireball_v2","sk_firewall","sk_condensing_tube",id]
	var before: Dictionary = p.snapshot()
	field = load(STAGE).instantiate()
	root.add_child(field)
	current_scene = field
	await process_frame
	field.set_physics_process(false)
	field.crit_chance = 0.0
	field.test_basic_attack = false
	var detached := B.new()
	detached.setup(null,ids)
	verify(detached.planned==ids.slice(0,4) and detached.recipe.is_empty(),"no profile cannot inherit a fifth")
	field.profile_store=F.stocked()
	verify(not field.configure_quality_test(ids,[]),"foreign profile cannot equip")
	field.profile_store=p
	verify(not field.configure_quality_test([id,reskin],[]),"training rejects cosmetic duplication")
	verify(field.configure_quality_test([id,variant],[]),"training accepts distinct rules")
	var probe := B.new()
	probe.setup(field,[id,reskin,variant])
	verify(probe.planned==[id,variant],"battle deduplicates same rules")
	var manager: SkillManager = field.test_skills()
	manager.set_quality_skills([id,reskin,variant])
	verify(manager.runtime_for(id)!=null and manager.runtime_for(reskin)==null and manager.runtime_for(variant)!=null,"actual equipped action identity")
	field.set_test_dummy_count(3)
	if _configure():
		_rune_and_window()
	if _configure():
		_swap_and_restore()
	verify(before==p.snapshot(),"practice never changes stock, run state or starter")
	field.queue_free()
	await process_frame
	await process_frame
	print("PRAYER LINKS checks=%d failures=%d" % [checks,failures])
	quit(1 if failures else 0)

func _configure() -> bool:
	var bindings := []
	var slots := []
	for key in ["quick","tracking"]:
		for slot in R.supported_slots(id,key,false):
			if slot not in slots:
				slots.append(slot)
				bindings.append({"host":id,"level":2,"rune":key,"slot":slot})
				break
	verify(bindings.size()==2,"two compatible rune sockets")
	var ok: bool = field.configure_quality_test(ids,bindings,1,false,false)
	verify(ok,"mixed roster with a generated fifth")
	if not ok:
		return false
	m=field.test_skills()
	m.quality_context=field.skill_action_context()
	m.quality_origin=field.player.position
	m.quality_enemies=field.enemies
	for i in field.enemies.size():
		var e: Dictionary=field.enemies[i]
		e.max_hp=500.0
		e.hp=500.0
		e.anchored=false
		e.body.position=field.player.position+Vector2(100+i*27,0)
	var b = field.quality_battle
	verify(b.recipe.kind=="star_41" and b.active==ids and b.planned==ids,"native 4+1 family and order")
	verify(b.runes.rank(id,"quick")==2 and b.runes.rank(id,"tracking")==2,"real bindings")
	return true

func _rune_and_window() -> void:
	var b = field.quality_battle
	verify(b.charge_practice(0) and b.beat==1 and b.window_left==8,"normal mixed release")
	verify(is_equal_approx(b.effects.factor(id,"damage"),1.2),"inherits group boost")
	verify(is_equal_approx(b.effects.factor(ids[3],"damage"),1.4),"singleton unchanged")
	var target: Dictionary = field.enemies[0]
	var loss := strike(id,target,10.0)
	var rt: SkillRuntime = m.runtime_for(id)
	var natural: float=b.runes.natural_cooldown(id,rt.base.cooldowns)
	verify(is_equal_approx(loss,12.0) and is_equal_approx(target.hp,488.0),"measured primary with 4+1")
	verify(natural<rt.base.cooldowns and is_equal_approx(rt.cooldown_total,natural),"quick applies exactly once")
	verify(is_equal_approx(report(id,"烈性受益施放"),1.0) and report(F.BASE,"烈性受益施放")==0,"one receipt on actual host")
	var serial: int=m._family_cast.serial
	verify(b.runes.rank(id,"tracking",serial)==2,"cast captures bound rune")
	verify(not b.charge_practice(1),"no overlapping bonus")
	b.advance(8.0,false)
	verify(b.window_left==0 and b.elapsed==8.0 and b.effects.factor(id,"damage")==1.0,"end after eight, next charge running")
	target.hp=500.0
	verify(is_equal_approx(strike(id,target,10.0),10.0),"returns to original power")
	print("MIXED damage=",loss," cooldown=",natural," window_after=",b.window_left," next_charge=",b.elapsed)

func _swap_and_restore() -> void:
	var b=field.quality_battle
	b.advance(5.0,true)
	verify(b.grant_catalyst("tide"),"obtain catalyst for generated fifth")
	var offer: Dictionary = b.catalyst_preview()
	verify(offer.usable and offer.source==id and offer.target not in ids,"native guest only")
	if not offer.usable:
		return
	var guest: String = offer.target
	var sockets := {}
	for key in ["quick","tracking"]:
		sockets[key] = b.runes.slots[id].find(b.runes._uid(id,key))
	verify(b.use_catalyst() and b.active[4]==guest and b.elapsed==5.0 and b.planned==ids,"borrow without paying twice or losing charge")
	verify(b.runes.combat_hosts()==b.active and b.runes.hosts==ids,"only actual combat host changes")
	for key in ["quick","tracking"]:
		var socket: int=sockets[key]
		var borrowed: int = b.runes.rank(guest,key)
		verify(socket>=0 and borrowed==(2 if socket in R.supported_slots(guest,key,false) else 0), "only compatible "+key+" borrowed")
	verify(b.charge_practice(0) and b.window_left==8.0,"guest uses mixed window")
	b.advance(3.0,false)
	var handoff: Dictionary=b.snapshot()
	verify(B.saved_slot_order(handoff)==b.active,"roster saved in original order")
	var resumed := B.new()
	resumed.setup(field,ids)
	resumed.restore(handoff,1)
	verify(resumed.active==b.active and resumed.planned==ids and resumed.beat==1 and resumed.window_left==5.0,"resume without duplicate release")
	resumed.advance(5.0,false)
	verify(resumed.active==ids and resumed.runes.rank(id,"quick")==2 and resumed.runes.rank(id,"tracking")==2,"resume returns both sockets")
	b.advance(5.0,false)
	verify(b.active==ids and b.runes.combat_hosts()==ids and b.temporary_skill.is_empty() and b.elapsed==8.0,"return fifth and continue charging")
	verify(m.runtime_for(id)!=null and b.runes.rank(id,"tracking")==2,"live skill restored")

extends SceneTree

const BATTLE := preload("res://scripts/run/quality_battle.gd")
const PANEL := preload("res://scripts/upgrade/quality_rune_panel.gd")
var errors := 0

class ClockField extends Node:
	var alchemy_system := {"skills":SkillManager.new()}

func check(ok: bool, label: String) -> void:
	if not ok:
		errors += 1
		push_error(label)

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	_numeric_rewards()
	var battle := BATTLE.new()
	battle.setup(null, [])
	var runes = battle.runes
	runes.random.seed = 713
	battle.configure_talents({"c1":3,"c2":1,"c6":1,"c8":1,"c9":1,"c10":1,"w5":1,"w7":1},"fixture","split",true)
	check(runes.slots.magic_bolt.size()==10 and runes.refresh_left==3,"empty spell loadout gets ten slots and three refreshes")
	var panel := PANEL.new()
	root.add_child(panel)
	check(panel.open_for(runes),"open formal rune panel")
	var first: Array = runes.current_offers()
	check("split" in first and first.size()==3 and runes.queue[0].fixed=="split","opening reward includes pinned rune")
	panel._refresh("fixture:level:2",runes.offer_revision())
	panel._refresh("fixture:level:2",runes.offer_revision())
	check(first==runes.current_offers() and runes.refresh_left==3,"repeat-clicking ordinary refresh cannot silently discard the paid offer")
	panel._select("")
	panel._ask_seal("split")
	check(first==runes.current_offers() and runes.sealed_type=="","sealing paid offer waits for the explicit confirmation")
	panel._select("")
	var action: Dictionary = runes.reward_actions("split")[0]
	check(runes.claim("fixture:level:2","split","magic_bolt",action.slot,action.old),"claim actual Lv2 in advance")
	battle.sync_level(2,"fixture")
	check(not runes.has_pending(),"level two cannot pay twice")
	battle.sync_level(3,"fixture")
	var second: Array = runes.current_offers()
	var upgraded: String = runes.queue[0].get("furnace","")
	check(upgraded in second and not runes.furnace_pending,"furnace bonus revealed on second reward")
	var resume := BATTLE.new()
	resume.setup(null,[])
	var state := battle.snapshot()
	state.runes.spec = "star"
	state.runes.weight = 2.3
	resume.restore(state,3)
	runes = resume.runes
	check(runes.current_offers()==second and runes.queue[0].furnace==upgraded,"reopening retains all three and their bonus")
	check(runes.specialization=="" and runes.specialization_weight==1.0,"legacy specialization cannot leak into a new talent snapshot")
	action = runes.reward_actions(upgraded)[0]
	check(action.level==2 and runes.claim("fixture:level:3",upgraded,"magic_bolt",action.slot,action.old),"new rune actually obtained at level two")
	resume.sync_level(4,"fixture")
	var offers: Array = runes.current_offers()
	var removed: String = offers[1]
	check(runes.seal("fixture:level:4",removed),"seal one reward slot")
	var replacement: Array = runes.current_offers()
	check(replacement[0]==offers[0] and replacement[2]==offers[2] and removed not in replacement,"seal leaves other slots intact")
	check(runes.refresh() and runes.refresh_left==2 and removed not in runes.current_offers(),"reroll excludes sealed type")
	check(runes.refine("fixture:level:4",runes._uid("magic_bolt","split")) and runes.rank("magic_bolt","split")==2 and not runes.has_pending(),"refine consumes exactly one reward")
	for rune in runes.GENERAL+runes.SPECIAL:
		if not runes.supports("magic_bolt",rune) or not runes._uid("magic_bolt",rune).is_empty():
			continue
		if not runes.slots.magic_bolt.has(""):
			break
		var uid := str(runes.next_item)
		runes.grant_bag("test:"+rune,rune)
		check(runes.relocate(uid,"magic_bolt",runes.slots.magic_bolt.find("")),"equip a legal type")
	check(runes.slots.magic_bolt.size()==10 and not runes.slots.magic_bolt.has(""),"all ten slots filled")
	var full := BATTLE.new()
	full.setup(null,[])
	full.restore(resume.snapshot(),4)
	check(full.runes.slots==runes.slots and full.runes.instances==runes.instances,"all ten and ranks survive actual runtime restore")
	check(removed not in runes.compass_choices(),"discovery excludes sealed type")
	var one := str(runes.next_item)
	check(runes.grant_bag("event:1",removed) and not runes.grant_bag("event:1",removed),"revealed compass can still pay once after seal")
	var two := str(runes.next_item)
	runes.grant_bag("material",removed)
	var result: Array = runes.preview_reforge(one,two)
	check(result.size()==3 and removed not in result,"reforge excludes both inputs, even if identical")
	check(not runes.relocate(one,"magic_bolt",0),"preview holds the two inputs")
	runes.cancel_reforge()
	check(runes.preview_reforge(two,one)==result,"same inputs cannot reroll")
	panel.open_for(runes)
	panel._switch("build")
	check(runes.confirm_reforge(result[0]) and not runes.confirm_reforge(result[0]) and not runes.instances.has(one) and not runes.instances.has(two),"reforge atomic and once per run")
	var ordinary := BATTLE.new()
	ordinary.setup(null,["sk_soul_needle"])
	ordinary.configure_talents({"c9":1},"other")
	check(ordinary.runes.slots.magic_bolt.size()==2,"one supplied skill prevents ten-slot build")
	var clock_field := ClockField.new()
	var clocks := BATTLE.new()
	clocks.setup(clock_field,["sk_thunder_salt","sk_soul_needle"])
	clocks.configure_talents({"c7":2},"clocks")
	for skill in clocks.active:
		var timer := SkillRuntime.new()
		timer.setup(skill)
		timer.cooldown_left = 3.0
		clock_field.alchemy_system.skills.runtimes.append(timer)
	var leading = clock_field.alchemy_system.skills.runtimes[0]
	var following = clock_field.alchemy_system.skills.runtimes[1]
	clocks.advance(5.9,true)
	check(leading.cooldown_left==3,"no recharge before reaction")
	clocks.advance(0.1,true)
	check(leading.cooldown_left==2 and following.cooldown_left==3,"real reaction decrements first tied runtime only")
	clocks.runes.grant_bag("stride","stride")
	clocks.runes.relocate("1",clocks.active[1],0)
	clocks.advance(6,true)
	check(leading.cooldown_left==1 and following.cooldown_left==3,"stride runtime excluded even with longer cooldown")
	clock_field.free()
	panel.free()
	print("TALENT_RUNE_FLOW failures=", errors)
	quit(1 if errors else 0)

func _numeric_rewards() -> void:
	var loadout := ["sk_frost_powder", "sk_renewal_flask", "sk_thunder_salt", "sk_wind_flask", "sk_dual_chamber_needle"]
	var battle := BATTLE.new()
	battle.setup(null, loadout)
	battle.sync_level(4, "numeric")
	var runes = battle.runes
	while runes.has_pending():
		runes.decline(runes.queue[0].id)
	runes.random.seed = 53829
	var seen := {}
	check(runes.GENERAL.size() == 10 and runes.SPECIAL.size() == 20, "eight new specialist runes, quick appears once")
	check(runes.targets("damage_up").all(func(a): return a.host not in ["sk_frost_powder","sk_renewal_flask","sk_wind_flask"]), "no attack bonuses for zero-damage hosts")
	for i in 160:
		battle.sync_level(i+5, "numeric")
		var key: String = runes.queue[0].id
		var offers: Array = runes.current_offers()
		var selected := ""
		for id: String in offers:
			if runes.STAT_BONUSES.has(id) and not seen.has(id):
				selected = id
				break
		if selected.is_empty():
			runes.decline(key)
			continue
		var actions: Array = runes.reward_actions(selected)
		var target: Dictionary = actions[0]
		check(runes.claim(key, selected, target.host, target.slot, target.old), "offered new rune equips " + selected)
		var saved := BATTLE.new()
		saved.setup(null, loadout)
		saved.restore(battle.snapshot(), i+5)
		check(saved.runes.rank(target.host, selected) == 1, "new reward restores its binding " + selected)
		check(runes.relocate(runes.slots[target.host][target.slot], "", -1), "new rune can be returned to bag " + selected)
		seen[selected] = true
		if seen.size() == runes.STAT_BONUSES.size():
			break
	check(seen.size() == 8, "all eight numeric runes offered to matching hosts in genuine three-choice pool")

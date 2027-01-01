extends "res://tests/campaign_v5_quest_compat.gd"
## Reuse the isolated campaign fixtures and the real interaction handlers.
const GATHER := preload("res://scripts/alchemy/quality_gathering.gd")

func run() -> void:
	if not OS.get_cmdline_user_args().has("--migration-test"):
		quit(2)
		return
	var ordinary := GATHER.MATERIALS.ids()
	var first_site := {}
	var valid := true
	for i in 400:
		var id := "first-harvest-%d" % i
		var draws := GATHER.greyford_companions(id)
		var seen := {}
		valid = valid and draws.size() == 4 and draws == GATHER.greyford_companions(id)
		for j in draws.size():
			valid = valid and draws[j] in ordinary and not seen.has(draws[j])
			seen[draws[j]] = true
			if j < 2:
				first_site[draws[j]] = true
	expect(valid and first_site.size() == 16, "400 runs cover every ordinary material at the first deposit, without boss drops")
	var press := InputEventAction.new()
	press.action = &"interact"
	press.pressed = true
	var f = enter("greyford_01", 27711, false)
	f.player.locked = false
	var g = f.quality_gathering
	for i in 2:
		g.sites[i].position = f.player.position
		if i == 1:
			g._input(press)
			expect(f.run_manager.ledger.total() == 3, "locked ore does not give companion materials")
			g.ward = g.WATCH_GOAL
		g._input(press)
		g._input(press)
		expect(g.sites[i].get("harvested", false) and f.run_manager.ledger.total() == 3 * (i + 1), "one harvest per site")
	g.trace = 2
	g.finish_dew()
	g.finish_dew()
	expect(f.run_manager.ledger.total() == 7 and not g.first_trip, "identifying dew keeps its single quest reward")
	for id in ["mist_moss","nitrate_frost","dew"]:
		expect(f.run_manager.material_count(id) >= 1, "quest keeps " + id)
	current_scene = null
	f.free()
	await process_frame
	f = enter("greyford_01", 27711, true)
	f.player.locked = false
	g = f.quality_gathering
	g.sites[0].position = f.player.position
	expect(g.treat_water("pure") and not g.treat_water("pure") and f.run_manager.ledger.total() == 5, "distillation pays once")
	var state: Dictionary = g.snapshot()
	var prior: Array = g.companion_materials.duplicate()
	state.target = "husk_gold"
	state.uncollected = [{"material":"chime_seed", "at":f.player.position, "source":"kill_12"}]
	g.free()
	g = GATHER.new()
	f.quality_gathering = g
	f.add_child(g)
	g.setup(f, state)
	g._input(press)
	expect(g.companion_materials == prior and f.run_manager.ledger.total() == 5, "restored spring remains spent")
	expect(g.target.is_empty() and f.material_drops.all(func(drop): return drop.material_id in ordinary), "boss materials cannot appear as tracked or loose gathering rewards")
	g.sites[1].position = f.player.position
	var before: int = f.material_drops.size()
	g._input(press)
	g._input(press)
	expect(f.run_manager.ledger.total() == 7 and f.material_drops.size() == before + 1, "one loose landmark item and two companions, eight finds in all")
	current_scene = null
	f.free()
	await process_frame
	print("GREYFORD GATHER V03 ", checks - failed, "/", checks)
	quit(int(failed > 0))

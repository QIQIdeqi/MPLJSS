extends SceneTree
## Fast deterministic simulation. Counts generated loot, not player collection.
## The optional columns are explicit gathering, tracking and talent assumptions.
const BUDGET := preload("res://data/materials/run_loot_budget.gd")
const DROPS := preload("res://data/materials/drop_table.gd")
const MATS := preload("res://data/materials/material_data.gd")
const EVENTS := preload("res://scripts/world_events/catalog.gd")
const REGION := preload("res://levels/first_level_enemies.tres")
const RUNS := 100
const DURATION := 900.0
var errors := 0
var pool := {}


func check(condition: bool, message: String) -> void:
	if not condition:
		errors += 1
		if errors <= 5:
			printerr(message)


func _initialize() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 251230
	var budget := BUDGET.new()
	budget.restore({}, 422.0)
	check(budget.defeat(422.0, 12, false, rng, 4, 3) == Vector2i.ONE, "legacy checkpoint doesn't pay past time")
	var saved := budget.snapshot()
	var restored := BUDGET.new()
	restored.restore(saved, 422.0)
	check(restored.snapshot() == saved and restored.defeat(422.0, 24, false, rng, 4, 3) == Vector2i.ZERO,
		"restoring the checkpoint doesn't release a second reward")
	for mastered in [false, true]:
		var major := EVENTS.payout(&"greyford_01", mastered)
		major.append_array(major.duplicate())
		var trophy: String = major.back()
		check(restored.event_rewards(422.0, major, true) == [trophy, trophy],
			"large event awards the best ingredient twice even when the budget is full")
	# 100, 600 and 3,600 kills over 15 minutes. Last two cases include
	# optional objectives. In case 3, include tracking.
	simulate("slow", 100, 0, 0)
	simulate("explore", 600, 5, 7)
	simulate("fast", 3600, 15, 10)
	for id: String in MATS.ids():
		check(pool.has(id), "missing basic ingredient " + id)
	for id: String in MATS.MANOR:
		check(not pool.has(id), "ordinary kill gave a Boss ingredient " + id)
	print("LOOT_BUDGET_","PASS" if errors == 0 else "FAIL"," cases=",RUNS * 3," errors=",errors," pool=",pool)
	quit(0 if errors == 0 else 1)


func simulate(label: String, kills: int, events: int, gathered: int) -> void:
	var totals := Vector2i.ZERO
	var low := Vector2i(999,999)
	var high := Vector2i.ZERO
	var valid := 0
	for trial in RUNS:
		var budget := BUDGET.new()
		var rng := RandomNumberGenerator.new()
		rng.seed = 12000 * kills + trial
		var result := Vector2i(gathered,0)
		var completed := 0
		var next_elite := 180.0
		for i in range(1,kills + 1):
			var seconds := (i - rng.randf()) * DURATION / kills
			if completed < events and seconds >= (completed + 0.5) * DURATION / events:
				var mastered := completed % 2 == 0
				var large := completed % 5 == 4
				var offered := EVENTS.payout(&"greyford_01",mastered)
				if large:
					offered.append_array(offered.duplicate())
				var payout := budget.event_rewards(seconds,offered,large)
				check(not payout.is_empty() and payout.back() == offered.back(), "event lost its trophy")
				if large:
					var middle := floori(float(payout.size()) / 2)
					check(payout.slice(0, middle) == payout.slice(middle), "large event does not double identical items")
				result.x += payout.size()
				completed += 1
			var elite := seconds >= next_elite
			if elite:
				next_elite += 180.0
			var reward := budget.defeat(seconds, i, elite, rng, REGION.normal_material_every, REGION.normal_coin_every)
			result += reward
			if reward.x > 0:
				var drop := DROPS.roll_enemy(rng,"elite" if elite else "common")
				var id := str(drop.keys()[0])
				check(drop.size() == 1 and drop[id] == 1, "kill reward must be one physical ingredient")
				pool[id] = int(pool.get(id,0)) + 1
			if i == kills / 2:
				var checkpoint := budget.snapshot()
				budget = BUDGET.new()
				budget.restore(checkpoint,seconds)
		if result.x >= 30 and result.x <= 50 and result.y >= 200 and result.y <= 300:
			valid += 1
		low = low.min(result)
		high = high.max(result)
		totals += result
	print("LOOT_15M ",label," range=",low,"..",high," average=",Vector2(totals)/RUNS," in_range=",valid,"/",RUNS)
	check(valid >= 95, label + " falls outside the target too often")

extends SceneTree
## godot --headless --script res://tests/workshop_batch_smoke.gd -- --migration-test
const STORE := preload("res://scripts/run/profile_store.gd")
const FORGE := preload("res://scripts/alchemy/quality_workshop.gd")
const STAR := preload("res://scripts/alchemy/workshop_talents.gd")
const CHART := preload("res://data/talents/star_chart.gd")
const SIEVE := "sk_furnace_lens"
const SALT := FORGE.TEACH_SKILL
var errors := 0
var checks := 0

class MemoryStore extends STORE:
	var writes := 0
	var reject := false

	func save_profile() -> bool:
		writes += 1
		return super.save_profile() and not reject

func _initialize() -> void:
	if not OS.get_cmdline_user_args().has("--migration-test"):
		printerr("Run with -- --migration-test")
		quit(2)
		return
	_run.call_deferred()

func _check(condition: bool, label: String) -> void:
	checks += 1
	if not condition:
		errors += 1
		push_error(label)

func _stocked(id: String, count: int) -> MemoryStore:
	var p := MemoryStore.new()
	p.setup(ConfigFile.new(), "")
	var r := FORGE.recipe(id)
	p.material_inventory[r.main] = count * r.main_units
	p.material_inventory[r.aux] = count * r.aux_units
	p.workshop.seed = 119
	return p

# Pick reproducible outcomes without relying on platform-specific seed constants.
func _seed_for(id: String, ranges: Array) -> int:
	var rng := RandomNumberGenerator.new()
	for value in 10000:
		var match_all := true
		for i in ranges.size():
			rng.seed = ("%s:quality:%s:%s" % [value, id, i + 1]).hash()
			var u := rng.randf()
			if u < ranges[i][0] or u >= ranges[i][1]:
				match_all = false
				break
		if match_all:
			return value
	_check(false, "unable to prepare roll sequence")
	return -1

func _compare_catalog() -> void:
	for id: String in FORGE.SKILLS.base_ids():
		var pair := FORGE.recipe(id)
		for buff in 4:
			var batch := _stocked(id, 5)
			var single := _stocked(id, 5)
			var q := FORGE.preview(batch, id)
			var label := "%s / %d" % [id, buff]
			var receipt := FORGE.brew_batch(batch, id, q.stock, q.sequence, 5, buff)
			_check(receipt.ok and batch.writes == 1 and q.max_batch == 5, "one write " + label)
			if not receipt.ok:
				continue
			var wins := 0
			for i in 5:
				var next := FORGE.preview(single, id)
				var one := FORGE.brew(single, id, next.stock, next.sequence) if buff == 0 else FORGE.brew_batch(single, id, next.stock, next.sequence, 1, buff)
				wins += int(one.learned)
			_check(wins == receipt.successes and 5 - wins == receipt.failures and wins > 0, "outcomes " + label)
			_check(batch.material_inventory == single.material_inventory and batch.quality_skill_stock() == single.quality_skill_stock() and FORGE.potion_stock(batch) == FORGE.potion_stock(single), "economy " + label)
			_check(STAR.state(batch) == STAR.state(single) and FORGE.preview(batch, id) == FORGE.preview(single, id), "next attempt " + label)
			_check(receipt.after == q.stock + wins * (2 if buff == 2 else 1) and receipt.produced == receipt.after - q.stock, "output " + label)
			_check(receipt.spent_main == wins * pair.main_units + (0 if buff == 3 else 5 - wins), "main " + label)
			_check(receipt.spent_aux == wins * pair.aux_units - receipt.refunded, "aux " + label)
			_check(receipt.first and batch.has_crafted_skill(id) and FORGE.preview(batch, id).sequence == 6, "discovery " + label)

func _check_pity_and_teaching() -> void:
	var unlucky := _seed_for(SIEVE, [[0.81, 1], [0.81, 1], [0.81, 1]])
	for buff in 4:
		var p := _stocked(SIEVE, 4)
		p.workshop.seed = unlucky
		var losses := FORGE.brew_batch(p, SIEVE, 0, 1, 3, buff)
		_check(losses.ok and not losses.learned and losses.pity == 3 and losses.spent_aux == 0, "three misses")
		_check(not p.has_crafted_skill(SIEVE) and FORGE.SKILLS.title(SIEVE) not in losses.message, "no spoiler")
		_check(losses.spent_main == (0 if buff == 3 else 3), "protection")
		var fourth := FORGE.preview(p, SIEVE)
		_check(FORGE.boosted_rate(fourth, buff) == 100, "guaranteed rate")
		var hit := FORGE.brew_batch(p, SIEVE, 0, 4, 1, buff)
		_check(hit.guaranteed == 1 and hit.pity == 0 and hit.produced == (2 if buff == 2 else 1), "guarantee")
		_check(hit.refunded == (1 if buff in [1, 3] else 0) and hit.spent_aux == 1 - hit.refunded, "guarantee compensation")
	var teaching := _stocked(SALT, 2)
	teaching.save.set_value("story_workbench", "progress", {"facts":{"c01_cleared":true}})
	teaching.save.set_value("quality_skills", "pity", {SALT:3})
	teaching.workshop.seed = _seed_for(SALT, [[0, 1], [0.96, 1]])
	var lesson := FORGE.brew_batch(teaching, SALT, 0, 1, 2, 1)
	_check(lesson.teaching and lesson.successes == 1 and lesson.pity == 1 and lesson.spent_aux == 1, "teaching once")
	_check(lesson.guaranteed == 0 and lesson.refunded == 0 and not FORGE.preview(teaching, SALT).teaching, "teaching takes precedence")
	_check(FORGE.boosted_rate({"rate":90}, 1) == 95 and FORGE.boosted_rate({"rate":40}, 1) == 50, "swirl cap")
	var edge := _stocked(SIEVE, 1)
	edge.workshop.seed = _seed_for(SIEVE, [[0.71, 0.79]])
	_check(FORGE.brew_batch(edge, SIEVE, 0, 1, 1, 1).learned, "swirl affects the actual roll")

func _check_transactions() -> void:
	var p := _stocked(SIEVE, 3)
	var pair := FORGE.recipe(SIEVE)
	p.material_inventory[pair.aux] -= 1
	_check(FORGE.max_batch(p, SIEVE) == 2 and FORGE.max_batch(p, "invalid") == 0, "full recipe capacity")
	var initial := p.snapshot()
	for args in [[0, 1, 3, 3], [0, 1, 0, 1], [0, 1, 1, 4], [0, 0, 1, 1], [1, 1, 1, 1]]:
		_check(not FORGE.brew_batch(p, SIEVE, args[0], args[1], args[2], args[3]).ok, "invalid request")
	_check(p.snapshot() == initial and p.writes == 0, "rejection is read-only")
	var ranks := {}
	for id in CHART.NODES:
		ranks[id] = 1
	ranks.w1 = 3
	p.save.set_value("talents", "star_version", 1)
	p.save.set_value("talents", "ranks", ranks)
	p.record_crafted_skill(SIEVE)
	STAR.put(p, {"offers":[SIEVE], "boosted":[SIEVE], "misses":3})
	p.workshop.seed = _seed_for(SIEVE, [[0.86, 0.89], [0.86, 0.89]])
	var before := p.snapshot()
	p.reject = true
	var failed := FORGE.brew_batch(p, SIEVE, 0, 1, 2, 2)
	_check(not failed.ok and p.snapshot() == before and p.writes == 1, "rollback including talent ledger")
	p.reject = false
	var r := FORGE.brew_batch(p, SIEVE, 0, 1, 2, 2)
	_check(r.ok and not r.first and r.successes == 1 and r.produced == 2 and r.extra == 1, "retry with one fire coupon")
	var data := STAR.state(p)
	_check(data.hot_used and data.charged and data.samples[SIEVE] == 1 and data.personal[SIEVE] == 2, "two copies, one talent event")
	var after := p.snapshot()
	_check(not FORGE.brew_batch(p, SIEVE, 0, 1, 2, 1).ok and not FORGE.brew(p, SIEVE, 0, 1).ok, "changed request blocked")
	_check(FORGE.brew_batch(p, SIEVE, 0, 1, 2, 2) == r and p.writes == 2 and p.snapshot() == after, "exact retry returns receipt")
	var saved := ConfigFile.new()
	saved.parse(after.config)
	var restored := MemoryStore.new()
	restored.setup(saved, "")
	_check(FORGE.brew_batch(restored, SIEVE, 0, 1, 2, 2) == r and restored.writes == 0, "replay after reload")

func _run() -> void:
	_compare_catalog()
	_check_pity_and_teaching()
	_check_transactions()
	print("WORKSHOP_BATCH ", checks, " checks, ", errors, " failed")
	quit(0 if errors == 0 else 1)

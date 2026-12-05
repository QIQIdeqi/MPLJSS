extends SceneTree
const C := preload("res://scripts/world_events/catalog.gd")
const Draw := preload("res://scripts/world_events/karma_draw.gd")
const GREYFORD := &"greyford_01"
const DRAWS_PER_SEED := 400
const SEEDS := 30
var checks := 0
var failures := 0

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, detail: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("WORLD_EVENT_KARMA_FAIL " + detail)

func run() -> void:
	var pool: Array = C.POOLS[GREYFORD]
	check(pool == [C.Kind.INTERACT, C.Kind.WAVES, C.Kind.SECTORS], "Greyford offers three legal event types, two combat-focused")
	var counts := {}
	var repeats := 0
	var backtracks := 0
	var rotations := 0
	var longest_gap := 0
	for seed_index in SEEDS:
		var sample := Draw.new()
		sample.setup(pool, 7261 * seed_index + 17)
		var last_at := {}
		var last := -1
		var previous := -1
		for i in DRAWS_PER_SEED:
			var draw := sample.take()
			counts[draw] = int(counts.get(draw, 0)) + 1
			repeats += int(draw == last)
			if previous >= 0:
				backtracks += int(draw == previous)
				rotations += int(draw != previous and draw != last)
			longest_gap = maxi(longest_gap, i - int(last_at.get(draw, -1)) - 1)
			last_at[draw] = i
			previous = last
			last = draw
	var observations := DRAWS_PER_SEED * SEEDS
	check(counts.size() == pool.size() and pool.all(func(kind: int) -> bool:
		return absf(float(counts.get(kind, 0)) / observations - 1.0 / pool.size()) < 0.02),
		"all legal types stay within two percentage points of equal long-term share")
	check(repeats == 0, "no consecutive repeats")
	check(backtracks > observations * 0.05 and rotations > observations * 0.55, "reduces A-B-A while avoiding a scripted A-B-C cycle")
	check(longest_gap <= Draw.MAX_MISSES, "drought priority bounds misses in the live three-kind pool")
	var live := Draw.new()
	live.setup(pool, 77)
	var untouched := live.checkpoint()
	var untouched_restored := Draw.new()
	untouched_restored.setup(pool, -77)
	untouched_restored.restore(untouched, -1, 0)
	check(untouched_restored.checkpoint() == untouched, "fresh checkpoint restores without implicitly drawing or changing initial state")
	for i in 5:
		live.take()
	var before_preview := live.checkpoint()
	var pending := live.peek()
	var pending_save := live.checkpoint()
	for i in 100:
		live.peek()
	check(live.checkpoint() == pending_save and before_preview.misses == pending_save.misses,
		"preview and retry do not alter drought, and only the first preview consumes a random ticket")
	var restored := Draw.new()
	restored.setup(pool, -321)
	restored.restore(pending_save, -1, 0)
	check(restored.peek() == pending and restored.take() == live.take(), "pending draw is honored on restore")
	var same := true
	for i in 100:
		same = (live.take() == restored.take()) and same
	check(same and live.checkpoint() == restored.checkpoint(), "checkpoint resumes exact future event sequence")
	var legacy0 := Draw.new()
	var legacy1 := Draw.new()
	legacy0.setup(pool, 7)
	legacy1.setup(pool, 9)
	legacy0.restore({}, C.Kind.INTERACT, 944)
	legacy1.restore({}, C.Kind.INTERACT, 944)
	var next := legacy0.take()
	check(next != C.Kind.INTERACT and next == legacy1.take(), "old shared-RNG checkpoints avoid repeating the last kind and migrate deterministically")
	var singleton := Draw.new()
	singleton.setup([C.Kind.WAVES], 0)
	check(singleton.take() == C.Kind.WAVES and singleton.take() == C.Kind.WAVES, "one-kind pool still works")
	singleton.setup([], 0)
	check(singleton.take() == -1, "empty pool does not draw")
	print("WORLD_EVENT_KARMA counts=%s max_misses=%d immediate_repeats=%d A-B-A=%d A-B-C=%d checks=%d failures=%d" %
		[counts, longest_gap, repeats, backtracks, rotations, checks, failures])
	quit(int(failures > 0))

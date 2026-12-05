extends RefCounted
## Draw only from the regional pool. History advances on successful placement,
## not on preview, failed placement, encounter discovery or completion.
const BASE_WEIGHT := 100
const MISS_WEIGHT := 55
const PENULTIMATE_PERCENT := 55
const MAX_MISSES := 7
const SEED_SALT := 0x4B41524D
const CHECKPOINT_VERSION := 1

var _rng := RandomNumberGenerator.new()
var _pool: Array = []
var _misses := {}
var _pending := -1
var _last := -1
var _previous := -1

func setup(pool: Array, run_seed: int) -> void:
	_pool.assign(pool)
	_rng.seed = run_seed ^ SEED_SALT
	_reset_misses()
	_pending = -1
	_last = -1
	_previous = -1

func peek() -> int:
	if _pending != -1 or _pool.is_empty():
		return _pending
	var overdue := false
	for candidate: int in _pool:
		if int(_misses.get(candidate, 0)) == MAX_MISSES:
			overdue = true
			break
	var weights: Array[int] = []
	var total := 0
	for candidate: int in _pool:
		var misses := int(_misses.get(candidate, 0))
		var weight := BASE_WEIGHT + MISS_WEIGHT * misses
		if (_pool.size() > 1 and candidate == _last) or (overdue and misses < MAX_MISSES):
			weight = 0
		elif candidate == _previous and not overdue:
			weight = roundi(weight * PENULTIMATE_PERCENT / 100.0)
		weights.append(weight)
		total += weight
	var ticket := _rng.randi_range(1, total)
	for i in _pool.size():
		ticket -= weights[i]
		if ticket <= 0:
			_pending = _pool[i]
			break
	return _pending

func take() -> int:
	var selected := peek()
	if selected == -1:
		return -1
	for candidate: int in _pool:
		_misses[candidate] = 0 if candidate == selected else mini(MAX_MISSES, int(_misses.get(candidate, 0)) + 1)
	_previous = _last
	_last = selected
	_pending = -1
	return selected

func checkpoint() -> Dictionary:
	return {"version": CHECKPOINT_VERSION, "rng_state": _rng.state, "pending": _pending,
		"last": _last, "previous": _previous, "misses": _misses.duplicate()}

func restore(snapshot: Dictionary, legacy_last: int, legacy_rng_state: int) -> void:
	_reset_misses()
	_pending = -1
	_previous = -1
	_last = legacy_last if _pool.has(legacy_last) else -1
	if int(snapshot.get("version", 0)) != CHECKPOINT_VERSION:
		# Older saves shared type and placement RNG. Start a separate deterministic
		# stream from that saved state, keeping the last placed type but no old deck.
		_rng.seed = legacy_rng_state ^ SEED_SALT
		return
	_rng.state = int(snapshot.get("rng_state", _rng.state))
	_last = _valid_kind(snapshot.get("last", -1))
	_previous = _valid_kind(snapshot.get("previous", -1))
	_pending = _valid_kind(snapshot.get("pending", -1))
	if _pool.size() > 1 and _pending == _last:
		_pending = -1
	var saved: Variant = snapshot.get("misses", {})
	if saved is Dictionary:
		for candidate: int in _pool:
			# The latest successful placement must never be marked overdue.
			_misses[candidate] = 0 if candidate == _last else clampi(int(saved.get(candidate, 0)), 0, MAX_MISSES)

func _reset_misses() -> void:
	_misses.clear()
	for candidate: int in _pool:
		_misses[candidate] = 0

func _valid_kind(candidate: Variant) -> int:
	return int(candidate) if candidate is int and _pool.has(candidate) else -1

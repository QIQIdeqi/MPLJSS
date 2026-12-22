extends RefCounted
## One transition per expedition. Apply after terrain and wave adjustments,
## at spawn only. Elites retain their own attacks and take full first hits.
const WINDOW := 18.0
const MIN_HITS := 12
const MIN_SPAN := 8.0
const MIN_SHARE := .60
const BATCHES := 4
const ARM_DELAY := 30.0
const ATTACK_SCALE := 1.20
const ELITE_HP_BONUS := 50.0

var locked := false
# Uses the saved outdoor combat clock. Neither real time nor menu time counts.
var activate_at := -1.0
var _samples: Array[Dictionary] = []
var _paused := false


func apply_at_birth(entry: Dictionary) -> void:
	if not locked or entry.has("_sweep_boosted") or entry.get("boss", false):
		return
	entry._sweep_boosted = true
	# Each segment has the unmodified HP of this species, terrain and batch.
	# Only the first hit is capped. Separate hits in one cast still connect.
	entry._first_hit_cap = float(entry.hp)
	entry.hp *= 2.0
	entry.max_hp = entry.hp
	# This factor stays separate from the capped terrain multiplier.
	if entry.has("body"):
		entry.body.sweep_attack_scale = ATTACK_SCALE


func apply_elite_at_birth(entry: Dictionary) -> void:
	if not locked or entry.has("_sweep_boosted") or entry.get("boss", false):
		return
	entry._sweep_boosted = true
	entry.hp += ELITE_HP_BONUS
	entry.max_hp = entry.hp


func pause_sampling(paused: bool) -> void:
	if locked or activate_at >= 0.0:
		return
	_paused = paused
	if paused:
		_samples.clear()


func activate_if_due(now: float) -> bool:
	if locked or activate_at < 0.0 or now + 0.000001 < activate_at:
		return false
	locked = true
	activate_at = -1.0
	return true


# Returns true only when the delay starts. Use damage before the remaining-HP
# clamp to distinguish a full-bar hit from a finisher after basic bolt chip.
func hit(entry: Dictionary, amount: float, now: float, incidental_bolt := false) -> bool:
	if locked or activate_at >= 0.0 or entry.get("_sweep_sampled",false):
		return false
	var batch := int(entry.get("ambient_batch", -1))
	if batch < 0 or batch >= BATCHES:
		return false
	var hp := float(entry.get("hp", 0.0))
	if hp <= 0.0 or amount <= 0.0 or not is_finite(amount) or not is_finite(now):
		return false
	var full := float(entry.get("max_hp", hp))
	if incidental_bolt:
		if is_equal_approx(hp, full):
			entry._sweep_bolt_opened = true
		return false
	entry["_sweep_sampled"] = true
	if _paused or (not is_equal_approx(hp, full) and not entry.has("_sweep_bolt_opened")):
		return false
	if not _samples.is_empty() and now < float(_samples[-1].at):
		_samples.clear()
	while not _samples.is_empty() and now - float(_samples[0].at) > WINDOW:
		_samples.pop_front()
	var batch_id := int(entry.get("ambient_cycle", 0)) * BATCHES + batch
	_samples.append({"at":now, "batch":batch_id, "lethal":amount >= full})
	if amount < full or _samples.size() < MIN_HITS or now - float(_samples[0].at) < MIN_SPAN:
		return false
	var kills := 0
	var batches := {}
	var first_kill := now
	var last_group := now - WINDOW - 1.0
	var groups := 0
	for sample in _samples:
		if sample.lethal:
			kills += 1
			batches[sample.batch] = true
			first_kill = minf(first_kill, float(sample.at))
			# A single ultimate can clear members of several batches at once.
			if float(sample.at) - last_group >= 1.0:
				last_group = float(sample.at)
				groups += 1
	if float(kills) / _samples.size() >= MIN_SHARE and batches.size() >= 3 and groups >= 3 and now - first_kill >= MIN_SPAN:
		activate_at = now + ARM_DELAY
		_samples.clear()
		return true
	return false


func snapshot() -> Dictionary:
	return {"locked":locked, "activate_at":activate_at, "paused":_paused, "samples":_samples.duplicate(true)}


func restore(data: Dictionary) -> void:
	# Any positive rank already earned in an older checkpoint qualifies.
	locked = bool(data.get("locked", int(data.get("rank",0)) > 0))
	activate_at = -1.0 if locked else float(data.get("activate_at", -1.0))
	var sampling := not locked and activate_at < 0.0
	_paused = sampling and bool(data.get("paused",false))
	_samples.clear()
	if sampling and not _paused:
		_samples.assign(data.get("samples",[]).duplicate(true))

extends RefCounted
## Each continuous stay rolls one opening delay, then fresh shorter delays.
const COUNT := 20
const FIRST_MIN := 36
const REPEAT_MIN := 30
const APPROACH := 5.5
const RETRY := 1.0
const EPS := .000001

var home := Vector2i.ZERO
var remaining := 0.0
var sent := 0
var approach_left := 0.0
var retry_left := 0.0
var _rng := RandomNumberGenerator.new()
var _weights := PackedFloat32Array([15,14,13,12,11,10,9,8,7,6,5])


func _init() -> void:
	_rng.randomize()
	_begin_stay(Vector2i.ZERO)


func set_seed(run_seed: int) -> void:
	_rng.seed = hash([run_seed, "v5_pursuit"])
	_begin_stay(home)


func _begin_stay(key: Vector2i) -> void:
	home = key
	sent = 0
	remaining = FIRST_MIN + _rng.rand_weighted(_weights)
	approach_left = 0.0
	retry_left = 0.0


func step(key: Vector2i, delta: float, paused: bool, _phase: float, unsafe: bool) -> bool:
	if key != home:
		_begin_stay(key)
	if delta <= 0.0:
		return false
	approach_left = maxf(0.0, approach_left - delta)
	if paused:
		return false
	retry_left = maxf(0.0, retry_left - delta)
	remaining = maxf(0.0, remaining - delta)
	# The off-screen group has its own clock. Aligning to the ambient cycle
	# would collapse the early 36–39s rolls into one 40s release.
	if remaining > EPS or retry_left > EPS or unsafe:
		return false
	retry_left = RETRY
	return true


func launched() -> void:
	sent += 1
	remaining = REPEAT_MIN + _rng.rand_weighted(_weights)
	retry_left = 0.0
	approach_left = APPROACH


func snapshot() -> Dictionary:
	return {"home":home,"remaining":remaining,"sent":sent,"approach":approach_left,
		"retry":retry_left,"rng":str(_rng.state)}


func restore(data: Dictionary) -> void:
	home = data.get("home",Vector2i.ZERO)
	sent = maxi(0,int(data.get("sent",0)))
	if data.has("rng"):
		_rng.state = int(data.rng)
	var minimum := FIRST_MIN if sent == 0 else REPEAT_MIN
	# Older snapshots already contain elapsed time. Carry it forward and
	# only draw if the save predates the pursuit timer entirely.
	if data.has("remaining"):
		remaining = clampf(float(data.remaining),0.0,minimum + _weights.size() - 1)
	else:
		remaining = minimum + _rng.rand_weighted(_weights)
	approach_left = clampf(float(data.get("approach",0.0)),0.0,APPROACH)
	retry_left = clampf(float(data.get("retry",0.0)),0.0,RETRY)

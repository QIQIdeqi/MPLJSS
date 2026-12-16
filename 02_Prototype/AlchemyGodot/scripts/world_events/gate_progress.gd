extends RefCounted
## One run, one gate. Odds are conditional on the previous checks not opening it.
const ODDS := [0, 0, 20, 45, 75, 100]

var seed_value := 0
var completed: Dictionary = {}
var herb_gate := false
var gate_position := Vector2.INF

func setup(run_seed: int, level: StringName) -> void:
	seed_value = ("%d:%s:boss-gate" % [run_seed, level]).hash()

func complete(chunk: Vector2i, at: Vector2) -> bool:
	if gate_position.is_finite() or completed.has(chunk) or not at.is_finite():
		return false
	completed[chunk] = true
	var index := mini(completed.size(), ODDS.size() - 1)
	var odds: int = ODDS[index]
	var roll := RandomNumberGenerator.new()
	roll.seed = ("%d:%d" % [seed_value, index]).hash()
	if roll.randi_range(0, 99) >= odds:
		return false
	gate_position = at
	return true

func snapshot() -> Dictionary:
	var state := {"completed": completed.keys()}
	if gate_position.is_finite():
		state.position = gate_position
		if herb_gate: state.herb_gate = true
	return state

func restore(state: Dictionary) -> void:
	for key in state.get("completed", []):
		if key is Vector2i and completed.size() < ODDS.size() - 1:
			completed[key] = true
	var point: Variant = state.get("position", Vector2.INF)
	herb_gate = state.get("herb_gate",false) == true
	if point is Vector2 and point.is_finite() and (completed.size() >= 2 or herb_gate):
		gate_position = point

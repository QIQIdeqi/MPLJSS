extends RefCounted

# Independent from catalysts and combat RNG. Previewing a guest never deals a card.
const FAMILIES := ["star", "tide", "crystal", "aether"]
var rng := RandomNumberGenerator.new()
var until_strong := 0
var queues := {}

func reset(run_id := "") -> void:
	if run_id.is_empty():
		rng.randomize()
	else:
		rng.seed = ("reaction/" + run_id).hash()
	until_strong = rng.randi_range(2, 4)
	queues.clear()
	for family in FAMILIES:
		queues[family] = []
		_refill(family)

func _refill(family: String) -> void:
	var queue: Array = queues[family]
	var pool := FAMILIES.duplicate()
	pool.erase(family)
	var last := "" if queue.is_empty() else str(queue.back())
	# Draw from the other two first, then let the previous tail back in.
	if last in pool:
		pool.erase(last)
		queue.append(pool.pop_at(rng.randi_range(0, pool.size()-1)))
		pool.append(last)
	while not pool.is_empty():
		queue.append(pool.pop_at(rng.randi_range(0, pool.size()-1)))

func preview(base: Dictionary, mode := -1, preferred := "") -> Dictionary:
	if base.is_empty():
		return {}
	var result := base.duplicate()
	result.strong = until_strong == 1 if mode < 0 else mode == 1
	result.accent = ""
	result.extra = ""
	if base.shape == "2111":
		var queue: Array = queues[base.family]
		result.accent = preferred if preferred in FAMILIES and preferred != base.family else queue.front()
		if result.strong:
			result.extra = queue[1] if queue.front() == result.accent else queue.front()
	return result

func consume(current: Dictionary) -> void:
	if current.shape == "2111":
		var queue: Array = queues[current.family]
		queue.pop_front()
		if queue.size() == 1:
			_refill(current.family)
	until_strong -= 1
	if until_strong <= 0:
		until_strong = rng.randi_range(2, 4)

func snapshot() -> Dictionary:
	return {"rng":str(rng.state), "remaining":until_strong, "queues":queues.duplicate(true)}

func restore(data: Dictionary) -> void:
	if not data.get("queues") is Dictionary:
		return
	for family in FAMILIES:
		var q = data.queues.get(family)
		if not q is Array or q.size() < 2 or q.size() > 4:
			return
		for i in q.size():
			if q[i] not in FAMILIES or q[i] == family or (i > 0 and q[i] == q[i-1]):
				return
	queues = data.queues.duplicate(true)
	until_strong = clampi(int(data.get("remaining",2)),1,4)
	rng.state = int(data.get("rng",rng.state))

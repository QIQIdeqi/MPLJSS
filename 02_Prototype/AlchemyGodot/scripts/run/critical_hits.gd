extends RefCounted
## Player offensive stats use fractions. 1.5 is the total multiplier, not +150%.
const BASE_CHANCE := 0.10
const BASE_MULTIPLIER := 1.50

# Separate from layout, material rewards, and upgrade choices.
var rng := RandomNumberGenerator.new()

func start(run_seed: int) -> void:
	rng.seed = hash([run_seed, "player_crit"])

func roll(chance: float) -> bool:
	return chance >= 1.0 or (chance > 0.0 and rng.randf() < chance)

func capture() -> Dictionary:
	return {"seed":rng.seed,"state":rng.state}

func restore(saved: Variant) -> void:
	if saved is Dictionary and saved.get("seed") is int and saved.get("state") is int:
		rng.seed = saved.seed
		rng.state = saved.state

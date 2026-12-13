extends RefCounted

## An active level-one run from the skill-point and fixed-combination format.
static func create(run_id: String) -> Dictionary:
	var draft_rng := RandomNumberGenerator.new()
	draft_rng.seed = 22147
	return {
		"run_id": run_id,
		"level": 1,
		"items": [],
		"materials": {},
		"settlement_status": RunMaterialLedger.SETTLE_ACTIVE,
		"skill_points": 0,
		"skills": [],
		"chain_cooldowns": {},
		"synergy_cooldowns": {},
		"upgrade_rng_seed": draft_rng.seed,
		"upgrade_rng_state": draft_rng.state,
		"player_cooldown": 0.0,
		"legacy_brew": {},
	}

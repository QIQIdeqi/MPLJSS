extends RefCounted
## One clock shared by the campaign and checkpoints using the older terrain.
const LIMIT_SECONDS := 15.0 * 60.0


static func due(elapsed: float, delta: float) -> bool:
	# Tolerate sub-microsecond drift after 54,000 physics steps at 60 Hz.
	return elapsed + delta >= LIMIT_SECONDS - 0.000001


static func settle_if_due(stage: Node, delta: float) -> bool:
	if not due(stage.run_time, delta):
		return false
	if stage.level_id != &"greyford_01" or stage.stage_is_boss or is_instance_valid(stage.boss) \
			or stage.ended or stage.hp <= 0.0 or not stage.stage_active \
			or not (stage.has_method("is_campaign_stream") or stage.is_infinite_field()):
		return false
	# Called after the usual pause and rune-choice checks, before attacks,
	# spawning, and the regular run_time increment on this same tick.
	stage.run_time = LIMIT_SECONDS
	var events = stage.world_events
	if events:
		if events.has_method("set_suspended"):
			events.set_suspended(true)
		else:
			events.finish(false, "已安全撤离")
	# The standard non-victory path keeps collected rewards, consumes the
	# loadout once and retains the normal retry-on-save-failure handling.
	stage.finish(false)
	stage.get_node("Interface/RunSettlement/Panel/Summary/Title").text = "探索满 15 分钟 · 安全撤离"
	return true

extends RefCounted
## The only action dispatch protocol. Hosts pass narrow, allowlisted handlers;
## this class never reaches into a scene or makes durable changes itself.
const Catalog := preload("res://scripts/story_workbench/action_catalog.gd")
const DONE := "done"
const WAITING := "waiting"
const BLOCKED := "blocked"
const FAILED := "failed"

static func result(status: String, message: String = "") -> Dictionary:
	return {"status":status, "message":message}

static func execute(action: Dictionary, context: Dictionary, ports: Dictionary) -> Dictionary:
	var cmd := Catalog.normalize(action)
	var source := str(context.get("source", ""))
	var phase := str(context.get("phase", ""))
	# Legacy workflow callers use source="avg" plus phase. Enforce the
	# same restrictions here as in the authoring validator, not at each port.
	if source == "avg" and phase in ["before", "after"]:
		source = "avg_" + phase
	elif source in ["avg_before", "avg_after"] and not phase.is_empty() and source != "avg_" + phase:
		return result(FAILED, "AVG 动作来源与执行阶段不一致。")
	var issue := Catalog.validate_canonical_shape(cmd, source)
	if not issue.is_empty():
		return result(FAILED, issue)
	var kind := str(cmd.get("kind", ""))
	var port: Variant = ports.get(kind)
	if not port is Callable or not port.is_valid():
		return result(BLOCKED, "当前流程没有接入动作「%s」。" % kind)
	var receipt: Variant = port.call(cmd, context)
	if not receipt is Dictionary or str(receipt.get("status", "")) not in [DONE, WAITING, BLOCKED, FAILED]:
		return result(FAILED, "动作「%s」没有返回有效结果。" % kind)
	return receipt

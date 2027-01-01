extends Node
## One shared foreground-first text queue for the application. A free slot is
## capacity, never permission to send. Only _before_send grants that permission.
signal changed(operation: String, state: String)
const RECORDS := preload("res://scripts/ai/records.gd")
const PROVIDER := preload("res://scripts/ai/responses.gd")
const SLOTS := 2
const VERSION := 1
const SUCCESS := "accepted"

class Pending extends RefCounted:
	signal finished(result: Dictionary)
	var binding: Dictionary
	var task: Dictionary
	var path: String
	var validate: Callable
	var guard: Callable
	var foreground: bool
	var phase := "queued"
	var epoch: int
	var issued := false
	var stopped := false

var _provider: RefCounted
var _epoch := 0
var _waiting: Array[Pending] = []
var _jobs := {}
var _running := 0
var _until := 0
var _next_sweep := 0

func _init(provider: RefCounted = null) -> void:
	_provider = provider
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_process(false)

# An application owns one queue. Only a game-specific, explicit connection
# can enable paid generation. Never inherit a machine's general API key or
# borrow a credential from the legacy book. Test suites opt in to loopback.
static func shared(tree: SceneTree):
	const NAME := "PrayerGateway"
	var found := tree.root.get_node_or_null(NodePath(NAME))
	if found != null:
		return found if found.get_script()==load("res://scripts/ai/gateway.gd") else null
	var provider: RefCounted
	var args := OS.get_cmdline_user_args()
	if "--migration-test" not in args and "--prayer-isolated" not in args and not Engine.is_editor_hint():
		var key := OS.get_environment("MPLJSS_PRAYER_OPENAI_API_KEY")
		if not key.is_empty():
			provider = PROVIDER.new(key,OS.get_environment("MPLJSS_PRAYER_CONNECTION_ID"))
	var service: Node = load("res://scripts/ai/gateway.gd").new(provider)
	service.name = NAME
	tree.root.add_child(service)
	return service

func use_connection(provider: RefCounted) -> void:
	_epoch += 1
	if _provider != null and _provider != provider:
		_provider.disconnect_key()
	_provider = provider

func _exit_tree() -> void:
	use_connection(null)
	for job: Pending in _jobs.values():
		_finish(job,{"state":"unknown" if job.issued else "cancelled"})

static func operation_id(owner: String, lane: String, sequence: int) -> String:
	return RECORDS.encode([owner,lane,sequence]).sha256_text()

static func location(owner: String, operation: String) -> String:
	if not RECORDS.hash_ok(owner) or not RECORDS.hash_ok(operation):
		return ""
	return RECORDS.ROOT + "/" + owner + "/operations/" + operation

func connection_tag() -> String:
	return _provider.identity() if _provider!=null and _provider.ready() else ""

func state(operation: String) -> String:
	return _jobs[operation].phase if _jobs.has(operation) else "idle"

func _alive(job: Pending) -> bool:
	return not job.stopped and is_inside_tree() and job.epoch == _epoch and _provider != null \
		and _provider.identity() == job.binding.connection and job.guard.is_valid() and bool(job.guard.call())

func _progress(job: Pending, phase: String) -> void:
	job.phase = phase
	changed.emit(job.binding.operation,phase)

# A repeat click can join only the exact original owner and requester. The
# output callback validates and normalises both live and recovered returns.
func submit(owner: String, operation: String, stamp: String, task: Dictionary, validate: Callable, guard: Callable, foreground := true) -> Dictionary:
	if _provider == null or not is_inside_tree() or not RECORDS.hash_ok(_provider.identity()):
		return {"state":"unconfigured"}
	var path := location(owner,operation)
	if path.is_empty() or not RECORDS.hash_ok(stamp) or not validate.is_valid() or not guard.is_valid() or not guard.call():
		return {"state":"cancelled"}
	var binding := {"v":VERSION,"owner":owner,"operation":operation,"connection":_provider.identity(),
		"intent":RECORDS.encode([stamp,task]).sha256_text()}
	if _jobs.has(operation):
		var prior: Pending = _jobs[operation]
		if prior.binding == binding and prior.guard == guard and prior.epoch == _epoch:
			return await prior.finished
		return {"state":"busy"}
	var job := Pending.new()
	job.binding = binding
	job.path = path
	job.epoch = _epoch
	job.validate = validate
	job.guard = guard
	job.foreground = foreground
	job.task = task.duplicate(true)
	var recovered := _recover(job)
	if not recovered.is_empty():
		return recovered
	if not _provider.ready():
		return {"state":"unconfigured"}
	if not RECORDS.put(_pending_path(job),binding):
		return {"state":"storage_error"}
	_jobs[operation] = job
	_waiting.append(job)
	set_process(true)
	_notify_queued.call_deferred(job)
	return await job.finished

func _notify_queued(job: Pending) -> void:
	if not job.stopped and job.phase == "queued":
		_progress(job,"queued")

func _pending_path(job: Pending) -> String:
	return job.path+"/pending/"+RECORDS.encode(job.binding).sha256_text()+".json"

func _process(_delta: float) -> void:
	# Waiting guards may recheck a save and a forecast. Bound their cost on
	# busy queues. Dispatch and the actual send still call _alive unconditionally.
	var now := Time.get_ticks_msec()
	if now >= _next_sweep:
		_next_sweep = now + 250
		for job in _waiting.duplicate():
			if not _alive(job):
				_finish(job,{"state":"cancelled"})
	if now < _until:
		return
	while _running < SLOTS and not _waiting.is_empty():
		var pick := _waiting.find_custom(func(item: Pending): return item.foreground)
		var job: Pending = _waiting.pop_at(maxi(0,pick))
		_running += 1
		_run(job)
	set_process(not _waiting.is_empty())

func _run(job: Pending) -> void:
	var result := _recover(job)
	if result.is_empty() and _alive(job):
		_progress(job,"connecting")
		var connection = _provider
		if _alive(job):
			var reply: Dictionary = await connection.exchange(get_tree(),job.task,_before_send.bind(job))
			if job.issued:
				result = _settle_reply(job,reply)
			else:
				result = _recover(job)
				if result.is_empty():
					result = {"state":reply.get("state","cancelled")}
	if not _alive(job):
		result = {"state":"cancelled"}
	_running -= 1
	_finish(job,result)

func _before_send(job: Pending) -> bool:
	if job.issued or not _alive(job) or Time.get_ticks_msec() < _until or RECORDS.read(_pending_path(job)) != job.binding:
		return false
	if not RECORDS.claim(job.path+"/wire"):
		return false
	if not RECORDS.put(job.path+"/wire/binding.json",job.binding):
		return false
	# No re-entrant signal between this claim and HTTPClient.request_raw.
	job.issued = true
	job.phase = "sent"
	return true

static func _bill_path(response: String) -> String:
	return RECORDS.ROOT + "/receipts/" + response + ".json"

static func _valid_bill(bill: Variant, binding: Dictionary) -> bool:
	return bill is Dictionary and bill.size()==4 and bill.get("binding")==binding \
		and RECORDS.hash_ok(bill.get("response")) and bill.get("model") in PROVIDER.MODELS \
		and PROVIDER.valid_usage(bill.get("usage"))

func _settle_reply(job: Pending, reply: Dictionary) -> Dictionary:
	var state_name: String = reply.get("state","unknown")
	var item := {"binding":job.binding,"state":state_name}
	if state_name == "limited":
		_until = Time.get_ticks_msec()+1000*clampi(int(reply.get("delay",30)),1,600)
	if RECORDS.hash_ok(reply.get("response")):
		var bill := {"binding":job.binding,"response":reply.response,"model":reply.get("model"),"usage":reply.get("usage")}
		if not _valid_bill(bill,job.binding):
			return {"state":"unknown"}
		var path := _bill_path(reply.response)
		if not RECORDS.claim(path+".claimed") and RECORDS.read(path)!=bill:
			return {"state":"unknown"}
		if not RECORDS.put(path,bill):
			return {"state":"unknown"}
		item.bill = bill
		if state_name == "returned" and job.validate.is_valid():
			var safe: Dictionary = job.validate.call(reply.get("output"))
			item.state = "invalid"
			if not safe.is_empty():
				item.state = SUCCESS
				item.value = safe
	elif state_name not in ["unknown","rejected","limited"]:
		item.state = "unknown"
	var seal := {"item":item,"sha":RECORDS.encode(item).sha256_text()}
	if not RECORDS.put(job.path+"/finished.json",seal):
		return {"state":"unknown"}
	return _recover(job)

func _recover(job: Pending) -> Dictionary:
	var wire := job.path+"/wire"
	var done := job.path+"/finished.json"
	if not DirAccess.dir_exists_absolute(ProjectSettings.globalize_path(wire)):
		return {"state":"unknown"} if FileAccess.file_exists(done) or FileAccess.file_exists(wire) else {}
	var blocked := {"state":"unknown"}
	var binding := RECORDS.read(wire+"/binding.json")
	if binding.is_empty():
		return blocked
	if binding != job.binding:
		return {"state":"occupied"}
	var seal := RECORDS.read(done)
	if not seal.get("item") is Dictionary or seal.get("sha") != RECORDS.encode(seal.item).sha256_text():
		return blocked
	var item: Dictionary = seal.item
	if item.get("binding") != binding:
		return blocked
	var result := {"state":item.get("state","unknown"),"operation":binding.operation}
	if item.has("bill"):
		var bill: Variant = item.bill
		if not _valid_bill(bill,binding):
			return blocked
		var path := _bill_path(bill.response)
		if not DirAccess.dir_exists_absolute(ProjectSettings.globalize_path(path+".claimed")) or RECORDS.read(path)!=bill:
			return blocked
		result.response = bill.response
		result.usage = bill.usage
		result.model = bill.model
	if result.state != SUCCESS:
		return result if result.state in ["invalid","limited","rejected","unknown"] else blocked
	if not result.has("response") or not job.validate.is_valid():
		return blocked
	var safe: Dictionary = job.validate.call(item.get("value"))
	if safe.is_empty() or safe != item.get("value"):
		return blocked
	result.value = safe
	return result

func _finish(job: Pending, result: Dictionary) -> void:
	if job.stopped:
		return
	job.stopped = true
	_waiting.erase(job)
	_jobs.erase(job.binding.operation)
	job.task.clear()
	_progress(job,result.state)
	job.finished.emit(result.duplicate(true))

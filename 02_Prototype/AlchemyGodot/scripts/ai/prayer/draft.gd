extends RefCounted
## One ephemeral modifier for a single opening of the workbench. The UI owns
## the edit dialog and calls confirm only on OK. No network on edit or confirm.
const WORKSHOP := preload("res://scripts/alchemy/quality_workshop.gd")
const PLAN := preload("res://scripts/ai/prayer/plan.gd")
const ARCHIVE := preload("res://scripts/ai/prayer/archive.gd")
const RESOURCES := preload("res://scripts/ai/prayer/resources.gd")
const HOST := preload("res://scripts/ai/gateway.gd")
const LANE := "alchemy"
const PLACEHOLDER := "请许下你的愿望吧"
const ERRORS := {
	"invalid":"这个愿望无法安全炼成。请移除祈祷或调整配方。",
	"unsupported":"现有配方无法炼成这个愿望。材料已保留，可移除祈祷。",
	"rejected":"服务未接受这次祈祷，本炉不会重复发送。",
	"limited":"服务暂时限流，本炉不会重复发送。",
	"unsent":"连接没有建立，愿望未发送。可在连接恢复后再次炼制。",
	"unconfigured":"请先接通祈祷服务，或移除祈祷后再炼制。",
	"invalid_request":"请调整愿望，尚未发送。",
	"unknown":"无法确认这次祈祷的结果。为避免重复计费，本炉不会重发。",
	"occupied":"本炉已有另一份祈祷记录。请核对原愿望或移除祈祷。",
	"storage_error":"祈祷记录无法写入，尚未发送。",
	"resource_error":"技能素材校验失败，材料已保留。",
	"cancelled":"本次祈祷已中止，未扣材料。",
	"connection_changed":"祈祷连接已更换。请重新确认愿望，或移除祈祷。",
	"busy":"正在炼制，请等待本炉结果。",
	"stale":"炉次或存档已变化，请重新确认。",
	"slot_changed":"这份存档已更新，请重新读档后再炼制。",
}
static var _current := {}
static var _edit_serial := 0
var _host: Node
var _profile: ProfileStore
var _owner: String
var _slot: ConfigFile
var _session: int
var _wish := ""
var _sequence := -1
var _revision := 0
var _busy := false
var _closed := false
var _blocked := ""
var _receipt := {}
var _connection := ""
var _local_pending := false
var _edit := 0
var _edit_sequence := -1
var _captured := -1
var _captured_revision := -1
var _disk := ""
var _order := {}

func _init(profile: ProfileStore, host: Node = null) -> void:
	_profile = profile
	_slot = profile.save
	_session = profile.prayer_session
	if not _slot.has_meta(ProfileStore.PRAYER_REVISION):
		_slot.set_meta(ProfileStore.PRAYER_REVISION,ProfileStore.prayer_disk_version(profile.save_path))
	_host = host
	_owner = ARCHIVE.scope(profile)
	for owner in _current.keys():
		if _current[owner].get_ref() == null:
			_current.erase(owner)
	if _current.has(_owner):
		_current[_owner].get_ref().close()
	_current[_owner] = weakref(self)

func _active() -> bool:
	return not _closed and _profile.prayer_session == _session and _slot == _profile.save \
		and ARCHIVE.scope(_profile) == _owner and _current.has(_owner) and _current[_owner].get_ref() == self

func attached_to(profile: ProfileStore, host: Node) -> bool:
	return _active() and profile==_profile and host==_host

# Switching to the still suspends this skill operation. A stale modal
# confirmation cannot replace the previously saved draft on return.
func dismiss_edit() -> void:
	_edit_sequence = -1

func _next() -> int:
	return int(_slot.get_value("quality_skills","next_sequence",1))

# A delayed OK from a dismissed window must never arm the following brew.
# The UI keeps the edit buffer. No draft or networking activity on typing.
func begin_edit() -> Dictionary:
	if busy() or not _active() or _profile.prayer_slot_changed:
		return {}
	_edit_serial += 1
	_edit = _edit_serial
	_edit_sequence = _next()
	return {"ticket":_edit,"placeholder":PLACEHOLDER,"value":text()}

func cancel_edit(ticket: int) -> void:
	if ticket == _edit:
		dismiss_edit()

func confirm_edit(ticket: int, value: String) -> bool:
	if not _active() or _edit != ticket or _edit_sequence != _next():
		return false
	return confirm(value)

func confirm(value: String) -> bool:
	value = value.strip_edges()
	if busy() or not _active() or _profile.prayer_slot_changed or not PLAN.safe_wish(value):
		return false
	clear()
	_receipt = {}
	_wish = value
	_sequence = _next()
	return true

func has_prayer() -> bool:
	return _active() and _sequence == _next() and not _wish.is_empty()

func text() -> String:
	return _wish if has_prayer() else ""

# Close the editing boundary at the original 开炉 input. The existing
# minigame still decides the buff before refine, with no prepayment or call.
func begin_brew(sequence: int) -> Dictionary:
	if not _active() or sequence!=_next() or (not _wish.is_empty() and not has_prayer()):
		return _error("stale")
	if _profile.prayer_slot_changed:
		return _error("slot_changed")
	if busy():
		return _error("busy")
	if not _blocked.is_empty() and _sequence==sequence:
		return _error(_blocked)
	if has_prayer() and not _same_slot():
		return _stale_slot()
	_edit_sequence = -1
	_captured = sequence
	_captured_revision = _revision
	return {"ok":true,"prayer":has_prayer()}

# Capacity alone cannot detect a change to the more plentiful ingredient.
static func input_counts(profile: ProfileStore, f: Dictionary) -> Array:
	if f.is_empty():
		return []
	return [profile.material_count(f.main),profile.material_count(f.aux),WORKSHOP.potion_stock(profile).get(f.potion,0)]

# Capture the previously confirmed string and the exact original transaction
# once. The UI still owns the minigame. It can supply only its final buff.
func capture(wish: String, id: String, forecast: Dictionary, count: int, potion: String) -> Dictionary:
	if busy() or not _order.is_empty():
		return _error("busy")
	if not _active() or _profile.prayer_slot_changed:
		return _error("stale")
	if not confirm(wish):
		return _error("invalid_request")
	if not is_instance_valid(_host) or not _host.is_inside_tree() or _host.connection_tag().is_empty():
		return _error("unconfigured")
	if not forecast.get("ready",false) or count<1 or count>forecast.get("max_batch",0) \
			or WORKSHOP.preview(_profile,id,potion)!=forecast:
		return _error("stale")
	var locked := begin_brew(forecast.sequence)
	if locked.get("ok",false):
		_connection = _host.connection_tag()
		_order = {"id":id,"count":count,"potion":potion,"counts":input_counts(_profile,forecast),"forecast":forecast.duplicate(true)}
	return locked

func complete(buff: int) -> Dictionary:
	if _busy:
		return _error("busy")
	if _order.is_empty() or _captured<0 or not _active():
		return _error("stale")
	var order := _order
	_order = {}
	var f: Dictionary = order.forecast
	if WORKSHOP.preview(_profile,order.id,order.potion)!=f or input_counts(_profile,f)!=order.counts:
		return _error("stale")
	return await refine(order.id,f.stock,f.sequence,order.count,buff,order.potion)

func busy() -> bool:
	return _busy or _captured>=0

func status() -> String:
	if _active() and _profile.prayer_slot_changed:
		return "slot_changed"
	if not _active() or _sequence!=_next():
		return "idle"
	if _captured>=0:
		return "brewing"
	if _busy and is_instance_valid(_host):
		return _host.state(HOST.operation_id(_owner,LANE,_sequence))
	if not _blocked.is_empty():
		return _blocked
	if _local_pending:
		return "local_pending"
	if not _connection.is_empty() and is_instance_valid(_host) and _connection != _host.connection_tag():
		return "connection_changed"
	return _receipt.get("state","saved") if has_prayer() else "idle"

func receipt() -> Dictionary:
	return _receipt.duplicate(true)

func clear() -> void:
	_edit_sequence = -1
	_revision += 1
	_wish = ""
	_sequence = -1
	_blocked = ""
	_connection = ""
	_disk = ""
	_order = {}
	_local_pending = false

func close() -> void:
	clear()
	_closed = true
	_captured = -1
	if _current.has(_owner) and _current[_owner].get_ref() == self:
		_current.erase(_owner)

func _error(state: String) -> Dictionary:
	return {"ok":false,"state":state,"message":ERRORS.get(state,ERRORS.unknown)}

# The same on-disk slot can be replaced while the minigame or the request is
# in progress. Never parse an intervening writer's data or commit over it.
func _same_slot() -> bool:
	var current := _profile.prayer_revision()
	if current.is_empty():
		return false
	# A legitimate potion save made before skill brewing updates the shared
	# revision. Once captured, even same-session edits invalidate this job.
	if _disk.is_empty():
		_disk = current
	return _disk == current

func _stale_slot() -> Dictionary:
	_profile.prayer_slot_changed = true
	_wish = ""
	_blocked = "slot_changed"
	return _error(_blocked)

func _eligible(revision: int, args: Array, stamp: String) -> bool:
	if _revision != revision or not has_prayer() or not ARCHIVE.valid_section(_profile) or not _same_slot():
		return false
	var checked: Dictionary = WORKSHOP.forecast_prayer.callv(args)
	return checked.get("stamp") == stamp

# The normal button calls the same function with or without a saved prayer.
func refine(id: String, expected_stock: int, sequence: int, count: int, buff: int, potion := "") -> Dictionary:
	if not _active():
		return _error("stale")
	if _profile.prayer_slot_changed:
		return _error("slot_changed")
	if _busy:
		return _error("busy")
	_edit_sequence = -1
	if _captured>=0:
		var captured := _captured
		_captured = -1
		if _captured_revision!=_revision or captured!=sequence or captured!=_next():
			return _error("stale")
	if not _blocked.is_empty() and _sequence == _next():
		return _error(_blocked)
	if not _wish.is_empty() and (not has_prayer() or _sequence != sequence):
		clear()
		return _error("stale")
	_receipt = {}
	if _wish.is_empty():
		return WORKSHOP.brew_batch(_profile,id,expected_stock,sequence,count,buff,potion)
	if not _same_slot():
		return _stale_slot()
	var args := [_profile,id,expected_stock,sequence,count,buff,potion]
	var order: Dictionary = WORKSHOP.forecast_prayer.callv(args)
	if not order.has("forecast"):
		return order
	if order.actions.is_empty():
		var plain := WORKSHOP.brew_batch(_profile,id,expected_stock,sequence,count,buff,potion)
		if plain.ok:
			clear()
		return plain
	if not is_instance_valid(_host) or not _host.is_inside_tree():
		return _error("unconfigured")
	if not RESOURCES.ready_for(order.actions) or not ARCHIVE.valid_section(_profile):
		return _error("resource_error")
	var selected: String = _host.connection_tag()
	if selected.is_empty():
		return _error("unconfigured")
	if not _connection.is_empty() and _connection!=selected:
		return _error("connection_changed")
	_connection = selected
	_busy = true
	var revision := _revision
	var operation := HOST.operation_id(_owner,LANE,sequence)
	var live := _eligible.bind(revision,args,order.stamp)
	var task := PLAN.task(_wish,order.forecast,order.actions)
	var reply: Dictionary = await _host.submit(_owner,operation,order.stamp,task,PLAN.normalize.bind(order.actions),live)
	_busy = false
	if _revision == revision and _active() and not _same_slot():
		return _stale_slot()
	if not live.call():
		return _error("cancelled")
	_receipt = reply.duplicate(true)
	_receipt.erase("value")
	if reply.state != HOST.SUCCESS:
		if reply.state in ["unknown","invalid","rejected","limited","occupied"]:
			_wish = ""
			_blocked = reply.state
		return _error(reply.state)
	if not reply.value.possible:
		_wish = ""
		_blocked = "unsupported"
		_receipt.state = _blocked
		_receipt.gap = reply.value.gap
		_receipt.review = PLAN.review_candidate(reply.value.gap,order.actions)
		var denied := _error(_blocked)
		denied.gap = _receipt.gap
		return denied
	_local_pending = true
	var designs := PLAN.accept(order.actions,reply.value)
	var bundle := ARCHIVE.prepare(_owner,designs,reply)
	if bundle.is_empty():
		return _error("resource_error")
	if not _same_slot():
		return _stale_slot()
	bundle.stamp = order.stamp
	var result := WORKSHOP._settle(_profile,id,expected_stock,sequence,count,buff,potion,bundle)
	if result.ok:
		clear()
	return result

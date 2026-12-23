extends RefCounted
## 专用 JSON 档。对象、密钥、提示词、音频、模型名、运行状态和正式技能 ID 都不保存。
const P := preload("res://scripts/ai_alchemy/protocol.gd")
const C := preload("res://scripts/ai_alchemy/compiler.gd")
const MAX_ENTRIES := 48
const MAX_FILE := 96 * 1024
const PATH := "user://ai_alchemy_v1.json"
const TEST_PATH := "user://ai_alchemy_qa_v1.json"

var entries: Array = []
var slots: Array = []
var notice := ""
var locked := false
var _path := TEST_PATH if OS.get_cmdline_user_args().has("--migration-test") else PATH
var _recovered := false
var _revision := ""

func open() -> void:
	entries = []
	slots = []
	notice = ""
	locked = false
	_recovered = false
	_revision = _fingerprint(_path)
	for suffix: String in ["", ".bak", ".tmp"]:
		if not FileAccess.file_exists(_path + suffix):
			continue
		var data := _read(_path + suffix)
		if data.has("future"):
			locked = true
			notice = "收藏来自新版魔法书。已保护原文件，本版只可试炼。"
			return
		if not data.is_empty():
			entries = data.entries
			slots = data.slots
			_recovered = suffix != ""
			if _recovered:
				notice = "上次存盘中断，已从备用文件恢复。"
			return
	if not _revision.is_empty() or FileAccess.file_exists(_path+".bak") or FileAccess.file_exists(_path+".tmp"):
		locked = true
		notice = "收藏及备份无法读取，已停止写入。仍可试放新咒语。"

func index_of(id: String) -> int:
	for i in entries.size():
		if entries[i].id == id:
			return i
	return -1

func loadout() -> Array:
	var result: Array = []
	for id: String in slots:
		var index := index_of(id)
		if index < 0:
			return []
		result.append(entries[index].spec.duplicate())
	return result

func ink() -> int:
	var amount := 0
	for spec: Dictionary in loadout():
		amount += spec.cost
	return amount

func add(raw: Dictionary, source: String) -> String:
	if not P.SOURCES.has(source):
		return "来源未知。"
	var check := C.compile(raw)
	if check.has("error"):
		return check.error
	if index_of(check.id) >= 0:
		return "这份咒语已归档。"
	if entries.size() >= MAX_ENTRIES:
		return "藏书架已满，请先移除一本收藏。"
	var next := entries.duplicate()
	next.append({"id":check.id, "spec":check.spec, "source":source})
	return _commit(next,slots.duplicate())

func remove(id: String) -> String:
	var index := index_of(id)
	if index < 0:
		return "收藏不存在。"
	var next := entries.duplicate()
	next.remove_at(index)
	var chosen := slots.duplicate()
	chosen.erase(id)
	return _commit(next,chosen)

func toggle(id: String) -> String:
	var index := index_of(id)
	if index < 0:
		return "请先归档。"
	var chosen := slots.duplicate()
	if id in chosen:
		chosen.erase(id)
	else:
		if chosen.size() >= P.SLOTS:
			return "五个槽位已满，请先卸下一招。"
		if ink() + int(entries[index].spec.cost) > P.CAPACITY:
			return "编成超过 10 点墨量，请先卸下一招或换用低消耗配方。"
		var adding: Dictionary = entries[index].spec
		var healing: float = adding.heal * 6.0 / adding.cooldown
		for other: Dictionary in loadout():
			if C.gameplay_key(other) == C.gameplay_key(adding):
				return "相同招式不能仅更换咒名或纹样后同时出战。"
			healing += other.heal * 6.0 / other.cooldown
		if healing > C.HEAL_WINDOW + 0.0001:
			return "整套折算每 6 秒最多编入 30 点治疗，请换下部分治疗咒。"
		chosen.append(id)
	return _commit(entries.duplicate(),chosen)

func _encode(next: Array, chosen: Array) -> String:
	var payload := JSON.stringify({"version":P.VERSION, "entries":next, "slots":chosen},"",true)
	# 检出截断/损坏；真正的边界是重编译，摘要不提供防篡改保证。
	return JSON.stringify({"payload":payload, "checksum":payload.sha256_text()})

func _fingerprint(file: String) -> String:
	if not FileAccess.file_exists(file):
		return ""
	var f := FileAccess.open(file,FileAccess.READ)
	if f == null or f.get_length() > MAX_FILE:
		return "unreadable"
	return f.get_buffer(f.get_length()).hex_encode().sha256_text()

func _read(file: String) -> Dictionary:
	var f := FileAccess.open(file, FileAccess.READ)
	if f == null or f.get_length() <= 0 or f.get_length() > MAX_FILE:
		return {}
	var envelope := JSON.new()
	if envelope.parse(f.get_as_text()) != OK or not envelope.data is Dictionary:
		return {}
	var payload: Variant = envelope.data.get("payload")
	if envelope.data.has("version"):
		return {"future":true}
	if not payload is String or not is_same(payload.sha256_text(),envelope.data.get("checksum")):
		return {}
	var doc := JSON.new()
	if doc.parse(payload) != OK or not doc.data is Dictionary:
		return {}
	var data: Dictionary = doc.data
	if typeof(data.get("version")) not in [TYPE_INT,TYPE_FLOAT] or data.version != P.VERSION:
		return {"future":true}
	if data.size() != 3 or not data.get("entries") is Array or not data.get("slots") is Array:
		return {}
	if data.entries.size() > MAX_ENTRIES or data.slots.size() > P.SLOTS:
		return {}
	var all := {}
	var restored := []
	for record in data.entries:
		if not record is Dictionary or record.size() != 3 or not record.get("spec") is Dictionary:
			return {}
		if not record.get("source") is String or not P.SOURCES.has(record.source):
			return {}
		var entry := C.compile(record.spec)
		if entry.has("error") or all.has(entry.id) or not is_same(record.get("id"), entry.id) or not entry.repairs.is_empty():
			return {}
		all[entry.id] = entry.spec
		restored.append({"id":entry.id, "spec":entry.spec, "source":record.source})
	var selected := []
	for id in data.slots:
		if not id is String or not all.has(id):
			return {}
		selected.append(all[id])
	if selected.size() != C.validated_loadout(selected).size():
		return {}
	return {"entries":restored, "slots":data.slots}

func _commit(next: Array, chosen: Array) -> String:
	if locked:
		return notice
	if _revision != _fingerprint(_path):
		return "收藏已在其他窗口改动，请重新打开魔法书。"
	var content := _encode(next,chosen)
	var temp := _path + ".tmp"
	if _recovered:
		temp = _path + ".recover"
	if content.to_utf8_buffer().size() > MAX_FILE:
		return "收藏超过容量。"
	var f := FileAccess.open(temp,FileAccess.WRITE)
	if f == null:
		return "无法创建收藏文件，请检查目录权限。"
	f.store_string(content)
	f.flush()
	var error := f.get_error()
	f.close()
	if error != OK or _read(temp).is_empty():
		return "新档写入或复核失败，已保留旧档。"
	var target := ProjectSettings.globalize_path(_path)
	if not _revision.is_empty() and not _recovered:
		if DirAccess.rename_absolute(target, target + ".bak") != OK:
			return "无法备份收藏，已取消本次变更。"
	if DirAccess.rename_absolute(ProjectSettings.globalize_path(temp),target) != OK:
		open()
		return "存盘未完成，请重新检查收藏。"
	_revision = _fingerprint(_path)
	_recovered = false
	entries = next
	slots = chosen
	notice = ""
	return ""

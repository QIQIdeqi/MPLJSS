@tool
extends RefCounted
## Shared, declarative capabilities. Workflow hosts decide when an action is
## offered; this table defines where it is safe and which fields it accepts.

const DEFINITIONS := {
	"notice": {"label":"说一句话 / 系统提示", "sources":["button", "avg", "system"], "fields":[
		{"key":"text","label":"显示文字","type":"multiline","required":true},
		{"key":"speaker","label":"说话者","type":"choice","default":"auto","options":{"auto":"自动（NPC 互动用气泡）","npc":"互动 NPC","player":"莉莉塔","system":"系统提示（无说话人）"}},
		{"key":"hints","label":"按剧情变化的提示","type":"notice_hints"}]},
	"workshop": {"label":"打开炼金工房", "sources":["button", "avg", "system"], "fields":[]},
	"shop": {"label":"打开指定商店", "sources":["button", "avg", "system"], "fields":[
		{"key":"id","label":"商店 ID","type":"text","required":true}]},
	"submit_task": {"label":"提交当前任务条件", "sources":["button", "system"], "fields":[
		{"key":"id","label":"目标任务","type":"task","required":true}]},
	"set_fact": {"label":"记下剧情事实", "sources":["task", "avg", "system"], "fields":[
		{"key":"id","label":"剧情事实 ID","type":"text","required":true}]},
	"grant_materials": {"label":"发放材料", "sources":["task", "avg", "system"], "fields":[
		{"key":"materials","label":"材料和数量","type":"materials","required":true}]},
	"unlock_recipe": {"label":"解锁炼金配方", "sources":["task", "avg", "system"], "fields":[
		{"key":"id","label":"配方 ID","type":"recipe","required":true}]},
	"enqueue_book": {"label":"加入绘本播放队列", "sources":["task", "avg", "system"], "fields":[
		{"key":"id","label":"绘本","type":"book","required":true},
		{"key":"boundary","label":"播放时机","type":"choice","options":{"pre":"下次出战前","post":"下次结算回村前"},"required":true}]},
	"start_avg": {"label":"启动 AVG 串", "sources":["task", "system"], "fields":[
		{"key":"id","label":"AVG 串","type":"avg","required":true}]},
	"play_dialogue": {"label":"播放当前 NPC 对话", "sources":["system"], "fields":[
		{"key":"id","label":"对话步骤 ID","type":"text","required":true}]},
	"play_book": {"label":"播放绘本", "sources":["system"], "fields":[
		{"key":"id","label":"绘本","type":"book","required":true}]},
	"npc_spawn": {"label":"调入 NPC", "sources":["system"], "fields":[
		{"key":"id","label":"NPC ID","type":"text","required":true}]},
	"npc_move": {"label":"调整 NPC 站位", "sources":["system"], "fields":[
		{"key":"id","label":"NPC ID","type":"text","required":true}]},
	"npc_fade": {"label":"定向行走并淡出 NPC", "sources":["system"], "fields":[
		{"key":"id","label":"NPC ID","type":"text","required":true}]},
	"npc_release": {"label":"归还 NPC 的日常用途", "sources":["system"], "fields":[
		{"key":"id","label":"NPC ID","type":"text","required":true}]},
}

static func options(source: String) -> Dictionary:
	var out := {}
	for kind: String in DEFINITIONS:
		if supports(kind, source):
			out[kind] = DEFINITIONS[kind].label
	return out

static func supports(kind: String, source: String) -> bool:
	var group := "avg" if source in ["avg_before", "avg_after"] else source
	if source == "avg_before" and kind in ["notice", "workshop", "shop"]:
		return false
	return DEFINITIONS.has(kind) and group in DEFINITIONS[kind].sources

static func fields(kind: String) -> Array:
	return DEFINITIONS.get(kind, {}).get("fields", []).duplicate(true)

static func normalize(action: Dictionary) -> Dictionary:
	var out := action.duplicate(true)
	var kind := str(action.get("kind", ""))
	match kind:
		"pre_book", "post_book":
			out["kind"] = "enqueue_book"
			out["boundary"] = "pre" if kind == "pre_book" else "post"
		"avg":
			out["kind"] = "start_avg"
		"complete_task":
			out["kind"] = "submit_task"
	if kind == "notice" and out.has("brief"):
		if not out.has("short"):
			out["short"] = out.brief
		out.erase("brief")
	if out.has("target_id"):
		if not out.has("id"):
			out["id"] = out.target_id
		out.erase("target_id")
	return out

static func button_action(button: Dictionary) -> Dictionary:
	if button.has("action"):
		return normalize(button.action) if button.action is Dictionary else {}
	# Flat V2 definitions are still readable, but a button ID is not an action target ID.
	var legacy := {}
	for key in ["kind", "target_id", "text", "hints", "short", "brief", "speaker"]:
		if button.has(key):
			legacy[key] = button[key]
	return normalize(legacy)

static func validate_shape(action: Dictionary, source: String) -> String:
	return validate_canonical_shape(normalize(action), source)

## The executor already has a copy in canonical form.
static func validate_canonical_shape(normalized: Dictionary, source: String) -> String:
	var kind := str(normalized.get("kind", ""))
	if not supports(kind, source):
		return "此处不能执行动作「%s」。" % kind
	if source in ["avg", "avg_before", "avg_after"] and str(normalized.get("on", "always")) not in (["always"] if source == "avg_before" else ["always", "natural", "skip"]):
		return "AVG 动作时机无效。"
	if kind == "set_fact" and normalized.has("value") and not normalized.value is bool:
		return "剧情事实只能设置为真或假。"
	if kind == "notice" and normalized.has("short") and not _is_text(normalized.short):
		return "重复提示必须是文字。"
	for spec: Dictionary in DEFINITIONS[kind].fields:
		var value: Variant = normalized.get(spec.key)
		var required: bool = spec.get("required", false)
		if value == null and not required:
			continue
		match str(spec.type):
			"choice":
				if not _is_text(value) or not spec.options.has(value):
					return "%s：请选择有效选项。" % spec.label
			"materials":
				if not value is Dictionary or value.is_empty():
					return "%s：至少填写一项材料。" % spec.label
				for id: Variant in value:
					if not _has_text(id) or not value[id] is int or int(value[id]) <= 0:
						return "材料 ID 必须非空，数量必须是正整数。"
			"notice_hints":
				if not value is Array:
					return "提示变体必须是列表。"
				for row: Variant in value:
					if not row is Dictionary or not _has_text(row.get("text")):
						return "提示变体缺少文字。"
					if (row.has("short") and not _is_text(row.short)) or (row.has("brief") and not _is_text(row.brief)) \
						or (row.has("requires_post") and not _is_text(row.requires_post)):
						return "提示变体的短句和站位 ID 必须是文字。"
					var requires: Variant = row.get("requires", [])
					if not requires is Array and not requires is PackedStringArray:
						return "提示变体的剧情条件必须是列表。"
					for requirement: Variant in requires:
						if not _has_text(requirement):
							return "提示变体的剧情条件不能留空。"
			_:
				if not _has_text(value) and required:
					return "%s：请填写有效内容。" % spec.label
	return ""

static func _has_text(value: Variant) -> bool:
	return _is_text(value) and not str(value).strip_edges().is_empty()

static func _is_text(value: Variant) -> bool:
	return value is String or value is StringName

@tool
extends Resource
## Data shared by the Story Workbench and the village runtime. IDs are save keys;
## rename display text freely, but keep IDs unchanged on deployed content.

const PictureBook = preload("res://scripts/picture_book/book.gd")
const ActionCatalog = preload("res://scripts/story_workbench/action_catalog.gd")
const MaterialCatalog = preload("res://data/materials/material_data.gd")
const WorkshopCatalog = preload("res://scripts/alchemy/workshop_catalog.gd")
const LevelCatalog = preload("res://scripts/levels/level_catalog.gd")
const LevelEntry = preload("res://scripts/levels/level_entry.gd")
const STARTUP_BOOK_ID := "P00"
const LEVEL_CATALOG_PATH := "res://levels/catalog.tres"

const CONDITION_KINDS := ["immediate", "fact", "level_clear", "departure", "return", "interaction"]
const AREAS := ["interior", "exterior"]
const AVAILABILITY := ["resident", "later", "guest"]
const ENTRIES := ["reuse", "spawn"]
const EXITS := ["stay", "fade", "move", "release"]

static var _level_catalog: LevelCatalog

@export var chapters: Array[Dictionary] = []
@export var avgs: Array[Dictionary] = []
@export var npcs: Array[Dictionary] = []
@export var interaction_buttons: Array[Dictionary] = []
@export var books: Dictionary = {}


func find_avg(id: String) -> Dictionary:
	return _find(avgs, id)


func find_npc(id: String) -> Dictionary:
	return _find(npcs, id)


func find_interaction_button(id: String) -> Dictionary:
	return _find(interaction_buttons, id)


func find_chapter(id: String) -> Dictionary:
	return _find(chapters, id)


func find_avg_step(id: String) -> Dictionary:
	for avg in avgs:
		var steps: Variant = avg.get("steps", [])
		if not steps is Array:
			continue
		for step: Variant in steps:
			if step is Dictionary and str(step.get("id", "")) == id:
				return step
	return {}


func find_task(id: String) -> Dictionary:
	for chapter in chapters:
		var steps: Variant = chapter.get("steps", [])
		if not steps is Array:
			continue
		for step: Variant in steps:
			if step is Dictionary and str(step.get("id", "")) == id:
				return step
	return {}


func book_path(id: String) -> String:
	return str(books.get(id, ""))


## Model the same IDs emitted by the game, not every row in the catalog:
## departures originate at the village gate, victory at a boss, and return
## may originate from either playable battle scene.
static func level_condition_targets(kind: String) -> Dictionary:
	var result := {}
	if kind not in ["level_clear", "departure", "return"]:
		return result
	if _level_catalog == null:
		_level_catalog = load(LEVEL_CATALOG_PATH) as LevelCatalog
	if _level_catalog == null:
		return result
	for normal in _level_catalog.selectable_levels():
		if kind != "level_clear":
			var id := String(normal.level_id)
			result[id] = "%s  [%s]" % [normal.display_name, id]
		if kind != "departure":
			var boss := _level_catalog.find_level(normal.boss_level_id)
			if boss != null and boss.enabled and boss.kind == LevelEntry.Kind.BOSS:
				var id := String(boss.level_id)
				result[id] = "%s  [%s]" % [boss.display_name, id]
	return result


func validate() -> PackedStringArray:
	var errors := PackedStringArray()
	var chapter_ids := {}
	var task_ids := {}
	var avg_ids := {}
	var avg_step_ids := {}
	var npc_ids := {}
	var button_ids := {}
	var assigned_buttons := {}
	var eligible_levels := {}
	for button in interaction_buttons:
		var label := _register_id(button, "交互按钮", button_ids, errors)
		_validate_interaction_button(button, label, errors)
	for npc in npcs:
		var label := _register_id(npc, "NPC", npc_ids, errors)
		_check_choice(npc, "availability", AVAILABILITY, "resident", label, errors)
		_check_choice(npc, "area", AREAS, "exterior", label, errors)
		if str(npc.get("availability", "")) == "later" and str(npc.get("fact", "")).strip_edges().is_empty():
			errors.append("%s：后期 NPC 缺解锁事实 ID。" % label)
		_check_vector(npc, "position", label, errors)
		_check_image_path(str(npc.get("appearance", "")), label, errors)
		var ids: Variant = npc.get("interaction_button_ids", [])
		if not _is_text_array(ids):
			errors.append("%s：交互按钮 ID 必须是列表。" % label)
		else:
			var referenced := {}
			for value: Variant in ids:
				var button_id := str(value)
				if referenced.has(button_id):
					errors.append("%s：交互按钮 ID 重复（%s）。" % [label, button_id])
				elif not button_ids.has(button_id):
					errors.append("%s：交互按钮 ID 不存在（%s）。" % [label, button_id])
				referenced[button_id] = true
				assigned_buttons[button_id] = true
	for book_id: Variant in books:
		if str(book_id).strip_edges().is_empty():
			errors.append("绘本：缺 ID。")
		var path := str(books[book_id])
		if not path.begins_with("res://") or not ResourceLoader.exists(path):
			errors.append("绘本 %s：资源路径不存在（%s）。" % [book_id, path])
		elif not ResourceLoader.load(path) is PictureBook:
			errors.append("绘本 %s：路径没有指向绘本资源（%s）。" % [book_id, path])
	for avg in avgs:
		var label := _register_id(avg, "AVG 串", avg_ids, errors)
		var steps := _rows(avg, "steps", label, errors)
		if steps.is_empty():
			errors.append("%s：至少需要一个对话步骤。" % label)
		for step in steps:
			var step_label := _register_id(step, label + " / 对话步骤", avg_step_ids, errors)
			var npc_id := str(step.get("npc_id", ""))
			if not npc_ids.has(npc_id):
				errors.append("%s：NPC ID 不存在（%s）。" % [step_label, npc_id])
			_check_choice(step, "area", AREAS, "exterior", step_label, errors)
			_check_choice(step, "entry", ENTRIES, "reuse", step_label, errors)
			_check_choice(step, "exit", EXITS, "stay", step_label, errors)
			for area_key in ["arrival_area", "after_area"]:
				if not str(step.get(area_key, "")).is_empty():
					_check_choice(step, area_key, AREAS, "", step_label, errors)
			_check_vector(step, "position", step_label, errors)
			_check_vector(step, "direction", step_label, errors)
			_check_image_path(str(step.get("appearance_override", "")), step_label, errors)
			var speakers: Variant = step.get("speakers", [])
			var lines: Variant = step.get("lines", [])
			if (not _is_text_array(speakers) or not _is_text_array(lines)
					or lines.is_empty() or speakers.size() != lines.size()):
				errors.append("%s：说话人和台词必须逐行对应，且至少有一行。" % step_label)
			if str(step.get("exit", "")) == "move":
				var step_id := str(step.get("id", ""))
				var target_id := str(step.get("move_target_step_id", ""))
				var target := resolve_move_target(step_id)
				if target.is_empty() or str(target.get("npc_id", "")) != npc_id:
					errors.append("%s：移动到下一站需要同一 NPC 的后续步骤（%s）。" % [step_label, target_id])
			var npc := find_npc(npc_id)
			var appearance_fact := str(npc.get("fact", ""))
			var introduces_npc := avg_sets_fact(step, appearance_fact)
			if (str(npc.get("availability", "")) == "later" and str(step.get("entry", "")) == "spawn"
					and not str(npc.get("visit_fact", "")).is_empty() and not introduces_npc
					and str(step.get("exit", "stay")) not in ["fade", "release"]):
				errors.append("%s：提前来访步骤结束须离场或归还，不能把来访当作常驻。" % step_label)
			if (str(npc.get("availability", "")) == "later" and str(step.get("entry", "reuse")) == "reuse"
					and not appearance_fact.is_empty() and introduces_npc
					and not _another_step_sets_fact(str(step.get("id", "")), appearance_fact)):
				errors.append("%s：复用的后期 NPC 需要先入村，不能仅依赖本次对话解锁。" % step_label)
			for phase: String in ["before", "after"]:
				var key := phase + "_actions"
				if step.has(key) and not step[key] is Array:
					errors.append("%s：%s 必须是列表。" % [step_label, key])
					continue
				_validate_action_rows(avg_actions(step, phase), "avg", phase, step_label, errors)
	for chapter in chapters:
		var label := _register_id(chapter, "剧情节点", chapter_ids, errors)
		var steps := _rows(chapter, "steps", label, errors)
		if steps.is_empty():
			errors.append("%s：至少需要一个任务节点。" % label)
		for step in steps:
			var step_label := _register_id(step, label + " / 任务节点", task_ids, errors)
			var condition: Variant = step.get("when", {})
			if not condition is Dictionary:
				errors.append("%s：完成条件格式错误。" % step_label)
			else:
				var kind := str(condition.get("kind", "immediate"))
				_check_choice(condition, "kind", CONDITION_KINDS, "immediate", step_label, errors)
				if kind in ["fact", "level_clear", "interaction"] and str(condition.get("id", "")).strip_edges().is_empty():
					errors.append("%s：%s 条件缺目标 ID。" % [step_label, kind])
				elif kind == "interaction":
					var matching := ActionCatalog.button_action(find_interaction_button(str(condition.get("id", ""))))
					if str(matching.get("kind", "")) != "submit_task" or str(matching.get("id", "")) != str(step.get("id", "")):
						errors.append("%s：指定的交互按钮未关联到此任务。" % step_label)
					elif not assigned_buttons.has(str(condition.get("id", ""))):
						errors.append("%s：交互按钮尚未分配给任何 NPC。" % step_label)
				elif kind in ["level_clear", "departure", "return"]:
					var level_id := str(condition.get("id", ""))
					if not level_id.is_empty():
						if not eligible_levels.has(kind):
							eligible_levels[kind] = level_condition_targets(kind)
						if not eligible_levels[kind].has(level_id):
							errors.append("%s：该关卡不会产生此完成事件（%s / %s）。" % [step_label, kind, level_id])
			_validate_action_rows(_rows(step, "actions", step_label, errors), "task", "", step_label, errors)
	_validate_npc_reuse(errors)
	return errors


## Follow the same ordered, one-shot AVG starts as the runtime. Only catch
## known absent guests/residents; later arrivals may depend on an external
## fact not declared in this plan.
func _validate_npc_reuse(errors: PackedStringArray) -> void:
	var visible := {}
	var availability := {}
	for npc in npcs:
		var npc_id := str(npc.get("id", ""))
		var policy := str(npc.get("availability", "resident"))
		if not npc_id.is_empty() and policy in ["resident", "guest"]:
			availability[npc_id] = policy
			visible[npc_id] = policy == "resident"
	var seen := {}
	for chapter in chapters:
		var tasks: Variant = chapter.get("steps", [])
		if not tasks is Array:
			continue
		for task: Variant in tasks:
			if not task is Dictionary or not task.get("actions", []) is Array:
				continue
			for raw: Variant in task.get("actions", []):
				if not raw is Dictionary:
					continue
				var action := ActionCatalog.normalize(raw)
				var avg_id := str(action.get("id", ""))
				if str(action.get("kind", "")) != "start_avg" or seen.has(avg_id):
					continue
				seen[avg_id] = true
				var steps: Variant = find_avg(avg_id).get("steps", [])
				if not steps is Array:
					continue
				for beat: Variant in steps:
					if not beat is Dictionary:
						continue
					var npc_id := str(beat.get("npc_id", ""))
					if not visible.has(npc_id):
						continue
					var entry := str(beat.get("entry", "reuse"))
					if not visible[npc_id] and entry == "reuse":
						var beat_id := str(beat.get("id", ""))
						errors.append("AVG %s / %s：NPC %s 不在场，复用不会让其出现。请先配置登场。" % [avg_id, beat_id, npc_id])
						continue
					match str(beat.get("exit", "stay")):
						"fade": visible[npc_id] = false
						"release": visible[npc_id] = availability[npc_id] == "resident"
						_: visible[npc_id] = true


func _validate_interaction_button(button: Dictionary, label: String, errors: PackedStringArray) -> void:
	if str(button.get("label", "")).strip_edges().is_empty():
		errors.append("%s：缺少玩家看到的文字。" % label)
	_check_image_path(str(button.get("icon", "")), label, errors)
	var action := ActionCatalog.button_action(button)
	_validate_action_rows([action], "button", "", label, errors)
	if str(action.get("kind", "")) == "submit_task":
		var task := find_task(str(action.get("id", "")))
		var condition: Variant = task.get("when", {})
		if (not condition is Dictionary or str(condition.get("kind", "")) != "interaction"
				or str(condition.get("id", "")) != str(button.get("id", ""))):
			errors.append("%s：目标任务必须显式使用此交互按钮作为完成条件。" % label)


func _validate_action_rows(actions: Array, source: String, phase: String, label: String, errors: PackedStringArray) -> void:
	var ids := {}
	for row: Variant in actions:
		if not row is Dictionary:
			errors.append("%s：动作列表含无效项目。" % label)
			continue
		var action := ActionCatalog.normalize(row)
		var key := _explicit_action_key(action)
		if not key.is_empty():
			if ids.has(key):
				errors.append("%s：动作保存 ID 重复（%s）。" % [label, key])
			ids[key] = true
		var issue := avg_action_issue(action, phase) if source == "avg" else ActionCatalog.validate_shape(action, source)
		if not issue.is_empty():
			errors.append("%s：%s" % [label, issue])
			continue
		var kind := str(action.get("kind", ""))
		var id := str(action.get("id", ""))
		match kind:
			"start_avg":
				if find_avg(id).is_empty():
					errors.append("%s：AVG 串不存在（%s）。" % [label, id])
			"enqueue_book":
				if not books.has(id):
					errors.append("%s：绘本 ID 不存在（%s）。" % [label, id])
			"unlock_recipe":
				if WorkshopCatalog.recipe(id).is_empty():
					errors.append("%s：配方 ID 不存在（%s）。" % [label, id])
			"grant_materials":
				for material_id: Variant in action.get("materials", {}):
					if str(material_id) not in MaterialCatalog.ids():
						errors.append("%s：材料 ID 不存在（%s）。" % [label, material_id])


static func avg_action_issue(action: Dictionary, phase: String) -> String:
	if phase not in ["before", "after"]:
		return "AVG 动作缺少有效阶段。"
	return ActionCatalog.validate_shape(action, "avg_" + phase)


## Interpret legacy declarative effects when no canonical after-action array
## has been authored. The live game still executes everything by one protocol.
static func avg_actions(step: Dictionary, phase: String) -> Array:
	var key := phase + "_actions"
	if step.has(key):
		return step[key] if step[key] is Array else []
	var actions: Array = []
	if phase != "after":
		return actions
	var fact_id := str(step.get("unlock_fact", ""))
	if not fact_id.is_empty():
		actions.append({"uid": "legacy_fact", "kind": "set_fact", "id": fact_id})
	var recipe_id := str(step.get("recipe_id", ""))
	if not recipe_id.is_empty():
		actions.append({"uid": "legacy_recipe", "kind": "unlock_recipe", "id": recipe_id})
	if str(step.get("finish_ui", "")) == "workbench":
		actions.append({"uid": "legacy_workshop", "kind": "workshop", "on": "natural"})
		var hint := str(step.get("skip_hint", ""))
		if not hint.is_empty():
			actions.append({"uid": "legacy_skip_hint", "kind": "notice", "text": hint, "on": "skip"})
	return actions


## A late NPC may rely on its introduction step only if both ordinary
## completion and skip leave the persistent fact set.
static func avg_sets_fact(step: Dictionary, fact_id: String) -> bool:
	if fact_id.is_empty():
		return false
	var natural := false
	var skipped := false
	for row: Variant in avg_actions(step, "after"):
		if not row is Dictionary:
			continue
		var action := ActionCatalog.normalize(row)
		if str(action.get("kind", "")) != "set_fact" or str(action.get("id", "")) != fact_id:
			continue
		var on := str(action.get("on", "always"))
		var value := bool(action.get("value", true))
		if on in ["always", "natural"]:
			natural = value
		if on in ["always", "skip"]:
			skipped = value
	return natural and skipped


static func explicit_action_key(action: Dictionary) -> String:
	return _explicit_action_key(action)


static func _explicit_action_key(action: Dictionary) -> String:
	return str(action.get("uid", action.get("action_uid", action.get("key", "")))).strip_edges()


func _find(rows: Array[Dictionary], id: String) -> Dictionary:
	for row in rows:
		if str(row.get("id", "")) == id:
			return row
	return {}


func _rows(parent: Dictionary, key: String, label: String, errors: PackedStringArray) -> Array[Dictionary]:
	var value: Variant = parent.get(key, [])
	var result: Array[Dictionary] = []
	if not value is Array:
		errors.append("%s：%s 必须是列表。" % [label, key])
		return result
	for row: Variant in value:
		if row is Dictionary:
			result.append(row)
		else:
			errors.append("%s：%s 内存在无效项目。" % [label, key])
	return result


func _register_id(row: Dictionary, prefix: String, ids: Dictionary, errors: PackedStringArray) -> String:
	var id := str(row.get("id", ""))
	var label := "%s %s" % [prefix, id] if not id.is_empty() else prefix
	if id.strip_edges().is_empty() or id != id.strip_edges():
		errors.append("%s：ID 不能为空或带首尾空格。" % label)
	elif ids.has(id):
		errors.append("%s：ID 重复。" % label)
	else:
		ids[id] = true
	return label


func _check_choice(row: Dictionary, key: String, choices: Array, fallback: String, label: String, errors: PackedStringArray) -> void:
	var choice := str(row.get(key, fallback))
	if choice not in choices:
		errors.append("%s：不支持的 %s（%s）。" % [label, key, choice])


func _check_vector(row: Dictionary, key: String, label: String, errors: PackedStringArray) -> void:
	if row.has(key) and not row[key] is Vector2:
		errors.append("%s：%s 必须是 Vector2。" % [label, key])


func _is_text_array(value: Variant) -> bool:
	if value is PackedStringArray:
		return true
	if not value is Array:
		return false
	for item: Variant in value:
		if not item is String and not item is StringName:
			return false
	return true


## Return the exact same-NPC authored destination, or the next occurrence in
## the same AVG when no explicit cross-AVG destination was authored.
func resolve_move_target(id: String) -> Dictionary:
	var current := find_avg_step(id)
	var npc_id := str(current.get("npc_id", ""))
	if current.is_empty() or npc_id.is_empty():
		return {}
	var target_id := str(current.get("move_target_step_id", ""))
	if not target_id.is_empty():
		if target_id == id:
			return {}
		var target := find_avg_step(target_id)
		if str(target.get("npc_id", "")) != npc_id:
			return {}
		# Same AVG uses presentation order. Cross-AVG links deliberately resolve
		# by stable ID so moving/renaming a chapter doesn't move the destination.
		for avg in avgs:
			var current_index := -1
			var target_index := -1
			var steps: Variant = avg.get("steps", [])
			if not steps is Array:
				continue
			for i in steps.size():
				var step: Variant = steps[i]
				if not step is Dictionary:
					continue
				if str(step.get("id", "")) == id:
					current_index = i
				if str(step.get("id", "")) == target_id:
					target_index = i
			if target_index != -1 and current_index >= target_index:
				return {}
		return target
	for avg in avgs:
		var steps: Variant = avg.get("steps", [])
		if not steps is Array:
			continue
		var past_current := false
		for step: Variant in steps:
			if not step is Dictionary:
				continue
			if past_current and str(step.get("npc_id", "")) == npc_id:
				return step
			if str(step.get("id", "")) == id:
				past_current = true
	return {}


func _another_step_sets_fact(id: String, fact: String) -> bool:
	for avg in avgs:
		var steps: Variant = avg.get("steps", [])
		if not steps is Array:
			continue
		for step: Variant in steps:
			if step is Dictionary and str(step.get("id", "")) != id and avg_sets_fact(step, fact):
				return true
	return false

func _check_image_path(path: String, label: String, errors: PackedStringArray) -> void:
	if not path.is_empty() and (not path.begins_with("res://") or not ResourceLoader.exists(path, "Texture2D") or not ResourceLoader.load(path) is Texture2D):
		errors.append("%s：形象须引用项目内有效纹理（%s）。" % [label, path])

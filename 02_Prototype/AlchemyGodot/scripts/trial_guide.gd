extends CanvasLayer

const Keys = preload("res://scripts/settings/controls.gd")
const UI := preload("res://scripts/hd2d/regions/entry_folio.gd")
const F := UI.F
const PATH = "user://trial_notes.cfg"
var notes := ConfigFile.new()
var card := Panel.new()
var heading := Label.new()
var description := Label.new()
var track := ColorRect.new()
var badge := TextureRect.new()
var playing: Tween
var held := false
var active := ""
var last := []
var scene_id := 0
var poll := 0.0
var pending := []

func _ready():
	layer = 72
	process_mode = Node.PROCESS_MODE_ALWAYS
	notes.load(PATH)
	card.add_theme_stylebox_override("panel", StyleBoxEmpty.new())
	card.draw.connect(_draw_guide)
	add_child(card)
	card.set_anchors_preset(Control.PRESET_CENTER_TOP)
	card.size = Vector2(562,92)
	card.position.x = (get_viewport().get_visible_rect().size.x-card.size.x)/2
	card.hide()
	badge.texture = preload("res://art/hd2d/ui/cauldron.png")
	badge.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	badge.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	badge.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	badge.size = Vector2(52,52)
	badge.position = Vector2(13,18)
	badge.pivot_offset = badge.size / 2
	card.add_child(badge)
	var replay := Label.new()
	for label in [heading,description,replay]:
		card.add_child(label)
		label.add_theme_font_size_override("font_size",19 if label == heading else (16 if label == description else 13))
		label.add_theme_color_override("font_color", F.HONEY if label == heading else (F.PAPER if label == description else F.MUTED))
	heading.add_theme_font_override("font", F.display_font())
	heading.position = Vector2(76,9)
	description.position = Vector2(76,38)
	description.size.x = 472
	description.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	replay.text = "H  收起"
	replay.position = Vector2(486,13)
	track.color = F.GOLD
	card.add_child(track)
	card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for child in card.get_children():
		child.mouse_filter = Control.MOUSE_FILTER_IGNORE

func _draw_guide() -> void:
	var rect := Rect2(Vector2.ZERO, card.size)
	UI.plate(card, rect.grow(2), F.DEEP, F.DEEP, F.DEEP, 10)
	UI.plate(card, rect, Color(F.COPPER, 0.98), Color(F.DEEP, 0.98), F.BRASS, 8, 1.4)
	card.draw_line(Vector2(67, 16), Vector2(67, card.size.y - 16), F.LINE)
	F.diamond(card, Vector2(67, card.size.y * 0.5), 3, F.GOLD)

func reset_notes():
	notes.clear()
	notes.save(PATH)
	_clear()

func _clear():
	pending.clear()
	last.clear()
	dismiss(active)

func hint(id: String, title: String, body: String, duration: float = 5.0):
	_sync_scene()
	# The boss bar already shows the cast and its counter. Keep the full
	# explanation on H without covering the first wind-up or the player's feet.
	if id=="outskirts_arena":
		last=[id,title,body,duration]
		return
	if notes.has_section_key("shown",id) or active == id:
		return
	for item in pending:
		if item[0] == id:
			return
	pending.append([id,title,body,duration])

func _show_note(item: Array):
	active = item[0]
	last = item
	notes.set_value("shown",active,true)
	notes.save(PATH)
	var art:=preload("res://scripts/hd2d/alchemy_art.gd")
	if active in ["walk","context"]: badge.texture=art.instrument("book")
	elif active in ["outskirts_gate","outskirts_linger"]: badge.texture=preload("res://art/ui/wilds_atlas/boss_gate.png")
	elif active.begins_with("outskirts"): badge.texture=art.instrument("star")
	else: badge.texture=preload("res://art/hd2d/ui/cauldron.png")
	heading.text = item[1]
	description.text = item[2]
	var h := maxf(92,description.get_minimum_size().y+51)
	card.size.y = h
	track.position = Vector2(6,h-5)
	track.size = Vector2(550,3)
	card.show()
	card.modulate.a = 0
	card.position.y = 95 if active=="outskirts_arena" else 14
	badge.scale = Vector2.ONE * 0.65
	held = false
	playing = create_tween().set_parallel()
	playing.tween_property(card,"modulate:a",1.0,0.2)
	playing.tween_property(card,"position:y",106.0 if active=="outskirts_arena" else (22.0 if not get_tree().current_scene.combat else 83.0),0.32).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	playing.tween_property(badge,"scale",Vector2.ONE,0.4).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	playing.tween_property(track,"size:x",0.0,item[3])
	playing.chain().tween_property(card,"modulate:a",0.0,0.23)
	playing.chain().tween_callback(func(): card.hide(); active = ""; playing = null)

func dismiss(id: String):
	pending = pending.filter(func(i): return i[0] != id)
	if not last.is_empty() and last[0] == id:
		last.clear()
	if active == id:
		if playing: playing.kill()
		active = ""
		card.hide()

func _unhandled_key_input(event):
	if not (event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_H):
		return
	var field := get_tree().current_scene
	if get_tree().paused or not field or not field.has_method("_town_task_definition"): return
	if not field.combat and field.quest_ui_suppressed(): return
	if card.visible:
		var replay := last
		dismiss(active)
		last = replay
	elif not field.combat:
		var task:Dictionary=field._town_task_definition()
		if task.is_empty(): return
		_show_note(["context",task.title,task.description,5.0])
	elif not last.is_empty():
		_show_note(last)
	else:
		return
	get_viewport().set_input_as_handled()

func _sync_scene():
	var field := get_tree().current_scene
	if field and field.get_instance_id() != scene_id:
		_clear()
		scene_id = field.get_instance_id()

func _process(delta):
	poll -= delta
	if poll > 0: return
	poll = 0.12
	_sync_scene()
	var field := get_tree().current_scene
	if not field or not field.has_method("_town_task_definition"): return
	var blocked: bool = get_tree().paused or (not field.combat and (field.quest_ui_suppressed() or (is_instance_valid(field.menu_confirm_dialog) and field.menu_confirm_dialog.visible)))
	if active != "" and playing and playing.is_valid():
		if blocked and playing.is_running():
			held = true
			playing.pause()
		elif not blocked and held:
			held = false
			playing.play()
		card.visible = not blocked
	if blocked:
		if not field.combat and active in ["walk","context"]: dismiss(active)
		return
	if field.combat and field.stage_active and field.level_id==&"greyford_01" and (field.is_infinite_field() or field.has_method("is_campaign_stream")) and field.town_done(&"c01_cleared") and field.profile_store.save.has_section_key("trial","starter") and not field.portal_ready:
		if not field.save.has_section_key("trial","spring"):
			hint("spring_arrival","找一找冒黑泡的泉水","看左侧方位找到雾泉，靠近按 %s 查验。按 %s 查看滴试图鉴。"%[Keys.label("interact"),Keys.label("journal")],7)
		else: hint("after_errand","这次跟着异变走","按 %s 看地图，完成不同区域的事件，寻找首领门。"%Keys.label("world_map"),7)
	if field.combat and field.stage_active and field.level_id==&"patrol_c02" and not field.town_done(&"c02_cleared"):
		hint("patrol","沿巡逻小路找人","沿路前行。哨点出现后跟随方位，靠近按 %s。滴试图鉴 [%s] 随时可查。"%[Keys.label("interact"),Keys.label("journal")],6)
	if field.combat and field.stage_active and field.level_id==&"trade_road_02" and field.save.has_section_key("trial","starter") and not field.save.get_value("trial","road_visited",false):
		hint("road_arrive","旧商路与受灾村庄 · 初探","取石样，在两个区域各完成一次事件。也可先回村。按 %s 查看滴试图鉴。"%Keys.label("journal"),7)
	if field.combat and field.stage_active and String(field.level_id) in ["manor_03","pilgrimage_04","capital_05"] and field.save.has_section_key("trial","starter"):
		hint("route_"+String(field.level_id),field.level_catalog.find_level(field.level_id).display_name,"按 %s 找不同区域的事件，第 2–5 次完成时开门。按 %s 查看滴试图鉴。"%[Keys.label("world_map"),Keys.label("journal")],7)
	if not field.combat:
		var task:Dictionary = field._town_task_definition()
		var step := str(task.get("id",""))
		if active=="context" and description.text!=task.get("description",""): dismiss("context")
		if step!="V01": dismiss("walk")
		if step=="V01":
			var keys := PackedStringArray()
			for key in Keys.DIRECTIONS: keys.append(Keys.label(key,true))
			hint("walk","先去药屋看看","用 %s 移动，靠近队长按 %s 对话。" % [" ".join(keys),Keys.label("interact")],6)
	if active.is_empty() and not pending.is_empty():
		_show_note(pending.pop_front())

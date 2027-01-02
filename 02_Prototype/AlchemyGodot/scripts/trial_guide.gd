extends CanvasLayer

const Keys = preload("res://scripts/settings/controls.gd")
const UI := preload("res://scripts/hd2d/regions/entry_folio.gd")
const F := UI.F
const PATH = "user://trial_notes.cfg"
var notes := ConfigFile.new()
var card := Panel.new()
var heading := Label.new()
var description := preload("res://scripts/hd2d/input_line.gd").new()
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
	for label in [heading,description]:
		card.add_child(label)
		label.add_theme_font_size_override("font_size",19 if label == heading else 16)
		label.add_theme_color_override("font_color", F.HONEY if label == heading else F.PAPER)
	heading.add_theme_font_override("font", F.display_font())
	heading.position = Vector2(76,9)
	description.position = Vector2(76,38)
	description.size.x = 472
	description.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	description.add_theme_constant_override("line_spacing",7)
	description.size.y = 40
	description.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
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
	F.INPUT.draw(card,Vector2(482,24),"H",13)
	UI.text(card,Vector2(535,24),"收起",13,F.MUTED)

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
	description.set_copy(item[2])
	description.size.y = maxf(40,description.get_minimum_size().y)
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
	if field.combat and field.ended: return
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
	var field := get_tree().current_scene
	# The guide outlives the HUD. End its queue before the first results frame.
	if field and field.has_method("_town_task_definition") and field.combat and field.ended:
		if not active.is_empty() or not pending.is_empty() or not last.is_empty():
			_clear()
		return
	poll -= delta
	if poll > 0: return
	poll = 0.12
	_sync_scene()
	if not field or not field.has_method("_town_task_definition"): return
	var blocked: bool = get_tree().paused or (not field.combat and (field.quest_ui_suppressed() or (is_instance_valid(field.menu_confirm_dialog) and field.menu_confirm_dialog.visible)))
	var notice := field.get_node_or_null("Interface/CombatHUD/SystemNotice" if field.combat else "Interface/SystemNotice")
	blocked = blocked or (notice != null and notice.visible)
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
	if field.combat and field.stage_active and is_instance_valid(field.quality_gathering):
		var source = field.quality_gathering
		if not source.first_trip and source.can_open_mix() and source.mix_available():
			hint("field_mix","野外调和","按 {key:alchemy} 调和药剂，查看搭配",5.5)
	if field.combat and field.stage_active and field.level_id==&"greyford_01" and (field.is_infinite_field() or field.has_method("is_campaign_stream")) and field.town_done(&"c01_cleared") and field.profile_store.save.has_section_key("trial","starter") and not field.portal_ready:
		if not field.save.has_section_key("trial","spring"):
			hint("spring_arrival","找一找冒黑泡的泉水","靠近按 {key:interact} 查验雾泉。按 {key:journal} 查看滴试图鉴。",7)
		else: hint("after_errand","这次跟着异变走","按 {key:world_map} 查看地图，在不同区域完成事件。",7)
	if field.combat and field.stage_active and field.level_id==&"patrol_c02" and not field.town_done(&"c02_cleared"):
		hint("patrol","沿巡逻小路找人","靠近哨点按 {key:interact} 查验。按 {key:journal} 查看滴试图鉴。",6)
	if field.combat and field.stage_active and field.level_id==&"trade_road_02" and field.save.has_section_key("trial","starter") and not field.save.get_value("trial","road_visited",false):
		hint("road_arrive","旧商路与受灾村庄","取石样，在两个区域各完成一次事件。按 {key:journal} 查看滴试图鉴。",7)
	if field.combat and field.stage_active and String(field.level_id) in ["manor_03","pilgrimage_04","capital_05"] and field.save.has_section_key("trial","starter"):
		hint("route_"+String(field.level_id),field.level_catalog.find_level(field.level_id).display_name,"按 {key:world_map} 找不同区域的事件，第 2–5 次完成时开门。按 {key:journal} 查看滴试图鉴。",7)
	if not field.combat:
		var task:Dictionary = field._town_task_definition()
		var step := str(task.get("id",""))
		if active=="context" and description.source!=task.get("description",""): dismiss("context")
		if step!="V01": dismiss("walk")
		if step=="V01":
			hint("walk","先去药屋看看","用 {key:movement} 移动，靠近队长按 {key:interact} 对话。",6)
		elif step == "V02" and field.town_done(&"V01"):
			hint("alchemy","已解锁药房炼药","按 {key:alchemy} 进入工房",5.5)
	if active.is_empty() and not pending.is_empty():
		_show_note(pending.pop_front())

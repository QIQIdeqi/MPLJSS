extends Control
## 右侧药架和左侧库存共用一个有序草稿。预览不写草稿，也不改玩家存档。
signal changed

const UI := preload("res://scripts/hd2d/regions/entry_folio.gd")
const F := UI.F
const SKILLS := preload("res://scripts/skills/quality_skill_catalog.gd")
const SPELLS := preload("res://scripts/hd2d/spell_icons.gd")
const REACTIONS := preload("res://scripts/run/quality_reactions.gd")
const BOTTLE := preload("res://ui/combat/resonance_flask.gd")
const LIMIT := ProfileStore.QUALITY_SKILL_LIMIT
const FAMILIES := UI.FAMILIES
const COLORS := UI.FAMILY_COLORS
const DRAG_DISTANCE := 6.0

var destination := "":
	set(value):
		destination = value
		queue_redraw()
var draft: Array = []
var stock := {}
var recipe := {}
var skill_list := Control.new()
var slots: Array[Button] = []
var cards := {}
var missing := PackedStringArray()
var _capacity := LIMIT
var _unload: Array[Button] = []
var _history: Array[Array] = []
var _undo: Button
var _filters: Array[Button] = []
var _family := ""
var _potion := "*"
var _potion_filters: Array[Button] = []
var _scroll := ScrollContainer.new()
var _grid := GridContainer.new()
var _status: Label
var _effect: Label
var _info := Control.new()
var _locked := false
var _armed := ""
var _origin := Vector2.ZERO
var _pressed_id := ""
var _dragging := false
var _block_click := false
var _target := -1
var _candidate: Array = []
var _ghost := TextureRect.new()
var _flight: Tween
var _pulse := 0.0
var _pulse_tween: Tween
var _names := {}


func _ready() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	UI.put(self,skill_list,Rect2(633,182,750,266))
	for i in LIMIT:
		var b := UI.button(skill_list,Rect2(150*i,0,150,266))
		b.name = "Slot%d" % (i+1)
		b.pressed.connect(_choose_slot.bind(i))
		b.gui_input.connect(_press.bind(i,""))
		b.mouse_entered.connect(_hover_slot.bind(i))
		b.mouse_exited.connect(_hover_slot.bind(-1))
		slots.append(b)
		var remove := UI.action(b,Rect2(96,1,51,27),"卸下",false,14)
		remove.focus_mode = FOCUS_NONE
		remove.pressed.connect(_remove.bind(i))
		remove.mouse_exited.connect(_refresh_unload, CONNECT_DEFERRED)
		remove.hide()
		_unload.append(remove)
	_undo = UI.action(self,Rect2(1165,118,94,34),"撤销",false,16)
	_undo.pressed.connect(undo)
	_undo.tooltip_text = "撤销上一步  Ctrl + Z"
	_status = UI.label(self,Rect2(812,115,335,40),"",16,F.MUTED)
	_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_effect = UI.label(self,Rect2(805,559,568,81),"",17,F.MUTED)
	_effect.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_effect.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	UI.put(self,_info,Rect2(637,475,735,153))
	for i in FAMILIES.size():
		var family: String = FAMILIES[i]
		var b := UI.button(self,Rect2(48+99*i,669,96,36))
		b.draw.connect(_draw_filter.bind(b,i))
		b.pressed.connect(_filter.bind(family))
		_filters.append(b)
	var kinds := ["*"] + SPELLS.ORIGINS.keys()
	for i in kinds.size():
		var kind: String = kinds[i]
		var b := UI.button(self,Rect2(48+99*i,712,96,36))
		b.name = "PotionFilter%d" % i
		b.draw.connect(_draw_potion_filter.bind(b,kind))
		b.pressed.connect(_filter_potion.bind(kind))
		b.tooltip_text = "全部药剂" if i==0 else ("不加药剂" if i==1 else SPELLS.ORIGINS[kind]+"药剂")
		_potion_filters.append(b)
	UI.put(self,_scroll,Rect2(48,165,509,492))
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.follow_focus = true
	_scroll.add_child(_grid)
	_grid.columns = 5
	_grid.add_theme_constant_override("h_separation",5)
	_grid.add_theme_constant_override("v_separation",6)
	_ghost.mouse_filter = MOUSE_FILTER_IGNORE
	_ghost.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_ghost.z_index = 4
	_ghost.hide()
	UI.put(self,_ghost,Rect2(0,0,110,110))
	_ghost.pivot_offset = _ghost.size*0.5
	get_window().focus_exited.connect(_on_focus_lost)
	visibility_changed.connect(_visibility)


func load_inventory(profile: ProfileStore) -> void:
	set_locked(false)
	_history.clear()
	cancel_edit()
	_block_click = false
	stock = profile.quality_skill_stock() if profile else {}
	draft = profile.quality_loadout() if profile else []
	missing.clear()
	if profile:
		for id in profile.missing_quality_skills():
			missing.append(SKILLS.title(id))
	_names.clear()
	cards.clear()
	for b in _grid.get_children():
		b.free()
	var available: Array = profile.quality_inventory_ids() if profile else []
	for id: String in available:
		if int(stock.get(id,0)) <= 0:
			continue
		# Leave a gap between hit areas. 117 design units map to whole pixels at both 720p and 900p.
		var b := UI.button(_grid,Rect2(0,0,94,117))
		b.custom_minimum_size = Vector2(94,117)
		b.name = id
		b.draw.connect(_draw_card.bind(b,id))
		b.pressed.connect(_choose_card.bind(id))
		b.gui_input.connect(_press.bind(-1,id))
		b.tooltip_text = _tooltip(id)
		cards[id] = b
	# 共用一个药架。凑不满五种库存时，收短药架并隐藏共鸣区。
	var distinct := []
	for id: String in cards:
		if not SKILLS.in_roster(distinct,id):
			distinct.append(id)
			if distinct.size()==LIMIT: break
	_capacity = clampi(distinct.size(),1,LIMIT)
	var full := _capacity == LIMIT
	skill_list.size.x = 150 * _capacity
	skill_list.position.x = 1008.0 - skill_list.size.x*0.5
	_info.visible = full
	_effect.visible = full
	for i in slots.size():
		slots[i].visible = i < _capacity and not cards.is_empty()
	_potion = "*"
	_filter("")
	_sync()


func _tooltip(id: String) -> String:
	if not _names.has(id):
		_names[id] = "%s　库存 %d\n%s\n%s" % [SKILLS.title(id),stock.get(id,0),SPELLS.origin(id),SKILLS.definition(id).get("description","")]
	return _names[id]


func _filter_potion(kind: String) -> void:
	if _locked: return
	_potion = kind
	_filter(_family)


func _filter(family: String) -> void:
	if _locked: return
	_family = family
	_scroll.scroll_vertical = 0
	for id in cards:
		cards[id].visible = (family.is_empty() or SKILLS.family(id) == family) and (_potion == "*" or SKILLS.potion(id) == _potion)
	for b: Button in _filters + _potion_filters:
		b.visible = cards.size() > 6
		b.queue_redraw()
	queue_redraw()


func focus_first() -> void:
	for b: Button in cards.values():
		if b.visible:
			b.grab_focus()
			return
	if slots[0].visible: slots[0].grab_focus()


func set_locked(value: bool) -> void:
	_locked = value
	if value:
		cancel_edit()
	for b: Button in slots + _filters + _potion_filters + cards.values():
		b.disabled = value
	for b in _unload: b.hide()
	_undo.disabled = value or _history.is_empty()


func editing() -> bool:
	return not _armed.is_empty() or _dragging


func _choose_card(id: String) -> void:
	if _locked or _block_click or not cards.has(id): return
	if id in draft:
		cancel_edit()
		slots[draft.find(id)].grab_focus()
		return
	if SKILLS.in_roster(draft,id):
		# A new name or palette can replace its source, never fill two slots.
		for i in draft.size():
			if SKILLS.in_roster([draft[i]],id):
				var swapped := draft.duplicate()
				swapped[i] = id
				_commit(swapped)
				_fly(id,i)
				return
	if draft.size() >= LIMIT:
		_arm(id if id != _armed else "")
		return
	var updated := draft.duplicate()
	updated.append(id)
	_commit(updated)
	_fly(id, draft.size()-1)


func _choose_slot(index: int) -> void:
	if _locked or _block_click: return
	if editing():
		_finish(index)
	elif index < draft.size():
		_arm(draft[index])
	else:
		focus_first()


func _arm(id: String) -> void:
	_armed = id
	_target = -1
	_sync()


func _plan(index: int) -> Array:
	if _armed.is_empty() or index < 0 or index >= _capacity: return []
	var source := draft.find(_armed)
	var result := draft.duplicate()
	if source < 0:
		var others := draft.duplicate()
		if index < others.size(): others.remove_at(index)
		if SKILLS.in_roster(others,_armed): return []
	if index >= draft.size():
		if source >= 0:
			if source == draft.size()-1: return []
			result.remove_at(source)
		result.append(_armed)
	elif source < 0:
		result[index] = _armed
	elif source != index:
		result[source] = draft[index]
		result[index] = _armed
	else:
		return []
	return result


func _finish(index: int) -> void:
	var planned := _plan(index)
	if planned.is_empty():
		cancel_edit()
	else:
		_commit(planned)


func _commit(planned: Array) -> void:
	_history.append(draft.duplicate())
	if _history.size() > 48:
		_history.pop_front()
	_apply(planned)


func _apply(ordered: Array) -> void:
	var previous := str(recipe.get("kind",""))
	draft = ordered
	_clear_gesture()
	_sync()
	if previous != recipe.get("kind","") and not recipe.is_empty():
		_pulse = 1.0
		if _pulse_tween: _pulse_tween.kill()
		_pulse_tween = create_tween()
		_pulse_tween.tween_method(_update_pulse,1.0,0.0,0.36)


func _update_pulse(value: float) -> void:
	_pulse = value
	queue_redraw()


func undo() -> void:
	if _locked: return
	if cancel_edit(): return
	if not _history.is_empty():
		_apply(_history.pop_back())


func _remove(index: int) -> void:
	if _locked or index < 0 or index >= draft.size(): return
	var ordered := draft.duplicate()
	ordered.remove_at(index)
	_commit(ordered)


func _clear_gesture() -> void:
	_pressed_id = ""
	_armed = ""
	_target = -1
	_dragging = false
	if _flight: _flight.kill()
	_ghost.hide()


func cancel_edit() -> bool:
	var active := editing() or not _pressed_id.is_empty()
	if active:
		_block_click = true
	_clear_gesture()
	if active:
		_sync()
	return active


func _visibility() -> void:
	if not is_visible_in_tree():
		cancel_edit()
		_block_click = false


func _on_focus_lost() -> void:
	if is_visible_in_tree(): cancel_edit()


func _press(event: InputEvent,index: int,id: String) -> void:
	if _locked or not event is InputEventMouseButton or not event.pressed: return
	if event.button_index == MOUSE_BUTTON_RIGHT:
		if not cancel_edit(): _remove(index)
		accept_event()
	elif event.button_index == MOUSE_BUTTON_LEFT:
		_block_click = false
		var source: Control = cards[id] if index < 0 else slots[index]
		_origin = get_global_transform_with_canvas().affine_inverse() * (source.get_global_transform_with_canvas() * event.position)
		_pressed_id = id if index < 0 else (str(draft[index]) if index < draft.size() else "")


func _input(event: InputEvent) -> void:
	if not is_visible_in_tree() or _locked: return
	if event is InputEventKey and event.pressed:
		_block_click = false
		if event.ctrl_pressed and event.keycode == KEY_Z:
			undo()
			get_viewport().set_input_as_handled()
		return
	if _pressed_id.is_empty(): return
	if event is InputEventMouseMotion:
		var pos: Vector2 = get_global_transform_with_canvas().affine_inverse() * event.position
		if not _dragging and pos.distance_to(_origin) >= DRAG_DISTANCE:
			if _flight: _flight.kill()
			_dragging = true
			_arm(_pressed_id)
			_ghost.texture = SPELLS.flask(_armed)
			_ghost.rotation = -0.12
			_ghost.scale = Vector2.ONE
			_ghost.modulate.a = 0.95
			_ghost.show()
		if _dragging:
			_ghost.position = pos - Vector2(55,72)
			_target_slot(_slot_at(pos))
	elif event is InputEventMouseButton and not event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		_pressed_id = ""
		if _dragging:
			# Leave button-up to Godot so the original BaseButton releases its capture.
			_block_click = true
			_finish(_slot_at(get_global_transform_with_canvas().affine_inverse() * event.position))


func _slot_at(pos: Vector2) -> int:
	for i in _capacity:
		if slots[i].get_rect().has_point(pos-skill_list.position):
			return i
	return -1


func _hover_slot(index: int) -> void:
	if not _dragging:
		_target_slot(index)
	_refresh_unload.call_deferred()


func _refresh_unload() -> void:
	if not is_inside_tree(): return
	var hovered := get_viewport().gui_get_hovered_control()
	for i in _unload.size():
		var over := hovered == slots[i] or hovered == _unload[i]
		_unload[i].visible = over and not _locked and not editing() and i < draft.size()


func _target_slot(index: int) -> void:
	if editing() and _target != index:
		_target = index
		_preview()
	queue_redraw()


func play_arrival(id:String) -> void:
	if not cards.has(id) or not draft.has(id): return
	var idx := draft.find(id)
	var low := preload("res://scripts/settings/graphics.gd").workshop_low_flash(get_node_or_null("/root/GameSettings"))
	if not low:
		_fly(id,idx)
	var slot:Button = slots[idx]
	slot.create_tween().tween_property(slot,"modulate",Color.WHITE,0.7).from(Color("b8ffe8"))

func _fly(id: String, index: int) -> void:
	var b: Button = cards[id]
	var start := get_global_transform().affine_inverse()*b.get_global_rect().get_center()
	if not _scroll.get_rect().has_point(start): return
	_ghost.position = start - _ghost.pivot_offset
	_ghost.scale = Vector2.ONE*0.5
	_ghost.texture = SPELLS.flask(id)
	_ghost.modulate.a = 0.9
	_ghost.rotation = 0.0
	_ghost.show()
	_flight = create_tween().set_parallel()
	_flight.tween_property(_ghost,"position",_center(index)-_ghost.pivot_offset,0.18).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_flight.tween_property(_ghost,"scale",Vector2.ONE,0.17)
	_flight.tween_property(_ghost,"modulate:a",0.0,0.09).set_delay(0.1)
	_flight.chain().tween_callback(_ghost.hide)


func _sync() -> void:
	_refresh_unload()
	for i in slots.size():
		slots[i].tooltip_text = "点击左侧库存即可添加" if i >= draft.size() else _tooltip(draft[i]) + ("\n第五格可在局内使用催化液替换。" if i == 4 else "") + "\n左键换位　右键卸下"
	for b in cards.values(): b.queue_redraw()
	_undo.disabled = _locked or (_history.is_empty() and not editing())
	_undo.text = "取消" if editing() else "撤销"
	_undo.modulate.a = 0.5 if _undo.disabled else 1.0
	_undo.queue_redraw()
	_preview()
	changed.emit()


func _preview() -> void:
	_candidate = _plan(_target)
	var order := draft if _candidate.is_empty() else _candidate
	recipe = REACTIONS.preview(order)
	var replace := editing() and not draft.has(_armed)
	if not _candidate.is_empty() and _target < draft.size():
		var verb := "用%s替换%s" if replace else "交换%s与%s"
		_status.text = ("松开" if _dragging else "点击") + verb % [SKILLS.title(_armed),SKILLS.title(draft[_target])]
	elif replace:
		_status.text = "选择要换下的一瓶" if draft.size() == LIMIT else "放入空位，或替换原技能"
	elif editing():
		_status.text = "选择另一瓶交换位置"
	else:
		_status.text = ""
	if cards.is_empty():
		_status.text = ""
	if recipe.is_empty():
		_effect.text = "带满五招即可共鸣，未满五招也能出发。" if order else "空手出战，魔法弹可以镶嵌 10 枚符文。"
		_info.tooltip_text = ""
	else:
		_effect.text = recipe.description + "\n" + REACTIONS.role(recipe)
		_info.tooltip_text = "数量最多的属性主导共鸣，同数取靠前者。\n" + REACTIONS.full_text(recipe)
		if not _candidate.is_empty():
			var lead: String = recipe.family
			var tags := PackedStringArray()
			for key in recipe.groups:
				if recipe.groups[key].size() == recipe.groups[lead].size():
					tags.append(SKILLS.FAMILY_NAMES[key])
			if tags.size() > 1:
				_effect.text = "%s各有 %d 招。\n%s在前，%s主导。\n%s" % ["和".join(tags),recipe.groups[lead].size(),SKILLS.title(recipe.groups[lead][0]),SKILLS.FAMILY_NAMES[lead],REACTIONS.role(recipe)]
	queue_redraw()

func _center(i: int) -> Vector2:
	return Vector2(skill_list.position.x+75+150*i,306)


func _draw() -> void:
	UI.rail(self,576)
	UI.section(self,Vector2(47,135),"成品库存",390)
	UI.text(self,Vector2(527,135),"只看持有",16,F.HONEY,HORIZONTAL_ALIGNMENT_RIGHT)
	UI.section(self,Vector2(632,135),destination,513 if _status.text.is_empty() else 178)
	UI.text(self,Vector2(1382,135),"%d / %d" % [draft.size(),LIMIT],20,F.HONEY,HORIZONTAL_ALIGNMENT_RIGHT)
	var order := draft if _candidate.is_empty() else _candidate
	for i in _capacity:
		if i > 0:
			UI.rule(self,_center(i-1)+Vector2(53,0),_center(i)-Vector2(53,0))
		_draw_slot(i,order)
	UI.rule(self,Vector2(638,466),Vector2(1376,466))
	_draw_reaction(order)
	if cards.is_empty():
		UI.text(self,Vector2(300,390),"暂无成药，可直接出发或回工房炼制。",18,F.MUTED)
	elif not cards.values().any(func(b): return b.visible):
		UI.text(self,Vector2(300,390),"没有符合筛选条件的技能",18,F.MUTED)


func _draw_slot(i: int, order: Array) -> void:
	var center := _center(i)
	var place := i == _target and not _candidate.is_empty()
	var hot := slots[i].is_hovered() or (not _armed.is_empty() and draft.find(_armed) == i)
	UI.text(self,center-Vector2(0,92),str(i+1),17,F.BRASS)
	if i >= order.size():
		UI.ring(self,center,52,F.HONEY if hot else F.EDGE,hot)
		UI.text(self,center,"＋",26,F.GOLD if hot else F.BRASS)
		UI.text(self,center+Vector2(0,92),"空位",18,F.MUTED)
		return
	var id: String = order[i]
	var alpha := 1.0
	if _dragging and id == _armed:
		alpha = 0.18
	elif editing() and not place and (draft.find(_armed) == i):
		alpha = 0.6
	var c: Color = COLORS[FAMILIES.find(SKILLS.family(id))]
	var bright := place or hot
	UI.ring(self,center,52,F.HONEY if bright else Color(c,0.76),true)
	preload("res://ui/combat/apothecary_light.gd").halo(self,center,70,Color(c,0.42 if bright else 0.25))
	var size_px := 100.0 if bright else 94.0
	draw_texture_rect(SPELLS.flask(id),Rect2(center-Vector2.ONE*size_px*0.5,Vector2.ONE*size_px),false,Color(1,1,1,alpha))
	UI.text(self,center+Vector2(0,92),SKILLS.title(id),19,F.HONEY if bright else F.PAPER)
	UI.text(self,center+Vector2(0,126),SKILLS.FAMILY_NAMES[SKILLS.family(id)],16,c)


func _draw_reaction(order:Array) -> void:
	var origin := Vector2(716,550)
	var title := "魔法弹" if order.is_empty() else "炼金共鸣"
	UI.ring(self,origin,54,F.BRASS,true)
	if order.is_empty():
		draw_texture_rect(preload("res://art/hd2d/runes/bolt.png"),Rect2(origin-Vector2(38,38),Vector2(76,76)),false)
	else:
		BOTTLE.paint(self,origin,1.25+_pulse*0.09,recipe,1.0,false,_pulse,0.0,true,false)
	if not recipe.is_empty():
		title = recipe.label
		var x := 1354
		for i in range(4,0,-1):
			var count: int = recipe.groups.get(FAMILIES[i],[]).size()
			if not count: continue
			UI.text(self,Vector2(x,531),"%s %d" % [SKILLS.FAMILY_NAMES[FAMILIES[i]],count],16,COLORS[i],HORIZONTAL_ALIGNMENT_RIGHT)
			x -= 83
	UI.text(self,Vector2(805,530),title,24,F.HONEY,HORIZONTAL_ALIGNMENT_LEFT)
	if not _effect.visible:
		UI.text(self,Vector2(805,575),"空手出战，魔法弹可以镶嵌 10 枚符文。" if order.is_empty() else "已装入 %d 招，未满五招也能出发。"%order.size(),18,F.PAPER,HORIZONTAL_ALIGNMENT_LEFT)


func _draw_filter(b: Button, index: int) -> void:
	var active: bool = _family == FAMILIES[index]
	if active or b.is_hovered():
		UI.highlight(b,Rect2(Vector2.ONE,b.size-Vector2(2,2)),active)
	if index:
		F.diamond(b,Vector2(19,18),5,COLORS[index])
	var name_text: String = SKILLS.FAMILY_NAMES[FAMILIES[index]] if index else "全部属性"
	UI.text(b,Vector2(54 if index else 48,18),name_text,16,F.HONEY if active else F.PAPER)


func _draw_potion_filter(b: Button, kind: String) -> void:
	var active := _potion == kind
	if active or b.is_hovered():
		UI.highlight(b,Rect2(Vector2.ONE,b.size-Vector2(2,2)),active)
	if kind != "*":
		b.draw_texture_rect(SPELLS.badge(kind),Rect2(10,8,20,20),false)
	UI.text(b,Vector2(48 if kind=="*" else 56,18),"全部药剂" if kind=="*" else SPELLS.ORIGINS[kind],16,F.HONEY if active else F.PAPER)


func _draw_card(b: Button, id: String) -> void:
	var equipped := id in draft
	var hot := b.is_hovered() or _armed == id
	var c := F.HONEY if hot else (Color("8bf7e3") if equipped else Color("856c51"))
	var center := Vector2(47,45)
	UI.ring(b,center,35,c,hot or equipped)
	if hot or equipped:
		preload("res://ui/combat/apothecary_light.gd").halo(b,center,39,Color(c,0.25))
	var width := 65 if hot else 60
	b.draw_texture_rect(SPELLS.flask(id),Rect2(center-Vector2.ONE*width*0.5,Vector2.ONE*width),false)
	var units: int = stock[id]
	UI.plate(b,Rect2(50,59,41,21),Color("201923"),Color("15111a"),c,4)
	UI.text(b,Vector2(70,69),"999+" if units>999 else str(units),14,F.PAPER)
	UI.text(b,Vector2(47,101),SKILLS.title(id),15 if SKILLS.title(id).length()>5 else 16,c if hot or equipped else F.PAPER)
	if equipped:
		b.draw_circle(Vector2(21,22),9,c,true,-1,true)
		b.draw_polyline(PackedVector2Array([Vector2(16,22),Vector2(20,26),Vector2(26,19)]),F.DEEP,1.6,true)

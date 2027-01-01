extends CanvasLayer
## The inventory owns the queue, instances, slots and receipts. This layer only
## owns the current gesture, the preview and the time before the next reveal.
signal closed

const BINDINGS := preload("res://scripts/settings/controls.gd")
const RUNES := preload("res://scripts/skills/quality_runes.gd")
const VIEW := preload("res://ui/combat/rune_draft_view.gd")
const TIERS := ["","Ⅰ","Ⅱ","Ⅲ"]
const PAGE := 10
const DRAG_THRESHOLD := 6.0
const REVEAL_TIME := 1.04

var runes: RUNES
var root_control: ColorRect
var column: VIEW
var mode := "reward"
var actor_level := 0
var offer_id := ""
var revision := -1
var cards: Array = []
var selected := ""
var select_host := {}
var moving := ""
var replace_host := ""
var preferred := ""
var talent_action := ""
var refine_uid := ""
var reforge_pair: Array = []
var reserve: Array = []
var page := 0

var hover := {}
var held := {}
var dragging := false
var press_point := Vector2.ZERO
var pointer := Vector2.ZERO
var trail := PackedVector2Array()
var clock := 0.0
var age := 0.0
var focus_age := 0.0
var notice := ""
var notice_time := 0.0
var hit := {}
var finishing := false
var _focus_key := ""
var _actions := {}
var _before_drag := ""

func _ready() -> void:
	layer = 125
	process_mode = Node.PROCESS_MODE_ALWAYS
	root_control = ColorRect.new()
	root_control.name = "PauseVeil"
	preload("res://scripts/hd2d/folio.gd").veil(root_control)
	add_child(root_control)
	root_control.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	column = VIEW.new()
	column.name = "RuneDraft"
	column.panel = self
	root_control.add_child(column)
	root_control.resized.connect(_layout)
	_layout()
	hide()
	set_process(false)

func _layout() -> void:
	column.size = Vector2(1280,720)
	column.scale = Vector2.ONE * minf(root_control.size.x/1280.0,root_control.size.y/720.0)
	column.position = (root_control.size-column.size*column.scale)*0.5

func open_for(value: RUNES, preferred_host := "", current_level := 0) -> bool:
	if value == null:
		return false
	runes = value
	actor_level = current_level
	preferred = preferred_host if preferred_host in runes.hosts else runes.borrowed_owner if preferred_host == runes.borrowed_skill else ""
	page = 0
	clock = 0.0
	show()
	set_process(true)
	_layout()
	_switch("reward" if runes.has_pending() else "build")
	return true

func close() -> void:
	if visible:
		hide()
		set_process(false)
		_cancel_gesture()
		closed.emit()

func _switch(tab: String) -> void:
	mode = tab
	cards.clear()
	offer_id = ""
	revision = -1
	age = 0.0
	hit.clear()
	finishing = false
	_cancel_gesture()
	hover = {}
	_clear_choice()
	reforge_pair = runes.reforge_inputs.duplicate()
	if mode == "reward" and runes.has_pending():
		cards = runes.current_offers()
		offer_id = runes.queue[0].id
		revision = runes.offer_revision()
	elif mode == "build" and reforge_pair.size() == 2:
		cards = runes.preview_reforge(reforge_pair[0],reforge_pair[1])
		if cards.is_empty():
			runes.cancel_reforge()
			reforge_pair.clear()
			_message("没有可重铸的符文，材料已保留")
		else:
			talent_action = "forge"
	_rebuild()

func _process(delta: float) -> void:
	if not visible:
		return
	clock += delta
	age += delta
	focus_age += delta
	notice_time -= delta
	if not hit.is_empty():
		hit.time += delta
		if finishing and hit.time >= REVEAL_TIME:
			if runes.has_pending() and not runes.is_early_choice(actor_level):
				_switch("reward")
			else:
				close()
			return
		if hit.time > 1.3:
			hit.clear()
	if dragging:
		_push_trail()
	column.queue_redraw()

func _rebuild() -> void:
	reserve = runes.reserve_ids() if mode == "build" else []
	page = clampi(page,0,maxi(0,ceili(reserve.size()/float(PAGE))-1))
	_focus_key = ""
	_actions.clear()
	_update_focus()
	column.rebuild()
	column.queue_redraw()

func _clear_choice() -> void:
	selected = ""
	select_host = {}
	moving = ""
	replace_host = ""
	talent_action = ""
	refine_uid = ""
	notice_time = 0.0
	_focus_key = ""

func _name(uid: String) -> String:
	if not runes.instances.has(uid):
		return ""
	var item: Dictionary = runes.instances[uid]
	return str(runes.NAMES[item.rune])+" "+TIERS[item.level]

func owner_of(uid: String) -> String:
	if not uid.is_empty():
		for host in runes.hosts:
			if uid in runes.slots[host]:
				return host
	return ""

func preview_uid(active := "") -> String:
	var uid := str(hover.get("uid",""))
	if runes.instances.has(uid):
		return uid
	if not moving.is_empty():
		return moving
	for slot in runes.slots.get(preferred if active.is_empty() else active,[]):
		if runes.instances.has(slot):
			return slot
	return ""

func focus_rune() -> String:
	if not selected.is_empty():
		return selected
	if hover.get("kind") == "card":
		return hover.rune
	return ""

func _update_focus() -> void:
	var rune := focus_rune()
	if rune == _focus_key:
		return
	_focus_key = rune
	focus_age = 0.0
	_actions.clear()
	if mode == "reward" and not rune.is_empty() and not finishing:
		for action in runes.reward_actions(rune):
			if not _actions.has(action.host):
				_actions[action.host] = action

func target_for(host: String) -> Dictionary:
	return _actions.get(host,{})

func can_move_to(host: String) -> bool:
	if host not in runes.hosts or not runes.instances.has(moving) or moving in runes.reforge_inputs:
		return false
	var rune: String = runes.instances[moving].rune
	if not runes.supports(host,rune):
		return false
	for uid in runes.slots[host]:
		if not uid.is_empty() and uid != moving and runes.instances[uid].rune == rune:
			return false
	return true

func _catalyst_note(host: String, rune: String) -> String:
	if runes.borrowed_skill.is_empty() or runes.borrowed_owner != host:
		return ""
	return " · %s借用" % runes.host_name(runes.borrowed_skill) if runes.supports(runes.borrowed_skill,rune) else " · 催化期间休眠"

func _message(s: String, duration := 1.6) -> void:
	notice = s
	notice_time = duration

func _current() -> bool:
	return runes.has_pending() and runes.queue[0].id == offer_id and revision == runes.offer_revision()

func _resync() -> void:
	if runes.has_pending():
		_switch("reward")
	else:
		close()

func _select(rune: String) -> void:
	if finishing or (not rune.is_empty() and rune not in cards):
		return
	_clear_choice()
	selected = rune
	if not selected.is_empty():
		var actions := runes.reward_actions(selected)
		if actions.size()==1 and actions[0].kind!="swap":
			select_host = actions[0].duplicate()
	_rebuild()

func _target(action: Dictionary) -> void:
	select_host = action.duplicate()

func _confirm() -> void:
	if finishing or select_host.is_empty() or selected.is_empty():
		return
	var a := select_host
	var old_area:int=runes.rank(a.host,selected) if selected=="area_up" else 0
	if not _current() or not runes.claim(offer_id,selected,a.host,a.slot,a.old,revision):
		_resync()
		return
	if selected=="area_up" and not str(a.host).is_empty() and is_inside_tree():
		var scene=get_parent()
		if scene and scene.has_method("show_area_gain"):
			scene.show_area_gain(a.host,old_area)
	var what := "升级" if a.kind=="upgrade" else "镶嵌"
	var extra := " · 旧符文已移至备用区" if a.kind=="swap" else _catalyst_note(a.host,selected)
	if a.level == 3:
		extra += " · 已满级，本局不再抽到"
	_finish("%s · %s%s %s%s" % [runes.host_name(a.host),what,runes.NAMES[selected],TIERS[a.level],extra],a.host,a.slot,selected,a.kind=="upgrade")

func _install(host: String, slot: int) -> void:
	if selected.is_empty():
		_message("先选择一枚符文石")
		return
	var action := target_for(host)
	if action.is_empty():
		_message(runes.host_name(host)+"无法镶嵌这枚符文")
		return
	if action.kind == "swap":
		if replace_host != host or slot < 0:
			replace_host = host
			_rebuild()
			return
		for option in runes.reward_actions(selected):
			if option.host == host and option.slot == slot and option.kind == "swap":
				_target(option)
				_confirm()
				return
		return
	# Aiming at an empty hole honours that choice. A same-name award always upgrades in place.
	if action.kind == "equip" and slot >= 0:
		if runes.slots[host][slot] != "":
			_message("这个孔位已有符文，请选空孔或点击药瓶自动装入")
			return
		action = action.duplicate()
		action.slot = slot
	_target(action)
	_confirm()

func _skip_empty() -> void:
	if finishing or mode != "reward" or not cards.is_empty() or not talent_action.is_empty():
		return
	# A restored queue can change while an old button is still held.
	if not runes.current_offers().is_empty() or not _current() or not runes.decline(offer_id):
		_resync()
		return
	if runes.has_pending() and not runes.is_early_choice(actor_level):
		_switch("reward")
	else:
		close()

func _finish(message: String, host: String, index: int, rune: String, upgraded := false) -> void:
	var origin := column.reward_origin(rune)
	var from_drag := dragging
	finishing = true
	_clear_choice()
	hover = {}
	_cancel_gesture()
	_rebuild()
	_impact(message,host,index,rune,upgraded)
	hit.origin = pointer if from_drag else origin
	hit.from_drag = from_drag
	if runes.introductory and host!="" and is_instance_valid(runes.field.trial_battle):
		runes.field.save.set_value("trial","rune_used",true)
		var action_level: int = runes.instances[runes.slots[host][index]].level
		var description := column.value_text(rune,action_level)
		runes.field.trial_battle.show_step("applied",runes.host_name(host)+" · "+runes.NAMES[rune]+"生效",description+"  点底栏可改装。")

func _impact(message: String, host: String, index: int, rune: String, upgraded := false, uid := "") -> void:
	if uid in reserve:
		page = floori(reserve.find(uid)/float(PAGE))
		column.rebuild()
	hit = {"host":host,"slot":index,"time":0.0,"upgrade":upgraded,"rune":rune,"uid":uid}
	_message(message,1.35)

func _has_bonus_card() -> bool:
	return _current() and (not str(runes.queue[0].fixed).is_empty() or not str(runes.queue[0].furnace).is_empty())

func _refresh(key: String, rev: int) -> void:
	if not _current() or offer_id != key or revision != rev or not runes.can_refresh():
		return
	if _has_bonus_card():
		_clear_choice()
		talent_action = "refresh"
		_rebuild()
	else:
		_commit_refresh()

func _commit_refresh() -> void:
	if runes.refresh(offer_id,revision):
		_switch("reward")
	else:
		_resync()

func _ask_seal(rune: String) -> void:
	if _current() and runes.can_seal(offer_id,rune):
		_select(rune)
		talent_action = "seal"
		_rebuild()

func _refine() -> void:
	if _current() and runes.refine(offer_id,refine_uid):
		var host := owner_of(refine_uid)
		var rune: String = runes.instances[refine_uid].rune
		_finish("%s · %s Ⅰ → Ⅱ" % [runes.host_name(host),runes.NAMES[rune]],host,runes.slots[host].find(refine_uid),rune,true)
	else:
		_resync()

func _confirm_special() -> void:
	match talent_action:
		"refresh":
			_commit_refresh()
		"seal":
			if runes.seal(offer_id,selected,revision):
				_switch("reward")
			else:
				_resync()
		"refine":
			if not refine_uid.is_empty():
				_refine()

func _move(uid: String, host: String, slot: int) -> void:
	if not runes.instances.has(uid):
		return
	var rune: String = runes.instances[uid].rune
	if not host.is_empty():
		if not can_move_to(host):
			_message("目标技能不兼容，或已有同名符文")
			return
		if slot < 0:
			slot = runes.slots[host].find("")
			if slot < 0:
				if owner_of(uid) == host:
					_message("这枚符文已装在这里，可点击孔位调整位置")
					return
				replace_host = host
				_message("点选要替换的孔位，旧符文将移至备用区")
				_rebuild()
				return
		if runes.slots[host][slot] == uid:
			moving = ""
			replace_host = ""
			_rebuild()
			return
	var name_before := _name(uid)
	if runes.relocate(uid,host,slot):
		moving = ""
		replace_host = ""
		preferred = host
		hover = {}
		_rebuild()
		_impact(name_before+(" 已卸下" if host.is_empty() else " → "+runes.host_name(host)),host,slot,rune,false,uid if host.is_empty() else "")
	else:
		_message("这枚符文无法移到这里")

func _build_pick(uid: String) -> void:
	if uid in runes.reforge_inputs:
		_message("该材料正用于重铸，取消重铸后可移动")
		return
	if not runes.instances.has(uid):
		return
	moving = "" if moving == uid else uid
	replace_host = ""
	_rebuild()

func _material(uid: String) -> void:
	if not runes.reforge_material(uid):
		_message("请选择备用区中的Ⅰ级符文")
	elif uid in reforge_pair:
		reforge_pair.erase(uid)
	elif reforge_pair.size() < 2:
		reforge_pair.append(uid)
	_rebuild()

func _preview_forge() -> void:
	if reforge_pair.size() == 2:
		cards = runes.preview_reforge(reforge_pair[0],reforge_pair[1])
		if not cards.is_empty():
			talent_action = "forge"
			age = 0.0
			hover = {}
			_rebuild()
		else:
			_message("没有可重铸的符文，材料不会消耗")

func _forge(rune: String) -> void:
	if runes.confirm_reforge(rune):
		var uid: String = runes.receipts["talent:reforge"].uid
		_switch("build")
		_impact("重铸成功 · "+_name(uid)+" 已收入备用区","",-1,rune,true,uid)
	else:
		_message("材料或目标已改变，请重新选择")

func _cancel_choice() -> void:
	_cancel_gesture()
	if not talent_action.is_empty():
		if talent_action in ["forge","materials"]:
			runes.cancel_reforge()
			_switch("build")
		else:
			_select("")
	elif not replace_host.is_empty():
		replace_host = ""
		_rebuild()
	elif not moving.is_empty() or not selected.is_empty():
		_select("")
	elif mode == "build" or runes.is_early_choice(actor_level):
		close()
	elif cards.is_empty():
		_skip_empty()
	else:
		_message("选择一枚符文，再点击亮起的药瓶或孔位")

func activate(zone: Dictionary) -> void:
	if finishing or zone.is_empty() or not visible:
		return
	if mode == "reward" and not _current():
		_resync()
		return
	if mode != "build" and zone.kind in ["stored","reserve","prev","next","materials","preview","forge"]:
		return
	var uid := str(zone.get("uid",""))
	match zone.kind:
		"card":
			if talent_action == "forge":
				selected = zone.rune
				_rebuild()
			else:
				_select(zone.rune)
		"host","hole":
			if talent_action == "refine":
				if uid != "" and runes.instances[uid].level == 1:
					refine_uid = uid
					_rebuild()
			elif mode == "reward":
				_install(zone.host,zone.get("slot",-1))
			elif moving.is_empty():
				if uid.is_empty():
					preferred = zone.host
					_rebuild()
					_message("点击或拖动符文，可在亮起的技能之间移装")
				else:
					_build_pick(uid)
			else:
				_move(moving,zone.host,zone.get("slot",-1))
		"stored":
			if talent_action == "materials":
				_material(uid)
			elif moving != "" and not owner_of(moving).is_empty() and dragging:
				_move(moving,"",-1)
			else:
				_build_pick(uid)
		"reserve":
			if moving != "" and not owner_of(moving).is_empty():
				_move(moving,"",-1)
		"prev","next":
			page += -1 if zone.kind == "prev" else 1
			hover = {}
			_rebuild()
		"refresh":
			_refresh(offer_id,revision)
		"decline":
			_skip_empty()
		"refine","materials":
			_clear_choice()
			talent_action = zone.kind
			_rebuild()
		"seal":
			_ask_seal(selected)
		"confirm":
			_confirm_special()
		"preview":
			_preview_forge()
		"forge":
			_forge(selected)
		"cancel":
			_cancel_choice()
		"close":
			if mode == "build" or runes.is_early_choice(actor_level):
				close()

func _cancel_gesture() -> void:
	held = {}
	dragging = false
	trail.clear()

func _push_trail() -> void:
	trail.append(pointer)
	if trail.size()>12:
		trail.remove_at(0)

func _track(point: Vector2) -> void:
	if not select_host.is_empty() and point.distance_squared_to(pointer)>1.0:
		select_host = {}
	pointer = point
	hover = column.hit_at(pointer)
	if not held.is_empty() and not dragging and point.distance_to(press_point) >= DRAG_THRESHOLD and talent_action == "":
		var from := held
		if from.kind == "card":
			_before_drag = selected
			_select(from.rune)
			dragging = true
		elif mode == "build" and from.kind in ["stored","hole"] and not str(from.get("uid","")).is_empty():
			_before_drag = moving
			moving = from.uid
			dragging = true
			_rebuild()
		if dragging:
			trail.append(press_point)
	if dragging:
		_push_trail()
	_update_focus()

func _release_pointer() -> void:
	var dest := hover
	if dragging:
		if dest.get("kind","") in ["host","hole"] or (mode == "build" and dest.get("kind","") in ["reserve","stored"]):
			if mode == "reward" and dest.get("kind") in ["host","hole"] and target_for(dest.host).is_empty():
				_select(_before_drag)
				_message("该技能不适配，符文未领取")
			elif mode == "build" and dest.get("kind") in ["host","hole"] and not can_move_to(dest.host):
				moving = _before_drag
				_rebuild()
				_message("该技能不适配或已有同名符文")
			elif mode == "build" and dest.get("kind") in ["reserve","stored"] and owner_of(moving).is_empty():
				moving = _before_drag
				_rebuild()
			else:
				activate(dest)
		elif mode == "reward":
			_select(_before_drag)
		else:
			moving = _before_drag
			_rebuild()
	elif not held.is_empty() and held == dest and not dest.get("disabled",false):
		activate(dest)
	_cancel_gesture()

func _keyboard(event: InputEventKey) -> void:
	if event.keycode == KEY_ESCAPE:
		_cancel_choice()
		return
	if column.edit:
		column.editor_key(event)
		return
	if mode != "reward" or not talent_action.is_empty():
		return
	if cards.is_empty():
		if event.keycode in [KEY_ENTER,KEY_KP_ENTER]:
			_skip_empty()
		return
	for i in cards.size():
		if BINDINGS.pressed(event, "rune_%d" % (i+1)):
			_select(cards[i])
			return
	if selected.is_empty():
		return
	if event.keycode in [KEY_LEFT,KEY_UP,KEY_RIGHT,KEY_DOWN]:
		var choices := runes.reward_actions(selected)
		if not choices.is_empty():
			var step := -1 if event.keycode in [KEY_LEFT,KEY_UP] else 1
			var index := choices.find(select_host)
			_target(choices[posmod(index+step if index>=0 else (0 if step==1 else -1),choices.size())])
	elif event.keycode in [KEY_ENTER,KEY_KP_ENTER]:
		_confirm()

func _input(event: InputEvent) -> void:
	if not visible:
		return
	if event is InputEventKey:
		get_viewport().set_input_as_handled()
		if event.pressed and not event.echo and not finishing:
			if event.keycode == KEY_ESCAPE or held.is_empty():
				_keyboard(event)
		return
	if not event is InputEventMouse:
		return
	var point: Vector2 = column.get_global_transform_with_canvas().affine_inverse() * event.position
	if event is InputEventMouseButton:
		get_viewport().set_input_as_handled()
	if finishing:
		return
	_track(point)
	if event is InputEventMouseButton:
		match event.button_index:
			MOUSE_BUTTON_RIGHT:
				if event.pressed:
					if mode == "build" and talent_action == "" and not dragging and hover.get("kind") == "hole" and hover.get("uid","") != "":
						_cancel_gesture()
						_move(hover.uid,"",-1)
					else:
						_cancel_choice()
			MOUSE_BUTTON_LEFT:
				if event.pressed:
					held = hover if not hover.get("disabled",false) else {}
					press_point = point
				else:
					_release_pointer()
			MOUSE_BUTTON_WHEEL_UP,MOUSE_BUTTON_WHEEL_DOWN:
				if event.pressed and mode == "build" and talent_action in ["","materials"] and reserve.size()>PAGE and column.reserve_contains(point) and not dragging:
					activate({"kind":"prev" if event.button_index==MOUSE_BUTTON_WHEEL_UP else "next"})

func _notification(what: int) -> void:
	if what in [NOTIFICATION_WM_MOUSE_EXIT,NOTIFICATION_APPLICATION_FOCUS_OUT] and visible:
		hover = {}
		_update_focus()
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT and not held.is_empty():
		_cancel_gesture()

extends Control

## Only the campaign connects these signals. Practice retains inspect-only hover.
signal edit_requested(host: String)
signal reaction_requested

const SPELLS := preload("res://scripts/hd2d/spell_icons.gd")
const SKILLS := preload("res://scripts/skills/quality_skill_catalog.gd")
const CAPTION := preload("res://scripts/hd2d/skill_caption.gd")
const RUNES := preload("res://scripts/skills/quality_rune_catalog.gd")
const RUNE_TEXT := preload("res://ui/combat/rune_text.gd")
const LIGHT := preload("res://ui/combat/apothecary_light.gd")
const FLASK := preload("res://ui/combat/resonance_flask.gd")
const VIAL := preload("res://ui/combat/apothecary_vial.gd")
const STREAM := preload("res://ui/combat/resonance_stream.gdshader")
const TRACE := preload("res://art/vfx/eleven/sheets/star_trace.png")
const STEP := 57.0
const ORB := 5
const BOLT := 6
const SOCKETS := RUNES.SOCKET_COUNT
const SOCKET_CENTER := (SOCKETS-1)*.5
const SOCKET_STEP := 36.0
const ROW_Y := 250.0
const GOLD := Color("#ffdfa0")
const INK := Color("#f8eaca")
const DARK := Color("#28160f")
const BRASS := Color("#c29e60")
const AQUA := Color("#92f5e6")
const MUTED := Color("#ddcdbb")

var hovered_slot := -1
var hovered_rune := -1
var _over_target := false
var _editing_available := false
var _reaction_available := false
var tip := PanelContainer.new()
var tip_title := Label.new()
var tip_body := RichTextLabel.new()
var _icon := TextureRect.new()
var _status := Label.new()
var _detail := Label.new()
var _count := Label.new()
var _dots := Control.new()
var _effect := Label.new()
var _value := Label.new()
var _stats := BoxContainer.new()
var _link := VBoxContainer.new()
var _first_mark := TextureRect.new()
var _first_name := Label.new()
var _second_mark := TextureRect.new()
var _second_name := Label.new()
var _link_result := Label.new()
var _tip_content := []
var _world
var _battle
var _ids: Array = []
var _streams: Array[ColorRect] = []
var _bottle_hits: Array[Control] = []
var _rune_hits: Array[Control] = []
var _orb_hit: Control
var _caption_hit: Control
var _bolt_hit: Control
var _magnified_hit: Control
var _pulses := PackedFloat32Array([0,0,0,0,0])
var _cooldowns := PackedFloat32Array([0,0,0,0,0])
var _last_beat := -1
var _warned_beat := -1
var _chime: AudioStreamPlayer
var _flash := 0.0
var _clock := 0.0
var _hover_age := 0.0
var _charge := 0.0
var _recipe := {}
var _first_x := 0.0
var _orb_x := 0.0
var _window := false
var _pair:Dictionary={}
var _flask_layers: Array[Control] = []
var _shell_family := ""
var _shell_shape := ""

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	for i in ORB:
		var flow := ColorRect.new()
		flow.name = "Stream%d" % i
		flow.show_behind_parent = true
		flow.mouse_filter = Control.MOUSE_FILTER_IGNORE
		flow.material = ShaderMaterial.new()
		flow.material.shader = STREAM
		flow.material.set_shader_parameter("beam",TRACE)
		flow.material.set_shader_parameter("lane",float(i))
		flow.hide()
		add_child(flow)
		_streams.append(flow)
		_bottle_hits.append(_hit("BottleHit%d"%i, i, -1))
		for j in SOCKETS:
			_rune_hits.append(_hit("RuneHit%d_%d"%[i,j], i, j))
	_orb_hit = _hit("OrbHit", ORB, -1)
	_caption_hit = _hit("CaptionHit", ORB, -1)
	_bolt_hit = _hit("BoltHit", BOLT, -1)
	_magnified_hit = _hit("MagnifiedHit", -1, -1)
	_create_tip()
	visibility_changed.connect(_on_visibility)
	_layout()

func _hit(id: String, slot: int, rune: int) -> Control:
	var area := Control.new()
	area.name = id
	area.mouse_filter = Control.MOUSE_FILTER_PASS
	if slot >= 0:
		area.mouse_entered.connect(_point.bind(slot,rune))
		area.focus_entered.connect(_point.bind(slot,rune))
		area.focus_exited.connect(_leave_focus.bind(slot,rune),CONNECT_DEFERRED)
	area.gui_input.connect(_on_hit.bind(slot,area))
	area.hide()
	add_child(area)
	return area

func _can_activate(slot: int) -> bool:
	if slot==ORB:
		return _reaction_available
	if not _editing_available:
		return false
	if slot==BOLT:
		return _ids.is_empty() and _battle.runes.ten_bolt_slots
	return slot>=0 and slot<_ids.size() and _ids==_battle.active

func _target(area: Control, slot: int, tab_stop := true) -> void:
	var enabled := _can_activate(slot)
	area.focus_mode = FOCUS_ALL if enabled and tab_stop else FOCUS_NONE
	area.mouse_default_cursor_shape = CURSOR_POINTING_HAND if enabled else CURSOR_ARROW

func _is_hot(slot: int, rune := -1) -> bool:
	return _over_target and hovered_slot==slot and hovered_rune==rune and _can_activate(slot)

func _leave_focus(slot: int, rune: int) -> void:
	if hovered_slot==slot and hovered_rune==rune:
		_point(-1,-1)

func _on_hit(event: InputEvent, slot: int, area: Control) -> void:
	if slot < 0:
		slot = hovered_slot
	if not area.is_visible_in_tree() or not _can_activate(slot) or not is_instance_valid(_world) or _battle!=_world.quality_battle:
		return
	# Space is dodge during combat. Only Enter confirms a keyboard target.
	var clicked: bool = event is InputEventMouseButton and event.button_index==MOUSE_BUTTON_LEFT
	var enter: bool = event is InputEventKey and event.keycode in [KEY_ENTER,KEY_KP_ENTER] and slot==hovered_slot
	if not event.is_pressed() or event.is_echo() or not (clicked or (enter and area.has_focus())):
		return
	area.accept_event()
	if slot == ORB:
		reaction_requested.emit()
	elif slot == BOLT:
		edit_requested.emit("magic_bolt")
	else:
		edit_requested.emit(_ids[slot])

func _place(node: Control, bounds: Rect2) -> void:
	node.position = bounds.position
	node.size = bounds.size

func _layout() -> void:
	# Keep the *visible* group centered. Only the full bottle has a caption.
	var n := _ids.size()
	_first_x = 330.0 - (STEP * (n-1) + 77.0) * 0.5 - (21.5 if n==5 else 0.0)
	_orb_x = _first_x + STEP * (n-1) + 77.0
	if n==0:
		_first_x = 253.0
		_orb_x = 388.0
	_bolt_hit.visible = n==0
	_target(_bolt_hit,BOLT)
	_place(_bolt_hit,Rect2(_center(BOLT)-Vector2(28,25),Vector2(124,54)))
	for i in ORB:
		_bottle_hits[i].visible = i < n
		_target(_bottle_hits[i],i)
		_place(_bottle_hits[i],bottle_rect(i))
		for j in SOCKETS:
			_target(_rune_hits[SOCKETS*i+j],i)
			_place(_rune_hits[SOCKETS*i+j],rune_rect(i,j))
		var flow := _streams[i]
		flow.size = Vector2(STEP if i<4 else 77,32)
		flow.position = _center(i) - Vector2(0,16)
		flow.material.set_shader_parameter("source_tint",segment_color(i))
	_place(_orb_hit,orb_rect())
	_orb_hit.show()
	_target(_orb_hit,ORB)
	_target(_caption_hit,ORB,false)
	_caption_hit.visible = n == 5 and reaction_requested.has_connections()
	_place(_caption_hit, Rect2(_center(ORB)+Vector2(35,-42),Vector2(96,70)))
	_dots.queue_redraw()

func _center(i: int) -> Vector2:
	if i==BOLT:
		return Vector2(_first_x,ROW_Y)
	return Vector2(_orb_x if i==ORB else _first_x+i*STEP,ROW_Y)

func _focus(i: int) -> Vector2:
	if i==ORB:
		return _center(i)-Vector2(0,124)
	# Keep the last rune clear of the glass stopper, even on a one-skill bar.
	return _center(i)-Vector2(0,153 if i==_ids.size()-1 else 138)

func bottle_rect(i: int) -> Rect2:
	return Rect2(_center(i)-Vector2(28,25),Vector2(56,54))

func rune_rect(i: int, j: int) -> Rect2:
	if j<0 or j>=SOCKETS:
		return Rect2()
	var slot := j-SOCKET_CENTER
	var center := _focus(i)+Vector2(slot*SOCKET_STEP,88.0-2.0*slot*slot)
	var bounds := Vector2.ONE*SOCKET_STEP
	return Rect2(center-bounds*.5,bounds)

func orb_rect() -> Rect2:
	return Rect2(_center(ORB)-Vector2(35,46),Vector2(70,82))

func segment_color(i: int) -> Color:
	if i < 0 or i >= _ids.size():
		return Color.TRANSPARENT
	return SKILLS.COLORS.get(SKILLS.family(str(_ids[i])),Color.TRANSPARENT)

func _point(slot: int, rune: int, direct := true) -> void:
	if hovered_slot==slot and hovered_rune==rune and direct==_over_target:
		return
	_over_target = direct and slot>=0
	if hovered_slot != slot:
		_hover_age = 0.0
		_magnified_hit.hide()
		for i in _rune_hits.size():
			_rune_hits[i].visible = slot >= 0 and slot < _ids.size() and i>=slot*SOCKETS and i<(slot+1)*SOCKETS
	hovered_slot = slot
	hovered_rune = rune
	if _battle and not _minis.is_empty():
		_sync_minis()
		_sync_flask(false)
	_update_tip()
	queue_redraw()

func _input(event: InputEvent) -> void:
	if not event is InputEventMouseMotion or hovered_slot<0 or not is_visible_in_tree():
		return
	# A contiguous hover corridor connects the small icon, runes and card.
	# Check sockets first so a diagonal trip across the bottle never closes it.
	var p := make_canvas_position_local(event.position)
	if _bolt_hit.visible and _bolt_hit.get_rect().has_point(p):
		_point(BOLT,-1)
		return
	if hovered_slot<ORB:
		for j in SOCKETS:
			if rune_rect(hovered_slot,j).has_point(p):
				_point(hovered_slot,j)
				return
	for i in _ids.size():
		if bottle_rect(i).has_point(p):
			_point(i,-1)
			return
	if orb_rect().has_point(p) or (_caption_hit.visible and _caption_hit.get_rect().has_point(p)):
		_point(ORB,-1)
		return
	var pos := _focus(hovered_slot)
	var bridge := Rect2(pos-Vector2(94,92),Vector2(188,ROW_Y-pos.y+70))
	if hovered_slot!=BOLT and (hovered_slot!=ORB or not _recipe.is_empty()) and bridge.has_point(p):
		_point(hovered_slot,-1,_magnified_hit.visible and _magnified_hit.get_rect().has_point(p))
	elif tip.visible and tip.get_rect().grow(14).has_point(p):
		_point(hovered_slot,hovered_rune,false)
	else:
		_point(-1,-1)

func _unhandled_key_input(event: InputEvent) -> void:
	if not event is InputEventKey or event.keycode!=KEY_TAB or not event.pressed or event.echo:
		return
	if not is_visible_in_tree() or get_viewport().gui_get_focus_owner()!=null:
		return
	var start := ORB if event.shift_pressed else BOLT if _ids.is_empty() else 0
	if not _can_activate(start):
		return
	var area: Control = _orb_hit if start==ORB else _bolt_hit if start==BOLT else _bottle_hits[0]
	area.grab_focus()
	get_viewport().set_input_as_handled()

func _on_visibility() -> void:
	if not is_visible_in_tree():
		_point(-1,-1)

func _benefit(host: String) -> void:
	var slot := _ids.find(host)
	if slot>=0:
		_pulses[slot] = 0.42

func _warn_strong() -> void:
	if _chime == null:
		_chime = AudioStreamPlayer.new()
		_chime.name = "StrongResonanceCue"
		_chime.bus = &"SFX"
		_chime.stream = preload("res://audio/S_BrewDone.wav")
		_chime.volume_db = -16.0
		add_child(_chime)
	_chime.pitch_scale = 1.12
	_chime.play()
	create_tween().tween_property(_chime,"pitch_scale",1.72,0.35)

func refresh(field, battle, delta: float) -> void:
	if not is_node_ready() or battle == null:
		return
	_world = field
	var changed: bool = _battle != battle
	if changed:
		if _battle != null and _battle.skill_benefited.is_connected(_benefit):
			_battle.skill_benefited.disconnect(_benefit)
		_battle = battle
		_pair.clear()
		battle.skill_benefited.connect(_benefit)
		_last_beat = battle.beat
		_warned_beat = -1
		if _chime != null:
			_chime.stop()
		_flash = 0.0
		_pulses.fill(0)
		_cooldowns.fill(0)
	var order: Array = battle.active
	# Campaign interaction gates can change without the roster changing,
	# notably during boss preparation. Practice never connects these signals.
	var live: bool = is_instance_valid(field) and field.get("quality_battle")==battle
	var can_edit: bool = live and edit_requested.has_connections() and field.can_open_skill_alchemy()
	var can_react: bool = live and reaction_requested.has_connections() and field._skill_economy_available()
	var relayout := changed or order != _ids or can_edit!=_editing_available or can_react!=_reaction_available
	_editing_available = can_edit
	_reaction_available = can_react
	if relayout:
		_magnified_hit.hide()
		if changed or _ids.size()!=order.size():
			_point(-1,-1)
		_ids = order.duplicate()
		_layout()
	_clock = fmod(_clock+maxf(delta,0.0),600.0)
	if not _pair.is_empty() and not get_tree().paused:
		_pair.age+=maxf(0.0,delta)
		if _pair.age>2.55: _pair.clear()
	_hover_age += delta
	if _can_activate(hovered_slot) and _hover_age>.12 and (hovered_slot<ORB or hovered_slot==ORB and _ids.size()==5):
		var pos := _focus(hovered_slot)
		_place(_magnified_hit, Rect2(pos-Vector2(58,70),Vector2(116,133)))
		_target(_magnified_hit,hovered_slot,false)
		_magnified_hit.show()
	_flash = maxf(0.0,_flash-delta)
	if _last_beat != battle.beat:
		_last_beat = battle.beat
		_flash = 0.48
	_window = battle.window_left>0.0
	_recipe = {}
	_charge = 0.0
	if _ids.size()==5:
		_recipe = battle.last if _window or battle.impact_time_left>0 else battle.recipe
		_charge = clampf(battle.window_left/battle.WINDOW if _window else battle.elapsed/battle.PERIOD,0.0,1.0)
		if _recipe.get("strong",false) and battle.elapsed >= battle.PERIOD-FLASK.WARNING_SECONDS and _warned_beat != battle.beat:
			_warned_beat = battle.beat
			_warn_strong()
	for i in _ids.size():
		_pulses[i] = maxf(0.0,_pulses[i]-delta)
		var remaining := 0.0
		if is_instance_valid(_world.alchemy_system):
			var runtime: SkillRuntime = _world.alchemy_system.skills.runtime_for(_ids[i])
			if runtime and runtime.cooldown_total>0.0:
				remaining = clampf(runtime.cooldown_left/runtime.cooldown_total,0.0,1.0)
		if remaining>_cooldowns[i]+0.25 and not changed:
			_pulses[i] = 0.26
		_cooldowns[i] = remaining
	for flow in _streams:
		flow.visible = not _recipe.is_empty()
		if flow.visible:
			var mat: ShaderMaterial = flow.material
			mat.set_shader_parameter("clock",battle.PERIOD+battle.WINDOW-battle.window_left if _window else battle.elapsed)
			mat.set_shader_parameter("charge",_charge)
			mat.set_shader_parameter("highlight",_flash/0.48)
	_sync_minis(relayout)
	_sync_flask(relayout)
	_update_tip()
	queue_redraw()

func _owner(id: String) -> String:
	return _battle.runes.borrowed_owner if id==_battle.runes.borrowed_skill and not id.is_empty() else id

func _equipped(id: String, j: int) -> Dictionary:
	var slots: Array = _battle.runes.slots.get(_owner(id),[])
	if j<0 or j>=slots.size():
		return {}
	return _battle.runes.instances.get(slots[j],{})

func _tip_row(parent: Control, children: Array) -> void:
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation",6)
	parent.add_child(row)
	for child: Control in children:
		child.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_child(child)

func _divider(parent: Control) -> void:
	var rule := ColorRect.new()
	rule.color = Color("#967442")
	rule.custom_minimum_size.y = 1
	rule.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(rule)

func _create_tip() -> void:
	tip.name = "RackTooltip"
	tip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tip.z_index = 2
	tip.add_theme_stylebox_override("panel",LIGHT.tip_box())
	tip.draw.connect(_draw_tip_trim)
	tip.minimum_size_changed.connect(_position_tip,CONNECT_DEFERRED)
	add_child(tip)
	var col := VBoxContainer.new()
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.custom_minimum_size.x = 284
	col.add_theme_constant_override("separation",6)
	tip.add_child(col)
	_tip_row(col,[_icon,tip_title,_status])
	_tip_row(col,[_detail,_count,_dots])
	_dots.custom_minimum_size.x = 81
	_dots.draw.connect(_draw_elements)
	_divider(col)
	_stats.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_stats.add_theme_constant_override("separation",6)
	_stats.add_child(_effect)
	_stats.add_child(_value)
	col.add_child(_stats)
	_link.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_link.add_theme_constant_override("separation",7)
	col.add_child(_link)
	_divider(_link)
	var plus := Label.new()
	plus.text = "＋"
	var linked := Label.new()
	linked.text = "已联动"
	linked.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_tip_row(_link,[_first_mark,_first_name,plus,_second_mark,_second_name,linked])
	_link.add_child(_link_result)
	for mark: TextureRect in [_icon,_first_mark,_second_mark]:
		mark.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		mark.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		mark.custom_minimum_size = Vector2.ONE*(27 if mark==_icon else 23)
	for label: Label in [tip_title,_status,_detail,_count,_effect,_value,_first_name,plus,_second_name,linked,_link_result]:
		label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		label.add_theme_font_size_override("font_size",22 if label==tip_title else 15)
		label.add_theme_color_override("font_color",GOLD)
		label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	for label: Label in [tip_title,_detail,_effect,_second_name,_link_result]:
		label.size_flags_horizontal = SIZE_EXPAND_FILL
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		label.size.x = 185
	for label: Label in [_count,plus]:
		label.add_theme_color_override("font_color",MUTED)
	for label: Label in [_effect,_link_result]:
		label.add_theme_color_override("font_color",INK)
	for label: Label in [_value,linked]:
		label.add_theme_color_override("font_color",AQUA)
	_link_result.add_theme_font_size_override("font_size",16)
	col.add_child(tip_body)
	tip_body.custom_minimum_size.x = 284
	tip_body.size.x = 284
	tip_body.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tip_body.fit_content = true
	tip_body.scroll_active = false
	tip_body.bbcode_enabled = true
	tip_body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	tip_body.add_theme_font_override("normal_font",get_theme_default_font())
	tip_body.add_theme_color_override("default_color",INK)
	tip_body.add_theme_constant_override("line_separation",4)
	tip.hide()

func _show_stats(rune: String, tier: int, owner: String, link: Dictionary) -> void:
	var parts := RUNE_TEXT.breakdown(rune,tier,owner)
	var simple: bool = parts[1].begins_with("−") or parts[1].begins_with("+")
	var left := 18 if simple else 16
	var right := 27 if simple else 15
	var font := get_theme_default_font()
	var width := font.get_string_size(parts[0],HORIZONTAL_ALIGNMENT_LEFT,-1,left).x
	width += font.get_string_size(parts[1],HORIZONTAL_ALIGNMENT_LEFT,-1,right).x
	_stats.vertical = width>276
	if _stats.vertical:
		_effect.size.x = 284
		_value.size.x = 284
	_stats.custom_minimum_size.y = 61 if link.is_empty() else 32
	_effect.add_theme_font_size_override("font_size",left)
	_value.add_theme_font_size_override("font_size",right)
	_effect.text = parts[0]
	_value.text = parts[1]
	_value.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART if _stats.vertical else TextServer.AUTOWRAP_OFF
	_icon.texture = LIGHT.STONE_ART.texture(rune)
	_link.visible = not link.is_empty()
	if link.is_empty():
		return
	_first_mark.texture = _icon.texture
	_first_name.text = RUNES.NAMES[rune]
	_second_name.text = link.mate
	_second_mark.texture = _partner_icon(owner,link.mate)
	_second_mark.visible = _second_mark.texture!=null
	var result := RUNE_TEXT.short_link(link.hint)
	_link_result.text = result.trim_suffix("。")+"。"

func _partner_icon(owner: String, mate: String) -> Texture2D:
	# Match installed instances first. Skills and runes can share a display
	# name, and Shatter may name a different attacking skill as its partner.
	for uid in _battle.runes.slots.get(owner,[]):
		var item: Dictionary = _battle.runes.instances.get(uid,{})
		if not item.is_empty() and RUNES.NAMES[item.rune]==mate:
			return LIGHT.STONE_ART.texture(item.rune)
	for id: String in _ids:
		if SKILLS.title(id)==mate:
			return SPELLS.glyph(id)
	return null

# Keep markup out of catalogue text and only tint the actual blend roles.
func _reaction_text() -> String:
	var timing := "蓄能 %s 秒"%String.num(_battle.PERIOD).trim_suffix(".0")
	if _battle.REACTIONS.effect_for(_recipe)!="screen":
		timing += "  ·  触发后强化 %s 秒"%String.num(_battle.WINDOW).trim_suffix(".0")
	var lines: PackedStringArray = _battle.REACTIONS.summary(_recipe).split("\n")
	for i in lines.size():
		lines[i] = lines[i].replace("[","[lb]")
		if not lines[i].contains(" · "):
			continue
		for key in ["accent","extra"]:
			var family := str(_recipe.get(key,""))
			if not SKILLS.COLORS.has(family):
				continue
			var title: String = _battle.REACTIONS.blend_title(_recipe.family,family)
			if not title.is_empty() and lines[i].ends_with(" · "+title):
				var tint: Color = SKILLS.COLORS[family].lightened(.35)
				lines[i] = "[color=#%s]%s[/color]"%[tint.to_html(false),lines[i]]
				break
	return timing+"\n"+"\n".join(lines)

func _draw_tip_trim() -> void:
	LIGHT.tip_trim(tip,Rect2(Vector2.ZERO,tip.size),_detail.get_theme_color("font_color"))

func _draw_elements() -> void:
	for i in _ids.size():
		LIGHT.diamond(_dots,Vector2(14+i*15,_dots.size.y*.5),4,segment_color(i))

# Prefer a clause break to a short orphan line. Longer variants and status
# lines continue to use the engine's full word wrapping.
func _skill_copy(text: String) -> String:
	var first := text.get_slice("\n",0)
	var font := get_theme_default_font()
	var width := tip_body.custom_minimum_size.x
	if font.get_string_size(first,HORIZONTAL_ALIGNMENT_LEFT,-1,17).x<=width:
		return text
	for i in first.length():
		if first[i]!="，":
			continue
		if font.get_string_size(first.left(i+1),HORIZONTAL_ALIGNMENT_LEFT,-1,17).x<=width and font.get_string_size(first.substr(i+1),HORIZONTAL_ALIGNMENT_LEFT,-1,17).x<=width:
			return text.insert(i+1,"\n")
	return text

func _time_label() -> String:
	if _window:
		return "强化 %.1f 秒" % _battle.window_left
	if _battle.impact_time_left>0.0:
		return "已发动"
	var left: float = _battle.PERIOD-_battle.elapsed
	if left<=0.0:
		return "已就绪"
	return ("蓄势 " if not _battle.windup_visual.is_empty() else "蓄能 ") + "%.1f 秒"%left

func _update_tip() -> void:
	if hovered_slot<0 or _battle==null or not is_visible_in_tree():
		tip.hide()
		return
	var heading := ""
	var body := ""
	var detail := ""
	var state := ""
	var tint := GOLD
	var orb := hovered_slot==ORB
	var count := ""
	var rune := ""
	var owner := ""
	var tier := 0
	var link := {}
	var state_color := GOLD
	if orb:
		if _recipe.is_empty():
			heading = "空瓶"
			detail = "出战技能 %d / 5"%_ids.size()
			body = "携带五个技能出战后，瓶中才会产生炼金共鸣。"
			if is_instance_valid(_world) and _world.get("trial_battle") and _world.save.has_section_key("trial","starter"):
				var pairs:=preload("res://scripts/trial_battle.gd").pair_summary(_ids)
				heading="双药 · "+pairs if pairs!="" else "药剂搭配"
				body=preload("res://scripts/trial_battle.gd").mix_rule(_battle.gate_brew=="boil") if pairs!="" else "试试魂针配迷雾。带满五招后改为共鸣。"
		else:
			heading = str(_recipe.label)
			detail = "%s共鸣 · %s" % [SKILLS.FAMILY_NAMES[_recipe.family],_battle.REACTIONS.ratio(_recipe)]
			tint = SKILLS.COLORS[_recipe.family].lightened(0.21)
			state = _time_label()
			state_color = AQUA if _window else GOLD
			body = _reaction_text()
	elif hovered_slot==BOLT:
		var slots: Array = _battle.runes.slots.get("magic_bolt",[])
		heading = "魔法弹"
		detail = "独立普攻 · 符文 %d / %d" % [slots.size()-slots.count(""),slots.size()]
		body = SKILLS.MAGIC_BOLT_DESCRIPTION % RUNES.TEN_BOLT_SOCKET_COUNT
		body += "带上技能后，这些符文会移到备用区。"
	else:
		var id := str(_ids[hovered_slot])
		owner = _owner(id)
		var slots: Array = _battle.runes.slots.get(owner,[])
		var host := SKILLS.title(id)
		var used := "%d / %d" % [slots.size()-slots.count(""),slots.size()]
		tint = segment_color(hovered_slot).lightened(0.22)
		if hovered_rune>=0:
			var item := _equipped(id,hovered_rune)
			detail = "%s · 符文位 %d / %d" % [host,hovered_rune+1,slots.size()]
			if item.is_empty():
				heading = "空符文位"
				body = "可镶嵌与本技能相容的符文。"
			else:
				rune = str(item.rune)
				tier = item.level
				heading = "%s %s" % [RUNES.NAMES[rune],["Ⅰ","Ⅱ","Ⅲ"][clampi(tier-1,0,2)]]
				state = "已装 "+used
				state_color = MUTED
				link = _battle.runes.partner_for(rune,owner,"",true)
				if owner!=id:
					body = "%s的符文 · %s" % [SKILLS.title(owner),"催化期间借用" if RUNES.supports(id,rune) else "催化期间休眠"]
		else:
			heading = host
			detail = SPELLS.origin(id).replace("　"," · ")
			count = "符文 "+used
			if hovered_slot==4:
				detail += " · 可催化"
			body = CAPTION.description(id)
			if owner!=id:
				body += "\n临时催化 · 借用%s的相容符文" % SKILLS.title(owner)
			if is_instance_valid(_world.alchemy_system):
				var manager = _world.alchemy_system.skills
				var runtime: SkillRuntime = manager.runtime_for(id)
				if runtime:
					state = "冷却 %.1f 秒" % runtime.cooldown_left if runtime.cooldown_left>0 else "已就绪"
					state_color = GOLD if runtime.cooldown_left>0 else AQUA
				var status: String = manager.quality_status(id,false)
				if not status.is_empty():
					body += "\n"+status
	if not orb and _can_activate(hovered_slot) and _battle.runes.has_pending():
		body += ("\n" if not body.is_empty() else "")+"待领符文 %d 份"%_battle.runes.pending_count()
	_status.text = state
	var content := [heading,body,detail,count,tint,state_color,owner,rune,tier,link]
	if _tip_content!=content:
		_tip_content = content
		tip_title.text = heading
		_icon.visible = not rune.is_empty()
		_stats.visible = _icon.visible
		_link.visible = not link.is_empty()
		if _stats.visible:
			_show_stats(rune,tier,owner,link)
		_status.add_theme_color_override("font_color",state_color)
		_status.add_theme_font_size_override("font_size",16 if rune.is_empty() else 15)
		tip_body.visible = not body.is_empty()
		tip_body.bbcode_enabled = orb and not _recipe.is_empty()
		tip_body.add_theme_font_size_override("normal_font_size",17 if not orb and hovered_rune<0 else 15)
		tip_body.text = _skill_copy(body) if hovered_slot<ORB and hovered_rune<0 else body
		_detail.text = detail
		_count.text = count
		_count.visible = not count.is_empty()
		_detail.add_theme_color_override("font_color",tint)
		_dots.visible = orb and not _recipe.is_empty()
		tip.queue_redraw()
	tip.show()
	_position_tip()

func _position_tip() -> void:
	if hovered_slot<0 or not tip.is_visible_in_tree():
		return
	var orb := hovered_slot==ORB
	# Wrapped text reflows after the first container sort. Re-anchor against
	# its current minimum height before clamping the tip above the skill bar.
	tip.reset_size()
	var pos := _focus(hovered_slot)
	var inverse := get_global_transform_with_canvas().affine_inverse()
	var bounds := get_viewport_rect()
	var origin := inverse*bounds.position+Vector2(8,8)
	var end := inverse*bounds.end-tip.size-Vector2(8,8)
	# Long links and borrowed reagents grow upward, clear of all five skills.
	end.y = minf(end.y,ROW_Y-(40.0 if orb else 32.0)-tip.size.y)
	var left := pos.x-tip.size.x-92
	var right := pos.x+92
	var start := left if (orb or pos.x>370) and left>=origin.x else right
	if start>end.x and left>=origin.x:
		start = left
	tip.position = Vector2(clampf(start,origin.x,maxf(origin.x,end.x)),clampf(pos.y-minf(82,tip.size.y*0.5),origin.y,maxf(origin.y,end.y)))

func _glyph(i: int) -> Texture2D:
	return SPELLS.glyph(_ids[i])

# Keep the original order within and between bottles. Godot retains each
# CanvasItem's commands: a moving liquid level need not redraw the rim, glyph,
# or sockets. The streams precede these items and the magnified vial follows.
var _minis: Array[Dictionary] = []


func _sync_minis(force := false) -> void:
	while _minis.size() < _ids.size():
		var i := _minis.size()
		var bottle := {"rim":Node2D.new(), "liquid":Node2D.new(), "glass":Node2D.new(),
			"flags":-1, "sockets":-1, "remaining":-1.0}
		_minis.append(bottle)
		for item: Node2D in [bottle.rim,bottle.liquid,bottle.glass]:
			item.show_behind_parent = true
			add_child(item)
		bottle.rim.draw.connect(_draw_rim.bind(bottle.rim,i))
		bottle.liquid.draw.connect(_draw_liquid.bind(bottle.liquid,i))
		bottle.glass.draw.connect(_draw_glass.bind(bottle.glass,i))
	for i in _minis.size():
		var bottle := _minis[i]
		var active := i < _ids.size()
		if bottle.rim.visible != active:
			bottle.rim.visible = active
			bottle.liquid.visible = active
			bottle.glass.visible = active
		if not active:
			continue
		var flags := int(_is_hot(i)) + 2*int(_cooldowns[i]<=0) + 4*int(_pulses[i]>0)
		var sockets := 0
		var ids: Array = _battle.runes.slots.get(_owner(_ids[i]),[])
		for j in mini(SOCKETS,ids.size()):
			if _battle.runes.instances.has(ids[j]) and not _battle.runes.instances[ids[j]].is_empty():
				sockets |= 1 << j
		if force or bottle.flags != flags:
			bottle.rim.queue_redraw()
		if force or bottle.remaining != _cooldowns[i]:
			bottle.liquid.queue_redraw()
		# Cooldown-ready glints and benefit pulses animate on every refresh.
		if force or bottle.flags != flags or flags >= 2 or bottle.sockets != sockets:
			bottle.glass.queue_redraw()
		bottle.flags = flags
		bottle.remaining = _cooldowns[i]
		bottle.sockets = sockets


func _sync_flask(relayout: bool) -> void:
	# Pair captions must stay behind the flask. During the pair and direct
	# interaction use the original single draw, also used by the zoomed copy.
	var retain := _pair.is_empty() and not _is_hot(ORB)
	if _flask_layers.is_empty():
		for part in [FLASK.Part.GLOW, FLASK.Part.SHELL, FLASK.Part.MOTES, FLASK.Part.GLASS_FRONT]:
			var layer := Control.new()
			layer.mouse_filter = MOUSE_FILTER_IGNORE
			layer.show_behind_parent = true
			layer.draw.connect(_draw_flask.bind(layer, part))
			add_child(layer)
			_flask_layers.append(layer)
	var family := String(_recipe.get("family", ""))
	var shape := String(_recipe.get("shape", ""))
	var dirty := relayout or family != _shell_family or shape != _shell_shape
	for layer in _flask_layers:
		if relayout:
			move_child(layer, -1)
		if layer.visible != retain:
			layer.visible = retain
			dirty = true
		if retain and (dirty or layer == _flask_layers[0] or layer == _flask_layers[2]):
			layer.queue_redraw()
	_shell_family = family
	_shell_shape = shape

func _draw_flask(layer: Control, part: int) -> void:
	FLASK.paint(layer,_center(ORB),1.0,_recipe,_charge,_window,_flash,_clock,false,_is_hot(ORB),part)

func _draw_rim(view: Node2D, i: int) -> void:
	if i >= _ids.size():
		return
	var p := _center(i)
	var family := FLASK.ROWS.find(SKILLS.family(_ids[i]))
	var hot := _is_hot(i)
	var ready := _cooldowns[i]<=0.0
	var tint: Color = FLASK.RIM[family]
	LIGHT.halo(view,p,36,Color("#241209d0"))
	if hot or ready or _pulses[i]>0:
		LIGHT.halo(view,p,35,Color(tint,0.56 if ready else 0.28))
	view.draw_circle(p,23,DARK,true,-1,true)
	view.draw_circle(p,21.3,Color("#311e14"),true,-1,true)
	view.draw_arc(p,21.2,0,TAU,56,Color("#ba8b56"),1.8,true)
	view.draw_arc(p,21.2,-2.66,-0.56,24,Color("#ffdead"),1.45,true)
	view.draw_arc(p,18.9,0,TAU,52,Color("#795d3d"),1.0,true)

func _draw_liquid(view: Node2D, i: int) -> void:
	if i >= _ids.size():
		return
	var p := _center(i)
	var family := FLASK.ROWS.find(SKILLS.family(_ids[i]))
	var tint: Color = FLASK.RIM[family]
	# Only the liquid level represents cooldown. The brass rim stays fixed.
	const R := 18.3
	var fill := 1.0-_cooldowns[i]
	if fill >= 0.998:
		view.draw_circle(p,R,VIAL.FLUID[family],true,-1,true)
		LIGHT.halo(view,p+Vector2(0,4),R,Color(tint,0.67))
	elif fill>0.01:
		var a := asin(1.0-2.0*fill)
		var surface := PackedVector2Array()
		surface.resize(41)
		for k in 41:
			surface[k] = p+Vector2.from_angle(lerpf(a,PI-a,k/40.0))*R
		view.draw_colored_polygon(surface,VIAL.FLUID[family])
		view.draw_line(surface[0],surface[-1],FLASK.GLASS[family],2.0,true)
		view.draw_line(surface[0],surface[-1],Color("#fff9ce"),0.8,true)

func _draw_glass(view: Node2D, i: int) -> void:
	if i >= _ids.size():
		return
	var p := _center(i)
	var family := FLASK.ROWS.find(SKILLS.family(_ids[i]))
	var hot := _is_hot(i)
	var ready := _cooldowns[i]<=0.0
	view.draw_arc(p,16.4,.35,1.9,17,Color("#28132251"),2.3,true)
	var half := Vector2.ONE * 15.0
	view.draw_texture_rect(_glyph(i),Rect2(p-half,half*2),false)
	view.draw_arc(p,16,-2.74,-2.12,10,Color("#fffde8bd"),1.4,true)
	if hot:
		LIGHT.focus_ring(view,p,23.4)
	if ready:
		LIGHT.halo(view,p+Vector2(14,-15),10,Color("#ffeb8eae"))
		LIGHT.star(view,p+Vector2(14,-15),4.7+0.8*sin(_clock*4+i),Color("#fffbd4"))
	if _pulses[i]>0:
		LIGHT.star(view,p,18,Color(INK,minf(1.0,_pulses[i]*3.8)))
	for j in SOCKETS:
		var offset := j-SOCKET_CENTER
		var point := p+Vector2(offset*9.5,26.6-absf(offset)*1.3)
		LIGHT.diamond(view,point,3.3,DARK)
		LIGHT.diamond(view,point,2.35,Color("#8e805e") if (_minis[i].sockets & (1 << j)) == 0 else FLASK.GLASS[family])

func _vial(i: int, amount: float, wobble: float) -> void:
	var family := FLASK.ROWS.find(SKILLS.family(_ids[i]))
	var tint: Color = FLASK.RIM[family]
	var center := _center(i).lerp(_focus(i),amount)-Vector2(0,wobble*6.4)
	var zoom := .28+.72*amount+.05*wobble
	draw_set_transform(center,-.09*wobble,Vector2.ONE*zoom)
	LIGHT.halo(self,Vector2(0,16),93,Color("#24150f9b"))
	LIGHT.halo(self,Vector2(0,22),77,Color(tint,.44+.08*sin(_clock*4)))
	var fill := 1.0-_cooldowns[i]
	VIAL.paint(self,family,fill,_clock,wobble)
	if fill>=1.0:
		LIGHT.star(self,Vector2(26,-4),7.8+sin(_clock*5),INK)
		for j in 5:
			var t := fposmod(_clock*.43+j*.24,1)
			var p := Vector2((-1 if j%2==0 else 1)*(44+cos(j*145)*10+t*8),60-t*86)
			LIGHT.star(self,p,2.5,Color(FLASK.GLASS[family],sin(PI*t)*.78))
	var pulse := sin(clampf((_hover_age-.14)/.50,0.0,1.0)*PI)
	var icon := Vector2(0,26)
	var rot := 0.0
	match family:
		0: LIGHT.halo(self,icon,32,Color(Color("#fff39b"),pulse*.75))
		1: icon += Vector2(sin(_clock*2),1.2*sin(_clock*3))
		2: rot = pulse*.31
		3: icon += Vector2(5,-5)*pulse
	var side := 44.0+5.0*pulse
	draw_set_transform(center+icon.rotated(-.09*wobble)*zoom,rot-.09*wobble,Vector2.ONE*zoom)
	draw_texture_rect(_glyph(i),Rect2(-Vector2.ONE*side*.5,Vector2.ONE*side),false)
	draw_set_transform(Vector2.ZERO)
	if amount>.65:
		_runes(i)

func _runes(i: int) -> void:
	var line := PackedVector2Array()
	for j in SOCKETS:
		line.append(rune_rect(i,j).get_center())
	draw_polyline(line,DARK,5,true)
	draw_polyline(line,BRASS,1.6,true)
	for j in SOCKETS:
		var pos := line[j]
		var hot := _is_hot(i,j)
		var radius := 16.5 if hot else 15.5
		var item := _equipped(_ids[i],j)
		if hot:
			LIGHT.halo(self,pos,26,Color(segment_color(i),.78))
			LIGHT.star(self,pos-Vector2(0,17),3.5,INK)
		draw_circle(pos,radius+1.4,DARK,true,-1,true)
		draw_circle(pos,radius,segment_color(i).darkened(.49) if hot else Color("#311e14"),true,-1,true)
		draw_arc(pos,radius,0,TAU,36,GOLD if hot else BRASS,1.5 if hot else 1.0,true)
		if hot:
			LIGHT.focus_ring(self,pos,radius+1.3)
		if item.is_empty():
			LIGHT.diamond(self,pos,2.3,Color("#98855f"))
		else:
			var tint := Color.WHITE if RUNES.supports(_ids[i],item.rune) else Color("#aaa39a85")
			LIGHT.rune_mark(self,item.rune,pos-Vector2(0,1),22,Color(1.25,1.18,1.05,tint.a) if hot else tint)
			for k in int(item.level):
				LIGHT.diamond(self,pos+Vector2((k-(item.level-1)*.5)*4.5,11.5),1.75,GOLD)

func first_pair(a:String,b:String,kind:String,extra:float,heal:float,screen:Vector2) -> void:
	if not screen.is_finite(): return
	var text:=kind+"  增伤 "+String.num(extra,1).trim_suffix(".0")
	if kind=="凝露": text+=(" · 实回 "+String.num(heal,1).trim_suffix(".0")) if heal>0 else " · 生命已满"
	var quiet:=preload("res://scripts/settings/graphics.gd").workshop_low_flash(get_node_or_null("/root/GameSettings"))
	_pair={"a":a,"b":b,"origin":get_global_transform_with_canvas().affine_inverse()*screen,"title":text,"age":0.0,"quiet":quiet}

func _pair_link() -> void:
	var ia:=_ids.find(_pair.a)
	var ib:=_ids.find(_pair.b)
	if ia<0 or ib<0 or hovered_slot>=0: return
	var t:float=_pair.age
	var arrive:=1.0 if _pair.quiet else smoothstep(.13,.67,t)
	var alpha:=1.0-smoothstep(2.04,2.55,t)
	var dock:=(_center(ia)+_center(ib))*0.5-Vector2(0,65)
	var start:Vector2=_pair.origin-Vector2(0,38)
	var center:=start.lerp(dock,arrive)-Vector2(0,sin(arrive*PI)*30)
	var font:=get_theme_default_font()
	var caption:String=_pair.title
	var width:=font.get_string_size(caption,HORIZONTAL_ALIGNMENT_LEFT,-1,16).x+34
	var screen_origin:=get_global_transform_with_canvas().origin
	center.x=clampf(center.x,width*.5+8-screen_origin.x,get_viewport_rect().size.x-width*.5-8-screen_origin.x)
	center.y=maxf(center.y,108-screen_origin.y)
	if arrive>.92:
		for i in [ia,ib]:
			var p:=_center(i)
			var c:=Color(segment_color(i).lightened(.28),alpha)
			draw_line(p-Vector2(0,26),center+Vector2(0,14),Color(DARK,alpha),3.6,true)
			draw_line(p-Vector2(0,26),center+Vector2(0,14),c,1.6,true)
			draw_arc(p,27,0,TAU,40,c,2.0,true)
	var card:=Rect2((center-Vector2(width*.5,14)).round(),Vector2(width,28))
	draw_rect(card,Color(DARK,.92*alpha))
	draw_rect(card,Color(GOLD,.78*alpha),false,1)
	for i in [ia,ib]:
		LIGHT.diamond(self,card.position+Vector2(9 if i==ia else width-9,14),4.5,Color(segment_color(i).lightened(.36),alpha))
	draw_string(font,card.position+Vector2(0,20),caption,HORIZONTAL_ALIGNMENT_CENTER,width,16,Color(INK,alpha))

func _draw() -> void:
	if not _battle:
		return
	if not _pair.is_empty(): _pair_link()
	var orb := _center(ORB)
	var retained := not _flask_layers.is_empty() and _flask_layers[0].visible
	_draw_flask(self, FLASK.Part.DIAL if retained else FLASK.Part.ALL)
	if not _recipe.is_empty():
		_text_line(orb+Vector2(39,-4),_recipe.label,16,INK)
		_text_line(orb+Vector2(39,17),_time_label(),14,AQUA if _window else GOLD)
		if not _battle.catalyst.is_empty() and hovered_slot in [-1,ORB]:
			LIGHT.star(self,orb+Vector2(41,-31),4.0+sin(_clock*4.0),GOLD)
			_text_line(orb+Vector2(51,-26),"催化液",13,GOLD)
	elif _ids.is_empty():
		var p := _center(BOLT)
		var hot := _is_hot(BOLT)
		LIGHT.halo(self,p,32,Color("#fcc26966") if hot else Color("#28160fcc"))
		draw_circle(p,23,DARK,true,-1,true)
		draw_arc(p,21,0,TAU,52,GOLD if hot else BRASS,1.7,true)
		if hot:
			LIGHT.focus_ring(self,p,23.4)
		draw_circle(p,18,Color("#9e6423"),true,-1,true)
		draw_arc(p,10,0,TAU,36,INK,1.2,true)
		LIGHT.star(self,p,14,INK)
		var slots: Array = _battle.runes.slots.get("magic_bolt",[])
		_text_line(p+Vector2(30,-4),"魔法弹",16,INK)
		_text_line(p+Vector2(30,16),"符文 %d/%d"%[slots.size()-slots.count(""),slots.size()],13,GOLD)
	if hovered_slot<0:
		return
	var t := clampf(_hover_age/.17,0.0,1.0)
	var amt: float = 1.0-pow(1.0-t,3)
	var age := maxf(0,_hover_age-.06)
	var lift := sin(age*18.0)*exp(-age*5.0)
	tip.modulate.a = smoothstep(.35,1.0,amt)
	if hovered_slot==ORB:
		if not _recipe.is_empty():
			var point := orb.lerp(_focus(ORB),amt)-Vector2(0,8*lift)
			FLASK.paint(self,point,1+1.04*amt+.07*lift,_recipe,_charge,_window,_flash,_clock,true,_is_hot(ORB))
	elif hovered_slot<ORB:
		_vial(hovered_slot,amt,lift)

func _text_line(at: Vector2, text: String, font_size: int, tint: Color) -> void:
	var font := get_theme_default_font()
	draw_string_outline(font,at,text,HORIZONTAL_ALIGNMENT_LEFT,-1,font_size,4,Color("#201e18"))
	draw_string(font,at,text,HORIZONTAL_ALIGNMENT_LEFT,-1,font_size,tint)

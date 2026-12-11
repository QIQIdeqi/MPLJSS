extends Control

const SKILLS := preload("res://data/brew_skills.gd").ROWS
const INGREDIENTS := preload("res://scripts/brew.gd").ICONS
const Q_LEVEL_GLINT := preload("res://ui/story_ui/q_level_glint.gd")
const SLOT_COOLDOWN := preload("res://scripts/skill_slot_cooldown.gd")
const ABILITIES := preload("res://data/alchemy_abilities/alchemy_ability_data.gd")
const COMBAT_GUIDE := preload("res://ui/story_ui/combat_target_guide.gd")
const MAX_VISIBLE_SKILLS := 6
const POINT_AMBER := Color("#ffe17b")
const EVENT_PIN_GOLD := Color("#ffd75e")
const EVENT_PIN_DARK := Color("#292218")
const EVENT_PIN_RADIUS := 9.0
const EVENT_PIN_CLEARANCE := 19.0
const EVENT_PIN_EDGE := Vector2(25.0, 25.0)
const EVENT_PIN_INSET := Vector2(13.0, 13.0)
const ALCHEMY_KEY_READY := Color("#ffd470")
const POINT_PULSE_RATE := 3.6
const POINT_CAPTION_HEIGHT := 25.0
const POINT_ROW_GAP := 3.0
const UPGRADE_SLOT_GAP := 4.0
const UPGRADE_BUTTON_SIZE := Vector2(34.0, 25.0)

const QUALITY_METER := preload("res://scripts/quality_reaction_hud.gd")
const CATALYST_PANEL := preload("res://scripts/resonance_catalyst_panel.gd")
var quality_meter: QUALITY_METER
var field
var panel := ""
var map_bounds: Rect2
var slot_cooldowns: Array[SLOT_COOLDOWN] = []
var phase_caption: Label
var workshop_caption: Label
var skill_point_caption: Label
var skill_alchemy_ready_rim: Panel
var skill_alchemy_glint: Q_LEVEL_GLINT
var skill_upgrade_buttons: Array[Button] = []
var skill_upgrade_icon: Texture2D
var skill_upgrade_pulse := 0.0
var notice_default_y := 0.0

@onready var minimap: Control = $Right/Map
@onready var minimap_event_ink: Control = $Right/MapEventInk
@onready var overlay: ColorRect = $Overlay
@onready var title: Label = $Overlay/Frame/Content/Title
@onready var actions: VBoxContainer = $Overlay/Frame/Content/Scroll/Actions

func _ready() -> void:
	phase_caption = Label.new()
	phase_caption.name = "PacingPhase"
	phase_caption.position = Vector2(-230, 46)
	phase_caption.size = Vector2(664, 32)
	phase_caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	phase_caption.add_theme_font_size_override("font_size", 14)
	phase_caption.add_theme_color_override("font_color", Color("#f0dca9"))
	phase_caption.add_theme_color_override("font_shadow_color", Color("#10140f"))
	phase_caption.add_theme_constant_override("shadow_offset_x", 1)
	phase_caption.add_theme_constant_override("shadow_offset_y", 1)
	phase_caption.mouse_filter = Control.MOUSE_FILTER_IGNORE
	$Top.add_child(phase_caption)
	workshop_caption = Label.new()
	workshop_caption.name = "WorkshopItem"
	workshop_caption.position = Vector2(22, 22)
	workshop_caption.mouse_filter = Control.MOUSE_FILTER_IGNORE
	workshop_caption.add_theme_font_size_override("font_size", 15)
	workshop_caption.add_theme_color_override("font_color", Color("#f1e5c9"))
	workshop_caption.add_theme_color_override("font_outline_color", Color("#252928"))
	workshop_caption.add_theme_constant_override("outline_size", 4)
	add_child(workshop_caption)
	move_child(workshop_caption, overlay.get_index())
	$Bottom/Alchemy.pressed.connect(toggle_alchemy)
	$Bottom/Alchemy.tooltip_text = "技能炼制 [Q]"
	$Bottom/Alchemy.disabled = true
	_build_skill_alchemy_ready_rim()
	skill_alchemy_glint = Q_LEVEL_GLINT.new()
	$Bottom/Alchemy.add_child(skill_alchemy_glint)
	notice_default_y = $Notice.offset_top
	_build_skill_point_caption()
	$Bottom/Bag.pressed.connect(toggle_bag)
	minimap.draw.connect(draw_minimap)
	minimap_event_ink.draw.connect(draw_world_event_minimap_marker)
	minimap.item_rect_changed.connect(_place_minimap_event_ink)
	_place_minimap_event_ink()
	var plus := Image.create_empty(15, 15, false, Image.FORMAT_RGBA8)
	plus.fill_rect(Rect2i(6, 1, 3, 13), Color("#271e13"))
	plus.fill_rect(Rect2i(1, 6, 13, 3), Color("#271e13"))
	skill_upgrade_icon = ImageTexture.create_from_image(plus)
	for i in MAX_VISIBLE_SKILLS:
		var slot: TextureRect = get_node("Bottom/Slot%d" % i)
		var cooldown := SLOT_COOLDOWN.new()
		slot.add_child(cooldown)
		cooldown.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		slot_cooldowns.append(cooldown)
		_make_slot_upgrade_button(i, slot)

func _build_skill_alchemy_ready_rim() -> void:
	var frame: TextureRect = $Bottom/Alchemy/Frame
	skill_alchemy_ready_rim = Panel.new()
	skill_alchemy_ready_rim.name = "SkillPointReadyRim"
	skill_alchemy_ready_rim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	skill_alchemy_ready_rim.hide()
	var rim := StyleBoxFlat.new()
	rim.draw_center = false
	rim.border_color = POINT_AMBER
	rim.set_border_width_all(2)
	rim.set_corner_radius_all(8)
	skill_alchemy_ready_rim.add_theme_stylebox_override("panel", rim)
	frame.add_child(skill_alchemy_ready_rim)
	skill_alchemy_ready_rim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

func _build_skill_point_caption() -> void:
	skill_point_caption = Label.new()
	skill_point_caption.name = "SkillPoints"
	skill_point_caption.mouse_filter = Control.MOUSE_FILTER_IGNORE
	skill_point_caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	skill_point_caption.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	skill_point_caption.add_theme_font_size_override("font_size", 18)
	skill_point_caption.add_theme_color_override("font_color", POINT_AMBER)
	skill_point_caption.add_theme_color_override("font_outline_color", Color("#211a13"))
	skill_point_caption.add_theme_constant_override("outline_size", 4)
	skill_point_caption.hide()
	$Bottom.add_child(skill_point_caption)
	var first: Control = $Bottom/Slot0
	var last: Control = get_node("Bottom/Slot%d" % (MAX_VISIBLE_SKILLS - 1))
	first.item_rect_changed.connect(_place_skill_point_caption)
	last.item_rect_changed.connect(_place_skill_point_caption)
	_place_skill_point_caption()

func _place_skill_point_caption() -> void:
	var first: Control = $Bottom/Slot0
	var last: Control = get_node("Bottom/Slot%d" % (MAX_VISIBLE_SKILLS - 1))
	# Center the caption on the six actual skills, not on the tool buttons or XP rail.
	skill_point_caption.position = first.position + Vector2(0.0, -UPGRADE_SLOT_GAP - UPGRADE_BUTTON_SIZE.y - POINT_ROW_GAP - POINT_CAPTION_HEIGHT)
	skill_point_caption.size = Vector2(last.position.x + last.size.x - first.position.x, POINT_CAPTION_HEIGHT)

func _make_slot_upgrade_button(index: int, slot: Control) -> void:
	var button := Button.new()
	button.name = "UpgradeSkill%d" % index
	button.icon = skill_upgrade_icon
	button.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	button.accessibility_name = "升级技能"
	button.focus_mode = Control.FOCUS_NONE
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	button.mouse_filter = Control.MOUSE_FILTER_STOP
	button.disabled = true
	button.hide()
	$Bottom.add_child(button)
	button.add_theme_stylebox_override("normal", _upgrade_plate(Color("#e6ba62"), Color("#ffe7a1")))
	button.add_theme_stylebox_override("hover", _upgrade_plate(Color("#ffdc82"), Color("#fff0bc")))
	button.add_theme_stylebox_override("pressed", _upgrade_plate(Color("#c79646"), Color("#eac575")))
	button.add_theme_stylebox_override("disabled", _upgrade_plate(Color("#886f48"), Color("#a99163")))
	button.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	button.size = UPGRADE_BUTTON_SIZE
	skill_upgrade_buttons.append(button)
	_place_slot_upgrade_button(index, slot)
	slot.item_rect_changed.connect(_place_slot_upgrade_button.bind(index, slot))
	button.pressed.connect(_spend_point_on_slot.bind(index))

func _upgrade_plate(fill: Color, rim: Color) -> StyleBoxFlat:
	var plate := StyleBoxFlat.new()
	plate.bg_color = fill
	plate.border_color = rim
	plate.set_border_width_all(1)
	plate.set_corner_radius_all(3)
	plate.shadow_color = Color("#21190fc8")
	plate.shadow_size = 2
	plate.content_margin_left = 3.0
	plate.content_margin_right = 3.0
	plate.content_margin_top = 0.0
	plate.content_margin_bottom = 0.0
	return plate

func _place_slot_upgrade_button(index: int, slot: Control) -> void:
	var button := skill_upgrade_buttons[index]
	button.position = slot.position + Vector2((slot.size.x - button.size.x) / 2.0, -button.size.y - UPGRADE_SLOT_GAP)

func attach(world: Node2D, bounds: Rect2) -> void:
	field = world
	$Foot.max_value = float(world.max_health())
	map_bounds = bounds

func _process(delta: float) -> void:
	if not is_instance_valid(field):
		return
	$Top/Time.text = "%02d:%02d" % [floori(field.run_time / 60.0), int(field.run_time) % 60]
	var definition = field.level_catalog.find_level(field.level_id)
	phase_caption.text = "%s · %s" % [definition.display_name if definition else "战斗", field.combat_phase_name()]
	if _has_split_alchemy():
		phase_caption.text += " · 分裂炼金（等待首个技能）" if field.alchemy_system.skills.runtimes.is_empty() else " · 分裂炼金"
	$Right/Kills.text = str(field.kills)
	$Right/Coins.text = str(field.coins)
	$Right/KillsFrame.set_amount(field.kills)
	$Right/CoinsFrame.set_amount(field.coins)
	var brewing: bool = is_instance_valid(field.brew) and field.brew.blocks_world()
	phase_caption.visible = not field.stage_is_boss and not brewing
	if field.workshop_combat:
		var lines := PackedStringArray()
		var kit = field.workshop_combat
		if not kit.item.is_empty():
			var label := String(kit.item.get("name", ""))
			if kit.spent:
				label += " · 已耗尽"
			elif kit.flawed_started_at >= 0.0:
				label += " · 剩余 %d 秒" % ceili(maxf(0.0, 6.0 - kit.elapsed + kit.flawed_started_at))
			lines.append(label)
		if not kit.tracking_text.is_empty():
			lines.append(kit.tracking_text)
		workshop_caption.text = "\n".join(lines)
		workshop_caption.visible = not brewing and not field.ended
	var build = field.get("quality_battle")
	$Bottom.visible = not brewing and build == null
	$Notice.visible = not brewing
	$Notice/Text.text = field.hint.text
	var foot: Vector2 = field.project_dash_stamina_anchor()
	$Foot.max_value = field.max_health()
	$Foot.present(foot, field.hp, not brewing and not field.ended, delta)
	$Boss.visible = is_instance_valid(field.boss) and not field.ended and not field.boss_death and not is_instance_valid(field.boss_victory)
	if $Boss.visible:
		$Boss/Name.text = field.boss.display_name
		$Boss/Health.max_value = field.boss.max_hp
		$Boss/Health.value = field.boss.entry.hp
	skill_upgrade_pulse = fposmod(skill_upgrade_pulse + maxf(0.0, delta) * POINT_PULSE_RATE, TAU)
	if build != null:
		if not quality_meter:
			quality_meter = QUALITY_METER.new()
			add_child(quality_meter)
			move_child(quality_meter, overlay.get_index())
			quality_meter.setup(self)
		quality_meter.visible = not brewing and not field.ended
		if quality_meter.visible:
			quality_meter.refresh(self, build, 0.0 if get_tree().paused else delta)
		$Notice.offset_top = -224.0
		$Notice.offset_bottom = -194.0
	else:
		if quality_meter:
			quality_meter.hide()
		var required_xp: int = field.xp_needed()
		$Bottom/Level.text = "Lv.%d" % field.level
		$Bottom/XP.max_value = required_xp
		$Bottom/XP.value = field.xp
		$Bottom/XPText.text = "%d / %d" % [field.xp, required_xp]
		update_slots()
		_refresh_skill_point_readout(delta)
		$Bottom/Bag.disabled = _another_modal_has_input() or panel == "pause"
	minimap.queue_redraw()
	minimap_event_ink.queue_redraw()

func _has_split_alchemy() -> bool:
	return is_instance_valid(field.alchemy_system) and field.alchemy_system.skills.has_rune(ABILITIES.ABILITY_SPLIT)

func update_slots() -> void:
	var runtimes: Array = field.alchemy_system.skills.runtimes if is_instance_valid(field.alchemy_system) else []
	var shown_fusions := {}
	var can_spend_here: bool = _skill_actions_available() and field.has_method("can_skill_point_upgrade")
	for i in slot_cooldowns.size():
		var rank: Label = get_node("Bottom/Level%d" % i)
		var slot: TextureRect = get_node("Bottom/Slot%d" % i)
		var rt: SkillRuntime = runtimes[i] if i < runtimes.size() else null
		_sync_slot_upgrade(i, rt, can_spend_here)
		var fusion: Dictionary = field.alchemy_system.skills.fusion_for(rt) if rt != null else {}
		if not fusion.is_empty():
			var ingredient := shown_fusions.has(fusion.id)
			shown_fusions[fusion.id] = true
			slot_cooldowns[i].show_runtime(rt, fusion, field.alchemy_system.skills.chain_cooldowns.get(fusion.id, 0.0), ingredient)
			var partner: SkillRuntime = field.alchemy_system.skills.runtime_for(rt.fusion_partner)
			# The two occupied slots still upgrade independently; show both underlying ranks if they differ.
			rank.text = "Lv.%d" % rt.level if ingredient or partner == null or rt.level == partner.level else "Lv.%d/%d" % [rt.level, partner.level]
			if partner != null:
				slot.tooltip_text = "%s · 融合技\n%s\n%s Lv.%d ＋ %s Lv.%d" % [fusion.name, fusion.description, rt.base.name, rt.level, partner.base.name, partner.level]
			else:
				slot.tooltip_text = String(fusion.name)
			continue
		slot_cooldowns[i].show_runtime(rt)
		if rt != null:
			rank.text = "" if field.get("quality_battle") != null else "Lv.%d" % rt.level
			slot.tooltip_text = "%s · %s" % [rt.base.name, rt.base.attribute]
		else:
			rank.text = ""
			slot.tooltip_text = ""

func _sync_slot_upgrade(index: int, runtime: SkillRuntime, can_spend_here: bool) -> void:
	var button := skill_upgrade_buttons[index]
	var id := StringName(runtime.base.get("id", "")) if runtime != null else &""
	var enabled: bool = can_spend_here and not id.is_empty() and field.can_skill_point_upgrade(id)
	button.visible = enabled
	button.disabled = not enabled
	if not enabled:
		button.set_meta(&"skill_id", &"")
		return
	if button.get_meta(&"skill_id", &"") != id or int(button.get_meta(&"display_rank", -1)) != runtime.level:
		button.set_meta(&"skill_id", id)
		button.set_meta(&"display_rank", runtime.level)
		button.accessibility_name = "升级%s，消耗 1 技能点" % runtime.base.name
		button.tooltip_text = "%s · Lv.%d → Lv.%d\n消耗 1 技能点" % [runtime.base.name, runtime.level, runtime.level + 1]

func _spend_point_on_slot(index: int) -> void:
	if not _skill_actions_available() or not field.has_method("spend_skill_point_upgrade") or not is_instance_valid(field.alchemy_system):
		return
	var runtimes: Array = field.alchemy_system.skills.runtimes
	if index < 0 or index >= runtimes.size() or index >= skill_upgrade_buttons.size():
		return
	var button := skill_upgrade_buttons[index]
	var runtime: SkillRuntime = runtimes[index]
	var id := StringName(runtime.base.get("id", "")) if runtime != null else &""
	# Refuse a stale button press if a modal/skill swap changed the slot meanwhile.
	if not button.visible or button.disabled or id.is_empty() or button.get_meta(&"skill_id", &"") != id:
		return
	if field.spend_skill_point_upgrade(id):
		update_slots()
		_refresh_skill_point_readout()

func show_skill_point_gain() -> void:
	if quality_meter and field.get("quality_battle") != null:
		quality_meter.level_glint.on_level_gain()
	else:
		skill_alchemy_glint.on_level_gain()


func _refresh_skill_point_readout(delta := 0.0) -> void:
	if field.get("quality_battle") != null:
		if quality_meter and quality_meter.visible:
			quality_meter.refresh(self, field.quality_battle, delta)
		return
	var points := int(field.skill_points) if field.has_method("can_skill_point_upgrade") else 0
	skill_point_caption.visible = points > 0
	if points > 0:
		var text_value := "技能点 ×%d" % points
		if skill_point_caption.text != text_value:
			skill_point_caption.text = text_value
		skill_point_caption.modulate.a = 0.90 + 0.10 * sin(skill_upgrade_pulse)
	# The run hint normally lives above the tray; keep it readable above the new controls.
	var notice: Control = $Notice
	var hint_y := notice_default_y
	if skill_point_caption.visible:
		hint_y = minf(hint_y, $Bottom.offset_top + skill_point_caption.position.y - notice.size.y - 5.0)
	if not is_equal_approx(notice.offset_top, hint_y):
		var hint_height := notice.size.y
		notice.offset_top = hint_y
		notice.offset_bottom = hint_y + hint_height
	var can_open: bool = _skill_actions_available() and field.has_method("can_open_skill_alchemy") and field.can_open_skill_alchemy()
	var action: Button = $Bottom/Alchemy
	action.disabled = not can_open
	action.modulate.a = 1.0 if can_open else 0.53
	# Availability and unspent points are different: a paid draft can reopen at zero.
	var spotlight := can_open and points > 0
	var breath := pow(0.5 + 0.5 * sin(skill_upgrade_pulse), 1.65)
	skill_alchemy_ready_rim.visible = spotlight
	skill_alchemy_ready_rim.modulate.a = 0.40 + 0.60 * breath
	$Bottom/Alchemy/Key.self_modulate = ALCHEMY_KEY_READY.lightened(0.38 * breath) if spotlight else Color.WHITE
	skill_alchemy_glint.update_glint(delta, spotlight, points, breath)
	if not can_open:
		action.tooltip_text = "技能炼制 [Q] · 当前不可开启"
	elif not field.skill_draft.is_empty():
		action.tooltip_text = "继续技能炼制 [Q] · 查看已支付的候选"
	else:
		action.tooltip_text = "技能炼制 [Q] · 抽取或重抽消耗 1 技能点"

func map_point(at: Vector2) -> Vector2:
	return (at - map_bounds.position) / map_bounds.size * minimap.size

func _place_minimap_event_ink() -> void:
	# Dedicated layer above the frame retains the arrow and badge at the minimap edges.
	minimap_event_ink.position = minimap.position
	minimap_event_ink.size = minimap.size

func _tracked_minimap_event() -> Variant:
	if not is_instance_valid(field) or not field.stage_active or field.ended:
		return null
	var event = field.world_events
	return event if event != null and event.has_navigation_marker() else null

## Clamp only the badge, not the meaning of the position. In-map points inside
## the margin (or under the player cursor) keep a visible tether to the real point.
func world_event_minimap_marker() -> Dictionary:
	# The Wilds atlas projects terrain and event markers in the same map
	# window. A second legacy pin reprojects them against stale bounds.
	if is_instance_valid(field) and field.has_method("owns_world_event_minimap_markers") and field.owns_world_event_minimap_markers():
		return {}
	var event = _tracked_minimap_event()
	if event == null or not map_bounds.has_area():
		return {}
	var boss_marker := boss_gate_minimap_marker()
	return _combat_minimap_marker(event.center, boss_marker.get("point", Vector2.INF))

func _combat_minimap_marker(world_target: Vector2, other := Vector2.INF) -> Dictionary:
	var all := Rect2(Vector2.ZERO, minimap.size)
	var edge := all.grow_individual(-EVENT_PIN_EDGE.x, -EVENT_PIN_EDGE.y, -EVENT_PIN_EDGE.x, -EVENT_PIN_EDGE.y)
	if not edge.has_area():
		return {}
	var target := map_point(world_target)
	var origin := map_point(field.player.position)
	if not all.has_point(target):
		var ray_origin := origin.clamp(edge.position, edge.end)
		var bearing := (target - ray_origin).normalized()
		var pin := COMBAT_GUIDE.pin_position(target, ray_origin, edge)
		return {"point":COMBAT_GUIDE.separate_pin(pin, other, edge, 21.0),
			"heading":bearing, "pinned":true, "target":target, "displaced":false}
	var safe := all.grow_individual(-EVENT_PIN_INSET.x, -EVENT_PIN_INSET.y, -EVENT_PIN_INSET.x, -EVENT_PIN_INSET.y)
	var point := target.clamp(safe.position, safe.end)
	if origin.distance_to(point) < EVENT_PIN_CLEARANCE or (other.is_finite() and point.distance_to(other) < 21.0):
		var nearest := INF
		var offset_point := point
		for i in 16:
			for distance: float in [EVENT_PIN_CLEARANCE + 2.0, (EVENT_PIN_CLEARANCE + 2.0) * 1.55]:
				var candidate := (target + Vector2.from_angle(i * TAU / 16.0) * distance).clamp(safe.position, safe.end)
				var displacement := candidate.distance_squared_to(target)
				if origin.distance_to(candidate) >= EVENT_PIN_CLEARANCE and (not other.is_finite() or candidate.distance_to(other) >= 21.0) and displacement < nearest:
					nearest = displacement
					offset_point = candidate
		point = offset_point
	return {"point":point, "heading":Vector2.ZERO, "pinned":false,
		"target":target, "displaced":not target.is_equal_approx(point)}

func draw_world_event_minimap_marker() -> void:
	var marker := world_event_minimap_marker()
	if marker.is_empty():
		return
	var at: Vector2 = marker.point.round()
	var ink := minimap_event_ink
	if marker.displaced:
		var aim: Vector2 = marker.target
		# The player arrow stays visible: draw the tether to the exact point under it.
		var tip := aim
		var cursor := map_point(field.player.position)
		if tip.distance_to(cursor) < 7.0:
			tip += (at - tip).normalized() * 7.0
		ink.draw_line(at, tip, EVENT_PIN_DARK, 3.4, true)
		ink.draw_line(at, tip, EVENT_PIN_GOLD, 1.5, true)
		if aim.distance_to(cursor) >= 7.0:
			ink.draw_circle(aim, 2.3, EVENT_PIN_DARK, true, -1.0, true)
			ink.draw_circle(aim, 1.2, EVENT_PIN_GOLD, true, -1.0, true)
	elif marker.pinned:
		var bearing: Vector2 = marker.heading
		var wing := bearing.orthogonal() * 4.6
		var shoulder := at + bearing * 12.0
		var tip := at + bearing * 21.0
		ink.draw_line(at + bearing * 7.0, shoulder, EVENT_PIN_DARK, 4.0, true)
		ink.draw_line(at + bearing * 7.0, shoulder, EVENT_PIN_GOLD, 2.0, true)
		var pointer := PackedVector2Array([tip, shoulder + wing, shoulder - wing])
		ink.draw_colored_polygon(pointer, EVENT_PIN_GOLD)
		ink.draw_polyline(PackedVector2Array([pointer[0], pointer[1], pointer[2], pointer[0]]), EVENT_PIN_DARK, 2.6, true)
	var cap := Vector2(0, EVENT_PIN_RADIUS)
	var side := Vector2(EVENT_PIN_RADIUS, 0)
	var badge := PackedVector2Array([at - cap, at + side, at + cap, at - side, at - cap])
	ink.draw_polyline(badge, Color(EVENT_PIN_DARK, 0.94), 5.0, true)
	ink.draw_colored_polygon(badge.slice(0, 4), EVENT_PIN_GOLD)
	ink.draw_polyline(badge, Color("#fff1aa"), 1.0, true)
	# Fixed-pixel exclamation stays legible and identical on all HUD fonts.
	ink.draw_rect(Rect2(at + Vector2(-1, -5), Vector2(2, 6)), EVENT_PIN_DARK)
	ink.draw_rect(Rect2(at + Vector2(-1, 3), Vector2(2, 2)), EVENT_PIN_DARK)

func boss_gate_minimap_marker() -> Dictionary:
	if not is_instance_valid(field) or not field.portal_ready or (field.ended and not field.victory_return_gate) \
			or not field.portal_position.is_finite() or not map_bounds.has_area():
		return {}
	return _combat_minimap_marker(field.portal_position)

func _draw_boss_gate_minimap_marker() -> void:
	var marker := boss_gate_minimap_marker()
	if marker.is_empty():
		return
	var at: Vector2 = marker.point
	var cyan := Color("#8ce7ed")
	var dark := Color("#142e31")
	if marker.displaced:
		var origin := map_point(field.player.position)
		var tip: Vector2 = marker.target
		if origin.distance_to(tip) < 7.0:
			tip += tip.direction_to(at) * 7.0
		minimap.draw_line(at, tip, dark, 3.4, true)
		minimap.draw_line(at, tip, cyan, 1.5, true)
	var ring := PackedVector2Array()
	for i in range(25):
		var radial := Vector2.from_angle(TAU * float(i) / 24.0)
		ring.append(at + radial * Vector2(5.0, 8.5))
	minimap.draw_polyline(ring, dark, 5.0, true)
	minimap.draw_polyline(ring, cyan, 2.2, true)
	minimap.draw_circle(at - Vector2(0, 8.0), 1.7, Color("#defcfa"), true, -1.0, true)
	if marker.pinned:
		var dir: Vector2 = marker.heading
		var wing := dir.orthogonal() * 2.5
		var stem := at + dir * 7.0
		minimap.draw_colored_polygon(PackedVector2Array([at + dir * 10.0, stem + wing, stem - wing]), cyan)

func draw_minimap() -> void:
	if is_instance_valid(field) and field.has_method("draw_authored_minimap"):
		field.draw_authored_minimap(minimap)
		return
	if not is_instance_valid(field):
		return
	if field.is_infinite_field():
		map_bounds = Rect2(field.player.position - Vector2(640, 360), Vector2(1280, 720))
	minimap.draw_rect(Rect2(Vector2.ZERO, minimap.size), Color("#292820"))
	for tile in field.tiles:
		var bounds: Rect2 = tile.rect
		if not bounds.intersects(map_bounds):
			continue
		bounds = bounds.intersection(map_bounds)
		var path: String = tile.texture.resource_path
		var tone := Color("#4e5538")
		if path.ends_with("/dirt.png"):
			tone = Color("#7b6345")
		elif path.ends_with("/cobblestone.png"):
			tone = Color("#6c695a")
		minimap.draw_rect(Rect2(map_point(bounds.position), bounds.size / map_bounds.size * minimap.size), tone)
	for prop in field.props:
		if map_bounds.has_point(prop.position):
			minimap.draw_circle(map_point(prop.position), 1.8, Color("#242d20"))
	for enemy in field.enemies:
		if is_instance_valid(enemy.body) and map_bounds.has_point(enemy.body.position):
			minimap.draw_circle(map_point(enemy.body.position), 4.0 if enemy.boss else 2.4, Color("#e26d61"))
	var at := map_point(field.player.position)
	minimap.draw_colored_polygon(PackedVector2Array([at + Vector2(0, -6), at + Vector2(5, 5), at + Vector2(0, 2), at + Vector2(-5, 5)]), Color("#ffe3a1"))
	_draw_boss_gate_minimap_marker()

## Unhandled routing lets the focused crafting/choice window receive Q/B/Esc first.
func _another_modal_has_input() -> bool:
	if not is_instance_valid(field) or not is_instance_valid(field.brew) or field.ended:
		return true
	if field.brew.is_open() or (is_instance_valid(field.portal_dialog) and field.portal_dialog.visible):
		return true
	if field.has_method("skill_alchemy_open") and field.skill_alchemy_open():
		return true
	if field.has_node("StoryQueueOverlay") or (get_tree().paused and panel.is_empty()):
		return true
	return field.has_method("world_controls_blocked") and field.world_controls_blocked()

func _skill_actions_available() -> bool:
	return panel.is_empty() and not _another_modal_has_input()

func _unhandled_input(event: InputEvent) -> void:
	if _another_modal_has_input():
		return
	if event.is_action_pressed("alchemy"):
		if toggle_alchemy():
			get_viewport().set_input_as_handled()
	elif event.is_action_pressed("skill_bag") and panel != "pause":
		toggle_bag()
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("ui_cancel"):
		if panel.is_empty():
			open_panel("pause")
		else:
			close_panel()
		get_viewport().set_input_as_handled()

func toggle_alchemy() -> bool:
	if not _skill_actions_available() or not field.has_method("can_open_skill_alchemy") or not field.can_open_skill_alchemy():
		return false
	var toggled: bool = field.toggle_skill_alchemy()
	if toggled:
		_refresh_skill_point_readout()
	return toggled

func toggle_bag() -> void:
	if _another_modal_has_input():
		return
	if panel == "bag":
		close_panel()
	elif panel.is_empty():
		open_panel("bag")

func open_catalyst() -> bool:
	if not is_instance_valid(field) or not field._skill_economy_available() or _another_modal_has_input():
		return false
	if panel == "bag":
		close_panel()
	if not panel.is_empty():
		return false
	return CATALYST_PANEL.present(self,field)

func open_panel(kind: String) -> void:
	if kind not in ["pause","bag"]:
		return
	panel = kind
	var half_height := 99.0 if kind == "pause" else 150.0
	var half_width := 180.0
	$Overlay/Frame.offset_left = -half_width
	$Overlay/Frame.offset_right = half_width
	$Overlay/Frame.offset_top = -half_height
	$Overlay/Frame.offset_bottom = half_height
	get_tree().paused = true
	overlay.show()
	for item in actions.get_children():
		actions.remove_child(item)
		item.queue_free()
	if kind == "pause":
		title.text = "暂停"
		add_action("继续战斗", close_panel)
		add_action("返回开始界面", return_to_menu)
	else:
		title.text = "已装备技能 · 分裂炼金" if _has_split_alchemy() else "已装备技能"
		var skills: SkillManager = field.alchemy_system.skills if is_instance_valid(field.alchemy_system) else null
		var runtimes: Array = skills.runtimes if skills != null else []
		if field.get("quality_battle") != null:
			title.text = "出战技能"
			var build = field.quality_battle
			var order: Array = build.slot_order()
			if not build.catalyst_preview().is_empty():
				add_action("查看催化液", open_catalyst)
			for i in order.size():
				var id := String(order[i])
				var data = build.CATALOG
				var state := "已启用" if i < build.active.size() else "角色%d级启用" % i
				var mark: Dictionary = QUALITY_METER.QUALITY.MARKS[StringName(data.quality(id))]
				add_action("%s　%s · %s　%s%s" % [data.title(id), data.FAMILY_NAMES[data.family(id)], mark.label, "催化中" if id == build.temporary_skill else state, _equipped_rune_text(build.runes, id)], Callable())
			if build.runes.ten_bolt_slots:
				_show_ten_bolt_slots(build.runes)
			else:
				add_action("魔法弹　独立普攻%s" % _equipped_rune_text(build.runes, "magic_bolt"), Callable())
			add_action("关闭", close_panel)
			return
		if runtimes.is_empty():
			var empty := Label.new()
			empty.text = "升级获得新技能"
			empty.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			empty.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
			empty.custom_minimum_size.y = 42
			empty.add_theme_font_size_override("font_size", 15)
			empty.add_theme_color_override("font_color", Color("#ddc5a5"))
			actions.add_child(empty)
		for rt in runtimes:
			var fusion := skills.fusion_for(rt)
			var info := String(rt.base.attribute) if fusion.is_empty() else "融合为%s" % fusion.name
			add_action("%s  Lv.%d  ·  %s" % [rt.base.name, rt.level, info], Callable())
		if skills != null:
			var chain_names := PackedStringArray()
			var descriptions := PackedStringArray()
			for chain in skills.unlocked_chains():
				chain_names.append(chain.name)
				if chain.has("description"):
					descriptions.append("%s　%s" % [chain.name, chain.description])
			if not chain_names.is_empty():
				var note := Label.new()
				note.text = "已激活组合 · 不占槽\n%s" % "、".join(chain_names)
				if not descriptions.is_empty():
					note.mouse_filter = Control.MOUSE_FILTER_PASS
					note.tooltip_text = "\n".join(descriptions)
				note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
				note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
				note.add_theme_color_override("font_color", Color("#ddc5a5"))
				actions.add_child(note)
		add_action("返回战斗", close_panel)

func _equipped_rune_text(runes, host: String) -> String:
	var names := PackedStringArray()
	var source: String = runes.borrowed_owner if not runes.borrowed_skill.is_empty() and host == runes.borrowed_skill else host
	for uid in runes.slots.get(source, []):
		if runes.instances.has(uid):
			var item: Dictionary = runes.instances[uid]
			if host != source and not runes.supports(host,item.rune):
				continue
			names.append("%s%s" % [runes.NAMES[item.rune], ["Ⅰ", "Ⅱ", "Ⅲ"][int(item.level) - 1]])
	return "　" + "、".join(names) if not names.is_empty() else ""

func _show_ten_bolt_slots(runes) -> void:
	var title := Label.new()
	title.text = "魔法弹　十纹"
	actions.add_child(title)
	var grid := GridContainer.new()
	grid.columns = 5
	actions.add_child(grid)
	for i in runes.slots.magic_bolt.size():
		var uid: String = runes.slots.magic_bolt[i]
		var item: Dictionary = runes.instances.get(uid,{})
		var cell := Label.new()
		var value := "空位"
		if not item.is_empty():
			value = str(runes.NAMES[item.rune])+["Ⅰ","Ⅱ","Ⅲ"][int(item.level)-1]
		cell.text = "%02d  %s" % [i+1,value]
		cell.tooltip_text = cell.text
		cell.mouse_filter = Control.MOUSE_FILTER_PASS
		cell.add_theme_font_size_override("font_size",14)
		cell.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		cell.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		grid.add_child(cell)

func add_action(caption: String, callback: Callable) -> void:
	var button := Button.new()
	button.text = caption
	button.custom_minimum_size.y = 38
	button.disabled = not callback.is_valid()
	actions.add_child(button)
	if callback.is_valid():
		button.pressed.connect(callback)

func equip_skill(id: int) -> void:
	field.brew.equip_skill(id)
	open_panel("bag")

func close_panel() -> void:
	var catalyst := get_node_or_null("CatalystPreview") as CATALYST_PANEL
	if catalyst and not catalyst.is_queued_for_deletion():
		catalyst.dismiss()
	overlay.hide()
	panel = ""
	get_tree().paused = false

func return_to_menu() -> void:
	close_panel()
	field.leave_run(true)

extends Control

const BINDINGS := preload("res://scripts/settings/controls.gd")
const F := preload("res://scripts/hd2d/folio.gd")
const ICONS := preload("res://scripts/hd2d/rune_icons.gd")

const SKILLS := preload("res://data/brew_skills.gd").ROWS
const INGREDIENTS := preload("res://scripts/brew.gd").ICONS
const Q_LEVEL_GLINT := preload("res://ui/story_ui/q_level_glint.gd")
const SLOT_COOLDOWN := preload("res://scripts/skill_slot_cooldown.gd")
const ABILITIES := preload("res://data/alchemy_abilities/alchemy_ability_data.gd")
const COMPASS := preload("res://ui/combat/apothecary_instrument.gd")
const FIELD_CHART := preload("res://scripts/hd2d/cartography/field_chart.gd")
const QUEST_TYPE := preload("res://ui/story_ui/quest_hud.gd")
const MAX_VISIBLE_SKILLS := 6
const POINT_AMBER := Color("#ffe17b")
const EVENT_PIN_GOLD := Color("#ffd75e")
const EVENT_PIN_DARK := Color("#292218")
const EVENT_PIN_RADIUS := 9.0
const EVENT_PIN_CLEARANCE := 19.0
const EVENT_PIN_EDGE := 25.0
const EVENT_PIN_INSET := 13.0
const ALCHEMY_KEY_READY := Color("#ffd470")
const POINT_PULSE_RATE := 3.6
const POINT_CAPTION_HEIGHT := 25.0
const POINT_ROW_GAP := 3.0
const UPGRADE_SLOT_GAP := 4.0
const UPGRADE_BUTTON_SIZE := Vector2(34.0, 25.0)

const QUALITY_METER := preload("res://scripts/quality_reaction_hud.gd")
const HEALTH := preload("res://ui/story_ui/player_health_hud.gd")
const CATALYST_PANEL := preload("res://scripts/resonance_catalyst_panel.gd")
var quality_meter: QUALITY_METER
var _timed_calves: Array[Dictionary] = []
var field
var _area_at:=Vector2.ZERO
var _area_radii:=Vector2.ZERO
var _area_left:=0.0
var _area_quiet:=false
var panel := ""
var _pause_stats: Label
var map_bounds: Rect2
var _chart: FIELD_CHART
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
@onready var terrain_ink: Control = $Right/Map/Terrain
@onready var minimap_event_ink: Control = $Right/MapEventInk
@onready var overlay: ColorRect = $Overlay
@onready var title: Label = $Overlay/Frame/Content/Title
@onready var actions: VBoxContainer = $Overlay/Frame/Content/Scroll/Actions

func _pause_hint() -> String:
	return "%s 移动　%s 闪避　Esc 继续" % [BINDINGS.movement(), BINDINGS.label("dodge")]

static func critical_stats_text(source) -> String:
	return "暴击率 %d%%　暴击伤害为平时的 %d%%" % [
		roundi(source.critical_chance() * 100.0), roundi(source.critical_multiplier() * 100.0)]

func _refresh_bindings() -> void:
	if actions and actions.has_node("PauseBindings"):
		actions.get_node("PauseBindings").text = _pause_hint()
	$Right/MapHint.text = BINDINGS.label("world_map") + "  查看地图"
	$Bottom/Alchemy/KeyText.text = BINDINGS.label("alchemy", true)
	$Bottom/Bag/KeyText.text = BINDINGS.label("skill_bag", true)
	$Bottom/Bag.tooltip_text = "技能背包 [%s]" % BINDINGS.label("skill_bag")
	$Bottom/Alchemy.tooltip_text = "技能炼制 [%s]" % BINDINGS.label("alchemy")
	$Right/ControlsLegend/KeyText1.text = BINDINGS.label("dodge")
	$Right/ControlsLegend/KeyText3.text = BINDINGS.label("skill_bag", true)
	for i in BINDINGS.DIRECTIONS.size():
		$Right/ControlsLegend.get_node("MoveKeyText%d" % i).text = BINDINGS.label(BINDINGS.DIRECTIONS[i], true)

func _ready() -> void:
	F.veil(overlay)
	$Overlay/Frame.texture = null
	$Overlay/Frame/Grain.hide()
	$Overlay/Frame.draw.connect(F.draw_frame.bind($Overlay/Frame))
	$Overlay/Frame/Content.theme = get_tree().root.theme
	actions.minimum_size_changed.connect(_fit_folio)
	resized.connect(_fit_folio)
	title.add_theme_color_override("font_color", F.GOLD)
	title.add_theme_font_override("font", F.display_font())
	# Finish the 3D camera projection before placing the two actor gauges.
	process_priority = 22
	var boss_face := FontVariation.new()
	boss_face.base_font = QUEST_TYPE._serif_font()
	boss_face.variation_embolden = 0.73
	$Boss/Name.add_theme_font_override("font", boss_face)
	var figure_face := FontVariation.new()
	figure_face.base_font = $Boss/Percentage.get_theme_default_font()
	figure_face.variation_embolden = 0.4
	$Boss/Percentage.add_theme_font_override("font", figure_face)
	$Boss.draw.connect(_draw_manor)
	phase_caption = Label.new()
	phase_caption.name = "PacingPhase"
	phase_caption.position = Vector2(24,105)
	phase_caption.mouse_filter = Control.MOUSE_FILTER_IGNORE
	phase_caption.add_theme_font_size_override("font_size", 14)
	phase_caption.add_theme_color_override("font_color", Color("#f0dca9"))
	var plate := StyleBoxFlat.new()
	plate.bg_color = Color("#311e14ed")
	plate.border_color = Color("#aa9761")
	plate.set_border_width_all(1)
	plate.set_corner_radius_all(5)
	plate.set_content_margin_all(8.0)
	phase_caption.add_theme_stylebox_override("normal", plate)
	$Right/MapHint.add_theme_stylebox_override("normal", plate)
	phase_caption.hide()
	$Right/MapHint.hide()
	$Top.add_child(phase_caption)
	workshop_caption = Label.new()
	workshop_caption.name = "WorkshopItem"
	workshop_caption.position = Vector2(26, 111)
	workshop_caption.mouse_filter = Control.MOUSE_FILTER_IGNORE
	workshop_caption.add_theme_font_size_override("font_size", 15)
	workshop_caption.add_theme_color_override("font_color", Color("#f1e5c9"))
	workshop_caption.add_theme_color_override("font_outline_color", Color("#281710"))
	workshop_caption.add_theme_constant_override("outline_size", 4)
	add_child(workshop_caption)
	move_child(workshop_caption, overlay.get_index())
	$Bottom/Alchemy.pressed.connect(toggle_alchemy)
	BINDINGS.watch(self)
	$Bottom/Alchemy.disabled = true
	_build_skill_alchemy_ready_rim()
	skill_alchemy_glint = Q_LEVEL_GLINT.new()
	$Bottom/Alchemy.add_child(skill_alchemy_glint)
	notice_default_y = $Notice.offset_top
	_build_skill_point_caption()
	$Bottom/Bag.pressed.connect(toggle_bag)
	terrain_ink.draw.connect(draw_minimap)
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

func track_timed_calf(entry: Dictionary) -> void:
	# Copy the player's gauge layout and theme. Each copy owns its own shader and hit trail.
	var bar := $Foot.duplicate(Node.DUPLICATE_SCRIPTS) as HEALTH
	bar.name = "TimedCalfHealth%d" % entry.timed_elite_period
	bar.hide()
	add_child(bar)
	move_child(bar, $Foot.get_index())
	_timed_calves.append({"entry":entry, "bar":bar})

func _calf_head(art: Sprite2D) -> Vector2:
	# The calf's action sheets share one frame and foot pivot. Use its top edge
	# to clear the raised horns without bouncing the gauge on each stride.
	var frame := art.get_rect()
	if not is_instance_valid(field.hd_view):
		return art.get_global_transform_with_canvas() * Vector2(frame.get_center().x, frame.position.y)
	var world = field.hd_view.world_view
	var card: Sprite3D = world.actor_cards.get(art.get_instance_id())
	if not is_instance_valid(card) or not card.is_visible_in_tree():
		return Vector2.INF
	var top := card.to_global(Vector3(card.offset.x, card.offset.y + frame.size.y * 0.5, 0.0) * card.pixel_size)
	return Vector2.INF if world.camera.is_position_behind(top) else world.camera.unproject_position(top)

func _refresh_timed_calves(seconds: float) -> void:
	for i in range(_timed_calves.size() - 1, -1, -1):
		var entry: Dictionary = _timed_calves[i].entry
		var bar: HEALTH = _timed_calves[i].bar
		var body = entry.body
		if not is_instance_valid(body) or body.is_queued_for_deletion() or entry.hp <= 0.0 or not field.enemies.has(entry):
			_timed_calves.remove_at(i)
			bar.hide()
			bar.queue_free()
			continue
		var head := _calf_head(body.art)
		bar.visible = $Foot.visible and body.art.is_visible_in_tree() and get_viewport_rect().has_point(head)
		if bar.visible:
			bar.position = (head - Vector2(bar.size.x * 0.5, bar.size.y + 4.0)).round()
			bar.modulate.a = body.art.modulate.a
		bar.max_value = entry.max_hp
		bar.update_life(entry.hp, bar.visible, seconds)

# Both rings use the live camera, actual landing position and physical
# radii. They are below HUD controls and never take input or pause time.
func show_area_comparison(at:Vector2,before:float,after:float) -> void:
	if before<=0.0 or after<=before or not at.is_finite(): return
	_area_at=at
	_area_radii=Vector2(before,after)
	_area_left=1.1
	_area_quiet=preload("res://scripts/settings/graphics.gd").workshop_low_flash(get_node_or_null("/root/GameSettings"))
	queue_redraw()

func _draw() -> void:
	if _area_left<=0.0 or not is_instance_valid(field) or field.ended: return
	var a:=smoothstep(0.0,0.5,_area_left)
	var inv:=get_global_transform_with_canvas().affine_inverse()
	var tx:Transform2D=field.get_global_transform_with_canvas()
	var hd=field.hd_view
	for idx in 2:
		var path:=PackedVector2Array()
		for i in 41:
			var world:=_area_at+Vector2.from_angle(TAU*float(i)/40.0)*_area_radii[idx]
			var screen:Vector2=hd.screen_at(world) if is_instance_valid(hd) else tx*world
			if not screen.is_finite(): return
			path.append(inv*screen)
		var tint:=Color("ffd591") if idx==0 else Color("92ffe1")
		draw_polyline(path,Color("2e271c",a*0.68),4.0,true)
		draw_polyline(path,Color(tint,a*(0.7 if idx==0 else 1.0)),1.5 if idx==0 else 2.1,true)
		if idx==1 and not _area_quiet:
			for i in 4: draw_circle(path[(i*10+int((1.1-_area_left)*8.0))%40],3.0,Color(tint,a),true,-1.0,true)

func _process(delta: float) -> void:
	if not is_instance_valid(field):
		return
	if _area_left>0 and not get_tree().paused:
		_area_left=maxf(0.0,_area_left-delta)
		queue_redraw()
	if panel == "pause":
		# Editor overrides can change while the pause menu stays open.
		_pause_stats.text = critical_stats_text(field)
	var brewing: bool = is_instance_valid(field.brew) and field.brew.blocks_world()
	_refresh_traveler(brewing)
	var build = field.get("quality_battle")
	var lines := PackedStringArray()
	if field.workshop_combat:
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
	if build and field.trial_battle:
		var effects:=PackedStringArray()
		if field.level_id==&"greyford_01_boss" and is_instance_valid(field.boss) and field.boss.mist_hunt:
			var room=field.boss.manor
			var trigger:="共鸣" if build.active.size()==5 else "双药"
			if room and room.root_repeat:
				lines.append("冷滴 · 下批冰封" if build.root_tone=="trace" else "热滴 · 下批灼伤")
			elif build.root_tone!="" and build.root_waves==0:
				lines.append(build.root_effect())
			elif build.root_waves==1 and build.root_primed():
				lines.append(trigger+"可再激活一次白根")
			if build.root_area()!="" and field.boss_fight_seconds<15.0:
				lines.append(build.ground_tip())
			if field.boss_fight_seconds<9.0:
				var label:="击倒稻草人会反伤"
				if build.active.size()==5: label="共鸣染绿 3 份 · 绿穗反噬"
				elif preload("res://scripts/trial_battle.gd").can_react(build.active): label="双药染绿 2 份 · 绿穗反噬"
				lines.append(label+"   H 详解")
		if field.level_id==&"trade_road_02_boss":
			if build.film_charges>0:
				var progress:String="共鸣" if build.active.size()>=5 else "反应或 %d/12"%build.film_hits
				effects.append("%s ×%d · %s"%[build.film_label(),build.film_charges,progress])
			if build.film_heat>0: effects.append("焰镀待发 +%d"%build.film_heat)
		if build.assay_ward>0: effects.append("滴试护膜 %d"%ceili(build.assay_ward))
		if build.seal>0:
			var source:="封签" if build.spring!="clear" else ("苔膜" if build.planned.is_empty() else "封签与苔膜")
			effects.append("%s 剩 %s"%[source,String.num(build.seal,1).trim_suffix(".0")])
		if build.gate_brew=="reserve": effects.append("回春露 · 缺 24 生命时喝")
		if build.gate_brew=="ward" and is_instance_valid(field.boss):
			effects.append("凝甲 · 下次抵挡 14" if field.boss.ward_ready else "双药反应可凝甲")
		elif build.gate_brew=="boil": effects.append("烈沸液 · 反应间隔 3 秒")
		if is_instance_valid(field.boss) and field.boss.quenched: effects.append("淬火 · 双药击中首领 +24")
		if build.spring=="spark": effects.append("泉水催化 +50%")
		if not effects.is_empty(): lines.append("  /  ".join(effects))
	workshop_caption.text = "\n".join(lines)
	workshop_caption.visible = not brewing and not field.ended
	$Bottom.visible = not brewing and build == null
	$Notice.visible = not brewing
	$Notice/Text.text = field.hint.text
	var foot: Vector2 = field.project_dash_stamina_anchor()
	$Foot.max_value = field.max_health()
	var seconds := 0.0 if get_tree().paused else delta
	$Foot.present(foot, field.hp, field.stage_active and not brewing and not field.ended, seconds)
	_refresh_timed_calves(seconds)
	var boss_active: bool = is_instance_valid(field.boss) and not field.ended and not field.boss_death and not is_instance_valid(field.boss_victory)
	if $Boss.visible and not boss_active:
		$Boss/Health.update_life(0.0,false,0.0)
	$Boss.visible = boss_active
	if $Boss.visible:
		$Boss/Name.text = field.boss.display_name
		if field.boss.manor: $Boss.queue_redraw()
		# The outskirts teach the attack cues without a hover gesture.
		var hovered := get_viewport().gui_get_hovered_control()
		var inspecting := hovered == $Boss or hovered == $Boss/Percentage
		$Notice.visible = not brewing and (field.boss.preparation > 0.0 or inspecting or field.boss.mist_hunt or field.boss.manor != null)
		$Boss/Health.max_value = field.boss.max_hp
		$Boss/Health.update_life(field.boss.entry.hp,true,seconds)
		$Boss/Percentage.text = field.boss.health_label()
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
		$Notice.position.y = 69.0 if boss_active else size.y - 224.0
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
	if minimap.visible:
		terrain_ink.queue_redraw()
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
	if field.get("quality_battle") == null:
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
	if $Boss.visible:
		hint_y = 69.0 - size.y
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
		action.tooltip_text = "技能炼制 [" + BINDINGS.label("alchemy") + "] · 当前不可开启"
	elif not field.skill_draft.is_empty():
		action.tooltip_text = "继续技能炼制 [" + BINDINGS.label("alchemy") + "] · 查看已支付的候选"
	else:
		action.tooltip_text = "技能炼制 [" + BINDINGS.label("alchemy") + "] · 抽取或重抽消耗 1 技能点"

func _refresh_traveler(brewing: bool) -> void:
	var definition = field.level_catalog.find_level(field.level_id)
	var title_text := String(definition.display_name) if definition else "战斗"
	var survey = field.get("topology_ui")
	var can_inspect: bool = not brewing and not field.ended and panel.is_empty() and not get_tree().paused
	var cursor := get_local_mouse_position()
	var location: Label = $Top/Location
	var region := title_text.get_slice(" · ", 1).trim_suffix(" Boss") if title_text.begins_with("第") else title_text
	var details := "%s · %s" % [title_text, field.combat_phase_name()]
	if is_instance_valid(survey) and survey.has_method("hud_region"):
		region = survey.hud_region()
		details = survey.hud_details()
	if _has_split_alchemy():
		details += " · 分裂炼金（等待首个技能）" if field.alchemy_system.skills.runtimes.is_empty() else " · 分裂炼金"
	if phase_caption.text != details:
		phase_caption.text = details
		phase_caption.reset_size()
	phase_caption.visible = can_inspect and $Top.get_rect().has_point(cursor)
	workshop_caption.position.y = 111.0 + (phase_caption.size.y + 6.0 if phase_caption.visible else 0.0)
	var gathering = field.get("quality_gathering")
	if is_instance_valid(gathering) and gathering.status.visible:
		gathering.status.position.y = workshop_caption.position.y
		if workshop_caption.visible and not workshop_caption.text.is_empty():
			gathering.status.position.y += workshop_caption.size.y+6.0

	# The divider follows the measured region name, including dynamic Wilds regions.
	location.text = region
	var divider := location.position.x + location.get_combined_minimum_size().x + 24.0
	var fighting:bool=is_instance_valid(field.boss) and (field.stage_is_boss or $Boss.visible)
	var seconds:float=field.boss_fight_seconds if fighting else field.run_time
	$Top/ClockFrame.size.x = divider + (138.0 if fighting else 92.0)
	$Top/Time.position.x = divider + 16.0
	$Top/Time.text = ("首领 " if fighting else "")+"%02d:%02d" % [floori(seconds/60.0),int(seconds)%60]
	var terrain: Label = $Top/Terrain
	terrain.visible = field.has_method("terrain_level_for") and field.arena_gate.is_empty()
	if terrain.visible:
		var level: int = field.terrain_level_for(field.active_key)
		terrain.position.x = divider + 96.0
		terrain.text = "地形 Lv.%d" % level
		terrain.modulate = Color("#ffa79a") if level >= field.level + 2 else Color("#dfedcf")
	$Top.size.x = terrain.position.x + terrain.size.x if terrain.visible else divider + 92.0

	var x := _set_trip_count(42.0, field.kills, $Right/Kills, $Right/KillsIcon, $Right/KillsFrame)
	x = _set_trip_count(x, field.coins, $Right/Coins, $Right/CoinsIcon, $Right/CoinsFrame)
	_set_trip_count(x, field._run_mat_total(), $Right/Materials, $Right/MaterialsIcon, $Right/MaterialsFrame)
	# The authored Wilds arena still needs its return-gate marker. A separate
	# campaign Boss room has no map objective until its victory gate appears.
	minimap.visible = not field.stage_is_boss or field.victory_return_gate
	$Right/MapFrame.visible = minimap.visible
	minimap_event_ink.visible = minimap.visible
	var hint: Label = $Right/MapHint
	var center := minimap.get_rect().get_center()
	hint.position.x = center.x - hint.size.x * 0.5
	hint.visible = can_inspect and is_instance_valid(survey) and minimap.visible and $Right.get_local_mouse_position().distance_to(center) <= minimap.size.x * 0.5

func _set_trip_count(x: float, amount: int, label: Label, icon: TextureRect, frame: Control) -> float:
	icon.position.x = x - icon.size.x * 0.5
	frame.position.x = x - frame.size.x * 0.5
	frame.set_amount(amount)
	label.text = str(amount)
	label.position.x = x + icon.size.x * 0.5 + 6.0
	return maxf(x + 74.0, label.position.x + label.get_combined_minimum_size().x + 26.0)

# Shared by event text and the quick cauldron. The hover card and the
# occasional workshop reminder both reserve space only while they are open.
func traveler_rect() -> Rect2:
	var bounds: Rect2 = $Top.get_global_rect()
	if phase_caption.visible:
		bounds = bounds.merge(phase_caption.get_global_rect())
	if workshop_caption.visible and not workshop_caption.text.is_empty():
		bounds = bounds.merge(workshop_caption.get_global_rect())
	var gathering = field.get("quality_gathering")
	if is_instance_valid(gathering) and gathering.status.is_visible_in_tree():
		bounds = bounds.merge(gathering.status.get_global_rect())
	return bounds

func _map_scale() -> float:
	if field.is_infinite_field():
		return minimap.size.x / maxf(map_bounds.size.x, 1.0)
	return COMPASS.page_frame(minimap.size, map_bounds.size).size.x / maxf(map_bounds.size.x, 1.0)

func map_point(at: Vector2) -> Vector2:
	return minimap.size * 0.5 + (at - map_bounds.get_center()) * _map_scale()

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
	var center := minimap.size * 0.5
	var radius := minf(center.x, center.y)
	if radius <= EVENT_PIN_EDGE:
		return {}
	var target := map_point(world_target)
	var origin := map_point(field.player.position)
	if not Rect2(Vector2.ZERO, minimap.size).has_point(target):
		var bearing := origin.direction_to(target)
		var limit := radius - EVENT_PIN_EDGE
		# Circular lens: intersect the bearing ray with its safe radius, even
		# in a finite arena where the player isn't in the center.
		var start := (origin - center).limit_length(limit)
		var dot := start.dot(bearing)
		var distance := sqrt(maxf(0.0, dot * dot + limit * limit - start.length_squared())) - dot
		var radial := start + bearing * distance
		if other.is_finite() and (center + radial).distance_to(other) < 21.0:
			var side := signf((other - center).angle_to(radial))
			radial = radial.rotated((1.0 if side == 0.0 else side) * PI / 5.0)
		return {"point":center + radial, "heading":bearing, "pinned":true, "target":target, "displaced":false}
	var safe := radius - EVENT_PIN_INSET
	var point := center + (target - center).limit_length(safe)
	if origin.distance_to(point) < EVENT_PIN_CLEARANCE or (other.is_finite() and point.distance_to(other) < 21.0):
		var nearest := INF
		var offset_point := point
		for i in 16:
			for separation: float in [EVENT_PIN_CLEARANCE + 2.0, (EVENT_PIN_CLEARANCE + 2.0) * 1.55]:
				var candidate := center + (target - center + Vector2.from_angle(i * TAU / 16.0) * separation).limit_length(safe)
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
		var center := minimap.size * 0.5
		var aim: Vector2 = center + (Vector2(marker.target) - center).limit_length(minf(center.x, center.y) - 3.0)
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

func _draw_manor() -> void:
	if not is_instance_valid(field) or not is_instance_valid(field.boss): return
	var room=field.boss.manor
	if not room or not field.boss.mist_hunt: return
	var panel:Control=$Boss
	var font:=get_theme_default_font()
	var left:=""
	var right:=""
	var mint:=Color("98ffe2")
	var amber:=Color("ffcf7f")
	if room.shield>0.0:
		left="护盾 %d"%ceili(room.shield)
		right="%.1f 秒后消散"%room._ward_left
		var ratio:=clampf(room.shield/(field.boss.max_hp*room.WARD_SHARE*room.SLOT_ROLES.size()),0,1)
		panel.draw_rect(Rect2(22,31,108,4),Color("372519"))
		panel.draw_rect(Rect2(22,31,108*ratio,4),Color("ffcf7f"))
	elif not room.members.is_empty():
		left="绿穗 %d / %d"%[room.stained,room.members.size()]
		right="收租 %.1f 秒"%room.rent_seconds()
		for i in room.members.size():
			var at:=Vector2(32+i*17,33)
			var tint:=mint if i<room.stained else amber
			panel.draw_line(at+Vector2(0,3),at-Vector2(0,4),tint,1.6,true)
			panel.draw_line(at,at+Vector2(-4,-3),tint,2.5,true)
			panel.draw_line(at+Vector2(0,-1),at+Vector2(4,-4),tint,2.5,true)
			if i<room.stained: panel.draw_circle(at+Vector2(0,-5),2.1,mint)
	else: return
	for item in [[Vector2(22,22),left],[Vector2(255,27),right]]:
		panel.draw_string_outline(font,item[0],item[1],HORIZONTAL_ALIGNMENT_CENTER,108,14,4,Color("271513"))
		panel.draw_string(font,item[0],item[1],HORIZONTAL_ALIGNMENT_CENTER,108,14,mint if room.stained>0 else amber)

func _draw_boss_gate_minimap_marker() -> void:
	var marker := boss_gate_minimap_marker()
	if marker.is_empty():
		return
	var at: Vector2 = marker.point
	var cyan := Color("#8ce7ed")
	var dark := Color("#291811")
	if marker.displaced:
		var origin := map_point(field.player.position)
		var tip: Vector2 = marker.target
		if origin.distance_to(tip) < 7.0:
			tip += tip.direction_to(at) * 7.0
		terrain_ink.draw_line(at, tip, dark, 3.4, true)
		terrain_ink.draw_line(at, tip, cyan, 1.5, true)
	var ring := PackedVector2Array()
	for i in range(25):
		var radial := Vector2.from_angle(TAU * float(i) / 24.0)
		ring.append(at + radial * Vector2(5.0, 8.5))
	terrain_ink.draw_polyline(ring, dark, 5.0, true)
	terrain_ink.draw_polyline(ring, cyan, 2.2, true)
	terrain_ink.draw_circle(at - Vector2(0, 8.0), 1.7, Color("#defcfa"), true, -1.0, true)
	if marker.pinned:
		var dir: Vector2 = marker.heading
		var wing := dir.orthogonal() * 2.5
		var stem := at + dir * 7.0
		terrain_ink.draw_colored_polygon(PackedVector2Array([at + dir * 10.0, stem + wing, stem - wing]), cyan)

func draw_minimap() -> void:
	if not is_instance_valid(field):
		return
	if field.has_method("draw_authored_minimap"):
		field.draw_authored_minimap(terrain_ink)
		return
	if field.is_infinite_field():
		map_bounds = Rect2(field.player.position - Vector2(640, 640), Vector2(1280, 1280))
	if not _chart:
		_chart = FIELD_CHART.new()
	_chart.draw(self)
	for enemy in field.enemies:
		if is_instance_valid(enemy.body) and map_bounds.has_point(enemy.body.position):
			COMPASS.draw_contact(terrain_ink, map_point(enemy.body.position), enemy.boss)
	COMPASS.draw_player(terrain_ink, map_point(field.player.position), field.player.direction)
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
	if GameSettings.panel_open() or _another_modal_has_input():
		return
	if field.get("quality_battle") == null and event.is_action_pressed("alchemy"):
		if toggle_alchemy():
			get_viewport().set_input_as_handled()
	elif field.get("quality_battle") == null and event.is_action_pressed("skill_bag") and panel != "pause":
		toggle_bag()
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("ui_cancel"):
		if panel.is_empty():
			open_panel("pause")
		else:
			close_panel()
		get_viewport().set_input_as_handled()

func toggle_alchemy() -> bool:
	if not _skill_actions_available() or field.get("quality_battle") != null or not field.has_method("can_open_skill_alchemy") or not field.can_open_skill_alchemy():
		return false
	var toggled: bool = field.toggle_skill_alchemy()
	if toggled:
		_refresh_skill_point_readout()
	return toggled

func toggle_bag() -> void:
	if _another_modal_has_input() or field.get("quality_battle") != null:
		return
	if panel == "bag":
		close_panel()
	elif panel.is_empty():
		open_panel("bag")

func open_rune_editor(host: String) -> void:
	if _skill_actions_available() and not GameSettings.panel_open() and field.has_method("open_rune_editor"):
		field.open_rune_editor(host)

func open_reaction_details() -> void:
	if _skill_actions_available() and not GameSettings.panel_open() and field.get("quality_battle") != null and field._skill_economy_available():
		open_panel("resonance")

func open_catalyst() -> bool:
	if not is_instance_valid(field) or not field._skill_economy_available() or _another_modal_has_input():
		return false
	if panel in ["bag", "resonance"]:
		close_panel()
	if not panel.is_empty():
		return false
	return CATALYST_PANEL.present(self,field)

func _fit_folio() -> void:
	if not overlay.visible or not is_inside_tree():
		return
	var frame := $Overlay/Frame as Control
	var title_area := title.get_combined_minimum_size().y + 14
	var padding := 48
	var height := ceilf((actions.get_combined_minimum_size().y + title_area + padding) * .5)
	height = minf(height, size.y * .5 - 20)
	frame.offset_top = -height
	frame.offset_bottom = height


func open_panel(kind: String) -> void:
	# Historical callers inspect the current build through "bag".
	if kind == "bag" and field.get("quality_battle") != null:
		kind = "resonance"
	if kind not in ["pause","bag","resonance"] or (kind == "resonance" and field.get("quality_battle") == null):
		return
	panel = kind
	var half_height := 155.0 if kind == "pause" else 150.0
	var half_width := 180.0
	if kind == "resonance":
		half_width = minf(342.0,size.x*.5-20)
		var rows: int = field.quality_battle.planned.size()
		half_height = minf(maxf(185.0,120.0+rows*24.0+(25 if not field.quality_battle.catalyst.is_empty() else 0)),size.y*.5-20)
	$Overlay/Frame.offset_left = -half_width
	$Overlay/Frame.offset_right = half_width
	$Overlay/Frame.offset_top = -half_height
	$Overlay/Frame.offset_bottom = half_height
	get_tree().paused = true
	overlay.show()
	_fit_folio.call_deferred()
	for item in actions.get_children():
		actions.remove_child(item)
		item.queue_free()
	if kind == "pause":
		title.text = "暂停"
		_pause_stats = Label.new()
		_pause_stats.name = "CriticalStats"
		_pause_stats.text = critical_stats_text(field)
		_pause_stats.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_pause_stats.add_theme_font_size_override("font_size",15)
		_pause_stats.add_theme_color_override("font_color", F.HONEY)
		actions.add_child(_pause_stats)
		var keys := Label.new()
		keys.name = "PauseBindings"
		keys.text = _pause_hint()
		keys.add_theme_font_size_override("font_size",15)
		keys.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		actions.add_child(keys)
		add_action("继续战斗", close_panel)
		add_action("设置", GameSettings.open_panel)
		add_action("返回开始界面", return_to_menu)
	else:
		title.text = "已装备技能 · 分裂炼金" if _has_split_alchemy() else "已装备技能"
		var skills: SkillManager = field.alchemy_system.skills if is_instance_valid(field.alchemy_system) else null
		var runtimes: Array = skills.runtimes if skills != null else []
		if kind == "resonance":
			var build = field.quality_battle
			var order: Array = build.slot_order()
			var reaction := Label.new()
			if not build.recipe.is_empty():
				var current: Dictionary = build.last if build.window_left > 0.0 else build.recipe
				title.text = "%s共鸣 · %s　%s" % [build.CATALOG.FAMILY_NAMES[current.family],current.label,build.REACTIONS.ratio(current)]
				reaction.text = build.REACTIONS.full_text(current)
			elif field.trial_battle and field.save.has_section_key("trial","starter") and order.size()<5:
				var details:=preload("res://scripts/trial_battle.gd").pair_summary(order,true)
				title.text="双药反应 · 已触发 %d 次"%build.pair_hits if not details.is_empty() else "药剂搭配"
				reaction.text=(details+"\n"+preload("res://scripts/trial_battle.gd").mix_rule(build.gate_brew=="boil") if not details.is_empty() else "迷雾瓶配魂针能回血，配火焰足迹能蒸爆。")+"\n带满五招后改为炼金共鸣。"
			else:
				title.text = "共鸣空瓶 · %d / 5" % order.size()
				reaction.text = "携带五个技能出战即可触发炼金共鸣。魔法弹不占出战槽。"
			reaction.add_theme_font_size_override("font_size",14)
			reaction.add_theme_color_override("font_color",Color("#f8dfaa"))
			reaction.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			reaction.custom_minimum_size.x = 274
			actions.add_child(reaction)
			if not build.catalyst_preview().is_empty():
				add_action("查看催化液", open_catalyst)
				actions.get_child(-1).name = "InspectCatalyst"
			for i in order.size():
				var id := String(order[i])
				var data = build.CATALOG
				var state := " · 催化中" if id == build.temporary_skill else ""
				var mark: Dictionary = QUALITY_METER.QUALITY.MARKS[StringName(data.quality(id))]
				add_action("%s　%s · %s%s　%s" % [data.title(id), data.FAMILY_NAMES[data.family(id)], mark.label, state, _equipped_rune_text(build.runes, id)], Callable())
				var row := actions.get_child(-1) as Button
				_host_icon(row, id)
				var edge := row.get_theme_stylebox("disabled").duplicate() as StyleBoxFlat
				edge.border_width_left = 4
				edge.border_color = data.COLORS[data.family(id)]
				row.add_theme_stylebox_override("disabled",edge)
			if build.runes.ten_bolt_slots:
				_show_ten_bolt_slots(build.runes)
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
	var slots: Array = runes.slots.get(source, [])
	if slots.is_empty():
		return ""
	for uid in slots:
		if runes.instances.has(uid):
			var item: Dictionary = runes.instances[uid]
			if host != source and not runes.supports(host,item.rune):
				continue
			names.append("%s%s" % [runes.NAMES[item.rune], ["Ⅰ", "Ⅱ", "Ⅲ"][int(item.level) - 1]])
	var count := "　%s %d/%d" % ["符文" if host==source else "生效",names.size(),slots.size()]
	return count if names.is_empty() else count+"　"+"、".join(names)

func _host_icon(button: Button, id: StringName) -> void:
	var glyph := ICONS.host_texture(id)
	if not glyph:
		return
	button.icon = glyph
	button.add_theme_constant_override("icon_max_width", 28)
	button.add_theme_constant_override("h_separation", 9)
	button.add_theme_color_override("icon_disabled_color", Color.WHITE)


func _show_ten_bolt_slots(runes) -> void:
	var slots: Array = runes.slots.magic_bolt
	var title := Label.new()
	title.text = "魔法弹　·　已装 %d / %d" % [slots.size()-slots.count(""),slots.size()]
	title.add_theme_color_override("font_color", F.GOLD)
	actions.add_child(title)
	var grid := GridContainer.new()
	grid.columns = 5
	actions.add_child(grid)
	for i in slots.size():
		var uid: String = slots[i]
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
		var card := F.plate(F.INK, F.EDGE)
		card.content_margin_left = 26
		cell.add_theme_stylebox_override("normal", card)
		if not item.is_empty():
			var sigil := TextureRect.new()
			sigil.texture = ICONS.texture(StringName(item.rune))
			sigil.mouse_filter = Control.MOUSE_FILTER_IGNORE
			sigil.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			sigil.position = Vector2(3,3)
			sigil.size = Vector2(20,20)
			cell.add_child(sigil)
		else:
			cell.add_theme_color_override("font_color", F.MUTED)
		grid.add_child(cell)

func add_action(caption: String, callback: Callable) -> void:
	var button := Button.new()
	button.text = caption
	button.custom_minimum_size.y = 38
	button.disabled = not callback.is_valid()
	F.action(button, callback == close_panel, 17)
	if panel == "resonance" and button.disabled:
		button.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		button.alignment = HORIZONTAL_ALIGNMENT_LEFT
		button.add_theme_color_override("font_disabled_color",Color("#e7e9d7"))
		button.custom_minimum_size.x = 274
		button.add_theme_font_size_override("font_size",15)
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

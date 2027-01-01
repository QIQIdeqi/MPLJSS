extends Control

const BINDINGS := preload("res://scripts/settings/controls.gd")
const F := preload("res://scripts/hd2d/folio.gd")
const ICONS := preload("res://scripts/hd2d/rune_icons.gd")

const DUEL_FX := preload("res://scripts/manor/duel_fx.gd")
const COMPASS := preload("res://ui/combat/apothecary_instrument.gd")
const FIELD_CHART := preload("res://scripts/hd2d/cartography/field_chart.gd")
const QUEST_TYPE := preload("res://ui/story_ui/quest_hud.gd")
const TRIAL := preload("res://scripts/run/trial_rules.gd")
const EVENT_PIN_GOLD := Color("#ffd75e")
const EVENT_PIN_DARK := Color("#292218")
const EVENT_PIN_RADIUS := 9.0
const EVENT_PIN_CLEARANCE := 19.0
const EVENT_PIN_EDGE := 25.0
const EVENT_PIN_INSET := 13.0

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
@onready var _folio := preload("res://ui/combat/battle_folio.gd").new()
var _leave_confirm: ConfirmationDialog
var map_bounds: Rect2
var _chart: FIELD_CHART
var phase_caption: Label
var workshop_caption: Label
var _trial_complete: QUEST_TYPE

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
	$Right/ControlsLegend/KeyText1.text = BINDINGS.label("dodge")
	$Right/ControlsLegend/KeyText3.text = BINDINGS.label("skill_bag", true)
	for i in BINDINGS.DIRECTIONS.size():
		$Right/ControlsLegend.get_node("MoveKeyText%d" % i).text = BINDINGS.label(BINDINGS.DIRECTIONS[i], true)

func _ready() -> void:
	F.veil(overlay)
	$Overlay/Frame.texture = null
	$Overlay/Frame/Grain.hide()
	overlay.add_child(_folio)
	overlay.move_child(_folio,0)
	_folio.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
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
	BINDINGS.watch(self)
	terrain_ink.draw.connect(draw_minimap)
	minimap_event_ink.draw.connect(draw_world_event_minimap_marker)
	minimap.item_rect_changed.connect(_place_minimap_event_ink)
	_place_minimap_event_ink()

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
	var brewing: bool = field.skill_alchemy_open()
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
		if field.level_id==&"greyford_01_boss" and is_instance_valid(field.boss) and field.boss.mist_hunt and not (field.boss.manor and field.boss.manor.duel):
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
	if field.victory_return_gate and field.level_id == TRIAL.MANOR:
		if not _trial_complete:
			_trial_complete = QUEST_TYPE.new()
			_trial_complete.name = "TrialComplete"
			_trial_complete.content_origin = Vector2(35, 112)
			add_child(_trial_complete)
			move_child(_trial_complete, overlay.get_index())
			_trial_complete.present(TRIAL.END_TEXT, "", "trial_complete", false)
		_trial_complete.visible = not field.victory_summary_open() and not field.story_leave_busy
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
	if minimap.visible:
		terrain_ink.queue_redraw()
	minimap_event_ink.queue_redraw()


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
	if not room: return
	if room.duel:
		DUEL_FX.hud($Boss,get_theme_default_font(),room.duel)
		return
	if not field.boss.mist_hunt: return
	var panel:Control=$Boss
	var font:=get_theme_default_font()
	var left:=""
	var right:=""
	var mint:=Color("98ffe2")
	var amber:=Color("ffcf7f")
	if room.shield>0.0:
		left="护盾 %d"%ceili(room.shield)
		right="%.1f 秒后消散"%room._ward_left
		var ratio:=clampf(room.shield/(room.reference_hp()*room.WARD_SHARE*room.SLOT_ROLES.size()),0,1)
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
	if not is_instance_valid(field) or field.ended:
		return true
	if (is_instance_valid(field.portal_dialog) and field.portal_dialog.visible):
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
	if event.is_action_pressed("ui_cancel"):
		if panel.is_empty():
			open_panel("pause")
		else:
			close_panel()
		get_viewport().set_input_as_handled()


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
	var k := minf(size.x/1280.0,size.y/720.0)
	var paused := panel == "pause"
	var width := 376.0 if paused else 542.0
	var height := minf(516,actions.get_combined_minimum_size().y+title.get_combined_minimum_size().y+66)
	frame.scale = Vector2.ONE * k
	frame.size = Vector2(width,height)
	frame.position = size/2 + Vector2(-596.0 if paused else 60.0,-height*0.5+8)*k
	_folio.queue_redraw()


func open_panel(kind: String) -> void:
	# Historical callers inspect the current build through "bag".
	if kind == "bag":
		kind = "resonance"
	if kind not in ["pause","resonance"] or (kind == "resonance" and field.get("quality_battle") == null):
		return
	panel = kind
	_folio.present(field,kind)
	title.visible = panel != "pause"
	title.add_theme_font_size_override("font_size",21)
	title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	actions.add_theme_constant_override("separation",14 if panel == "pause" else 8)
	get_tree().paused = true
	overlay.show()
	_fit_folio.call_deferred()
	for item in actions.get_children():
		actions.remove_child(item)
		item.queue_free()
	if kind == "pause":
		title.text = "暂停"
		add_action("继续战斗", close_panel)
		add_action("设置", GameSettings.open_panel)
		add_action("返回开始界面", _ask_leave)
		actions.get_child(0).grab_focus.call_deferred()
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

	else:
		title.text = "已装备技能"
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
			reaction.text=(details+"\n"+preload("res://scripts/trial_battle.gd").mix_rule(build.gate_brew=="boil") if not details.is_empty() else "迷雾瓶配魂针能回血，配火墙能蒸爆。")+"\n带满五招后改为炼金共鸣。"
		else:
			title.text = "共鸣空瓶 · %d / 5" % order.size()
			reaction.text = "携带五个技能出战即可触发炼金共鸣。魔法弹不占出战槽。"
		reaction.add_theme_font_size_override("font_size",16)
		reaction.add_theme_constant_override("line_spacing",5)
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
			var state := "催化中　" if id == build.temporary_skill else ""
			add_action("%s%s　%s" % [state, data.title(id), _equipped_rune_text(build.runes, id)], Callable())
			var row := actions.get_child(-1) as Button
			_host_icon(row, id)
			row.tooltip_text = preload("res://scripts/hd2d/spell_icons.gd").origin(id)
			var edge := row.get_theme_stylebox("disabled").duplicate() as StyleBoxFlat
			edge.border_width_left = 4
			edge.border_color = data.COLORS[data.family(id)]
			row.add_theme_stylebox_override("disabled",edge)
		if build.runes.ten_bolt_slots:
			_show_ten_bolt_slots(build.runes)
		add_action("关闭", close_panel)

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
	button.custom_minimum_size.y = 50 if panel == "pause" else 38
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

func close_panel() -> void:
	var catalyst := get_node_or_null("CatalystPreview") as CATALYST_PANEL
	if catalyst and not catalyst.is_queued_for_deletion():
		catalyst.dismiss()
	overlay.hide()
	panel = ""
	get_tree().paused = false

func _ask_leave() -> void:
	if not is_instance_valid(_leave_confirm):
		_leave_confirm = ConfirmationDialog.new()
		_leave_confirm.title = "返回开始界面？"
		_leave_confirm.dialog_text = "将结束本局并结算已收集的金币和材料。"
		_leave_confirm.ok_button_text = "结算并离开"
		_leave_confirm.cancel_button_text = "继续战斗"
		_leave_confirm.exclusive = true
		_leave_confirm.confirmed.connect(return_to_menu)
		_leave_confirm.canceled.connect(close_panel)
		overlay.add_child(_leave_confirm)
		F.attach_dialog(_leave_confirm)
	_leave_confirm.popup_centered()
	_leave_confirm.get_cancel_button().grab_focus()


func return_to_menu() -> void:
	close_panel()
	field.leave_run(true)

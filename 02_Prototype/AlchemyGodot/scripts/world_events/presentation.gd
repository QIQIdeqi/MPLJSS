extends Node2D
## Separate true world-ground effects from readable, screen-projected hints.
const GUIDE := preload("res://ui/story_ui/combat_target_guide.gd")
const EVENT_TRACKER := preload("res://ui/story_ui/quest_hud.gd")
const ROUTE_LANDMARKS := preload("res://scripts/world_events/route_landmarks.gd")
const GOLD := Color("#efd49e")
const MINT := Color("#bad8b7")
const BRICK := Color("#e7a28f")
const DARK := Color("#281e1a")
const LOCAL_MARK_HEIGHT := 30.0
var runtime: RefCounted
var _was_drawing := false
var _region_prop: Sprite2D
var _region_texture: Texture2D
var _region_sprite_id: StringName
var _route_landmarks: ROUTE_LANDMARKS
var world_ink: Node2D
var hint_ink: Node2D
var event_tracker: Control
var _combat_hud: Control
var guide: GUIDE
var _last_action: Dictionary = {}
var _last_action_instance := -1
var _outline_instance := -1
var _outline := PackedVector2Array()
var _areas: Array[Rect2] = []
var _dashes := PackedVector2Array()
var _native_rings: Array[Dictionary] = []
const CLUES:={
	&"greyford_01": preload("res://art/field_clues/mist.svg"),
	&"patrol_c02": preload("res://art/field_clues/patrol.svg"),
	&"trade_road_02": preload("res://art/field_clues/road.svg")
}

var _mist_time:=0.0

# Smoke belongs to the actual seep. Keep the interact icon above the plume.
func _seep_smoke(base:Vector2, near:bool) -> void:
	var fade:=0.32 if near else 1.0
	for i in 12:
		var age:=fposmod(_mist_time*0.48+float(i)/12.0,1.0)
		var side:=1.0 if i%2==0 else -1.0
		var p:=base+Vector2(side*(11+age*15)+sin(age*6+i)*6,-5-age*45)
		var radius:=8.0+age*8.0
		var alpha:=fade*(1.0-smoothstep(0.45,1.0,age))
		for j in 4:
			hint_ink.draw_circle(p,radius*(1.0-j*0.16),Color(0.065,0.035,0.105,alpha*0.24),true,-1,true)
		if i%3==0: hint_ink.draw_circle(p,1.7,Color(0.86,0.65,1.0,alpha),true,-1,true)

func _draw_clue(i:int,done:bool) -> void:
	var stage=runtime.field.level_id
	var point:Vector2=runtime.targets[i]
	var icon:Texture2D=CLUES.get(stage)
	if icon==null or (stage==&"greyford_01" and not runtime._investigation()):
		mark(point,"✓" if done else str(i+1),MINT if done else GOLD)
		return
	var base:=hint_anchor(point,0)
	if not base.is_finite(): return
	var near:bool=runtime.field.player.position.distance_to(point)<=runtime.USE_RADIUS
	var tint:=Color.WHITE if not done else Color(0.7,1.0,0.88,0.56)
	if near: tint.a*=0.55
	if stage==&"greyford_01" and not done: _seep_smoke(base,near)
	hint_ink.draw_texture(icon,base.round()-Vector2(24,45),tint)
	if not near or done:
		draw_mark(hint_ink,base-Vector2(0,60),"✓" if done else str(i+1),MINT if done else GOLD)

func _ready() -> void:
	name = "WorldEventDisplay"
	z_index = 8
	process_priority = 20
	process_mode = Node.PROCESS_MODE_ALWAYS
	var field: Node2D = runtime.field
	event_tracker = EVENT_TRACKER.new()
	event_tracker.name = "WorldEventTracker"
	event_tracker.process_mode = Node.PROCESS_MODE_ALWAYS
	# Keep the tracker below the combat modal layer. The world ink below
	# remains independent and can be occluded by actors as before.
	var layer := get_parent()
	# Only semantic hints use this overlay; grass must not occlude UI that
	# players need to locate an interaction. The radius and effects stay in depth.
	hint_ink = Node2D.new()
	hint_ink.name = "WorldEventFloatingHints"
	hint_ink.z_index = -1 # Keep the true F button and directional guide above static glyphs.
	hint_ink.draw.connect(_draw_hints)
	add_child(hint_ink)
	guide = GUIDE.new()
	guide.name = "WorldEventGuide"
	add_child(guide)
	guide.interaction_pressed.connect(_interact)
	layer.add_child(event_tracker)
	_combat_hud = layer.get_node_or_null("CombatHUD")
	if _combat_hud != null:
		layer.move_child(event_tracker, _combat_hud.get_index())
	world_ink = Node2D.new()
	world_ink.name = "WorldEventGroundInk"
	world_ink.draw.connect(_draw_world)
	field.add_child(world_ink)
	# Field draws the terrain itself; its ground marks then precede sibling effects and actors.
	field.move_child(world_ink, 0)

func _process(_delta: float) -> void:
	var drawing := can_paint()
	var quiet := _quiet_offer()
	if not _route_landmarks and runtime.has_method("quiet_offer") and (quiet or runtime.field.get("route_cue")):
		_route_landmarks = ROUTE_LANDMARKS.new()
	if _route_landmarks:
		_route_landmarks.sync(runtime, quiet, _delta)
	_update_region_sprite(quiet)
	if drawing and not preload("res://scripts/settings/graphics.gd").workshop_low_flash(get_node_or_null("/root/GameSettings")):
		_mist_time+=_delta
	_update_event_tracker(drawing)
	_update_navigation(drawing)
	var field: Node2D = runtime.field
	if is_instance_valid(field.hd_view):
		field.hd_view.set_event_ground_layer(world_ink, drawing and _has_world_ink())
	else:
		# Keep screen-space-sized marks but draw them on the world canvas behind actors.
		world_ink.transform = field.get_global_transform_with_canvas().affine_inverse()
	if drawing or _was_drawing:
		world_ink.queue_redraw()
		hint_ink.queue_redraw()
	_was_drawing = drawing

## Flat renderer only: inverse projection is unnecessary for a proper world prop.
func _update_region_sprite(quiet := false) -> void:
	var field: Node2D = runtime.field
	if quiet or is_instance_valid(field.hd_view) or not runtime.region_prop_visible():
		if is_instance_valid(_region_prop): _region_prop.hide()
		return
	var key := StringName(field.level_id)
	if _region_sprite_id != key:
		_region_sprite_id = key
		var path := "res://art/world_event_sites/%s.png" % key
		_region_texture = load(path) as Texture2D if ResourceLoader.exists(path) else null
	if _region_texture == null:
		return
	if not is_instance_valid(_region_prop):
		_region_prop = field.make_sprite(_region_texture, runtime.center, Vector2(48,48), 44.0 / 96.0)
		_region_prop.name = "RegionalEventSite"
		_region_prop.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_region_prop.texture = _region_texture
	_region_prop.position = runtime.center
	_region_prop.show()
	if is_instance_valid(runtime.objective_art):
		runtime.objective_art.hide()

func can_paint() -> bool:
	var field: Node2D = runtime.field
	return field.stage_active and not field.ended and not field.world_controls_blocked() \
		and not get_tree().paused and runtime.state != runtime.State.NONE

func project(point: Vector2) -> Vector2:
	var field: Node2D = runtime.field
	if is_instance_valid(field.hd_view):
		return field.hd_view.screen_at(point)
	return field.get_global_transform_with_canvas() * point

## Map the same world point as the local interactive diamond, never a HUD edge pin.
func channel_marker(point: Vector2) -> Vector2:
	return hint_anchor(point, LOCAL_MARK_HEIGHT)

func hint_anchor(point: Vector2, height: float) -> Vector2:
	if not point.is_finite() or not GUIDE.in_front(runtime.field, point):
		return Vector2.INF
	return project(point) - Vector2(0, height)

func ring(at: Vector2, radius: float, color: Color, fill_alpha := 0.0) -> void:
	if is_instance_valid(runtime.field.hd_view):
		_native_rings.append({"center": at, "radius": radius, "color": color, "fill_alpha": fill_alpha})
		return
	var points := PackedVector2Array()
	for i in range(65):
		points.append(project(at + Vector2.from_angle(TAU * i / 64.0) * radius))
	if fill_alpha > 0.0:
		world_ink.draw_colored_polygon(points.slice(0, points.size() - 1), Color(color, fill_alpha))
	world_ink.draw_polyline(points, Color(DARK, 0.55), 3.0, true)
	world_ink.draw_polyline(points, color, 1.5, true)

func label_at(layer: CanvasItem, at: Vector2, copy: String, color: Color, size := 16) -> void:
	if copy.is_empty():
		return
	var font := ThemeDB.fallback_font
	var width := font.get_string_size(copy, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	var baseline := (at - Vector2(width * 0.5, 0.0)).round()
	layer.draw_string_outline(font, baseline, copy, HORIZONTAL_ALIGNMENT_LEFT, -1, size, 5, DARK)
	layer.draw_string(font, baseline, copy, HORIZONTAL_ALIGNMENT_LEFT, -1, size, color)

func mark(at: Vector2, glyph: String, tint: Color) -> void:
	mark_top(at, glyph, tint, LOCAL_MARK_HEIGHT)

func mark_top(at: Vector2, glyph: String, tint: Color, height: float) -> void:
	var anchor := hint_anchor(at, height)
	if anchor.is_finite():
		draw_mark(hint_ink, anchor, glyph, tint)

func draw_mark(layer: CanvasItem, pos: Vector2, glyph: String, tint: Color) -> void:
	var frame := PackedVector2Array([pos + Vector2(0,-12), pos + Vector2(12,0),
		pos + Vector2(0,12), pos + Vector2(-12,0), pos + Vector2(0,-12)])
	layer.draw_colored_polygon(frame.slice(0, 4), Color(DARK, 0.86))
	layer.draw_polyline(frame, DARK, 4.0, true)
	layer.draw_polyline(frame, tint, 1.8, true)
	label_at(layer, pos + Vector2(0, 4), glyph, tint, 12)

## Intersect the ray with the inset rectangle (not a coordinate-wise clamp,
## which would lose the bearing at diagonals). Both HUD scales use this.
static func pin_position(target: Vector2, origin: Vector2, bounds: Rect2) -> Vector2:
	return GUIDE.pin_position(target, origin, bounds)

func offer_navigation(screen: Rect2, projected: Vector2, _caption: String) -> Dictionary:
	return GUIDE.navigation(screen, projected - Vector2(0.0, LOCAL_MARK_HEIGHT))

func _event_actions_allowed() -> bool:
	var field: Node2D = runtime.field
	return can_paint() and not field._story_queue_overlay_open() and not field.can_interact_with_boss_gate()

func _quiet_offer() -> bool:
	return runtime.has_method("quiet_offer") and runtime.quiet_offer()

func _interact() -> void:
	if not _event_actions_allowed() or _last_action_instance != int(runtime.next_instance) or _last_action.is_empty():
		return
	var actual: Dictionary = runtime.interaction_offer()
	if actual == _last_action:
		runtime.interact()

func _update_navigation(drawing: bool) -> void:
	if not drawing or not runtime.has_navigation_marker():
		_last_action.clear()
		guide.dismiss()
		return
	var field: Node2D = runtime.field
	_last_action = runtime.interaction_offer() if _event_actions_allowed() else {}
	_last_action_instance = int(runtime.next_instance)
	if _quiet_offer():
		# Keep the clickable F button alive across frames, without the orbit arrow or edge pin.
		if guide.focus.is_finite():
			guide.dismiss()
		if _last_action.is_empty():
			guide.button.dismiss()
		else:
			guide.button.present(_last_action.id, channel_marker(_last_action.point), _last_action.label, null, 33.0)
		return
	var other_pin := Vector2.INF
	if is_instance_valid(field.boss_gate_hud) and field.boss_gate_hud.visible:
		other_pin = field.boss_gate_hud.door_marker
	var caption: String = runtime.offer_caption() if runtime.state == runtime.State.OFFERED else runtime.name_for_site()
	# The local badge uses the projected hint layer below this shared guide.
	# Offscreen navigation and the actionable F button stay on the guide itself.
	guide.present(field, runtime.navigation_target(), caption, _last_action, 0.0, -LOCAL_MARK_HEIGHT, false, other_pin)

func _has_world_ink() -> bool:
	if runtime.state == runtime.State.OFFERED:
		return _offer_badge().is_finite()
	return runtime.state == runtime.State.ACTIVE

func show_interaction_prompt() -> bool:
	return runtime.interaction.is_empty()

func _update_event_tracker(drawing: bool) -> void:
	if not is_instance_valid(event_tracker):
		return
	if not drawing or runtime.state not in [runtime.State.ACTIVE, runtime.State.RESULT]:
		event_tracker.call("present", "", "", "", false)
		return
	if is_instance_valid(_combat_hud) and _combat_hud.has_method("traveler_rect"):
		var occupied: Rect2 = _combat_hud.traveler_rect()
		var origin := Vector2(32, occupied.end.y + 16.0)
		if event_tracker.get("content_origin") != origin:
			event_tracker.set("content_origin", origin)
	var title: String = runtime.name_for_site()
	var identity := "world-event:%d" % runtime.next_instance
	var page: Array = runtime.region_incident()
	if runtime.state == runtime.State.RESULT:
		var lines: PackedStringArray = str(runtime.result).split(" · ", true, 1)
		var result_detail := lines[1] if lines.size() > 1 else ""
		var epilogue := ""
		if not page.is_empty():
			epilogue = page[2] if lines[0] in ["事件完成", "精通达成"] else runtime.RegionStories.failure(runtime.field.level_id, lines[0])
		event_tracker.call("present", title, lines[0], identity + ":result", false, result_detail, epilogue)
		return
	var objective: String = runtime.objective()
	var detail: String = runtime.hard_timer_label()
	if runtime.kind == runtime.C.Kind.DEFEND:
		# Countdown and HP change without restarting the title/background.
		detail += "   ·   耐久 %d%%   ·   坚守 %d 秒" % [ceili(runtime.objective_hp),
			ceili(maxf(0.0, runtime.DEFEND_TIME - runtime.elapsed))]
		objective = "守护药箱，优先拦截袭击者" if runtime.field.level_id==&"trade_road_02" else "守住物资"
	# Give the opening one short, actionable sentence, then yield to the live counters.
	if not page.is_empty() and runtime.elapsed < 3.0 and runtime.assay.is_empty():
		objective = page[1]
	elif not page.is_empty() and runtime.kind == runtime.C.Kind.DEFEND:
		objective = "守住%s，拦截靠近的魔物" % runtime.RegionStories.OBJECTS[runtime.field.level_id]
	if not runtime.assay.is_empty():
		title+=" · "+str(runtime.assay.title)
	event_tracker.call("present", title, objective, identity, false, detail, runtime.mastery_label())

func _draw_world() -> void:
	_native_rings.clear()
	_paint_world()
	var hd = runtime.field.hd_view
	if is_instance_valid(hd):
		hd.world_view.set_event_ground_rings(_native_rings)

func _offer_badge() -> Vector2:
	if _quiet_offer():
		return Vector2.INF
	var anchor := hint_anchor(runtime.center, LOCAL_MARK_HEIGHT)
	if anchor.is_finite() and GUIDE.safe_rect(get_viewport_rect()).has_point(anchor):
		return anchor
	return Vector2.INF

func _boundary(lines: PackedVector2Array, tint: Color, width: float) -> void:
	if lines.is_empty():
		return
	if is_instance_valid(runtime.field.hd_view):
		_native_rings.append({"center": runtime.center, "lines": lines, "color": tint, "width": width})
	else:
		var screen := PackedVector2Array()
		for p in lines:
			screen.append(project(p))
		world_ink.draw_multiline(screen, tint, width, true)

func _paint_boundaries() -> void:
	if _outline_instance != runtime.next_instance:
		_outline_instance = runtime.next_instance
		_outline = runtime.activity_outline()
	_boundary(_outline, Color(GOLD, 0.46), 2.4)
	var areas: Array[Rect2] = runtime.pursuit_areas()
	if areas != _areas:
		_areas = areas
		var paths: Array[PackedVector2Array] = []
		for area in areas:
			paths.append(runtime.BOUNDARY.box(area))
		_dashes = runtime.BOUNDARY.segments(paths, true)
	_boundary(_dashes, Color(BRICK, 0.40), 2.1)

func _paint_world() -> void:
	if not can_paint():
		return
	var center: Vector2 = runtime.center
	if runtime.state == runtime.State.OFFERED:
		if _offer_badge().is_finite():
			_paint_boundaries()
			ring(center, runtime.USE_RADIUS, Color(GOLD, 0.87), 0.11)
		return
	if runtime.state != runtime.State.ACTIVE:
		return
	_paint_boundaries()
	match runtime.kind:
		runtime.C.Kind.INTERACT, runtime.C.Kind.ALTARS, runtime.C.Kind.SECTORS:
			for i in runtime.targets.size():
				var done: bool = runtime.done[i]
				var tint := MINT if done else GOLD
				var radius: float = 69.0 if runtime.kind == runtime.C.Kind.SECTORS else runtime.USE_RADIUS
				ring(runtime.targets[i], radius, Color(tint, 0.55 if done else 0.82), 0.045 if done else 0.095)
			if runtime.kind == runtime.C.Kind.ALTARS:
				ring(center, 36, Color(MINT if runtime.elite_live else GOLD, 0.40))
		runtime.C.Kind.WAVES:
			ring(center, 119, Color(GOLD, 0.40))
		runtime.C.Kind.RECOVER:
			for point: Vector2 in runtime.tokens:
				ring(point, runtime.USE_RADIUS, Color(MINT, 0.86), 0.095)
		runtime.C.Kind.DEFEND:
			ring(center, 42, Color(GOLD, 0.40))
		runtime.C.Kind.EMPOWERED:
			_draw_support_links()

func _draw_support_links() -> void:
	if runtime.buffs >= runtime.MAX_BUFF:
		return
	var elite: Array[Dictionary] = runtime.mobs("elite")
	if elite.is_empty():
		return
	var boss_anchor := hint_anchor(elite[0].body.position, 19.0)
	if not boss_anchor.is_finite():
		return
	var power: float = clampf(1.0 - (runtime.support_charge - runtime.elapsed) / 4.0, 0.0, 1.0)
	for support: Dictionary in runtime.mobs("support"):
		var support_anchor := hint_anchor(support.body.position, 19.0)
		if support_anchor.is_finite():
			world_ink.draw_line(support_anchor, boss_anchor, Color(BRICK, 0.35 + power * 0.4), 1.4 + power, true)

func _draw_hints() -> void:
	if not can_paint():
		return
	var center: Vector2 = runtime.center
	if runtime.state == runtime.State.OFFERED:
		var anchor := _offer_badge()
		if anchor.is_finite():
			if runtime.kind==runtime.C.Kind.INTERACT and runtime._investigation():
				var base:=hint_anchor(center,0)
				if base.is_finite(): _seep_smoke(base,runtime.field.player.position.distance_to(center)<=runtime.USE_RADIUS)
			draw_mark(hint_ink, anchor, "!", GOLD)
			if not is_instance_valid(guide) or not guide.button.visible:
				label_at(hint_ink, anchor - Vector2(0, 18), runtime.offer_caption(), GOLD)
		return
	if runtime.state != runtime.State.ACTIVE:
		return
	_draw_trace()
	var here:Vector2=runtime.field.player.position
	var sector:=-1
	if runtime.kind==runtime.C.Kind.SECTORS:
		sector=runtime.closest_pending(here,runtime.targets,true,INF)
	var threat:Vector2=runtime.focus_enemy(here,sector)
	if threat.is_finite() and (runtime.kind!=runtime.C.Kind.RECOVER or runtime.tokens.is_empty()):
		var at:=hint_anchor(threat,70)
		if at.is_finite():
			var pin:=PackedVector2Array([at+Vector2(-6,-4),at+Vector2(0,1),at+Vector2(6,-4)])
			hint_ink.draw_polyline(pin,DARK,5.0,true)
			hint_ink.draw_polyline(pin,Color("#ffd374"),2.5,true)
	match runtime.kind:
		runtime.C.Kind.INTERACT, runtime.C.Kind.ALTARS, runtime.C.Kind.SECTORS:
			for i in runtime.targets.size():
				var done: bool = runtime.done[i]
				if runtime.kind==runtime.C.Kind.INTERACT:
					_draw_clue(i,done)
				else:
					mark(runtime.targets[i], "✓" if done else str(i + 1), MINT if done else GOLD)
			if runtime.kind == runtime.C.Kind.ALTARS and not runtime.elite_live:
				mark(center, "×", GOLD)
		runtime.C.Kind.RECOVER:
			for point: Vector2 in runtime.tokens:
				mark(point, "↓", MINT)
		runtime.C.Kind.DEFEND:
			mark_top(center, "盾", GOLD, 43.0)
			_draw_hint_meter(center, 58.0, 48.0, runtime.objective_hp / 100.0, MINT if runtime.objective_hp >= 70 else BRICK)
		runtime.C.Kind.EMPOWERED:
			var elite: Array[Dictionary] = runtime.mobs("elite")
			if not elite.is_empty():
				var leader: Vector2 = elite[0].body.position
				mark_top(leader, str(runtime.buffs), BRICK, 56.0)
				_draw_hint_meter(leader, 71.0, 44.0, float(elite[0].hp) / float(elite[0].max_hp), BRICK)
				for support: Dictionary in runtime.mobs("support"):
					mark(support.body.position, "＋", GOLD)

func _draw_hint_meter(point: Vector2, height: float, width: float, fraction: float, tint: Color) -> void:
	var anchor := hint_anchor(point, height)
	if not anchor.is_finite():
		return
	var rect := Rect2((anchor - Vector2(width * 0.5, 0)).round(), Vector2(width, 4.0))
	hint_ink.draw_rect(rect.grow(1.0), DARK)
	if fraction > 0.0:
		rect.size.x *= clampf(fraction, 0.0, 1.0)
		hint_ink.draw_rect(rect, tint)

func _draw_trace() -> void:
	if runtime.elapsed>2.2 or runtime.assay.get("action","") not in ["trace","burn"]: return
	var first:int=runtime.done.find(true)
	if first<0: return
	var origin:=hint_anchor(runtime.center,10)
	var end:=hint_anchor(runtime.targets[first],12)
	if not origin.is_finite() or not end.is_finite(): return
	var hue:=Color("a0fff3") if runtime.assay.choice==0 else Color("ffb34b")
	var t:=clampf(runtime.elapsed/1.25,0.0,1.0)
	hue.a=1.0-smoothstep(1.3,2.2,runtime.elapsed)
	for i in 19:
		var f:=t*i/18
		var at:=origin.lerp(end,f)-Vector2(0,50*sin(PI*f))
		hint_ink.draw_circle(at,3+2*f,Color(hue,hue.a*0.22))
		hint_ink.draw_circle(at,1+2*f,hue)

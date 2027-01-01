extends RefCounted
## Quick Alchemy point and charge presentation; independent of events and the Boss gate.

const REDRAW := preload("res://scripts/run/combat_redraw.gd")
const QUICK := preload("res://scripts/run/quick_alchemy.gd")
const MARKER := preload("res://ui/combat/quick_alchemy_marker.gd")
const FOLIO := preload("res://scripts/hd2d/folio.gd")
const ART := preload("res://scripts/hd2d/alchemy_art.gd")
const QUICK_ART := [
	preload("res://game/art/ui/quick_alchemy/miss.png"),
	preload("res://game/art/ui/quick_alchemy/small.png"),
	preload("res://game/art/ui/quick_alchemy/large.png"),
	preload("res://game/art/ui/quick_alchemy/jackpot.png"),
]
const CAULDRON := preload("res://game/art/ui/quick_alchemy/cauldron.png")
const RESULT_DISPLAY_MS := 5000
const QUICK_POINT := Vector2i(2147483647, 0)
const LAYOUT := preload("res://scripts/level_layout.gd")
const RADIUS := 80.0
const CHARGE_SECONDS := 1.5
const ROUTE_MIN := 48.0 + RADIUS + 17.0
const ROUTE_MAX := 48.0 + RADIUS + 52.0
const DAMAGE_RESET_SECONDS := 0.22
const DAMAGE_RESET_COLOR := Color("#FF3B30")

var field: Node2D
var points: Dictionary = {}
var ink: Node2D
var quick_ink: Node2D
var marker := MARKER.new()
var _quick_card := FOLIO.box(Color("#19141ef0"), Color(FOLIO.BRASS,.8), 5)
var result_hide_at_ms := 0
var campaign_stream := false
var start_chunk_loaded := false
var charging := false
var wait_for_exit := false
var progress_s := 0.0
var unloaded_frame := -1
var damage_reset_at := Vector2.ZERO
var damage_reset_strength := 0.0
var damage_reset_tween: Tween

func setup(source: Node2D) -> void:
	field = source
	campaign_stream = field.has_method("is_campaign_stream")
	ink = Node2D.new()
	ink.name = "QuickAlchemyChargeGround"
	# Leave the world-event hints under this effect, and still draw the effect below the actors.
	field.add_child(ink)
	field.move_child(ink, field.actors.get_index())
	ink.draw.connect(draw_marks)
	quick_ink = Node2D.new()
	quick_ink.name = "QuickAlchemyMarker"
	quick_ink.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	var ui := field.get_node("Interface")
	ui.add_child(quick_ink)
	ui.move_child(quick_ink, ui.get_node("CombatHUD").get_index())
	quick_ink.draw.connect(draw_quick_point)
	sync()

func sync() -> void:
	var point: Vector2 = points.get(QUICK_POINT, Vector2.INF)
	var resident: Dictionary = field.chunks if campaign_stream else field.infinite_layout.active_chunks
	start_chunk_loaded = resident.has(Vector2i.ZERO)
	if quick_ink.visible and start_chunk_loaded:
		if not point.is_finite():
			point = _campaign_point(resident[Vector2i.ZERO]) if campaign_stream else find_point(resident[Vector2i.ZERO])
		if point.is_finite():
			points[QUICK_POINT] = point
	else:
		if charging:
			reset_charge("unloaded")
			unloaded_frame = Engine.get_physics_frames()
		points.clear()
		marker.clear()
	REDRAW.request(ink)
	REDRAW.request(quick_ink)

## Prefer a visible, traversable approach from spawn, outside event centres.
## Fallback rings stay in the resident starter chunk, independently of load order.
func _campaign_point(chunk: Dictionary) -> Vector2:
	var start: Vector2 = field.spawn_position
	var seeded := RandomNumberGenerator.new()
	seeded.seed = int(chunk.seed)
	var phase := seeded.randf() * TAU
	var valid_bounds: Rect2 = chunk.bounds.grow(-RADIUS)
	for radius in [480.0, 380.0, 580.0, 280.0, 180.0, 96.0, 48.0, 0.0]:
		for ray in 48:
			var there := start + Vector2.from_angle(phase + TAU * ray / 48.0) * float(radius)
			if not valid_bounds.has_point(there) or not field.lab_can_walk(there, 22.0):
				continue
			if chunk.sites.any(func(site: Dictionary) -> bool: return there.distance_to(site.position) < RADIUS + 70.0):
				continue
			if field._clip_line(start, there, 14.0).distance_squared_to(there) <= 0.04:
				return there
	return Vector2.INF

func find_point(layout: Dictionary) -> Vector2:
	var bounds: Rect2 = layout.bounds.grow(-RADIUS)
	var spawn: Vector2 = field.spawn_position
	var candidates := PackedVector2Array()
	var footprints: Array[Rect2] = []
	for prop: Dictionary in layout.props:
		if prop.collision != Vector2.ZERO:
			footprints.append(Rect2(prop.position - prop.collision * 0.5, prop.collision))
	for y in range(ceili(bounds.position.y), floori(bounds.end.y) + 1, 12):
		for x in range(ceili(bounds.position.x), floori(bounds.end.x) + 1, 12):
			var at := Vector2(x, y)
			var distance := at.distance_to(spawn)
			if distance < 380.0 or distance > 620.0:
				continue
			var route := LAYOUT.route_distance(field.layout_preset, at)
			if route < ROUTE_MIN or route > ROUTE_MAX:
				continue
			if footprints.any(func(footprint: Rect2) -> bool:
				return at.distance_squared_to(at.clamp(footprint.position, footprint.end)) < RADIUS * RADIUS):
				continue
			candidates.append(at)
	if candidates.is_empty():
		return Vector2.INF
	var seeded := RandomNumberGenerator.new()
	seeded.seed = field.infinite_layout.chunk_seed(Vector2i.ZERO)
	return candidates[seeded.randi_range(0, candidates.size() - 1)]

func reset_charge(reason: String) -> void:
	if charging and reason == "hp_loss" and points.has(QUICK_POINT):
		damage_reset_at = points[QUICK_POINT]
		if damage_reset_tween and damage_reset_tween.is_valid():
			damage_reset_tween.kill()
		set_damage_reset_strength(1.0)
		damage_reset_tween = ink.create_tween()
		damage_reset_tween.tween_method(set_damage_reset_strength, 1.0, 0.0, DAMAGE_RESET_SECONDS)
	charging = false
	progress_s = 0.0
	REDRAW.request(ink)

func set_damage_reset_strength(value: float) -> void:
	damage_reset_strength = value
	REDRAW.request(ink)

# A timed sampling route may cross this optional cauldron. Do not silently
# spend ingredients while the player is standing still for a different action.
func _sampling() -> bool:
	if not campaign_stream or not field.world_events: return false
	var ev=field.world_events
	return ev.state==ev.State.ACTIVE and (ev.kind==ev.C.Kind.INTERACT or not ev.interaction.is_empty())

func tick_charge(delta: float, hp_lost: bool) -> void:
	if campaign_stream and start_chunk_loaded != field.chunks.has(Vector2i.ZERO):
		sync()
	REDRAW.request(quick_ink)
	if Engine.get_physics_frames() == unloaded_frame or not points.has(QUICK_POINT):
		return
	if field.player.position.distance_to(points[QUICK_POINT]) > RADIUS:
		wait_for_exit=false
		reset_charge("left_circle")
		return
	if _sampling(): wait_for_exit=true
	if wait_for_exit or hp_lost:
		reset_charge("sampling" if wait_for_exit else "hp_loss")
		return
	if not field.quick_alchemy.receipt.is_empty() or field.quick_alchemy.missing() > 0:
		return
	charging = true
	progress_s += delta
	REDRAW.request(ink)
	if progress_s + 0.000001 >= CHARGE_SECONDS:
		reset_charge("submitted")
		if not field.quick_alchemy.settle():
			field.show_pickup_notice("发现存档未保存 · 站在圈内可重试炼金" if field.quick_alchemy.missing() == 0 else "发现材料不足")

func draw_marks() -> void:
	if damage_reset_strength > 0.0:
		var tint := Color(DAMAGE_RESET_COLOR, damage_reset_strength * 0.48)
		var radius := RADIUS * lerpf(0.38, 1.0, damage_reset_strength)
		for i in 12:
			var angle := TAU * i / 12.0
			var arc := lerpf(0.05, 0.32, damage_reset_strength)
			ink.draw_arc(damage_reset_at, radius, angle, angle + arc, 5, tint, 2.0, true)
	if charging and points.has(QUICK_POINT) and not is_instance_valid(field.hd_view):
		var at: Vector2 = points[QUICK_POINT]
		ink.draw_arc(at, RADIUS, -PI * 0.5, -PI * 0.5 + TAU * minf(1.0, progress_s / CHARGE_SECONDS),
			64, Color("#fff1ba"), 4.0, true)

# The world charge ring lives below the 2-D actors. The HD viewport covers it,
# so project the two ground axes through the current battle camera as well.
func _draw_range(point:Vector2,at:Vector2,available:bool) -> void:
	var dx:Vector2=(field.hd_view.screen_at(point+Vector2.RIGHT*RADIUS)-field.hd_view.screen_at(point-Vector2.RIGHT*RADIUS))*.5
	var dy:Vector2=(field.hd_view.screen_at(point+Vector2.DOWN*RADIUS)-field.hd_view.screen_at(point-Vector2.DOWN*RADIUS))*.5
	var tone:=FOLIO.HONEY if available else FOLIO.MUTED
	if damage_reset_strength>0: tone=tone.lerp(DAMAGE_RESET_COLOR,damage_reset_strength)
	var rim:=PackedVector2Array()
	for i in 49:
		var angle:=TAU*i/48.0
		rim.append(at+dx*sin(angle)-dy*cos(angle))
	quick_ink.draw_polyline(rim,Color(tone,.76 if charging else .42),1.5,true)
	if charging:
		var n:=clampi(ceili(48*progress_s/CHARGE_SECONDS),1,48)
		quick_ink.draw_polyline(rim.slice(0,n+1),FOLIO.HONEY,3,true)


func draw_quick_point() -> void:
	marker.clear()
	if not points.has(QUICK_POINT) or field.ended:
		return
	var point: Vector2 = points[QUICK_POINT]
	var quick: QUICK = field.quick_alchemy
	var ready_to_show := not quick.receipt.is_empty() and quick.reveal_left <= 0.0
	# The receipt expires even when the player or camera leaves the point.
	if ready_to_show and result_hide_at_ms == 0:
		result_hide_at_ms = Time.get_ticks_msec() + RESULT_DISPLAY_MS
		quick_ink.get_tree().process_frame.connect(update_result_visibility)
		quick_ink.tree_exiting.connect(stop_result_clock, CONNECT_ONE_SHOT)

	var world = field.hd_view.world_view if is_instance_valid(field.hd_view) else null
	var transform := ink.get_global_transform_with_canvas()
	var at: Vector2 = world.screen_at(point) if world else transform * point
	var hero: Vector2 = world.screen_at(field.player.position) if world else transform * field.player.position
	var target := Rect2(at + Vector2(-36, -74), Vector2(72, 72))
	var top := at - Vector2(0, 74)
	if world:
		if world.camera.is_position_behind(world.surface_at(point)):
			return
		var kettle: MeshInstance3D = world.quick_kettle
		if not is_instance_valid(kettle) or not kettle.mesh:
			return
		top = world.screen_at(point, kettle.get_aabb().size.y * kettle.scale.y + 0.17)
		target = target.merge(Rect2(top - Vector2(44, 0), Vector2(88, 48)))
	var nearby: bool = field.player.position.distance_squared_to(point) <= (RADIUS * 2.0) ** 2
	if not marker.place(field.get_node("Interface/CombatHUD"), at, top, hero, nearby):
		return
	var idle: bool = quick.receipt.is_empty() and quick.draft.is_empty()
	var cursor := quick_ink.get_local_mouse_position()
	var inspect := target.has_point(cursor) or marker.icon_rect.has_point(cursor)
	var sampling := idle and _sampling()
	var deferred := idle and (wait_for_exit or sampling)
	var mode := "wait"
	var progress := 0.0
	var result: Texture2D
	var label := "快速炼金"
	var details: Array[String] = []
	var available:=false
	if ready_to_show:
		mode = "result"
		var grade: int = quick.receipt.grade
		result = QUICK_ART[grade]
		var spent:=0
		for units in quick.receipt.get("cost",{}).values(): spent+=int(units)
		if spent>0: label+="  ·  消耗 %d 份素材"%spent
		var prize:String=QUICK.NAMES[grade]
		var legacy_labels := ["", "金币 +3", "金币 +8", "等级 +1"]
		var reward_label: String = quick.receipt.get("label", legacy_labels[grade])
		if not reward_label.is_empty():
			prize += "  ·  " + reward_label
		details.append(prize)
	elif not quick.receipt.is_empty():
		mode = "reveal"
		progress = 1.0 - quick.reveal_left / QUICK.REVEAL_SECONDS
		label = "揭晓中…"
	elif not quick.draft.is_empty():
		label = "抽签已锁定 · 等待保存"
	elif deferred:
		details.append("先离开再走近" if wait_for_exit and not sampling else "先完成眼前的调查")
	else:
		var total := quick.material_count()
		var missing := QUICK.MIN_MATERIALS - total
		if charging:
			mode = "charging"
			progress = progress_s / CHARGE_SECONDS
		else:
			mode = "short" if missing > 0 else "ready"
		available=missing<=0
		if missing > 0:
			details.append("还缺 %d 份本局素材" % missing)
		if nearby or inspect:
			if available: label+="   ·   圈内停留 1.5 秒自动炼制"
			if total == QUICK.MIN_MATERIALS:
				details.append("扣除 %d 份本局素材" % total)
			elif total > QUICK.MIN_MATERIALS:
				details.append("随机扣除 %d–%d 份本局素材" % [QUICK.MIN_MATERIALS, mini(QUICK.MAX_MATERIALS, total)])
			var weights := QUICK.weights_for(quick.pity_misses())
			var odds := PackedStringArray()
			for grade in weights.size():
				odds.append("%s %s%%" % [QUICK.NAMES[grade], str(weights[grade] / 100.0)])
			details.append("下一抽  " + " · ".join(odds))
	if not world:
		quick_ink.draw_texture_rect(result if result else CAULDRON, target, false)
	marker.draw(quick_ink, mode, progress, result)
	if idle and not deferred and (nearby or inspect) and world:
		_draw_range(point,at,available)
	if idle and not inspect and (not nearby or deferred):
		return
	var font := ThemeDB.fallback_font
	details.push_front(label)
	var width := 180.0
	for line in details:
		width = maxf(width, ceilf(font.get_string_size(line, HORIZONTAL_ALIGNMENT_LEFT, -1, 16).x) + 24.0)
	var indent := 68 if ready_to_show else 0
	width = minf(width + indent, quick_ink.get_viewport_rect().size.x - 16.0)
	var height := 76 if ready_to_show else details.size() * 22 + 19
	var ground := Rect2(at, Vector2.ZERO)
	for direction: Vector2 in [Vector2.DOWN, Vector2.UP, Vector2.RIGHT, Vector2.LEFT]:
		var edge := point + direction * RADIUS
		ground = ground.expand(world.screen_at(edge) if world else transform * edge)
	var block := marker.place_card(Vector2(width, height), at, hero, ground)
	quick_ink.draw_style_box(_quick_card, block)
	if ready_to_show:
		var emblem:=block.position+Vector2(39,38)
		var mat:String=quick.receipt.get("material","")
		var seal := ART.ingredient(mat) if mat in ART.MATERIALS else result
		quick_ink.draw_circle(emblem,27,FOLIO.LINE,false,1,true)
		quick_ink.draw_circle(emblem,30,Color(FOLIO.GOLD,.36),false,1,true)
		quick_ink.draw_texture_rect(seal,Rect2(emblem-Vector2.ONE*23,Vector2.ONE*46),false)
	elif charging:
		var left:=block.position+Vector2(8,height-5)
		var end:=left+Vector2(width-16,0)
		quick_ink.draw_line(left,end,FOLIO.LINE,2)
		quick_ink.draw_line(left,left.lerp(end,progress_s/CHARGE_SECONDS),FOLIO.HONEY,3)
	for line in details.size():
		var baseline:=Vector2(block.position.x+indent,block.position.y+(29+27*line if ready_to_show else 24+22*line))
		var color:=FOLIO.PAPER if line==0 else (FOLIO.MINT if ready_to_show else FOLIO.MUTED)
		quick_ink.draw_string(font,baseline,details[line],HORIZONTAL_ALIGNMENT_CENTER,width-indent,16 if ready_to_show or line==0 else 14,color)

func update_result_visibility() -> void:
	if Time.get_ticks_msec() >= result_hide_at_ms:
		points.erase(QUICK_POINT)
		marker.clear()
		quick_ink.hide()
		stop_result_clock()

func stop_result_clock() -> void:
	var frame := quick_ink.get_tree().process_frame
	if frame.is_connected(update_result_visibility):
		frame.disconnect(update_result_visibility)

extends Control
## Field visuals read the saved gathering sites after camera projection. They
## own no interaction, world RNG, collision, persistent position or rewards.
const ART := preload("res://scripts/hd2d/alchemy_art.gd")
const VOX := preload("res://scripts/hd2d/voxel.gd")
const FOLIO := preload("res://scripts/hd2d/folio.gd")
const METER := preload("res://ui/story_ui/actor_meter_ink.gd")
const MATERIAL := preload("res://data/materials/material_data.gd")
const GRAPHICS := preload("res://scripts/settings/graphics.gd")
const QUEST_HUD := preload("res://ui/story_ui/quest_hud.gd")

var _source
var story_badge: TextureRect
var _story_index := -1
var _badge_side := 0
var _spark_from:=Vector2.ZERO
var _spark_to:=Vector2.ZERO
var _trace_phase:=0.0
var pieces: Array[MeshInstance3D] = []
var _dots := PackedVector2Array()
var _active := PackedByteArray()
var _occupied: Array[Rect2] = []
var _safe := Rect2()
var _previous := PackedInt32Array()
var _points := PackedVector2Array()
var _surface: ShaderMaterial


func setup(source) -> void:
	_source = source
	name = "GatheringLandmarks"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	process_priority = 20 # The battle camera must be up to date before the labels.
	source.layer.add_child(self)
	source.layer.move_child(self, 0)
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	story_badge = ART.icon(QUEST_HUD.TARGET_ART, 34)
	story_badge.name = "StoryTargetBadge"
	story_badge.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	story_badge.hide()
	add_child(story_badge)
	for i in source.labels.size():
		var id: String = source.material_ids[i]
		var marker = source.labels[i]
		var box := FOLIO.plate(Color("#10212edb"), Color("#b39464b8"), 7)
		marker.as_site(box,ART.ingredient(id))
		marker.add_theme_constant_override("outline_size", 0)
		marker.add_theme_color_override("font_color",MATERIAL.QUALITY_COLORS[MATERIAL.quality_of(id)])
		pieces.append(null)
		_dots.append(Vector2.ZERO)
		_points.append(Vector2.INF)
		_active.append(0)
		_previous.append(-1)
	# Snow settles on the site skirt. Retain the distinctive tips in a storm.
	_surface = VOX.material().duplicate() as ShaderMaterial
	_surface.set_shader_parameter("exposure_to_weather", 0.35)


func _exit_tree() -> void:
	for piece in pieces:
		if is_instance_valid(piece) and not piece.is_queued_for_deletion():
			piece.queue_free()


func remove_site(i: int) -> void:
	if i == _story_index:
		story_badge.hide()
	_active[i] = 0
	_previous[i] = -1
	_points[i] = Vector2.INF
	if is_instance_valid(pieces[i]):
		pieces[i].hide()
		pieces[i].queue_free()
		pieces[i] = null
	queue_redraw()


func _landmark(i: int, world, at: Vector2, distance: float) -> void:
	if not is_instance_valid(world) or distance >= 570.0:
		if is_instance_valid(pieces[i]):
			pieces[i].hide()
		return
	var piece := pieces[i]
	if not is_instance_valid(piece) or piece.get_parent()!=world:
		if is_instance_valid(piece):
			piece.queue_free()
		piece = VOX.create("regions/site_" + _source.material_ids[i])
		piece.material_override = _surface
		world.add_child(piece)
		pieces[i] = piece
		_points[i] = Vector2.INF
	# One pivot per site, even when a streamed neighbour replaces its visual
	# terrain. Resample after returning to range and when the site moves.
	if not piece.visible or _points[i] != at:
		_points[i] = at
		var dx := Vector2(8,0)
		var dz := Vector2(0,8)
		var x: Vector3 = world.surface_at(at + dx) - world.surface_at(at - dx)
		var z: Vector3 = world.surface_at(at + dz) - world.surface_at(at - dz)
		var normal := z.cross(x).normalized()
		if normal.y < 0.88:
			normal = Vector3.UP
		piece.transform = Transform3D(Basis(Quaternion(Vector3.UP, normal)),world.surface_at(at))
	piece.show()
	# Small walk-through deposits yield to the hero's feet as one unit.
	piece.transparency = maxf(1.0 - smoothstep(2.0, 26.0, distance),smoothstep(450.0, 570.0, distance))


func _process(_delta: float) -> void:
	if not is_instance_valid(_source) or not is_instance_valid(_source.field) or _source.sites.size()!=pieces.size():
		story_badge.hide()
		return
	var field = _source.field
	if not is_instance_valid(field.player):
		story_badge.hide()
		return
	var view = field.hd_view
	var world = view.world_view if is_instance_valid(view) else null
	var here: Vector2 = field.player.position
	var foot: Vector2 = field.project_dash_stamina_anchor()
	var span := 80.0
	if is_instance_valid(world):
		var dx: Vector2 = world.screen_at(here+Vector2(100,0))-foot
		span = clampf(dx.length()*0.77,70.0,116.0)
	var half := maxf(METER.WIDTH*0.5 + 10,span * 0.50)
	_safe = Rect2(foot - Vector2(half,span+7),Vector2(half*2,span+METER.DASH_Y+19))
	_occupied.assign([_safe, Rect2(0,0,380,155), Rect2(size.x-212,0,212,212),
			Rect2(size.x*0.5-310,size.y-231,620,231)])
	var redraw := _spark_from!=_spark_to
	_spark_from=foot
	_spark_to=foot
	if _source.first_trip and _source.sites.size()==3 and _source.sites[2].has("position"):
		var aim:Vector2=_source.sites[2].position
		var ahead:=here+here.direction_to(aim)*minf(here.distance_to(aim),230.0)
		var goal:Vector2=world.screen_at(ahead) if is_instance_valid(world) else field.actors.get_global_transform_with_canvas()*ahead
		if goal.is_finite() and goal.distance_to(foot)>90:
			_spark_to=goal
			_trace_phase=fposmod(field.run_time*0.72,1.0)
			redraw=true
	var index: int = _source.story_site_index()
	if index != _story_index:
		_badge_side = 0
	_story_index = index
	var story_dot := Vector2.INF
	for i in pieces.size():
		var site: Dictionary = _source.sites[i]
		var marker: Label = _source.labels[i]
		if site.get("harvested",false) or not site.has("position"):
			if is_instance_valid(pieces[i]) or _active[i]:
				remove_site(i)
			continue
		var at: Vector2 = site.position
		var distance := here.distance_to(at)
		_landmark(i,world,at,distance)
		if not marker.is_visible_in_tree():
			if _active[i]:
				_active[i] = 0
				_previous[i] = -1
				redraw = true
			continue
		var dot: Vector2 = world.screen_at(at,0.26) if is_instance_valid(world) else field.actors.get_global_transform_with_canvas() * at
		if not dot.is_finite():
			continue
		if marker.size != marker.get_combined_minimum_size():
			marker.reset_size()
		var within: bool = distance <= _source.REACH
		marker.modulate = Color(1,1,1,1.0 if within else lerpf(0.94,0.64,smoothstep(150,390,distance)))
		marker.position = _place(i,dot,marker.size).round()
		_occupied.append(marker.get_rect().grow(4))
		if i == _story_index and Rect2(Vector2.ZERO, size).has_point(dot):
			# screen_at mirrors points behind the camera for direction arrows.
			# A marker on an actual object must never use that fallback.
			if not is_instance_valid(world) or (is_instance_valid(pieces[i]) and not world.camera.is_position_behind(pieces[i].position + Vector3.UP * 0.26)):
				story_dot = dot
		_dots[i] = dot
		_active[i] = 1
		redraw = true
	# Keep all existing labels (especially the interaction prompt) first in layout.
	story_badge.visible = story_dot.is_finite() and _place_story_badge(story_dot)
	if not story_badge.visible:
		_badge_side = 0
	if redraw:
		queue_redraw()


func _place_story_badge(dot: Vector2) -> bool:
	# Keep the nameplates fixed. Only the diamond uses measured HUD bounds
	# instead of the generous default reserves at the top and bottom.
	var hud = _source.field.get_node_or_null("Interface/CombatHUD")
	if hud and hud.is_visible_in_tree():
		_occupied[1] = hud.traveler_rect().grow(4)
		var footer := hud.get_node_or_null("ApothecaryHUD/Footer") as Control
		if footer and footer.is_visible_in_tree():
			_occupied[3] = footer.get_global_rect().grow_side(SIDE_TOP,22)
			var hint := footer.get_node("StarterHint") as Label
			if hint.is_visible_in_tree():
				_occupied.append(hint.get_global_rect().grow(4))
	if _source.route.is_visible_in_tree():
		_occupied.append(_source.route.occupied_rect().grow(4))
	var guide := get_node_or_null("/root/TrialGuide")
	if guide and guide.card.is_visible_in_tree():
		_occupied.append(guide.card.get_global_rect().grow(6))
	var events = _source.field.field_events
	if events:
		if events.marker.icon_rect.has_area():
			_occupied.append(events.marker.icon_rect.grow(8))
		if events.marker.card_rect.has_area():
			_occupied.append(events.marker.card_rect.grow(4))
	var half := story_badge.size * 0.5
	var center := dot.round() - Vector2(0,34)
	var label: Rect2 = _source.labels[_story_index].get_rect()
	if label.position.y < dot.y and label.end.y > center.y - half.y - 1:
		center.y = label.position.y - half.y - 6
	# If the hero steps over the site, stay on the site's side of the hero.
	# Never pin a second compass to the screen edge or to the player's head.
	var frame := Rect2(Vector2.ZERO,size).grow(-6)
	for y in [center.y,dot.y-21,dot.y-54,dot.y-74,dot.y-94]:
		var box := Rect2((Vector2(center.x,y) - half).round(),story_badge.size)
		if _safe.intersects(box):
			box.position.x = ceilf(_safe.end.x)+2 if dot.x >= _safe.get_center().x else floorf(_safe.position.x)-box.size.x-2
		if frame.encloses(box) and not _occupied.any(func(area: Rect2): return area.intersects(box)):
			_badge_side = 0
			story_badge.position = box.position
			return true
	return _beside_story_site(dot, frame)


# The name and HUD sometimes leave no vertical slot. For each nearby row
# find the nearest free interval on either side, never over the hero or label.
func _beside_story_site(dot: Vector2, frame: Rect2) -> bool:
	var extent := story_badge.size
	var origin := (dot - extent * 0.5).round()
	var best := INF
	var chosen := Vector2.ZERO
	var side := 0
	for rise in [34, 22, 46, 58, 70, 82, 94, 106, 118, 130, 10, 0]:
		var y: float = origin.y - rise
		if y < frame.position.y or y + extent.y > frame.end.y:
			continue
		for direction: int in [-1, 1]:
			var x: float = origin.x + (direction * 36 if rise < 20 else 0)
			var box := Rect2(Vector2(clampf(x, frame.position.x, frame.end.x - extent.x), y), extent)
			# Each push crosses at least one blocker; recheck earlier rectangles.
			for _step in _occupied.size() + 1:
				var clear := true
				for obstacle in _occupied:
					if not box.intersects(obstacle):
						continue
					clear = false
					box.position.x = ceilf(obstacle.end.x) + 1 if direction > 0 else floorf(obstacle.position.x) - extent.x - 1
				var dx := absf(box.position.x - origin.x)
				if dx > 92 or not frame.encloses(box):
					break
				if not clear:
					continue
				if rise < 20 and dx < 36:
					break
				var cost := dx + absf(rise - 34) + (48 if rise < 20 else 0)
				if _badge_side != 0 and direction != _badge_side:
					cost += 14
				if cost < best:
					chosen = box.position
					best = cost
					side = direction
				break
	if side == 0:
		return false
	_badge_side = side
	story_badge.position = chosen
	return true


func _place(i: int, dot: Vector2, extent: Vector2) -> Vector2:
	var lower := Vector2(9,9)
	var upper := (size - extent - Vector2(9,92)).max(lower)
	var center := dot.x - extent.x*0.5
	var above := Vector2(center,dot.y-extent.y-10)
	var choices: Array[Vector2] = [above,Vector2(center,dot.y+38),
			Vector2(center,_safe.position.y-extent.y-10), Vector2(center,_safe.end.y+10),
			Vector2(_safe.position.x-extent.x-10,above.y),Vector2(_safe.end.x+10,above.y)]
	# Both sites can have the same screen projection on a slope or at an
	# entrance. Keep the F prompt visible and give the second name its own row.
	if _occupied.size()>4:
		var other: Rect2 = _occupied.back()
		choices.append(Vector2(center,other.position.y-extent.y-5))
		choices.append(Vector2(center,other.end.y+5))
	var best := INF
	var result := above
	var picked := -1
	for j in choices.size():
		var p := choices[j].clamp(lower,upper)
		var box := Rect2(p,extent)
		var score: float = p.distance_to(above) + (0 if j==_previous[i] else 12)
		for obstacle in _occupied:
			if obstacle.intersects(box):
				score += 10000 + obstacle.intersection(box).get_area()
		if score < best:
			best = score
			picked = j
			result = p
	_previous[i] = picked
	return result


# A persistent ground pool and a slower particle pass. Reduced flashes and
# pause keep the pool lit. Nothing here samples the encounter random stream.
func _glow(at: Vector2, id: String, quiet: bool) -> void:
	var quality := MATERIAL.quality_of(id)
	var color: Color = MATERIAL.QUALITY_COLORS[quality]
	var rank := clampi(["common","fine","epic"].find(quality),0,2)
	var phase := 0.25 if quiet else fposmod(float(_source.field.run_time)*0.65,1.0)
	var wave := 0.86 + 0.14*cos(phase*TAU)
	draw_set_transform(at,0,Vector2(1,0.38))
	for i in 12:
		draw_circle(Vector2.ZERO,(49+rank*7-i*2.84)*wave,Color(color,(0.036+rank*0.014)*wave))
	for j in 2:
		draw_arc(Vector2.ZERO,32+rank*3,0.12+j*PI,2.75+j*PI,34,Color(color,0.74*wave),2,true)
	draw_set_transform(Vector2.ZERO)
	for j in 7+rank*5:
		var progress := fposmod(j*0.307+phase,1.0)
		var offset := Vector2(cos(j*2.4)*(23+rank*3)*(1.0-0.18*progress),sin(j*2.4)*6-progress*(45+rank*11))
		var point := (at+offset).round()
		if _safe.has_point(point):
			continue
		var power := sin(PI*progress)
		draw_circle(point,4,Color(color,power*0.22))
		draw_rect(Rect2(point-Vector2(1,2),Vector2(2,4)),Color(color,power))
		if j%3 == 0:
			draw_rect(Rect2(point-Vector2(3,1),Vector2(6,2)),Color(color,power))
			draw_rect(Rect2(point-Vector2.ONE,Vector2(2,2)),Color.WHITE*Color(1,1,1,power))
	for j in rank+1:
		var x := at.x+(j-rank*0.5)*16
		for n in 14:
			draw_rect(Rect2(x-1,at.y-n*5,3,5),Color(color,0.25*wave*pow(1.0-n/14.0,1.5)))


func _draw() -> void:
	if not is_instance_valid(_source):
		return
	if _spark_from!=_spark_to:
		var axis:=_spark_from.direction_to(_spark_to)
		for n in 6:
			var t:=fposmod(_trace_phase+n/6.0,1.0)
			var p:=_spark_from.lerp(_spark_to,lerpf(0.35,1.0,t))+axis.orthogonal()*sin(t*TAU)*7.0
			if _safe.has_point(p): continue
			var strength:=sin(t*PI)
			draw_circle(p,6.0*strength,Color("19455cb3"))
			draw_circle(p,3.8*strength,Color("65e2d9"))
			draw_circle(p-Vector2(0,1),1.8*strength,Color("fff9df"))
	var quiet := GRAPHICS.workshop_low_flash(get_node_or_null("/root/GameSettings"))
	for i in _dots.size():
		if not _active[i]:
			continue
		var point := _dots[i]
		if not (i == 0 and _source.has_spring()) and not (_source.first_trip and i == 2):
			_glow(point+Vector2(0,13),_source.material_ids[i],quiet)
		var rect: Rect2 = _source.labels[i].get_rect()
		var edge := point.clamp(rect.position + Vector2(5,2),rect.end - Vector2(5,2))
		# Avoid tracing a line over the hero or through the gauges.
		if point.distance_to(edge)>88 or _safe.intersects(Rect2(point,edge-point).abs().grow(2.0)):
			continue
		draw_line(edge, point, Color("#0b1628bf"), 3, true)
		draw_line(edge, point, FOLIO.GOLD, 1, true)
		draw_circle(point, 2.4, FOLIO.DEEP)
		draw_circle(point, 1.45, FOLIO.PAPER)

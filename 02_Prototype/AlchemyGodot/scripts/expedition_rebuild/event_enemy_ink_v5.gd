extends "res://scripts/world_events/presentation.gd"
## Event ownership, not enemy species, selects markers. The objective line
## terminates on the ground; the diamond uses the actually rendered sprite.

var _images := {}
var _silhouettes := {}

func _paint_world() -> void:
	super._paint_world()
	if not can_paint() or runtime.state!=runtime.State.ACTIVE:
		return
	var live: Array[Dictionary] = runtime.mobs()
	var leader := _leader(live)
	var screen := get_viewport_rect().grow(12.0)
	for entry: Dictionary in live:
		var body: Node2D = entry.get("body")
		if not is_instance_valid(body) or body.is_queued_for_deletion():
			continue
		var at := hint_anchor(body.position,0.0)
		if not at.is_finite() or not screen.has_point(at):
			continue
		var target := hint_anchor(_goal(entry,leader),0.0)
		if not target.is_finite():
			continue
		var towards := at.direction_to(target)
		var endpoint := at+at.direction_to(target)*minf(at.distance_to(target),174.0)
		if at.distance_to(endpoint)<10.0:
			# A central leader can stand directly on the anchor.
			endpoint=at+Vector2(0,10.0)
		var tint := _tint(entry)
		var start := at+towards*4.0
		world_ink.draw_line(start,endpoint,Color(DARK,.46),2.35,true)
		world_ink.draw_line(start,endpoint,Color(tint,.53),1.30,true)
		world_ink.draw_circle(at,2.0,Color(tint,.75),true,-1.0,true)

func _draw_support_links() -> void:
	pass # V5 projects all ownership links once, including support.

func _draw_hints() -> void:
	if not can_paint():
		return
	# In this scene use one head marker per mob even for a leader or support.
	if runtime.state!=runtime.State.ACTIVE or runtime.kind!=runtime.C.Kind.EMPOWERED:
		super._draw_hints()
	if runtime.state!=runtime.State.ACTIVE:
		return
	var screen := get_viewport_rect().grow(15.0)
	for entry: Dictionary in runtime.mobs():
		var p := head_anchor(entry)
		if not p.is_finite() or not screen.has_point(p):
			continue
		var role: String = entry.event_role
		var tint := _tint(entry)
		var size := 8.5 if role=="elite" else 5.4
		var outline := PackedVector2Array([p+Vector2(0,-size),p+Vector2(size*.80,0),
			p+Vector2(0,size),p+Vector2(-size*.80,0),p+Vector2(0,-size)])
		hint_ink.draw_colored_polygon(outline.slice(0,4),Color(DARK,.92))
		hint_ink.draw_polyline(outline,tint,1.6,true)
		if role=="elite":
			var is_buffed: bool = runtime.kind == runtime.C.Kind.EMPOWERED
			if is_buffed:
				label_at(hint_ink,p+Vector2(0,3.5),str(runtime.buffs),tint,10)
			var bar := Rect2(p+Vector2(-20.0,-15.0),Vector2(40.0,3.0))
			hint_ink.draw_rect(bar.grow(1.0),DARK)
			bar.size.x*=clampf(float(entry.hp)/maxf(1.0,float(entry.max_hp)),0,1)
			hint_ink.draw_rect(bar,tint)
		else:
			hint_ink.draw_circle(p,1.6,tint,true,-1.0,true)

func head_anchor(entry: Dictionary) -> Vector2:
	var body: Node2D = entry.get("body")
	if not is_instance_valid(body) or body.is_queued_for_deletion():
		return Vector2.INF
	var foot := hint_anchor(body.position,0)
	if not foot.is_finite():
		return Vector2.INF
	var art: Sprite2D = body.art
	var subject := _silhouette(art)
	var hd = runtime.field.hd_view
	if is_instance_valid(hd) and is_instance_valid(art):
		var rig = hd.world_view
		var card: Sprite3D = rig.actor_cards.get(art.get_instance_id())
		if is_instance_valid(card):
			var bounds := card.get_aabb()
			var on_card := Vector3(bounds.position.x+bounds.size.x*subject.x,
				bounds.end.y-bounds.size.y*subject.y,bounds.get_center().z)
			var world := card.to_global(on_card)
			if rig.camera.is_position_behind(world):
				return Vector2.INF
			return rig.camera.unproject_position(world)-Vector2(0,10.0)
	if is_instance_valid(art):
		var box := art.get_rect()
		var p := art.global_transform * (box.position+box.size*subject)
		return project(p)-Vector2(0,8)
	return foot-Vector2(0,46)

func _silhouette(art: Sprite2D) -> Vector2:
	if not is_instance_valid(art) or art.texture==null:
		return Vector2(.5,.12)
	var tex := art.texture
	var id := tex.get_instance_id()
	var frame_base := Rect2i(art.region_rect) if art.region_enabled else Rect2i(Vector2i.ZERO,Vector2i(tex.get_size()))
	var size := frame_base.size/Vector2i(art.hframes,art.vframes)
	if size.x<1 or size.y<1:
		return Vector2(.5,.12)
	var frame_box := Rect2i(frame_base.position+art.frame_coords*size,size)
	var key := [id,frame_box,art.flip_h,art.flip_v]
	if _silhouettes.has(key):
		return _silhouettes[key]
	if not _images.has(id):
		_images[id]=tex.get_image()
	var pixels: Image = _images[id]
	if pixels==null or pixels.is_empty() or pixels.is_compressed() or not Rect2i(Vector2i.ZERO,pixels.get_size()).encloses(frame_box):
		return Vector2(.5,.12)
	var opaque := pixels.get_region(frame_box).get_used_rect()
	if not opaque.has_area():
		return Vector2(.5,.12)
	var u := (float(opaque.position.x)+float(opaque.size.x)*.5)/float(size.x)
	var v := float(size.y-opaque.end.y if art.flip_v else opaque.position.y)/float(size.y)
	var result := Vector2(1.0-u if art.flip_h else u, v)
	_silhouettes[key]=result
	return result

func _goal(entry: Dictionary, leader: Variant) -> Vector2:
	if entry.event_role=="support" and is_instance_valid(leader):
		return leader.position
	return entry.get("event_anchor",runtime.center)

func _leader(live: Array[Dictionary]) -> Node2D:
	for e in live:
		if e.event_role=="elite" and is_instance_valid(e.body):
			return e.body
	return null

func _tint(entry: Dictionary) -> Color:
	return BRICK if entry.event_role in ["elite","support"] else (MINT if entry.event_role=="carrier" else GOLD)

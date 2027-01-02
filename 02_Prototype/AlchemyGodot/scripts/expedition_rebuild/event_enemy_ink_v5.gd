extends "res://scripts/world_events/presentation.gd"
## Event ownership selects foot dots and diamonds on the rendered sprites.

var _images := {}
var _silhouettes := {}

func _paint_world() -> void:
	super._paint_world()
	if not can_paint() or runtime.state!=runtime.State.ACTIVE:
		return
	var live: Array[Dictionary] = runtime.mobs()
	var screen := get_viewport_rect().grow(12.0)
	for entry: Dictionary in live:
		var body: Node2D = entry.get("body")
		if not is_instance_valid(body) or body.is_queued_for_deletion():
			continue
		var at := hint_anchor(body.position,0.0)
		if not at.is_finite() or not screen.has_point(at):
			continue
		world_ink.draw_circle(at,2.0,Color(GOLD,.75),true,-1.0,true)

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

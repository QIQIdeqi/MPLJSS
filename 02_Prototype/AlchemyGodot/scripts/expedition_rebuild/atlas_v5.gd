extends "res://scripts/expedition_lab/lab_map.gd"
## Survey map and interaction callouts for the streamed expedition.
## Atlas terrain comes from the exact same chunks as world collision. Only
## physically entered chunks enter the long-lived survey; no gates are leaked.

const INK := Color("#121d19")
const FRAME := Color("#56685b")
const EVENT_INK := Color("#89c6ae")
const OWNER_MARK := Color("#fff3cd")
const GATE_INK := Color("#8ce7ed")
const SURVEY_MEMORY_RADIUS := 2
const GUIDE := preload("res://ui/story_ui/combat_target_guide.gd")
const DIRECTION := preload("res://ui/story_ui/quest_direction.gd")
const BOSS_POINTER := preload("res://ui/story_ui/boss_gate_direction.svg")
const TERRAIN_TINTS := {
	"field":Color("#62785a"),"plain":Color("#62785a"),"meadow":Color("#62785a"),"grassland":Color("#62785a"),
	"valley":Color("#547674"),"ford":Color("#547674"),"river":Color("#547674"),"canyon":Color("#5f736f"),
	"maze":Color("#4e705b"),"woodland":Color("#4e705b"),"forest":Color("#4e705b"),"woods":Color("#4e705b"),
	"fishbone":Color("#807759"),"road":Color("#807759"),"trade":Color("#807759"),
	"three_yards":Color("#8a7655"),"reinforcement_keep":Color("#79616d"),
	"dungeon":Color("#726470"),"cave":Color("#726470"),"arena":Color("#726470")
}

var _survey: Dictionary = {}
var _in_arena := false
var _arena_page: Dictionary = {}
var _arena_stamp := ""
var _visited_keys: Dictionary = {}
var _boss_guide: GUIDE

func setup(source: Node2D) -> void:
	super.setup(source)
	name = "WildCountrySurvey"
	texture_filter = TEXTURE_FILTER_NEAREST
	_register_active()
	_boss_guide = GUIDE.new()
	_boss_guide.name = "WildsBossGateGuide"
	_boss_guide.tint = GATE_INK
	_boss_guide.glyph = "门"
	_boss_guide.lane = DIRECTION.Lane.BOSS_GATE
	_boss_guide.orbit_art = BOSS_POINTER
	add_child(_boss_guide)
	_boss_guide.interaction_pressed.connect(_interact_boss)

func _interact_boss() -> void:
	if not is_instance_valid(field) or atlas or retry or get_tree().paused or field.world_controls_blocked():
		return
	var gate: Dictionary = field.wilds_guided_gate()
	if not gate.is_empty() and field.nearest_gate.get("id", "") == gate.id:
		field.use_gate(field.nearest_gate)

func _update_boss_guide() -> void:
	if _in_arena or atlas or retry or field.ended or not field.stage_active or get_tree().paused or field.world_controls_blocked():
		_boss_guide.dismiss()
		return
	var gate: Dictionary = field.wilds_guided_gate()
	if gate.is_empty():
		_boss_guide.dismiss()
		return
	var wording := String(gate.get("label", "首领门"))
	var point: Vector2 = gate.position
	var intent := {}
	if field.nearest_gate.get("id", "") == gate.id:
		intent = {"id":"boss_gate", "label":"挑战首领", "point":point, "height":0.65, "y_offset":0.0}
	var other_pin := Vector2.INF
	if is_instance_valid(field.world_events.view) and is_instance_valid(field.world_events.view.guide):
		other_pin = field.world_events.view.guide.edge_point
	_boss_guide.present(field, point, wording, intent, 1.58, -18.0, true, other_pin)

func _process(dt: float) -> void:
	if not is_instance_valid(field):
		return
	_register_active()
	_update_boss_guide()
	super._process(dt)

func _register_active() -> void:
	var arena: Dictionary = field.arena_gate
	_in_arena = not arena.is_empty()
	if _in_arena:
		var stamp := str(arena.get("id", "arena"))
		if _arena_stamp != stamp:
			_arena_stamp = stamp
			var chamber: Variant = field.get("_rift_arena")
			if chamber is Rect2 and chamber.has_area():
				var solid := Image.create_empty(1,1,false,Image.FORMAT_RGBA8)
				solid.fill(TERRAIN_TINTS.arena)
				_arena_page = {"picture":ImageTexture.create_from_image(solid),"world":chamber,"label":String(arena.get("label","封闭试炼场"))}
			else:
				_arena_page = _capture(field.layout)
		return
	_arena_stamp = ""
	_arena_page.clear()
	var key: Vector2i = field.active_key
	_visited_keys[key] = true
	if field.chunks.has(key) and not _survey.has(key):
		_survey[key] = _capture(field.chunks[key])
	for old: Vector2i in _survey.keys():
		var diff := (old-key).abs()
		if maxi(diff.x,diff.y) > SURVEY_MEMORY_RADIUS:
			_survey.erase(old)

func _capture(chunk: Dictionary) -> Dictionary:
	var grid: Dictionary = chunk.get("grid", {})
	var extent: Vector2i = grid.get("size", Vector2i.ZERO)
	var cell_size := float(grid.get("cell_size", 24.0))
	var origin: Vector2 = grid.get("origin", Vector2.ZERO)
	var mask: PackedByteArray = grid.get("open", PackedByteArray())
	if extent.x < 1 or extent.y < 1 or mask.size() != extent.x * extent.y:
		return {}
	var top_color: Color = TERRAIN_TINTS.get(String(chunk.get("biome", "arena" if _in_arena else "field")), Color("#61745d"))
	var edge_color := top_color.lightened(.35)
	var body := PackedByteArray()
	body.resize(mask.size()*4)
	for y in extent.y:
		for x in extent.x:
			var n := x+y*extent.x
			if mask[n] == 0:
				continue
			# Do not artificially outline the seam of two adjoining chunks.
			var edge: bool = (x>0 and mask[n-1]==0) or (x<extent.x-1 and mask[n+1]==0) or (y>0 and mask[n-extent.x]==0) or (y<extent.y-1 and mask[n+extent.x]==0)
			var c := edge_color if edge else top_color.lightened(float(posmod(x*17+y*23,4))*.013)
			body[n*4] = c.r8
			body[n*4+1] = c.g8
			body[n*4+2] = c.b8
			body[n*4+3] = 246
	# The faint tracks are terrain ink, not player markers, and are clipped to
	# the surveyed page. The unmarked meadow on either side is still walkable.
	for trail: Dictionary in chunk.get("paths", []):
		if trail.get("kind","")!="plain_worn_track":
			continue
		for point: Vector2 in trail.points:
			var p := Vector2i(((point-origin)/cell_size).floor())
			for d: Vector2i in [Vector2i.ZERO,Vector2i.RIGHT,Vector2i.DOWN]:
				var q := p+d
				if not Rect2i(Vector2i.ZERO,extent).has_point(q):
					continue
				var n := q.x+q.y*extent.x
				if mask[n]!=0:
					var ink := top_color.lerp(Color("#c5b483"),.32 if d==Vector2i.ZERO else .17)
					body[n*4]=ink.r8
					body[n*4+1]=ink.g8
					body[n*4+2]=ink.b8
	return {
		"picture": ImageTexture.create_from_image(Image.create_from_data(extent.x,extent.y,false,Image.FORMAT_RGBA8,body)),
		"world": Rect2(origin, Vector2(extent)*cell_size),
		"label": String(chunk.get("label","封闭试炼场")),
		"landmarks": chunk.get("terrain_marks", [])
	}

func draw_minimap_layer(target: Control) -> void:
	if not is_instance_valid(field) or not is_instance_valid(field.player) or target.size.x < 32 or target.size.y < 32:
		return
	target.draw_rect(Rect2(Vector2.ZERO,target.size),INK)
	var frame := Rect2(Vector2.ZERO, target.size).grow(-6.0)
	_draw_survey(target, _minimap_source(frame), frame, true)

func _minimap_source(frame: Rect2) -> Rect2:
	if _in_arena and not _arena_page.is_empty():
		return _arena_page.world
	var extent := Vector2(1740.0 * frame.size.x/frame.size.y,1740.0)
	return Rect2(field.player.position - extent * .5, extent)

func _compact_gate_pin(at: Vector2, source: Rect2, frame: Rect2) -> Dictionary:
	# Only the currently guided gate is pinned outside the map. Every known
	# gate inside the map is plotted at its exact terrain coordinate.
	if not at.is_finite() or source.has_point(at):
		return {}
	var target := _map_at(at, source, frame)
	var origin := _map_at(field.player.position, source, frame)
	var bearing := origin.direction_to(target)
	return {"point": GUIDE.pin_position(target, origin, frame.grow(-10.0)), "heading": bearing}

func _draw_survey(c: Control, source: Rect2, frame: Rect2, compact: bool) -> void:
	if not source.has_area():
		return
	for key: Vector2i in field.chunks if not _in_arena else []:
		# Draw explored sectors even if they are outside the immediate vicinity.
		if not _visited_keys.has(key):
			continue
		if not _survey.has(key):
			_survey[key] = _capture(field.chunks[key])
	var drawn: Array = [_arena_page] if _in_arena else _survey.values()
	for page: Dictionary in drawn:
		if page.is_empty():
			continue
		_draw_page(c, page, source, frame)
		if not compact and not _in_arena:
			var world: Rect2 = page.world
			var p := world.position + world.size * Vector2(.10, .15)
			if source.grow(-40).has_point(p):
				c.draw_string(_font, _map_at(p, source, frame), String(page.label), HORIZONTAL_ALIGNMENT_LEFT, -1, 14, LIGHT)
	if not _in_arena:
		for gate: Dictionary in _known_gates():
			if not compact and gate.has("key") and not _survey.has(gate.key):
				continue
			var p: Vector2 = gate.get("position",Vector2.INF)
			var id := String(gate.get("id",""))
			if not field.seen_bosses.has(id) or not source.has_point(p):
				continue
			var at := _map_at(p,source,frame)
			c.draw_circle(at, 6.0 if compact else 8.0, INK, true, -1.0, true)
			_diamond(c,at,4.0 if compact else 6.0,GATE_INK)
			if not compact:
				_mark_survey(c,at,String(gate.get("label","首领门")),GATE_INK,frame)
		var runtime: Variant = field.world_events
		if is_instance_valid(runtime) and runtime.has_method("markers"):
			for event: Dictionary in runtime.markers():
				if not compact and event.has("chunk") and not _survey.has(event.chunk):
					continue
				var p: Vector2 = event.get("position", Vector2.INF)
				if not source.has_point(p):
					continue
				var at := _map_at(p,source,frame)
				c.draw_circle(at, 5.4, INK, true, -1.0, true)
				var state := String(event.get("state", "available"))
				var ink := EVENT_INK if not state in ["completed","failed"] else FRAME.lightened(.18)
				_diamond(c,at,3.3 if compact else 4.7,ink)
				if not compact:
					var label := String(event.get("label","世界事件"))
					if state == "completed":
						label += " · 完成"
					elif state == "failed":
						label += " · 已结束"
					_mark_survey(c,at,label,ink,frame)
		if is_instance_valid(runtime) and runtime.has_method("active_objective_markers"):
			for optic: Dictionary in runtime.active_objective_markers():
				var at: Vector2 = optic.position
				if not source.has_point(at):
					continue
				var mini_at := _map_at(at,source,frame)
				c.draw_circle(mini_at,4.4,INK,true,-1,true)
				c.draw_circle(mini_at,3.1,Color("#e7bd83"),false,1.6,true)
				if not compact:
					_mark_survey(c,mini_at,optic.label,Color("#e7bd83"),frame)
		if compact:
			var pin := _compact_gate_pin(field.wilds_guided_gate().get("position", Vector2.INF), source, frame)
			if not pin.is_empty():
				var point: Vector2 = pin.point
				var dir: Vector2 = pin.heading
				# Badge is intentionally inset; arrowhead distinguishes bearing
				# from an accurate position diamond.
				var shoulder := point - dir * 3.0
				var wing := dir.orthogonal() * 4.0
				c.draw_circle(point, 6.0, INK, true, -1.0, true)
				c.draw_colored_polygon(PackedVector2Array([point + dir * 5.5, shoulder + wing, shoulder - wing]), GATE_INK)
	else:
		var back: Variant = field.get("_return_gate")
		if back is Dictionary and back.has("position") and source.has_point(back.position):
			_diamond(c,_map_at(back.position,source,frame),4.0 if compact else 6.0,RETURN_COLOR)
	if source.has_point(field.player.position):
		var point := _map_at(field.player.position,source,frame)
		c.draw_circle(point, 5.8 if compact else 8.0, INK, true, -1.0, true)
		c.draw_circle(point, 3.6 if compact else 5.2, OWNER_MARK, true, -1.0, true)

func _known_gates() -> Array[Dictionary]:
	var collected := {}
	for gate: Dictionary in field.boss_gates.values():
		if field.seen_bosses.has(String(gate.get("id",""))):
			collected[String(gate.get("id",""))] = gate
	for id: Variant in field.seen_bosses:
		var state: Variant = field.seen_bosses[id]
		if state is Dictionary:
			collected[String(id)] = state
	var result: Array[Dictionary] = []
	result.assign(collected.values())
	return result

func _draw_page(c: Control, page: Dictionary, source: Rect2, frame: Rect2) -> void:
	var original: Rect2 = page.world
	var expose := original.intersection(source)
	if not expose.has_area():
		return
	var tex: Texture2D = page.picture
	var scale_px := tex.get_size() / original.size
	var tex_source := Rect2((expose.position-original.position)*scale_px, expose.size*scale_px)
	c.draw_texture_rect_region(tex,_map_rect(expose,source,frame),tex_source)

func _mark_survey(c: Control, at: Vector2, label: String, ink: Color, frame: Rect2) -> void:
	var label_size := _font.get_string_size(label,HORIZONTAL_ALIGNMENT_LEFT,-1,13)
	var plate := Rect2(at+Vector2(8,-13), Vector2(label_size.x+10,20))
	if not frame.encloses(plate):
		plate.position.x = at.x-plate.size.x-8
	if not frame.encloses(plate):
		return
	c.draw_rect(plate,Color(INK,.94))
	c.draw_string(_font,plate.position+Vector2(5,14),label,HORIZONTAL_ALIGNMENT_LEFT,-1,13,ink)

func _draw() -> void:
	if not is_instance_valid(field) or not is_instance_valid(field.player) or _font == null:
		return
	if atlas:
		_draw_atlas()
		return
	var key: Vector2i = field.active_key
	var current: Dictionary = field.chunks.get(key,{})
	var region := String(current.get("label","野外"))
	if _in_arena:
		region = String(field.arena_gate.get("label", "首领试炼"))
	var header := Rect2(20,12,270,52)
	draw_rect(header,Color(INK,.90))
	draw_line(header.position, header.position+Vector2(header.size.x,0),FRAME.lightened(.2),1.4)
	draw_string(_font,Vector2(32,31),"灰渡 · 无垠边野   /   #%d" % int(field.field_seed),HORIZONTAL_ALIGNMENT_LEFT,-1,14,LIGHT)
	# Keep region ink neutral; level danger is a small accent, not a second tracker.
	draw_string(_font, Vector2(32,54), region, HORIZONTAL_ALIGNMENT_LEFT, -1, 22, PAPER)
	if not _in_arena:
		var terrain_level: int = field.terrain_level_for(key)
		var label := "地形 Lv.%d" % terrain_level
		var right_align := _font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, 14).x
		var high: bool = terrain_level >= field.level + 2
		draw_string(_font, Vector2(277-right_align,54), label, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, BOSS_COLOR if high else LIGHT)
	var shortcuts := "M 通行图" if field.from_village_selection else "M 通行图  ·  F6 重开  ·  F7/F8 换种子"
	draw_string(_font,Vector2(28,size.y-24),shortcuts,HORIZONTAL_ALIGNMENT_LEFT,-1,13,LIGHT)
	if retry:
		var box := Rect2(size*.5-Vector2(192,48),Vector2(384,96))
		draw_rect(box,Color(INK,.98))
		draw_rect(box,ELITE_COLOR,false,1.2)
		draw_string(_font,box.position+Vector2(23,41),"本次远征结束",HORIZONTAL_ALIGNMENT_LEFT,-1,27,PAPER)
		draw_string(_font,box.position+Vector2(23,74),"F6 重开本图  /  F7 新地图",HORIZONTAL_ALIGNMENT_LEFT,-1,16,LIGHT)
		return
	_draw_world_marks()

func _draw_atlas() -> void:
	draw_rect(Rect2(Vector2.ZERO,size),Color("#101916eb"))
	var outer := Rect2(size*Vector2(.065,.085),size*Vector2(.87,.83))
	draw_rect(outer,INK)
	draw_rect(outer,FRAME.lightened(.14),false,1.2)
	draw_string(_font,outer.position+Vector2(22,36),"实地通行图   /   生境与领地   /   #%d" % int(field.field_seed),HORIZONTAL_ALIGNMENT_LEFT,-1,24,PAPER)
	draw_line(outer.position+Vector2(22,51),outer.position+Vector2(outer.size.x-22,51),FRAME,1.1)
	var frame := Rect2(outer.position+Vector2(22,71),outer.size-Vector2(44,119))
	var source := _chart_source(frame)
	if _in_arena and not _arena_page.is_empty():
		source = _arena_page.world
	_draw_survey(self,source,frame,false)
	draw_string(_font,Vector2(outer.position.x+22,outer.end.y-18),"青菱 已发现首领门  ·  绿菱 附近世界事件  ·  白点 当前位置      M 关闭",HORIZONTAL_ALIGNMENT_LEFT,-1,14,LIGHT)

func _chart_source(frame: Rect2) -> Rect2:
	# Follow the visited masks rather than a wide, mostly blank, fixed viewport.
	# The streaming state lives in the field; zoom changes chart framing only.
	var combined := Rect2(field.player.position, Vector2.ONE)
	var screen_ratio := frame.size.x/frame.size.y
	var maximum := Vector2(7560.0*screen_ratio,7560.0)
	var allowed := Rect2(field.player.position-maximum*.5,maximum)
	for page: Dictionary in _survey.values():
		if not page.is_empty():
			var sector: Rect2 = page.world
			var crop := sector.intersection(allowed)
			if crop.has_area():
				combined = combined.merge(crop)
	combined = combined.grow(240.0)
	var span := combined.size
	if span.x/span.y < screen_ratio:
		span.x = span.y*screen_ratio
	else:
		span.y = span.x/screen_ratio
	return Rect2(combined.get_center()-span*.5,span)

func _draw_world_marks() -> void:
	var best: Dictionary = field.nearest_gate
	if _in_arena:
		if not best.is_empty() and best.get("kind") == "return":
			var dest: Vector2 = field.screen_at(best.position)-Vector2(0,84)
			_mark(dest,"F  "+String(best.get("label","回到野外")),RETURN_COLOR,true)
		return

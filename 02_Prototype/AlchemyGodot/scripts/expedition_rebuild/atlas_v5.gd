extends "res://scripts/expedition_lab/lab_map.gd"
## Survey map and interaction callouts for the streamed expedition.
## Atlas terrain comes from the exact same chunks as world collision. Only
## physically entered chunks enter the long-lived survey; no gates are leaked.

const INK := Color("#2c190f")
const F := preload("res://scripts/hd2d/folio.gd")
const RELIEF := preload("res://scripts/hd2d/cartography/relief.gd")
const GRANARY := preload("res://scripts/hd2d/abandoned_granary.gd")
const CHART := preload("res://scripts/hd2d/cartography/atlas.gd")
const LENS := preload("res://scripts/hd2d/cartography/field_chart.gd")
const EVENT_INK := Color("#89c6ae")
const OWNER_MARK := Color("#fff3cd")
const GATE_INK := Color("#8ce7ed")
const MAP_ART_DIR := "res://art/ui/wilds_atlas/"
const MAP_ART_KEYS := ["player","boss_gate","return_gate","collect","objective","elite","event",
	"event_interact","event_waves","event_sectors","event_altars","event_recover","event_defend","event_empowered"]
const EVENT_ART := ["event_interact","event_waves","event_sectors","event_altars","event_recover","event_defend","event_empowered"]
const MATERIALS := preload("res://data/materials/material_data.gd")
const MAP_GOLD := Color("#f5ce88")
const MAP_PEARL := Color("#ffecc4")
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
var _map_art: Dictionary = {}
var _map_veil := ColorRect.new()
var _map_base: Control
var _pins: Control

func setup(source: Node2D) -> void:
	super.setup(source)
	# Keep the brass lens between the moving survey and the live markers.
	# Its antialiased rim only changes on resize. Other map consumers can
	# still draw the complete chart into a single target.
	_map_base = source.get_node_or_null("Interface/CombatHUD/Right/Map/Terrain")
	if _map_base:
		var glass := _chart_layer()
		glass.draw.connect(LENS.glass.bind(glass))
		_pins = _chart_layer()
		_pins.draw.connect(_draw_pins)
	_map_veil.mouse_filter = MOUSE_FILTER_IGNORE
	_map_veil.show_behind_parent = true
	_map_veil.visible = atlas
	# Combine the former two dark washes below the terrain and legend.
	_map_veil.color = Color("#141119fc")
	_map_veil.material = F.IMPRINT
	add_child(_map_veil)
	_map_veil.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	name = "WildCountrySurvey"
	texture_filter = TEXTURE_FILTER_NEAREST
	for key: String in MAP_ART_KEYS:
		var path := MAP_ART_DIR + key + ".png"
		if ResourceLoader.exists(path):
			var tex := load(path) as Texture2D
			if tex:
				_map_art[key] = tex
	if not field.get("slice_atlas"):
		_register_active()
	_boss_guide = GUIDE.new()
	_boss_guide.name = "WildsBossGateGuide"
	_boss_guide.tint = GATE_INK
	_boss_guide.glyph = "门"
	_boss_guide.lane = DIRECTION.Lane.BOSS_GATE
	_boss_guide.orbit_art = BOSS_POINTER
	add_child(_boss_guide)
	_boss_guide.interaction_pressed.connect(_interact_boss)

func toggle_atlas() -> void:
	super.toggle_atlas()
	_map_veil.visible = atlas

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
				var solid: Image
				if GRANARY.bounds_for(field).has_area():
					solid = GRANARY.survey(chamber, chamber)
				else:
					solid = RELIEF.court(chamber.size, int(arena.get("identity", 0)))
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
	var biome := String(chunk.get("biome","arena" if _in_arena else "field"))
	var ground: Color = TERRAIN_TINTS.get(biome,Color("#61745d"))
	return RELIEF.capture(chunk, ground)

func _chart_layer() -> Control:
	var layer := Control.new()
	layer.mouse_filter = MOUSE_FILTER_IGNORE
	_map_base.add_child(layer)
	layer.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	return layer

func _draw_pins() -> void:
	if not is_instance_valid(field) or not is_instance_valid(field.player) or _pins.size.x < 32 or _pins.size.y < 32:
		return
	var frame := Rect2(Vector2.ZERO, _pins.size)
	var source := _minimap_source(frame)
	if _in_arena:
		frame = COMPASS.page_frame(_pins.size, source.size)
	if source.has_area():
		_draw_map_marks(_pins, source, frame, true)

func draw_minimap_layer(target: Control) -> void:
	if not is_instance_valid(field) or not is_instance_valid(field.player) or target.size.x < 32 or target.size.y < 32:
		return
	target.texture_filter = TEXTURE_FILTER_NEAREST
	target.draw_rect(Rect2(Vector2.ZERO,target.size),CHART.SURFACE)
	var frame := Rect2(Vector2.ZERO, target.size)
	var source := _minimap_source(frame)
	if _in_arena:
		frame = COMPASS.page_frame(target.size, source.size)
	_draw_survey(target, source, frame, true)

func _minimap_source(frame: Rect2) -> Rect2:
	if _in_arena and not _arena_page.is_empty():
		return _arena_page.world
	var extent := Vector2(1740.0 * frame.size.x/frame.size.y,1740.0)
	return Rect2(field.player.position - extent * .5, extent)

func _compact_gate_pin(at: Vector2, source: Rect2, frame: Rect2) -> Dictionary:
	# A target in the square page corners may lie outside the round glass.
	if not at.is_finite():
		return {}
	var target := _map_at(at, source, frame)
	var radius := minf(frame.size.x, frame.size.y) * 0.5
	if source.has_point(at) and frame.get_center().distance_to(target) <= radius - 10.0:
		return {}
	var bearing := frame.get_center().direction_to(target)
	return {"point": frame.get_center() + bearing * (radius - 15.0), "heading": bearing}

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
				var title:=String(page.label)
				var ink:=F.PAPER
				if _tracking_regions():
					var counted:bool=field.quality_gathering.region_counted(world.get_center())
					title+=" · 已计" if counted else " · 未计"
					ink=Color("91e0ce") if counted else MAP_GOLD
				_mark_survey(c,_map_at(p,source,frame),title,ink,frame)
	if compact and c == _map_base:
		_pins.queue_redraw()
		return
	if compact:
		LENS.glass(c)
	_draw_map_marks(c, source, frame, compact)

func _tracking_regions() -> bool:
	if _in_arena or field.get("portal_ready"): return false
	var gathering=field.get("quality_gathering")
	return gathering and (gathering.tracking or gathering.revisit or (gathering.road and gathering._road_sampled()))

static func map_event_art(kind: int) -> String:
	return EVENT_ART[kind] if kind >= 0 and kind < EVENT_ART.size() else "event"

func _is_mapped(at: Vector2) -> bool:
	return at.is_finite() and (_in_arena or _survey.has(field.chunk_at(at)))

func _map_marks(source: Rect2, compact: bool) -> Array[Dictionary]:
	var marks: Array[Dictionary] = []
	if not _in_arena:
		for gate: Dictionary in _known_gates():
			var at: Vector2 = gate.get("position",Vector2.INF)
			if source.has_point(at) and _is_mapped(at):
				marks.append({"at":at,"art":"boss_gate","label":String(gate.get("label","首领门")),"ink":GATE_INK,"priority":90})
		var runtime: Variant = field.world_events
		if _tracking_regions() and (not runtime or runtime.state!=runtime.State.ACTIVE):
			var exit_point:Vector2=field.quality_gathering.road_exit(field.player.position)
			if source.has_point(exit_point) and exit_point.is_finite():
				marks.append({"at":exit_point,"art":"objective","label":"路口 · 前往未计区域","ink":Color("9cfce0"),"priority":78})
		if is_instance_valid(runtime) and runtime.has_method("markers"):
			for event: Dictionary in runtime.markers():
				var at: Vector2 = event.get("position",Vector2.INF)
				if not source.has_point(at) or not _is_mapped(at):
					continue
				var state := String(event.get("state","available"))
				var done := state in ["completed","failed"]
				var label := String(event.get("label","世界事件"))
				if done:
					label += " · 完成" if state == "completed" else " · 已结束"
				elif _tracking_regions():
					label+=" · 本区已计" if field.quality_gathering.region_counted(at) else " · 可推进寻门"
				marks.append({"at":at,"art":map_event_art(int(event.get("kind",-1))),"label":label,
					"ink":EVENT_INK,"muted":done,"priority":30 if done else 74})
		if is_instance_valid(runtime) and runtime.has_method("active_objective_markers"):
			for objective: Dictionary in runtime.active_objective_markers():
				var at: Vector2 = objective.position
				if source.has_point(at) and _is_mapped(at):
					marks.append({"at":at,"art":"objective","label":objective.label,"ink":MAP_GOLD,"priority":76})
	else:
		var back: Variant = field.get("_return_gate")
		if back is Dictionary and back.has("position") and source.has_point(back.position):
			marks.append({"at":back.position,"art":"return_gate","label":String(back.get("label","回村")),"ink":RETURN_COLOR,"priority":95})
	# Display only existing, nearby important material in the run; never reveal
	# remembered/offloaded drops, basic XP/currency, or unopened event rewards.
	var notable: Array[Dictionary] = []
	for drop: Dictionary in field.material_drops:
		if int(drop.get("tier",0)) < 2 or not is_instance_valid(drop.get("sprite")) \
			or drop.has("landing") or float(drop.get("magnet_speed",0.0)) > 0.0:
			continue
		var at: Vector2 = drop.sprite.position
		var distance: float = field.player.position.distance_squared_to(at)
		if distance <= 900.0 * 900.0 and source.has_point(at) and _is_mapped(at):
			notable.append({"at":at,"art":"collect","label":MATERIALS.name_of(String(drop.material_id)),
				"ink":Color("#efc978"),"priority":60,"distance":distance})
	notable.sort_custom(func(a:Dictionary,b:Dictionary)->bool: return a.distance < b.distance)
	for i in mini(notable.size(), 4 if compact else 8):
		marks.append(notable[i])
	for enemy: Dictionary in field.enemies:
		# Ordinary contacts are drawn by _draw_contacts. Avoid looking up
		# their surveyed chunk a second time in the elite-only pass.
		var boss := bool(enemy.get("boss",false))
		if not boss and enemy.get("event_role","") != "elite":
			continue
		if not is_instance_valid(enemy.get("body")):
			continue
		var body: Node2D = enemy.body
		var at := body.position
		if not source.has_point(at) or not _is_mapped(at):
			continue
		marks.append({"at":at,"art":"elite","label":"首领" if boss else "精英",
			"ink":ELITE_COLOR,"priority":69})
	return marks

func _draw_map_marks(c: Control, source: Rect2, frame: Rect2, compact: bool) -> void:
	var marks := _map_marks(source,compact)
	var center := frame.get_center()
	var radius := minf(frame.size.x,frame.size.y)*0.5
	var hero_is_visible := source.has_point(field.player.position)
	var hero := _map_at(field.player.position,source,frame).round()
	var icon_size := 16.0 if compact else 24.0
	var hero_size := 24.0 if compact else 32.0
	if compact:
		_draw_contacts(c,source,frame)
	var claimed: Array[Rect2] = []
	if hero_is_visible:
		claimed.append(Rect2(hero - Vector2.ONE * (hero_size*.5+1),Vector2.ONE * (hero_size+2)))
	# Remove overlapping lower-priority symbols instead of shifting their world
	# anchors. Compact map uses the true marker center or the explicit Boss bearing.
	marks.sort_custom(func(a:Dictionary,b:Dictionary)->bool: return a.priority > b.priority)
	var accepted: Array[Dictionary] = []
	for mark: Dictionary in marks:
		var at := _map_at(mark.at,source,frame).round()
		if compact and center.distance_to(at) > radius - (icon_size*.5+1):
			continue
		var box := Rect2(at - Vector2.ONE*icon_size*.5,Vector2.ONE*icon_size)
		if claimed.any(func(other:Rect2)->bool: return other.intersects(box)):
			if mark.priority < 60:
				continue
			var placed := _nearby_pin(at,center,frame,radius,compact,icon_size,claimed)
			if not placed.has_area():
				continue
			box = placed
			mark.leader = at
		if not frame.encloses(box):
			continue
		claimed.append(box.grow(1))
		mark.box = box
		accepted.append(mark)
	accepted.reverse()
	for mark: Dictionary in accepted:
		var box: Rect2 = mark.box
		if mark.has("leader"):
			c.draw_line(mark.leader,box.get_center(),INK,3.0,false)
			c.draw_line(mark.leader,box.get_center(),mark.ink,1.0,false)
		_draw_icon(c,mark.art,box,mark.ink,bool(mark.get("muted",false)))
	if compact and not _in_arena:
		var pin := _compact_gate_pin(field.wilds_guided_gate().get("position",Vector2.INF),source,frame)
		if not pin.is_empty():
			var point: Vector2 = pin.point.round()
			var dir: Vector2 = pin.heading
			_draw_icon(c,"boss_gate",Rect2(point-Vector2(8,8),Vector2(16,16)),GATE_INK)
			_bearing(c,point,dir,7.0,GATE_INK)
	if hero_is_visible:
		_draw_icon(c,"player",Rect2(hero-Vector2.ONE*hero_size*.5,Vector2.ONE*hero_size),MAP_PEARL)
		var heading: Vector2 = field.player.direction
		if heading.length_squared() > .01:
			_bearing(c,hero,heading.normalized(),hero_size*.5-1,MAP_PEARL)
	if not compact:
		var pointer := c.get_local_mouse_position()
		for mark: Dictionary in accepted:
			if mark.box.grow(3).has_point(pointer):
				_mark_survey(c,mark.box.get_center()+Vector2(5,0),mark.label,mark.ink,frame)
				return
		if not _in_arena and frame.has_point(pointer) and pointer.distance_to(hero) > hero_size * 0.5:
			var scale_ := minf(frame.size.x / source.size.x, frame.size.y / source.size.y)
			var world := source.get_center() + (pointer - frame.get_center()) / scale_
			var land := RELIEF.landmark_at(_survey.get(field.chunk_at(world), {}), world)
			if not land.is_empty():
				_mark_survey(c, pointer + Vector2(6, 0), land, F.MINT, frame)

# Only use an offset for true collisions, prefer the shortest separation
# away from the portrait; a leader connects every offset pin to its anchor.
static func _nearby_pin(at:Vector2, center:Vector2, frame:Rect2, radius:float, compact:bool,
		side:float, claimed:Array[Rect2])->Rect2:
	var preferred := center.direction_to(at) if at.distance_squared_to(center) > 1.0 else Vector2.UP
	for ring: int in [1,2]:
		for eighth: int in [0,1,-1,2,-2,3,-3,4]:
			var candidate := (at + preferred.rotated(PI*.25*eighth) * (side*.75+8.0)*ring).round()
			if compact and center.distance_to(candidate) > radius-side*.5-2.0:
				continue
			var box := Rect2(candidate-Vector2.ONE*side*.5,Vector2.ONE*side)
			if frame.encloses(box) and not claimed.any(func(other:Rect2)->bool: return other.intersects(box)):
				return box
	return Rect2()

func _draw_contacts(c:Control, source:Rect2, frame:Rect2) -> void:
	var radius := minf(frame.size.x,frame.size.y)*0.5-3
	var center := frame.get_center()
	var limit := radius * radius
	var count := 0
	for enemy: Dictionary in field.enemies:
		if count >= 96:
			return
		if not is_instance_valid(enemy.get("body")) or bool(enemy.get("boss",false)) or enemy.get("event_role","") == "elite":
			continue
		var body: Node2D = enemy.body
		var at := body.position
		if not source.has_point(at) or not _is_mapped(at):
			continue
		var xy := _map_at(at,source,frame).round()
		if center.distance_squared_to(xy) < limit:
			c.draw_rect(Rect2(xy-Vector2.ONE,Vector2(2,2)),Color("#9d6659aa"))
			count += 1

func _draw_icon(c: Control, art: String, bounds: Rect2, ink: Color, muted := false) -> void:
	var tex := _map_art.get(art) as Texture2D
	if tex:
		var modulate_ := Color(.66,.67,.64,.60) if muted else Color.WHITE
		c.draw_texture_rect(tex,bounds,false,modulate_)
	else:
		var center := bounds.get_center()
		c.draw_rect(Rect2(center-Vector2(4,4),Vector2(8,8)),INK)
		_diamond(c,center,2.8,ink)

static func _bearing(c: Control, at: Vector2, dir: Vector2, ridge: float, fill: Color) -> void:
	var stem := at+dir*ridge
	var wing := dir.orthogonal()*3.0
	var points := PackedVector2Array([(stem+dir*6).round(),(stem+wing).round(),(stem-wing).round()])
	c.draw_colored_polygon(points,fill)
	points.append(points[0])
	c.draw_polyline(points,Color("#202321"),2.0,false)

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
	var target := _map_rect(expose,source,frame)
	c.draw_texture_rect_region(tex,target,tex_source)
	if page.has("edges"):
		preload("res://scripts/expedition_rebuild/survey_terrain_v5.gd").draw_edges(c,page.edges,tex_source,target)

func _mark_survey(c: Control, at: Vector2, label: String, ink: Color, frame: Rect2) -> void:
	var label_size := _font.get_string_size(label,HORIZONTAL_ALIGNMENT_LEFT,-1,13)
	var plate := Rect2(at+Vector2(8,-13), Vector2(label_size.x+10,20))
	if not frame.encloses(plate):
		plate.position.x = at.x-plate.size.x-8
	if not frame.encloses(plate):
		return
	c.draw_style_box(F.box(Color("#311e14df"), F.LINE, 3), plate.grow(2))
	c.draw_string(_font,plate.position+Vector2(5,14),label,HORIZONTAL_ALIGNMENT_LEFT,-1,13,ink)

func hud_region() -> String:
	if _in_arena:
		return "废弃粮仓" if field.level_id in [&"greyford_wilds", &"greyford_wilds_lab"] else String(field.arena_gate.get("label", "首领试炼"))
	var current: Dictionary = field.chunks.get(field.active_key,{})
	return String(current.get("label","野外"))

func hud_details() -> String:
	var shortcuts := BINDINGS.label("world_map") + " 通行图" + ("" if field.from_village_selection else "  ·  F6 重开  ·  F7/F8 换种子")
	return "灰渡 · 无垠边野   /   #%d\n%s" % [int(field.field_seed), shortcuts]

func _draw() -> void:
	if not is_instance_valid(field) or not is_instance_valid(field.player) or _font == null:
		return
	if atlas:
		_draw_atlas()
		return
	if retry:
		var box := Rect2(size*.5-Vector2(192,48),Vector2(384,96))
		draw_rect(box,Color(INK,.98))
		draw_rect(box,ELITE_COLOR,false,1.2)
		draw_string(_font,box.position+Vector2(23,41),"本次远征结束",HORIZONTAL_ALIGNMENT_LEFT,-1,27,PAPER)
		draw_string(_font,box.position+Vector2(23,74),"F6 重开本图  /  F7 新地图",HORIZONTAL_ALIGNMENT_LEFT,-1,16,LIGHT)
		return
	_draw_world_marks()

func _draw_atlas() -> void:
	var page := CHART.draw_page(self, _font, BINDINGS.label("world_map") + " 关闭")
	var window := _chart_source(page)
	if _in_arena and not _arena_page.is_empty():
		window = _arena_page.world
	_draw_survey(self, window, page, false)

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
			_mark(dest,BINDINGS.label("interact")+"  "+String(best.get("label","回到野外")),RETURN_COLOR,true)
		return

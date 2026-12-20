extends SceneTree
## Unit + engine contracts; not a timed playthrough.
const S = preload("res://scripts/world_events/region_stories.gd")
const E = preload("res://scripts/expedition_rebuild/events_v5.gd")
const C = preload("res://scripts/world_events/catalog.gd")
class OpenGround extends Node2D:
	var terrain_seed := 731
	var level_id := &"manor_03"
	var quality_gathering = null
	func lab_can_walk(_at, _radius := 0.0): return true
var checks := 0
var faults := 0
func check(ok: bool, why: String) -> void:
	checks += 1
	if not ok:
		push_error(why)
		faults += 1
func _initialize() -> void:
	run.call_deferred()
func run() -> void:
	var field := OpenGround.new()
	root.add_child(field)
	var rt := E.new()
	rt.field = field
	var exposed := 0
	for region: StringName in C.POOLS:
		field.level_id = region
		exposed += C.POOLS[region].size()
		for kind in C.TITLES.size():
			var row := S.incident(region,kind)
			check(row.size()==3 and row[1].length()<=36 and row[2].length()<=36, "compact localized copy %s/%d" % [region,kind])
		var debug_site := {"id":"square", "position":Vector2.ZERO,"radius":390.0,"profile":"open","kind":C.Kind.EMPOWERED,"major":true,"placements":[Vector2(-240,0),Vector2(0,240),Vector2(240,0)],"bounds":Rect2(-1200,-1200,2400,2400)}
		rt.set_chunk_sites(Vector2i.ZERO,[debug_site])
		var site: Dictionary = rt._chunks[Vector2i.ZERO][0]
		check(site.allowed == C.POOLS[region], "district contract captured before worker")
		rt._resolve_profile(site)
		check(C.POOLS[region].has(site.kind), "downgrade still yields a playable district kind: %s" % region)
		check(site.major==(region==&"capital_05"), "only capital keeps the reinforced leader major")
		var mesh := load("res://art/hd2d/models/campaign_v5/%s/event.res" % region) as ArrayMesh
		var texture := load("res://art/world_event_sites/%s.png" % region) as Texture2D
		check(mesh != null and mesh.get_surface_count()>0 and mesh.get_aabb().size.y >= 0.45, "real voxel mesh: %s" % region)
		check(texture != null and texture.get_size()==Vector2(96,96), "2D renderer texture: %s" % region)
		var title := rt.RegionStories.failure(region,"守卫目标已损毁")
		check(S.OBJECTS[region] in title,"failure names the actual defended object")
	check("核对" in S.incident(&"greyford_01",C.Kind.INTERACT,true,true)[1],"investigation explains center return")
	check("核对" not in S.incident(&"greyford_01",C.Kind.INTERACT,true)[1],"older pocket map does not promise hand-in")
	check("截断两路" in S.incident(&"capital_05",C.Kind.EMPOWERED,false,true,true)[1],"major's distinct two-line objective")
	check("赶在强化前" in S.incident(&"capital_05",C.Kind.EMPOWERED,false,true,false)[1],"ordinary elite is rushable")
	check(exposed==16,"exactly sixteen deck entries (including trade road rut)")
	check(S.incident(&"greyford_01",C.Kind.INTERACT,true)[0]=="黑雾的源头","quest variant owns its title")
	check(S.incident(&"patrol_c02",0).is_empty(),"off-deck story never acquires campaign skin")
	field.level_id = &"greyford_wilds_lab"
	rt.set_chunk_sites(Vector2i.ZERO,[{"id":"free","position":Vector2.ZERO,"radius":360.0,"profile":"open","kind":C.Kind.EMPOWERED,"major":true}])
	check(not rt._chunks[Vector2i.ZERO][0].has("allowed") and rt._chunks[Vector2i.ZERO][0].major,"free Wilds is not campaign")
	rt.field = null
	field.queue_free()
	print("CAMPAIGN_EVENT_STORY checks=",checks," failures=",faults)
	quit(1 if faults else 0)

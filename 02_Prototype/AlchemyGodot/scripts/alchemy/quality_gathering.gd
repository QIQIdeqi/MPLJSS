extends Node

const BINDINGS := preload("res://scripts/settings/controls.gd")

const SITES := preload("res://scripts/hd2d/regions/gathering.gd")
const REACH := 60.0
const MATERIALS := preload("res://data/materials/material_data.gd")
const ROUTES := {
	"greyford_01":["nitrate_frost","mist_moss"], "trade_road_02":["shale_flake","copper_filings"],
	"manor_03":["glow_mycelium","gel_bead"], "pilgrimage_04":["shell_lime","shell_lime"],
	"capital_05":["mica_flake","mica_flake"]
}
const LANDMARKS := {"nitrate_frost":"白霜矿皮","mist_moss":"湿地苔丛","shale_flake":"断层石堆",
	"copper_filings":"废车金属件","glow_mycelium":"发光菌床","gel_bead":"凝胶沉积","shell_lime":"石灰沉积","mica_flake":"碎岩堆"}
const THRESHOLDS := [12,30]
var field
var sites: Array = []
var labels: Array[Label] = []
var material_ids: Array = []
var target := ""
var eligible_kills := 0
var paid := 0
var origin := Vector2.ZERO
var first_chunk := Vector2i.ZERO
var landmarks: SITES
var layer := Control.new()
var status := Label.new()

func setup(p_field, state: Dictionary = {}) -> void:
	field = p_field
	var id := String(field.level_id)
	layer.add_child(status)
	if id != "greyford_wilds" and not ROUTES.has(id):
		# The HUD still reads status on stages without a gathering route.
		# Keep both controls hidden and owned for the lifetime of this stage.
		add_child(layer)
		layer.hide()
		status.hide()
		set_physics_process(false)
		return
	if id == "greyford_wilds":
		var pool := LANDMARKS.keys()
		var local_rng := RandomNumberGenerator.new()
		local_rng.seed = str(field.run_manager.run_id).hash()
		material_ids.append(pool.pop_at(local_rng.randi_range(0,pool.size()-1)))
		material_ids.append(pool[local_rng.randi_range(0,pool.size()-1)])
	else:
		material_ids = ROUTES[id].duplicate()
	target = String(state.get("target", field.profile_store.tracked_quality_material()))
	eligible_kills = int(state.get("kills",0))
	paid = int(state.get("paid",0))
	origin = state.get("origin",field.player.position)
	first_chunk = field.chunk_at(origin) if field.is_infinite_field() else Vector2i.ZERO
	sites = state.get("sites", [{},{}]).duplicate(true)
	for drop in state.get("uncollected",[]):
		if drop is Dictionary and MATERIALS.ids().has(drop.get("material","")) and drop.get("at") is Vector2:
			_spawn(drop.at,drop.material,drop.source)
	# Screen-space names belong under the combat controls and all their modals.
	# The skill range has an Interface layer but no campaign HUD.
	var hud: Node = field.get_node("Interface")
	layer.name = "GatheringHints"
	layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud.add_child(layer)
	hud.move_child(layer,0)
	tree_exiting.connect(layer.queue_free,CONNECT_ONE_SHOT)
	layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	status.position = Vector2(32,111)
	_style(status, target)
	status.add_theme_font_size_override("font_size",15)
	for i in material_ids.size():
		var marker := Label.new()
		_style(marker, material_ids[i])
		layer.add_child(marker)
		labels.append(marker)
		marker.hide()
	if SITES.ART.enabled():
		landmarks = SITES.new()
		landmarks.setup(self)

func _style(label: Label, id: String) -> void:
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_color_override("font_color", MATERIALS.QUALITY_COLORS.get(MATERIALS.quality_of(id), Color("d8e8b5")))
	label.add_theme_color_override("font_outline_color", Color("222c22"))
	label.add_theme_constant_override("outline_size",4)

func snapshot() -> Dictionary:
	var loose := []
	for drop in field.material_drops:
		if drop.has("quality_source") and is_instance_valid(drop.get("sprite")):
			loose.append({"source":drop.quality_source,"material":drop.material_id,"at":drop.sprite.position})
	return {"target":target,"kills":eligible_kills,"paid":paid,"sites":sites.duplicate(true),"origin":origin,"uncollected":loose}

func _spawn(at: Vector2, id: String, source: String) -> void:
	for existing in field.material_drops:
		if existing.get("quality_source","") == source and is_instance_valid(existing.get("sprite")):
			return
	var drop: Dictionary = field.spawn_material_drop(at,id,1,false)
	drop.quality_source = source

# Called only by the real enemy death path, before the enemy is removed.
func defeated(entry: Dictionary, at: Vector2) -> void:
	if target.is_empty() or paid >= THRESHOLDS.size() or entry.get("boss",false) or entry.get("summoned",false) or entry.get("test_dummy",false):
		return
	eligible_kills += 1
	if eligible_kills >= THRESHOLDS[paid]:
		_spawn(at, target, "kill_%d" % THRESHOLDS[paid])
		paid += 1

func _physics_process(_delta: float) -> void:
	if not is_instance_valid(field) or sites.size() != 2:
		return
	var active: bool = field.stage_active and field.combat and not field.world_controls_blocked() and not field.player.locked
	layer.visible = active
	if not active:
		return
	status.visible = not target.is_empty()
	if status.visible:
		status.text = "寻材 · %s（%s）　%d/%d" % [MATERIALS.name_of(target), MATERIALS.QUALITY_NAMES.get(MATERIALS.quality_of(target),"未知"), mini(eligible_kills,30),THRESHOLDS[mini(paid,1)]]
	var here: Vector2 = field.player.position
	for i in sites.size():
		var site: Dictionary = sites[i]
		var marker: Label = labels[i]
		if site.get("harvested", false):
			marker.hide()
			continue
		if not site.has("position"):
			if i == 1 and ((field.is_infinite_field() and field.chunk_at(here) == first_chunk) or (not field.is_infinite_field() and here.distance_to(origin) < 330.0)):
				continue
			for offset in [Vector2(72,22),Vector2(-72,22),Vector2(0,-68),Vector2.ZERO]:
				var at: Vector2 = here + offset
				if field._gate_walk_clear(here,at):
					site.position = at
					break
			if not site.has("position"):
				continue
		var at: Vector2 = site.position
		var near := here.distance_to(at) <= REACH
		marker.visible = here.distance_to(at) < 400.0
		if marker.visible:
			var material: String = material_ids[i]
			marker.text = ("" if landmarks else "◇ ") + String(LANDMARKS[material])
			if near:
				marker.text = "[%s] 采集 %s · %s（%s）" % [BINDINGS.label("interact"), LANDMARKS[material], MATERIALS.name_of(material), MATERIALS.QUALITY_NAMES[MATERIALS.quality_of(material)]]
			if landmarks:
				continue # Place after the camera has moved for this frame.
			var screen: Vector2 = field.hd_view.screen_at(at) if is_instance_valid(field.hd_view) else field.actors.get_global_transform_with_canvas() * at
			marker.position = screen - Vector2(marker.size.x * 0.5,25)

func _input(event: InputEvent) -> void:
	if not event.is_action_pressed("interact") or not is_instance_valid(field) or not field.stage_active or not field.combat or field.world_controls_blocked() or field.player.locked:
		return
	for i in sites.size():
		var site: Dictionary = sites[i]
		if site.has("position") and not site.get("harvested",false) and field.player.position.distance_to(site.position) <= REACH:
			site.harvested = true
			_spawn(site.position, material_ids[i],"site_%d" % i)
			labels[i].hide()
			if landmarks:
				landmarks.remove_site(i)
			get_viewport().set_input_as_handled()
			return

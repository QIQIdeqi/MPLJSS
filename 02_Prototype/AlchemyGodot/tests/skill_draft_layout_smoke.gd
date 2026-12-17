extends SceneTree
## Run with -- --migration-test; add --capture-dir=<absolute folder> to capture real frames.
const STAGE := "res://scenes/levels/greyford_01.tscn"
const SKILLS := preload("res://data/skills/skill_data.gd")
const SCREENSHOT_CARDS := [&"sk_dew_tonic", &"sk_copper_stamp", &"sk_sandcrystal_die"]
const QUALITY_CARDS := [&"sk_blast_flask", &"sk_copper_stamp", &"sk_frost_powder"]
const QUALITY_LABELS := {&"common": "普通品质", &"fine": "精良品质", &"epic": "史诗品质"}

var checks := 0
var failures := 0
var capture_dir := ""
var captured: Array[String] = []
var field: Node
var panel: Control

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	if not OS.get_cmdline_user_args().has("--migration-test"):
		quit(2)
		return
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--capture-dir=") and DisplayServer.get_name() != "headless":
			capture_dir = arg.trim_prefix("--capture-dir=")
			if not capture_dir.is_absolute_path() or DirAccess.make_dir_recursive_absolute(capture_dir) != OK:
				quit(2)
				return
	root.size = Vector2i(1280, 720)
	# The old three-skill desk only exists when continuing a pre-rune run.
	var arena := load(STAGE) as PackedScene
	var fresh = arena.instantiate()
	fresh.field_seed = 49209
	root.add_child(fresh)
	var legacy: Dictionary = fresh.capture_run()
	legacy.erase("quality_battle")
	legacy.skills = []
	legacy.items = []
	fresh.free()
	field = arena.instantiate()
	field.incoming_run = legacy
	field.field_seed = 49209
	root.add_child(field)
	current_scene = field
	field.set_physics_process(false)
	field.player.set_physics_process(false)
	field.stage_active = true
	field.alchemy_system.skills.add_skill(&"sk_geode_jaws")
	field.alchemy_system.skills.add_skill(&"sk_iceland_prism")
	field.alchemy_system.upgrades.rng.seed = 1199
	field.skill_points = 2
	field.toggle_skill_alchemy()
	panel = field.skill_alchemy_panel
	_press("RollDraft")
	while panel.is_transitioning():
		await process_frame
	await _settle()
	_verify_quality_catalog()
	_show_cards(QUALITY_CARDS)
	await _settle()
	await _verify_rects("three qualities at 1280x720")
	var icons := {}
	var borders := {}
	for card: PanelContainer in panel.find_child("CandidateCards", true, false).get_children():
		var badge := card.find_child("QualityBadge", true, false) as TextureRect
		if badge != null and badge.texture != null:
			icons[badge.texture] = true
		var frame := card.get_theme_stylebox("panel") as StyleBoxFlat
		borders[frame.border_color] = true
	_expect(icons.size() == 3 and borders.size() == 3, "Three qualities use distinct icons and frame colours")
	await _capture("quality-1280x720")
	for window_size: Vector2i in [Vector2i(1280,720), Vector2i(960,540), Vector2i(1600,900), Vector2i(1280,720)]:
		root.size = window_size
		await _settle()
		_press("RerollDraft")
		await _settle()
		# Exercise the reported cards plus the fusion hint for the equipped Geode Jaws.
		_show_cards(SCREENSHOT_CARDS)
		await _settle()
		await _verify_rects("reported %s" % window_size)
		await _capture("reported-%dx%d" % [window_size.x, window_size.y])
		for pass_index in range(3):
			_press("RerollDraft")
			await _settle()
			await _verify_rects("%s refresh %d" % [window_size, pass_index + 1])
	# The shipped canvas normally scales its 1280-wide layout. Also exercise a native
	# 960-wide canvas where the desk switches to two columns and vertical scrolling.
	root.content_scale_size = Vector2i(960, 540)
	root.size = Vector2i(960, 540)
	await _settle()
	_press("RerollDraft")
	await _settle()
	await _verify_rects("native 960x540")
	paused = false
	field.free()
	await process_frame
	print("DRAFT_LAYOUT checks=%d failures=%d" % [checks, failures])
	quit(int(failures > 0))

func _show_cards(ids: Array) -> void:
	field.skill_draft.clear()
	for id: StringName in ids:
		field.skill_draft.append(field.alchemy_system.upgrades.new_skill_card(SKILLS.by_id(id)))
	panel.refresh()

func _verify_quality_catalog() -> void:
	var families := {}
	for skill: Dictionary in SKILLS.ROWS:
		var tier := SKILLS.quality_of(skill.id)
		var counts: Dictionary = families.get_or_add(skill.attribute, {})
		counts[tier] = counts.get(tier, 0) + 1
	_expect(families.size() == 4, "Quality ranks use four separate basic-skill pools")
	for family: String in families:
		var fine := 2 if family == SKILLS.ATTRIBUTE_CRYSTAL_CORE else 3
		var common := 5 if family == SKILLS.ATTRIBUTE_AETHER else 6
		_expect(families[family] == {&"epic":1, &"fine":fine, &"common":common}, family + " keeps the original tiers of the remaining skills")
	for id: StringName in [&"sk_blast_flask", &"sk_mercury_ring", &"sk_crystal_growth", &"sk_feather_draught"]:
		_expect(SKILLS.quality_of(id) == &"epic", "Per-family scoring winner " + String(id) + " is epic")
	_expect(SKILLS.CHAINS.size() == 20 and SKILLS.CHAINS.all(func(combo: Dictionary) -> bool:
		return SKILLS.quality_of(combo.id).is_empty()), "All 20 combinations have no basic-skill quality")
	_expect(SKILLS.quality_of(&"").is_empty() and SKILLS.quality_of(&"missing_skill").is_empty(), "Missing IDs receive no quality")

func _press(key: String) -> void:
	if key == "RerollDraft" and field.skill_points == 0:
		# Simulate the next level's point to keep exercising the paid-refresh control.
		field.skill_points = 1
		panel.refresh()
	var button := panel.find_child(key, true, false) as Button
	_expect(is_instance_valid(button) and not button.disabled, key + " is available")
	if is_instance_valid(button) and not button.disabled:
		var before: int = field.skill_points
		button.pressed.emit()
		_expect(field.skill_points == before - 1, key + " charges exactly one skill point")

func _settle() -> void:
	for frame in 6:
		await process_frame

func _verify_rects(tag: String) -> void:
	var viewport := panel.get_viewport_rect().grow(1.0)
	var shell := panel.find_child("SkillAlchemyDesk", true, false) as Control
	var notes := panel.find_child("AlchemistNotes", true, false) as ScrollContainer
	var grid := panel.find_child("CandidateCards", true, false) as GridContainer
	if grid == null:
		_expect(false, tag + " has visible candidates")
		return
	var rect := shell.get_global_rect()
	var first := grid.get_child(0) as Control
	var last := grid.get_child(-1) as Control
	print("DRAFT_GEOMETRY %s viewport=%s margins=%s shell=%s shell_min=%s desk=%s notes=%s grid=%s card=%s card_min=%s right=%d" % [
		tag, panel.get_viewport_rect().size, panel._margin.size, rect.size, shell.get_combined_minimum_size(),
		panel._desk.size, notes.size, grid.size, first.size, first.get_combined_minimum_size(), roundi(last.get_global_rect().end.x)])
	_expect(viewport.encloses(rect), tag + " shell stays inside viewport")
	_expect(viewport.encloses(panel._close.get_global_rect()), tag + " return-to-combat stays visible")
	_expect(grid.get_child_count() == 3, tag + " displays three choices")
	var controls: Array[Control] = [panel.find_child("RerollDraft", true, false) as Button]
	for card: Control in grid.get_children():
		controls.append(card)
		var skill_id := StringName(field.skill_draft[card.get_index()].skill_id)
		var tier := SKILLS.quality_of(skill_id)
		var badge := card.find_child("QualityBadge", true, false) as TextureRect
		var frame := card.get_theme_stylebox("panel") as StyleBoxFlat
		var pick := card.find_child("PickDraft*", true, false) as Button
		var quality_label := str(QUALITY_LABELS.get(tier, ""))
		_expect(not quality_label.is_empty() and badge != null and badge.texture != null
			and badge.tooltip_text.contains(quality_label) and frame != null and frame.border_width_left >= 2
			and pick.accessibility_description.contains(quality_label), tag + " matches badge, tooltip, raised border and focus description to " + String(skill_id))
		for key in ["PickDraft*", "SkillName", "SkillEffect", "CooldownValue", "QualityBadge"]:
			var inner := card.find_child(key, true, false) as Control
			_expect(inner != null and card.get_global_rect().grow(1.0).encloses(inner.get_global_rect()),
				tag + " card contains " + key)
			if inner:
				controls.append(inner)
	for item: Control in controls:
		# Short windows can scroll vertically. Every control must be reachable without horizontal scrolling.
		notes.ensure_control_visible(item)
		if notes.get_v_scroll_bar().visible:
			await process_frame
			await process_frame
		var reachable := notes.get_global_rect().intersection(viewport).grow(1.0)
		var area := item.get_global_rect()
		_expect(reachable.encloses(area) if area.size.y <= reachable.size.y else
			(area.position.x >= reachable.position.x and area.end.x <= reachable.end.x and reachable.intersects(area)),
			tag + " reaches " + str(item.name))
	notes.scroll_vertical = 0

func _capture(label: String) -> void:
	if capture_dir.is_empty() or captured.has(label):
		return
	captured.append(label)
	await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	_expect(image.save_png(capture_dir.path_join(label + ".png")) == OK, "capture " + label)

func _expect(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("DRAFT_LAYOUT_FAIL ", label)

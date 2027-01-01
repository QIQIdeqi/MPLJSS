extends SceneTree
## Render-component contract, independent of the village quest/navigation policies.

const HUD := preload("res://ui/story_ui/quest_hud.gd")
const DIRECTION := preload("res://ui/story_ui/quest_direction.gd")
const TARGET := preload("res://ui/story_ui/quest_target.svg")
const VILLAGE_WORLD := preload("res://scripts/hd_village.gd")

var _checks := 0
var _failed := 0

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	root.size = Vector2i(1280, 720)
	var overlay := CanvasLayer.new()
	root.add_child(overlay)
	var hud := HUD.new()
	var arrow := DIRECTION.new()
	# A parent can set data before adding either component to the scene.
	hud.present("向队长报告", "去东路找队长")
	arrow.present(Vector2(500, 430), Vector2(950, 430), 0.8)
	overlay.add_child(hud)
	overlay.add_child(arrow)
	await process_frame
	_check(hud.visible and arrow.visible, "Components show a pre-ready presentation")
	_check(hud.size.is_equal_approx(Vector2(root.get_visible_rect().size)), "HUD anchors to the CanvasLayer viewport")
	_check(arrow.size.is_equal_approx(Vector2(root.get_visible_rect().size)), "Direction anchors to the CanvasLayer viewport")
	_check(hud.mouse_filter == Control.MOUSE_FILTER_IGNORE and arrow.mouse_filter == Control.MOUSE_FILTER_IGNORE, "Overlay never takes player clicks")
	for child: Control in hud.get_children():
		_check(child.mouse_filter == Control.MOUSE_FILTER_IGNORE, "Child ignores input: " + child.name)
	_check(hud.get_node("TaskDiamond").texture == TARGET and TARGET.get_size() == Vector2(24, 24), "HUD uses the shared diamond")
	var symbol := TARGET.get_image()
	var gold := Color("#F2D38A")
	_check(symbol.get_pixel(11, 2).is_equal_approx(gold) and absf(symbol.get_pixel(12, 12).get_luminance() - gold.get_luminance()) < 0.035,
		"Flat gold outline and center spot use the exact same color")
	_check(symbol.get_pixel(0, 0).a == 0.0 and symbol.get_pixel(12, 7).a == 0.0,
		"Diamond has a genuinely open center and no background panel")
	var pointer := DIRECTION.MARK.get_image()
	var bone := Color("#E8DABC")
	_check(pointer.get_pixel(0, 0).a == 0.0 and pointer.get_pixel(40, 22).is_equal_approx(bone)
		and pointer.get_pixel(36, 27).is_equal_approx(bone), "Direction is a single flat bone fill with no backdrop")
	_check(hud.get_node("TaskTitle").text == "向队长报告" and hud.get_node("TaskDescription").text == "去东路找队长", "Renders authored text only")
	var title_face: Font = hud.get_node("TaskTitle").get_theme_font("font")
	_check(title_face == preload("res://ui/fonts/TrialYuan700.res") and title_face.get_font_weight() == 700, "Title uses the bundled rounded bold face")
	_check(title_face.has_char("庄".unicode_at(0)) and title_face.has_char("✦".unicode_at(0)), "Bundled Chinese and fallback symbols are available")
	var scrim_image: Image = HUD._get_scrim().get_image()
	var last_glyph := scrim_image.get_pixel(128, 44)
	_check(last_glyph.a > .6 and Color(last_glyph, 1.0).is_equal_approx(HUD.FOLIO.DEEP), "Last glyph keeps the HUD ink backing against snow")
	_check(hud.get_node("TaskDescription").get_theme_constant("outline_size") == 2, "Thin stroke survives both task lines")
	_check(scrim_image.get_pixel(80, 32).a > 0.25 and is_zero_approx(scrim_image.get_pixel(0, 32).a) and is_zero_approx(scrim_image.get_pixel(80, 0).a), "Scrim fades out on both axes, no rectangular borders")

	hud.present("行一\n行二", "说明".repeat(150))
	await process_frame
	_check(hud.get_node("TaskTitle").text == "行一 行二", "An authored newline does not expand the two-row HUD")
	_check(hud.get_node("TaskDescription").size.x <= HUD.MAX_TEXT_WIDTH, "Long copy is ellipsized within the configured width")
	_check(hud.get_node("TaskDescription").position.x + hud.get_node("TaskDescription").size.x < hud.size.x, "Copy stays within viewport")
	root.size = Vector2i(320, 240)
	await process_frame
	_check(hud.get_node("TaskDescription").position.x + hud.get_node("TaskDescription").size.x < hud.size.x, "Resize keeps long copy inside narrow test window")
	hud._entrance.custom_step(1.6)
	hud.present("", " ")
	_check(hud.visible and hud.get_node("OutgoingContent").visible, "Empty task starts retiring current visuals")
	hud._exit.custom_step(1.6)
	_check(not hud.visible, "Finished exit removes icon, text and scrim")
	hud.present("循路调查", "")
	_check(hud.visible and not hud.get_node("TaskDescription").visible, "Description can be omitted")

	_test_shared_tracker(hud)

	var start := Vector2(500, 430)
	arrow.present(start, start + Vector2(200, 0), 0.5)
	var east := arrow._arrow_point
	_check(arrow.visible and arrow._arrow_angle == 0.0 and is_equal_approx(arrow._alpha, 0.5), "Angle and opacity update independently")
	arrow.present(start, start + Vector2(40, 0), 0.5)
	_check(arrow._arrow_point == east, "Orbit radius is independent of distance to the target")
	for direction: Vector2 in [Vector2.UP, Vector2.RIGHT, Vector2.DOWN, Vector2.LEFT, Vector2(1.0, -1.0).normalized()]:
		arrow.present(start, start + direction * 80.0, 0.34, 63.0)
		_check(arrow._arrow_point.is_equal_approx(start + direction * 63.0)
			and Vector2.from_angle(arrow._arrow_angle).is_equal_approx(direction), "True outward radial orbit for %s" % direction)
	arrow.present(start, start + Vector2.UP * 67.0, 0.34, 63.0)
	_check(is_equal_approx(arrow._arrow_point.x, start.x) and is_equal_approx(arrow._arrow_point.y, start.y - 63.0)
		and is_equal_approx(arrow._alpha, 0.34), "North sits directly up, never shunts the arrow sideways")
	arrow.present(start, start, 1.0)
	_check(not arrow.visible, "Zero direction hides")
	arrow.present(start, start + Vector2.ONE, 0.0)
	_check(not arrow.visible, "Zero opacity hides")
	arrow.present(Vector2.INF, start, 1.0)
	_check(not arrow.visible, "Invalid screen projection hides safely")
	arrow.present(start, start + Vector2.UP * 30.0, 1.0, 0.0)
	_check(not arrow.visible, "Invalid ring radius hides safely")
	_test_world_geometry()

	print("quest_ui_smoke: %d/%d checks passed" % [_checks - _failed, _checks])
	quit(0 if _failed == 0 else 1)

func _test_shared_tracker(hud: Control) -> void:
	var front_title := hud.get_node("TaskTitle") as Label
	var front_description := hud.get_node("TaskDescription") as Label
	var front_detail := hud.get_node("TaskDetail") as Label
	var front_scrim := hud.get_node("SoftScrim") as TextureRect
	var front_diamond := hud.get_node("TaskDiamond") as TextureRect
	var past := hud.get_node("OutgoingContent") as Control
	var previous_title := past.get_node("TaskTitle") as Label
	var ghost := hud.get_node("OutgoingDescription") as Label
	hud.content_origin = Vector2(32, 85)
	hud.present("守住阵地", "保护仪器", "defend-A", false, "剩余 32 秒 · 耐久 100%")
	var entrance: Tween = hud._entrance
	entrance.pause()
	_check(not front_diamond.visible and front_title.position.x == hud.content_origin.x and front_detail.visible and
		front_detail.position.y > front_description.position.y, "Combat drops the icon and aligns optional timer beneath shared two-line text")
	_check(front_title.modulate.a == 0.0 and front_scrim.modulate.a == 0.0, "New tracker starts transparent")
	entrance.custom_step(0.5)
	_check(front_title.modulate.a > front_scrim.modulate.a and front_title.modulate.a < 1.0, "Text leads the softer scrim")
	entrance.custom_step(0.51)
	_check(is_equal_approx(front_title.modulate.a, 1.0) and front_scrim.modulate.a < 1.0, "Title reaches full opacity after one second")
	entrance.custom_step(0.5)
	_check(is_equal_approx(front_scrim.modulate.a, 1.0), "Scrim reaches full opacity after 1.5 seconds")
	hud.present("守住阵地", "保护仪器", "defend-A", false, "剩余 31 秒 · 耐久 97%")
	_check(hud._entrance == entrance and not ghost.visible and front_detail.text == "剩余 31 秒 · 耐久 97%" and
		is_equal_approx(front_title.modulate.a, 1.0), "Timer and percentage update in place without starting another fade")
	hud.present("守住阵地", "击退第二波", "defend-A", false, "剩余 31 秒 · 耐久 97%")
	var local: Tween = hud._body_swap
	local.pause()
	_check(ghost.visible and ghost.text == "保护仪器" and front_description.text == "击退第二波" and
		front_description.self_modulate.a == 0.0, "A semantic line cross-dissolves locally")
	local.custom_step(0.4)
	_check(ghost.self_modulate.a > 0.0 and front_description.self_modulate.a > 0.0 and is_equal_approx(front_scrim.modulate.a, 1.0),
		"Both lines mix on the still-present same scrim")
	hud.present("守住阵地", "击退第二波", "defend-A", false, "剩余 30 秒 · 耐久 95%")
	_check(hud._body_swap == local and front_detail.text.contains("30 秒"), "Timer does not restart an in-progress semantic dissolve")
	local.custom_step(0.42)
	_check(not ghost.visible and is_equal_approx(front_description.self_modulate.a, 1.0), "Local dissolve finishes by 0.8 seconds")
	hud.present("清理营地", "击败首领", "clear-A", false)
	_check(past.visible and previous_title.text == "守住阵地" and front_title.text == "清理营地", "Changing identity layers old and new tracker")
	var exiting: Tween = hud._exit
	exiting.pause()
	hud._entrance.pause()
	exiting.custom_step(0.25)
	hud._entrance.custom_step(0.25)
	_check(previous_title.modulate.a > 0.0 and front_title.modulate.a > 0.0, "Both titles are drawn partway through identity transition")
	hud.present("继续前进", "绕过断桥", "clear-B", false)
	_check(past.visible and previous_title.text == "守住阵地", "Fast changes preserve the visible outgoing layer")
	hud._entrance.custom_step(1.6)
	hud.present("", "")
	var dismissal: Tween = hud._exit
	dismissal.pause()
	dismissal.custom_step(1.35)
	_check(hud.visible and past.visible and previous_title.text == "继续前进", "Ordinary dismissal lasts through about 1.5 seconds")
	dismissal.custom_step(0.17)
	_check(not hud.visible, "Ordinary dismissal leaves no visible tracker")

func _test_world_geometry() -> void:
	var world := VILLAGE_WORLD.new()
	root.add_child(world)
	var camera := Camera3D.new()
	world.add_child(camera)
	world.camera = camera
	camera.position = Vector3(1.4, 2.9, 5.5)
	camera.look_at(Vector3(0.0, 0.45, 0.0))
	camera.make_current()
	world.town_quest_target_texture = TARGET

	var fixture := Image.create_empty(128, 48, false, Image.FORMAT_RGBA8)
	fixture.fill(Color.TRANSPARENT)
	fixture.fill_rect(Rect2i(14, 6, 10, 13), Color.WHITE)
	fixture.fill_rect(Rect2i(8, 20, 28, 24), Color.WHITE)
	fixture.fill_rect(Rect2i(100, 11, 10, 14), Color.WHITE)
	fixture.fill_rect(Rect2i(91, 26, 28, 19), Color.WHITE)
	var card := Sprite3D.new()
	card.texture = ImageTexture.create_from_image(fixture)
	card.pixel_size = 0.012
	card.hframes = 2
	card.offset.y = 23
	world.add_child(card)
	var label := Label3D.new()
	label.position.x = 1.2
	label.text = "队长"
	card.add_child(label)
	var obsolete_background := Sprite3D.new()
	obsolete_background.name = "Background"
	label.add_child(obsolete_background)
	world._style_story_name(label)
	var badge := world._add_story_target_badge(label)
	_check(label.get_node_or_null("Background") == null and label.outline_size == 5, "Name keeps glyph contrast, not its legacy backdrop")
	var scrim := label.get_node("NameScrim") as Sprite3D
	_check(scrim.texture == HUD._get_scrim(), "Name gets the same transparent feathering as the task HUD")
	_check(badge.texture == TARGET and badge.modulate == Color.WHITE, "World badge uses the same flat gold, without an extra tint")
	var head1 := world._story_card_head_world(card)
	_check(head1.x < 0.0 and head1.y > card.global_position.y, "Opaque head ignores transparent atlas padding")
	card.flip_h = true
	var mirrored := world._story_card_head_world(card)
	_check(is_equal_approx(head1.x, -mirrored.x) and is_equal_approx(head1.y, mirrored.y), "Head anchor mirrors with the sprite")
	card.flip_h = false
	card.frame = 1
	var head2 := world._story_card_head_world(card)
	_check(head2.x > 0.0 and head2.y < head1.y, "Head tracks the displayed atlas frame")
	for position: Vector3 in [Vector3.ZERO, Vector3(-0.95, 0.2, -1.7), Vector3(1.3, 0.0, 1.4)]:
		card.position = position
		world._update_story_name_geometry(card, label, badge)
		var head := camera.unproject_position(world._story_card_head_world(card))
		var name_pos := camera.unproject_position(label.global_position)
		var badge_pos := camera.unproject_position(badge.global_position)
		var width_px := badge_pos.distance_to(camera.unproject_position(
			badge.global_position + camera.global_basis.x * (TARGET.get_width() * badge.pixel_size)))
		_check(absf(badge_pos.x - head.x) < 0.2 and absf(name_pos.x - head.x) < 0.2 and badge_pos.y < name_pos.y
			and name_pos.y < head.y, "Name/badge stay vertically above the head at %s" % position)
		_check(absf(width_px - VILLAGE_WORLD.QUEST_TARGET_SCREEN_SIZE) < 0.3, "Badge retains its larger screen size at each depth")
		var em := name_pos.distance_to(camera.unproject_position(
			label.global_position + camera.global_basis.x * (label.font_size * label.pixel_size)))
		_check(em >= 12.95 and em <= 16.05, "NPC names stay readable at each depth")
	var short_scrim_width := scrim.scale.x
	var fixed_badge := badge.global_position
	label.text = "研究院临时访客"
	world._update_story_name_geometry(card, label, badge)
	_check(scrim.visible and scrim.scale.x > short_scrim_width and scrim.modulate.a < 0.75,
		"Light feathered NPC scrim fits the name instead of drawing a fixed banner")
	_check(fixed_badge.is_equal_approx(badge.global_position), "Name length never shifts tracked badge away from the head")
	world.walker_card = card
	var nav := world.project_story_player_navigation()
	var feet: Vector2 = nav.feet
	var head: Vector2 = nav.head
	var center: Vector2 = nav.center
	_check(center.is_equal_approx((feet + head) * 0.5) and float(nav.radius) > feet.distance_to(head) * 0.5, "Projected body center and radius clear the head")
	world.queue_free()

func _check(passed: bool, name: String) -> void:
	_checks += 1
	if not passed:
		_failed += 1
		push_error(name)

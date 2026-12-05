@tool
extends EditorPlugin

const Generator = preload("res://scripts/level_layout.gd")
const Preview = preload("res://addons/level_layout/map_preview.gd")
const EnemyWaveDock = preload("res://addons/level_layout/enemy_wave_dock.gd")
const CatalogDock = preload("res://addons/level_layout/catalog_dock.gd")
const Preset = preload("res://levels/preset.gd")
const GrassSettings := preload("res://levels/grass_settings.gd")
const GrassPreview := preload("res://addons/level_layout/grass_preview.gd")
const VILLAGE_GRASS := preload("res://levels/village_grass.tres")

var dock: VBoxContainer
var enemy_dock: EnemyWaveDock
var catalog_dock: CatalogDock
var stages: OptionButton
var stage_entries: Array[Resource] = []
var current_entry: Resource
var preview: Preview
var settings: Preset
var seed_input: SpinBox
var width_input: SpinBox
var height_input: SpinBox
var infinite_toggle: CheckButton
var brushes: OptionButton
var status: Label
var grass_density_input: SpinBox
var grass_height_input: SpinBox
var grass_mode: OptionButton
var grass_preview: GrassPreview
var grass_caption: Label
var grass_settings: GrassSettings

func _enter_tree() -> void:
	dock = VBoxContainer.new()
	var tools := HBoxContainer.new()
	dock.add_child(tools)
	stages = OptionButton.new()
	stages.item_selected.connect(_select_stage)
	tools.add_child(stages)
	seed_input = SpinBox.new()
	seed_input.min_value = -2147483648
	seed_input.max_value = 2147483647
	seed_input.tooltip_text = "预览 Seed"
	tools.add_child(seed_input)
	_button(tools, "按 Seed 生成", _reroll.bind(0))
	_button(tools, "重摇地面", _reroll.bind(1))
	_button(tools, "重摇物件", _reroll.bind(2))
	_button(tools, "编辑配置", func() -> void:
		if grass_settings:
			EditorInterface.edit_resource(grass_settings))
	_button(tools, "保存配置", _save_preset)

	var area := HBoxContainer.new()
	dock.add_child(area)
	infinite_toggle = CheckButton.new()
	infinite_toggle.text = "无限地图"
	infinite_toggle.name = "InfiniteMap"
	infinite_toggle.tooltip_text = "普通关按标准区块连续展开；数量和密度按每块计算。Boss 保持独立有限竞技场。"
	infinite_toggle.toggled.connect(_update_infinite)
	area.add_child(infinite_toggle)
	width_input = _size_input(area, "区域宽度", Preset.MIN_PLAYABLE_SIZE.x, Preset.MAX_PLAYABLE_SIZE.x)
	height_input = _size_input(area, "区域高度", Preset.MIN_PLAYABLE_SIZE.y, Preset.MAX_PLAYABLE_SIZE.y)
	width_input.name = "PlayableWidth"
	height_input.name = "PlayableHeight"
	width_input.value_changed.connect(_update_playable_size)
	height_input.value_changed.connect(_update_playable_size)

	var painting := HBoxContainer.new()
	dock.add_child(painting)
	brushes = OptionButton.new()
	brushes.item_selected.connect(func(_i: int) -> void: _sync_grass_controls())
	painting.add_child(brushes)
	var legend := Label.new()
	legend.text = "叶形标记表示生草。左键涂格，右键解锁。锁格仅用于预览。"
	painting.add_child(legend)
	var grass_row := HBoxContainer.new()
	dock.add_child(grass_row)
	grass_density_input = _grass_input(grass_row, "草密度", 0.0, 32.0, 0.5, "簇/㎡")
	grass_height_input = _grass_input(grass_row, "草高", 4.0, 32.0, 1.0, "cm")
	grass_density_input.value_changed.connect(func(value: float) -> void:
		if grass_settings: grass_settings.grass_density = value)
	grass_height_input.value_changed.connect(func(value: float) -> void:
		if grass_settings: grass_settings.grass_height = value / 100.0)
	var brush_label := Label.new()
	brush_label.text = "地面笔刷"
	grass_row.add_child(brush_label)
	grass_mode = OptionButton.new()
	for title in ["自动识别草皮", "草皮（生草）", "无草"]:
		grass_mode.add_item(title)
	grass_mode.tooltip_text = "选择地面笔刷后修改。使用该笔刷的所有格都会一起更新。"
	grass_mode.item_selected.connect(_change_grass_mode)
	grass_row.add_child(grass_mode)
	status = Label.new()
	dock.add_child(status)
	var views := HBoxContainer.new()
	views.size_flags_vertical = Control.SIZE_EXPAND_FILL
	dock.add_child(views)
	preview = Preview.new()
	preview.custom_minimum_size.y = 200.0 * EditorInterface.get_editor_scale()
	preview.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	preview.size_flags_vertical = Control.SIZE_EXPAND_FILL
	preview.cell_pressed.connect(_paint_cell)
	views.add_child(preview)
	var sample := VBoxContainer.new()
	views.add_child(sample)
	grass_caption = Label.new()
	sample.add_child(grass_caption)
	grass_preview = GrassPreview.new()
	grass_preview.custom_minimum_size = Vector2(222, 145) * EditorInterface.get_editor_scale()
	grass_preview.size_flags_vertical = Control.SIZE_EXPAND_FILL
	sample.add_child(grass_preview)
	add_control_to_bottom_panel(dock, "Alchemy 关卡")
	enemy_dock = EnemyWaveDock.new()
	add_control_to_bottom_panel(enemy_dock, "怪物波次")
	catalog_dock = CatalogDock.new()
	catalog_dock.level_selected.connect(_catalog_selected)
	catalog_dock.editor_requested.connect(_open_level_settings)
	add_control_to_bottom_panel(catalog_dock, "关卡总表")
	VILLAGE_GRASS.changed.connect(_village_grass_changed)
	_refresh_stages()
	if not stage_entries.is_empty():
		_select_stage(0)

func _exit_tree() -> void:
	_disconnect_preset()
	VILLAGE_GRASS.changed.disconnect(_village_grass_changed)
	remove_control_from_bottom_panel(catalog_dock)
	catalog_dock.queue_free()
	remove_control_from_bottom_panel(enemy_dock)
	enemy_dock.queue_free()
	remove_control_from_bottom_panel(dock)
	dock.queue_free()

func _button(row: HBoxContainer, title: String, action: Callable) -> void:
	var button := Button.new()
	button.text = title
	button.pressed.connect(action)
	row.add_child(button)

func _size_input(row: HBoxContainer, title: String, minimum: int, maximum: int) -> SpinBox:
	var label := Label.new()
	label.text = title
	row.add_child(label)
	var spin := SpinBox.new()
	spin.custom_minimum_size.x = 112.0 * EditorInterface.get_editor_scale()
	spin.min_value = minimum
	spin.max_value = maximum
	spin.suffix = "px"
	spin.update_on_text_changed = true
	spin.tooltip_text = "%d–%d px。红线实时更新，保存配置后用于开局。" % [minimum, maximum]
	row.add_child(spin)
	return spin

func _select_stage(index: int) -> void:
	if index < 0 or index >= stage_entries.size():
		return
	var entry: Resource = stage_entries[index]
	catalog_dock.select_level(entry.level_id)

func _grass_input(row: HBoxContainer, title: String, minimum: float, maximum: float, step: float, suffix: String) -> SpinBox:
	var label := Label.new()
	label.text = title
	row.add_child(label)
	var spin := SpinBox.new()
	spin.min_value = minimum
	spin.max_value = maximum
	spin.step = step
	spin.suffix = suffix
	spin.custom_minimum_size.x = 115 * EditorInterface.get_editor_scale()
	spin.update_on_text_changed = true
	row.add_child(spin)
	return spin

func _refresh_stages() -> void:
	stages.clear()
	stage_entries.clear()
	var catalog: Resource = catalog_dock.catalog
	if catalog == null:
		return
	for entry: Resource in catalog.entries:
		if entry != null and entry.kind != 0 and entry.layout is Preset:
			stage_entries.append(entry)
			stages.add_item(entry.display_name)
			stages.set_item_tooltip(stages.item_count - 1, String(entry.level_id))
	for entry: Resource in catalog.entries:
		if entry != null and entry.level_id == &"village_greyford":
			stage_entries.append(entry)
			stages.add_item(entry.display_name)
			stages.set_item_tooltip(stages.item_count - 1, "手工村庄 · 调整全村草皮")

func _catalog_selected(entry: Resource) -> void:
	_refresh_stages()
	if entry == null or entry.kind == 0 or not entry.layout is Preset:
		_disconnect_preset()
		settings = null
		grass_settings = VILLAGE_GRASS if entry != null and entry.level_id == &"village_greyford" else null
		current_entry = entry
		preview.preset = null
		preview.layout = {}
		preview.queue_redraw()
		width_input.editable = false
		height_input.editable = false
		infinite_toggle.disabled = true
		stages.select(stage_entries.find(entry))
		brushes.clear()
		brushes.disabled = true
		_sync_grass_controls()
		enemy_dock.set_table(null)
		status.text = "村庄草皮按手工地形分布。调整后点击“保存配置”，从村庄场景查看。" if grass_settings else "请选择有关卡配置的条目。"
		return
	var index := stage_entries.find(entry)
	if index >= 0:
		stages.select(index)
	_apply_entry(entry)

func _open_level_settings(entry: Resource, section: StringName) -> void:
	_catalog_selected(entry)
	if entry == null:
		return
	if section == &"layout" and grass_settings:
		EditorInterface.edit_resource(grass_settings)
		make_bottom_panel_item_visible(dock)
	elif section == &"waves" and entry.kind != 0 and entry.enemy_config:
		EditorInterface.edit_resource(entry.enemy_config)
		make_bottom_panel_item_visible(enemy_dock)

func _apply_entry(entry: Resource) -> void:
	_disconnect_preset()
	current_entry = entry
	settings = entry.layout as Preset
	grass_settings = settings
	brushes.disabled = false
	width_input.editable = true
	height_input.editable = true
	preview.layout = {}
	preview.preset = settings
	preview.spawn = entry.spawn_position
	enemy_dock.set_table(entry.enemy_config, String(entry.level_id))
	_sync_size_inputs()
	settings.changed.connect(_on_preset_changed)
	for brush in settings.palette:
		if brush != null and not brush.changed.is_connected(_on_preset_changed):
			brush.changed.connect(_on_preset_changed)
	seed_input.value = settings.preview_seed
	_reroll(0)

func _disconnect_preset() -> void:
	if not settings:
		return
	settings.changed.disconnect(_on_preset_changed)
	for brush in settings.palette:
		if brush != null and brush.changed.is_connected(_on_preset_changed):
			brush.changed.disconnect(_on_preset_changed)

func _village_grass_changed() -> void:
	if grass_settings == VILLAGE_GRASS:
		_sync_grass_controls()

func _sync_grass_controls() -> void:
	var active := grass_settings != null
	grass_density_input.editable = active
	grass_height_input.editable = active
	grass_mode.disabled = true
	grass_preview.visible = active
	grass_caption.visible = active
	if not active:
		return
	grass_density_input.set_value_no_signal(grass_settings.grass_density)
	grass_height_input.set_value_no_signal(grass_settings.grass_height * 100.0)
	var art: Texture2D = preload("res://art/grass.png")
	var surface_name := "村庄草皮" if not settings else "标准草皮"
	var growing := true
	var id := brushes.get_selected_id()
	if settings and id >= 0 and id < settings.palette.size() and settings.palette[id].ground:
		var brush := settings.palette[id]
		grass_mode.disabled = false
		grass_mode.select(brush.grass_mode)
		art = brush.texture
		surface_name = brush.display_name
		growing = brush.grows_grass()
	else:
		grass_mode.select(-1)
	grass_caption.text = "%s · 2×2 米样地" % surface_name
	grass_preview.show_brush(art, growing, grass_settings)

func _change_grass_mode(mode: int) -> void:
	var id := brushes.get_selected_id()
	if settings and id >= 0 and id < settings.palette.size() and settings.palette[id].ground:
		settings.palette[id].grass_mode = mode

func _update_playable_size(_value: float) -> void:
	if settings == null or settings.infinite:
		return
	settings.playable_size = Vector2i(int(width_input.value), int(height_input.value))

func _update_infinite(enabled: bool) -> void:
	if settings == null or settings.boss:
		return
	settings.infinite = enabled

func _sync_size_inputs() -> void:
	infinite_toggle.disabled = settings.boss
	infinite_toggle.set_pressed_no_signal(settings.infinite and not settings.boss)
	var extent := settings.chunk_size if settings.infinite and not settings.boss else settings.playable_size
	width_input.editable = not settings.infinite or settings.boss
	height_input.editable = not settings.infinite or settings.boss
	width_input.tooltip_text = "无限地图的标准区块宽度；在配置资源 Chunk Size 调整。次数和密度都按每个标准区块计算。" if settings.infinite else "有限战斗区域宽度，红线实时更新。"
	height_input.tooltip_text = "无限地图的标准区块高度；这里不表示地图总高度。" if settings.infinite else "有限战斗区域高度，红线实时更新。"
	if int(width_input.value) != extent.x:
		width_input.set_value_no_signal(extent.x)
	if int(height_input.value) != extent.y:
		height_input.set_value_no_signal(extent.y)

func _on_preset_changed() -> void:
	_sync_size_inputs()
	_refresh()

func _reroll(layer: int) -> void:
	if settings == null:
		return
	var old_ground := settings.ground_seed_offset
	var old_prop := settings.prop_seed_offset
	var old_seed := settings.preview_seed
	if layer == 0:
		settings.preview_seed = int(seed_input.value)
	elif layer == 1:
		settings.ground_seed_offset += 1
	elif layer == 2:
		settings.prop_seed_offset += 1
	if not _refresh():
		settings.preview_seed = old_seed
		settings.ground_seed_offset = old_ground
		settings.prop_seed_offset = old_prop
	seed_input.set_value_no_signal(settings.preview_seed)

func _refresh() -> bool:
	if settings == null:
		return false
	var selected := brushes.get_selected_id()
	brushes.clear()
	brushes.add_item("物件 · 留空", settings.palette.size())
	for i in settings.palette.size():
		var brush := settings.palette[i]
		if brush != null:
			brushes.add_item(("地面 · " if brush.ground else "物件 · ") + brush.display_name, i)
	var selected_index := brushes.get_item_index(selected)
	brushes.select(maxi(0, selected_index))
	_sync_grass_controls()
	var result := Generator.build(settings, settings.preview_seed, preview.map_bounds(), preview.spawn, Vector2.ZERO, true)
	if not result.error.is_empty():
		status.text = result.error + "。红线显示当前范围，地块保留上一次成功预览。"
		preview.queue_redraw()
		return false
	preview.layout = result
	preview.queue_redraw()
	status.text = "Seed %d · 地面 %d 格 · 物件 %d 个" % [settings.preview_seed, result.tiles.size(), result.props.size()]
	status.text += " · 草皮 %d 格" % result.tiles.filter(func(tile: Dictionary) -> bool: return tile.grass).size()
	if settings.infinite and not settings.boss:
		status.text += " · 无限地图：这里只预览 1 块 %d×%d px，次数/密度按每块计算" % [settings.chunk_size.x, settings.chunk_size.y]
	return true

func _paint_cell(cell: int, unlock: bool) -> void:
	if settings == null:
		return
	var selected := brushes.get_selected_id()
	if selected < 0:
		return
	var ground := selected < settings.palette.size() and settings.palette[selected].ground
	var locks := settings.locked_ground if ground else settings.locked_props
	if unlock:
		locks.erase(cell)
		_refresh()
		return
	var had_cell := locks.has(cell)
	var previous: int = locks.get(cell, -1)
	locks[cell] = selected if selected < settings.palette.size() else -1
	if not _refresh():
		if had_cell:
			locks[cell] = previous
		else:
			locks.erase(cell)

func _save_preset() -> void:
	if grass_settings == VILLAGE_GRASS:
		var saved := ResourceSaver.save(VILLAGE_GRASS)
		status.text = "已保存村庄草皮配置" if saved == OK else "村庄草皮配置保存失败（%d）" % saved
		return
	if not _refresh():
		return
	var result := Generator.build(settings, settings.preview_seed, preview.map_bounds(), preview.spawn)
	if not result.error.is_empty():
		status.text = "正式生成校验失败 · " + result.error
		return
	var outcome := ResourceSaver.save(settings)
	status.text += " · 已保存" if outcome == OK else " · 保存失败（%d）" % outcome

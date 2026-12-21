@tool
extends VBoxContainer

const WaveTable = preload("res://levels/enemy_wave_table.gd")

var table: WaveTable
var level_name: LineEdit
var opening_count: SpinBox
var grid: GridContainer
var status: Label
var save_button: Button
var selected_level_id := ""

func set_table(value: Resource, level_id := "") -> void:
	table = value as WaveTable
	selected_level_id = level_id
	if is_node_ready():
		_refresh()

func _ready() -> void:
	name = "EnemyWaveDock"
	custom_minimum_size.y = 430
	var toolbar := HBoxContainer.new()
	add_child(toolbar)
	_label(toolbar, "关卡", 0)
	level_name = LineEdit.new()
	level_name.custom_minimum_size.x = 234
	level_name.tooltip_text = "关卡显示名称"
	level_name.text_changed.connect(_set_level_name)
	toolbar.add_child(level_name)
	_label(toolbar, "开局怪物", 0)
	opening_count = _number(toolbar, 0, 0, 1, _set_opening_count, 48)
	opening_count.name = "OpeningCount"
	save_button = _button(toolbar, "保存怪物表", _save)
	_button(toolbar, "在 Inspector 打开", _inspect)
	_button(toolbar, "刷新表格", _refresh)

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_child(scroll)
	grid = GridContainer.new()
	grid.add_theme_constant_override("h_separation", 8)
	grid.add_theme_constant_override("v_separation", 4)
	scroll.add_child(grid)
	status = Label.new()
	status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	add_child(status)

	_refresh()

func _refresh() -> void:
	for child in grid.get_children():
		grid.remove_child(child)
		child.queue_free()
	if table == null:
		status.text = "请在“关卡总表”或“Alchemy 关卡”选中有怪物表的战斗关卡。"
		save_button.disabled = true
		level_name.editable = false
		opening_count.editable = false
		return
	level_name.editable = true
	opening_count.editable = true
	level_name.text = table.level_name
	opening_count.set_value_no_signal(table.opening_count)
	var wave_count := table.mix_levels.size()
	var invalid := table.validation_error()
	if not invalid.is_empty():
		status.text = invalid + "。请在 Inspector 修复后刷新。"
		save_button.disabled = true
		return
	grid.columns = wave_count + 2
	_label(grid, "编号 · 怪物", 128)
	_label(grid, "素材图集 · 下方编辑出场权重", 222)
	for player_level: int in table.mix_levels:
		_label(grid, "Lv.%d" % player_level, 100)

	for key in ["批量 / 间隔", "同屏 / 起手"]:
		_label(grid, key, 128)
		_label(grid, "共享公式 · 常态 / 整备", 222)
		for player_level: int in table.mix_levels:
			var active: Dictionary = table.plan(player_level, 0.0)
			var relief: Dictionary = table.plan(player_level, 20.0)
			var preview := "%d只 / %.2fs\n%d只 / %.2fs" % [active.batch, active.interval, relief.batch, relief.interval] \
				if key == "批量 / 间隔" else "%d只 / %d起手\n%d只 / %d起手" % [active.capacity, active.attack_slots, relief.capacity, relief.attack_slots]
			_label(grid, preview, 118)
	for row_index in table.rows.size():
		_add_monster_row(row_index, wave_count)
	_update_status()

func _add_monster_row(row_index: int, wave_count: int) -> void:
	var row = table.rows[row_index]
	var identity := HBoxContainer.new()
	grid.add_child(identity)
	_label(identity, str(row.kind), 20)
	var display := LineEdit.new()
	display.custom_minimum_size.x = 104
	display.text = row.display_name
	display.tooltip_text = "同名小怪按各自编号的权重和数值出场。"
	display.text_changed.connect(_set_monster_name.bind(row_index))
	identity.add_child(display)
	var picker := EditorResourcePicker.new()
	picker.name = "Atlas%d" % row_index
	picker.custom_minimum_size.x = 222
	picker.base_type = "Texture2D"
	picker.edited_resource = row.atlas
	picker.resource_selected.connect(func(texture: Resource, _inspect_only: bool) -> void: EditorInterface.edit_resource(texture))
	picker.resource_changed.connect(_set_monster_atlas.bind(row_index))
	grid.add_child(picker)
	for wave in wave_count:
		var weight := _number(grid, row.mix_weights[wave], 0, 0.01, _set_monster_weight.bind(row_index, wave))
		weight.name = "Weight%d_%d" % [row_index, wave]

func _label(parent: Container, title: String, width: float) -> void:
	var label := Label.new()
	label.text = title
	label.custom_minimum_size.x = width
	parent.add_child(label)

func _button(parent: Container, title: String, action: Callable) -> Button:
	var button := Button.new()
	button.text = title
	button.pressed.connect(action)
	parent.add_child(button)
	return button

func _number(parent: Container, value: float, minimum: float, step: float, action: Callable, maximum := 100000.0) -> SpinBox:
	var spin := SpinBox.new()
	spin.custom_minimum_size.x = 118
	spin.min_value = minimum
	spin.max_value = maximum
	spin.allow_greater = maximum == 100000.0
	spin.step = step
	spin.set_value_no_signal(value)
	spin.value_changed.connect(action)
	parent.add_child(spin)
	return spin

func _set_level_name(value: String) -> void:
	table.level_name = value
	_update_status()

func _set_opening_count(value: float) -> void:
	table.opening_count = int(value)
	_update_status()

func _set_monster_name(value: String, row_index: int) -> void:
	table.rows[row_index].display_name = value
	_update_status()

func _set_monster_atlas(value: Resource, row_index: int) -> void:
	table.rows[row_index].atlas = value as Texture2D
	_update_status()

func _set_monster_weight(value: float, row_index: int, wave: int) -> void:
	var row = table.rows[row_index]
	var weights: PackedFloat32Array = row.mix_weights
	weights[wave] = value
	row.mix_weights = weights
	_update_status()

func _inspect() -> void:
	if table != null:
		EditorInterface.edit_resource(table)

func _update_status() -> void:
	var problem := table.validation_error()
	save_button.disabled = not problem.is_empty()
	status.text = problem if save_button.disabled else "关卡 %s · 中间等级的权重线性插值；刷怪节奏由全局公式计算。悬停权重查看出场概率。保存后，下次进入本关使用新配置。" % selected_level_id
	for wave in table.mix_levels.size():
		var total := 0.0
		for row in table.rows:
			total += table.weight(row, wave)
		for row_index in table.rows.size():
			var spin := grid.get_node_or_null("Weight%d_%d" % [row_index, wave]) as SpinBox
			if spin:
				var chance := table.weight(table.rows[row_index], wave) / total if total > 0.0 else 0.0
				spin.tooltip_text = "此等级出场概率 %.1f%% · 权重为 0 时不出场" % (chance * 100.0)

func _save() -> void:
	_update_status()
	if save_button.disabled:
		return
	var error := ResourceSaver.save(table)
	if error == OK:
		status.text = "已保存 " + table.resource_path
	else:
		status.text = "保存失败（%d）" % error

extends Node
signal chosen(record: Dictionary)
signal update(message: String)
const P := preload("res://scripts/ai_alchemy/protocol.gd")
const ART := preload("res://scripts/ai_alchemy/art/spell_art.gd")
const UI := preload("res://scripts/ai_alchemy/book/widgets.gd")
const F := UI.F
var archive
var dialog: Window
var _erase: ConfirmationDialog
var _rows: VBoxContainer
var _chosen_id := ""
var _total: Label

func setup(source) -> void:
	name = "Library"
	archive = source

func open() -> void:
	if not dialog:
		dialog = UI.modal(self,"Volumes","魔法书 · 收藏与编成",Vector2i(808,552))
		_total = UI.label(dialog,"Heading","",Rect2(22,12,758,36),18,F.HONEY,true)
		var scroller := ScrollContainer.new()
		scroller.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		UI.place(dialog,scroller,"Scroll",Rect2(22,60,764,404))
		_rows = VBoxContainer.new()
		_rows.name = "Rows"
		_rows.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_rows.add_theme_constant_override("separation",6)
		scroller.add_child(_rows)
		UI.label(dialog,"Rule","最多五招、10 墨，折算每 6 秒治疗预算 30。",Rect2(22,486,455,36),16,F.MUTED)
		UI.button(dialog,"Dismiss","返回书页",Rect2(605,479,177,46),dialog.hide,UI.TEAL,F.PAPER)
		_erase = ConfirmationDialog.new()
		_erase.name = "Remove"
		_erase.exclusive = true
		_erase.title = "移除收藏"
		_erase.ok_button_text = "确认移除"
		_erase.cancel_button_text = "保留"
		_erase.confirmed.connect(_delete)
		dialog.add_child(_erase)
		F.attach_dialog(_erase)
	_refresh()
	dialog.popup_centered()

func _refresh() -> void:
	_total.text = "藏书 %d / %d    ·    已装备 %d / 5    ·    占用 %d / 10 墨" % [archive.entries.size(),archive.MAX_ENTRIES,archive.slots.size(),archive.ink()]
	for child in _rows.get_children():
		_rows.remove_child(child)
		child.queue_free()
	if archive.entries.is_empty():
		var info := Label.new()
		info.text = "书架还是空的。炼制后点击「确认归档」，就能离线装备与出战。"
		info.custom_minimum_size = Vector2(620,150)
		info.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		info.add_theme_color_override("font_color",F.PAPER)
		_rows.add_child(info)
	for i in range(archive.entries.size()-1,-1,-1):
		var record: Dictionary = archive.entries[i]
		var s: Dictionary = record.spec
		var row := Panel.new()
		row.name = "Volume%d"%i
		row.custom_minimum_size = Vector2(724,72)
		row.add_theme_stylebox_override("panel", F.box(F.INK,F.LINE))
		_rows.add_child(row)
		var icon := TextureRect.new()
		icon.texture = ART.icon(s)
		icon.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		UI.place(row,icon,"Icon",Rect2(12,12,48,48))
		UI.label(row,"Title",s.name,Rect2(72,5,332,32),20,F.PAPER,true)
		var sub := "%s · %s · %s · %d 墨" % [P.SOURCES[record.source],P.FAMILIES[s.family],P.SHAPES[s.shape],s.cost]
		UI.label(row,"Subtitle",sub,Rect2(72,36,337,26),15,F.MUTED)
		UI.button(row,"Preview","查看",Rect2(410,15,94,42),_inspect.bind(record),F.COPPER,F.PAPER)
		var equipped: bool = record.id in archive.slots
		UI.button(row,"Toggle","卸下" if equipped else "装备",Rect2(514,15,96,42),_toggle.bind(record.id),
			UI.TEAL if equipped else F.COPPER,F.PAPER)
		UI.button(row,"Remove","移除",Rect2(621,15,90,42),_confirm_remove.bind(record),F.DEEP,F.MUTED)

func _inspect(entry: Dictionary) -> void:
	dialog.hide()
	chosen.emit(entry)

func _toggle(id: String) -> void:
	var reason: String = archive.toggle(id)
	if reason.is_empty():
		_refresh()
		update.emit("已更新出战编成。")
	else:
		_total.text = reason

func _confirm_remove(record: Dictionary) -> void:
	_chosen_id = record.id
	_erase.dialog_text = "从收藏和编成中移除「%s」？" % record.spec.name
	_erase.popup_centered()

func _delete() -> void:
	var reason: String = archive.remove(_chosen_id)
	_refresh()
	if not reason.is_empty():
		_total.text = reason
	update.emit(reason if not reason.is_empty() else "已移除收藏。")

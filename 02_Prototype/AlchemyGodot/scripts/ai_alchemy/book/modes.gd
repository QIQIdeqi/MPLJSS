extends HBoxContainer
## 原版只识别一个独立偏好字节。工房、解释器及 HTTP 模块均在选中 AI 后加载。
const F := preload("res://scripts/hd2d/folio.gd")
const MODE_PATH := "user://alchemy_mode_v1.txt"
const ATELIER := "res://scenes/ai_alchemy/book.tscn"
var menu
var actions: Control
var book: Control
var _opening := false

func install(host: Control, buttons: Control) -> void:
	menu = host
	actions = buttons
	name = "AlchemyModes"
	menu.add_child(self)
	set_anchors_and_offsets_preset(PRESET_TOP_RIGHT)
	offset_left = -295
	offset_right = -26
	offset_top = 24
	offset_bottom = 66
	add_theme_constant_override("separation",0)
	var original := _button("Original","原始模式",true)
	original.tooltip_text = "原始配方与战役存档"
	var ai := _button("AI","AI 炼金",false)
	ai.tooltip_text = "翻开魔法书，写下咒语。独立收藏与无垠边野。"
	ai.pressed.connect(open_book)
	actions.visibility_changed.connect(func(): visible = actions.visible)
	var args := OS.get_cmdline_user_args()
	if menu.has_meta("ai_return") or ("--workshop-demo" not in args and "--original-mode" not in args \
			and ("--ai-alchemy" in args or _restore())):
		open_book.call_deferred()

func _button(id: String, caption: String, selected: bool) -> Button:
	var b := Button.new()
	b.name = id
	b.text = caption
	b.disabled = selected
	b.size_flags_horizontal = SIZE_EXPAND_FILL
	b.custom_minimum_size = Vector2(132,40)
	b.add_theme_font_size_override("font_size",18)
	var underline := F.box(Color("#1f1822ce"), F.HONEY, 0, 0)
	underline.border_width_bottom = 2
	b.add_theme_stylebox_override("normal", F.box(Color("#16121abe"), Color.TRANSPARENT, 0, 0))
	b.add_theme_stylebox_override("hover", F.box(Color("#46382bea"), Color.TRANSPARENT, 0, 0))
	b.add_theme_stylebox_override("disabled", underline)
	b.add_theme_color_override("font_disabled_color",F.HONEY)
	b.add_theme_color_override("font_color",F.PAPER)
	add_child(b)
	return b

func _restore() -> bool:
	if OS.get_cmdline_user_args().has("--migration-test") or not FileAccess.file_exists(MODE_PATH):
		return false
	var f := FileAccess.open(MODE_PATH,FileAccess.READ)
	return f != null and f.get_length() == 1 and f.get_8() == 1

func _remember(ai: bool) -> bool:
	if OS.get_cmdline_user_args().has("--migration-test"):
		return true
	var f := FileAccess.open(MODE_PATH,FileAccess.WRITE)
	if not f:
		return false
	f.store_8(1 if ai else 0)
	f.flush()
	return f.get_error() == OK

func open_book() -> void:
	if not preload("res://scripts/ai_alchemy/access.gd").allowed(get_tree()):
		return
	if _opening or is_instance_valid(book) or not actions.is_visible_in_tree() or menu._entering_village or menu._menu_loading or GameSettings.panel_open():
		return
	_opening = true
	if menu._hd_prebuild_busy:
		if not await menu.wait_for_scenery() or menu._entering_village or not actions.is_visible_in_tree():
			_opening = false
			return
	var packed := load(ATELIER) as PackedScene
	_opening = false
	if packed == null:
		menu.show_message("魔法书加载失败，仍可游玩原始模式。")
		return
	book = packed.instantiate()
	if not book.has_method("setup"):
		book.free()
		menu.show_message("魔法书无法打开。")
		return
	var state: Dictionary = menu.get_meta("ai_return",{})
	menu.remove_meta("ai_return")
	book.setup(state,menu.save_path)
	book.closed.connect(close_book)
	actions.hide()
	if is_instance_valid(menu.message):
		menu.message.hide()
	menu.add_child(book)
	if not _remember(true):
		book.notify_user("无法保存模式偏好。本次仍可使用。")

func close_book() -> void:
	if not is_instance_valid(book):
		return
	menu.remove_child(book)
	book.queue_free()
	book = null
	actions.show()
	actions.get_node("Start").grab_focus()
	if not _remember(false):
		menu.show_message("无法保存模式偏好。本次已经回到原始模式。")

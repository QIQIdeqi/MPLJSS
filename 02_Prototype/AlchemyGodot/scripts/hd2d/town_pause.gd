extends ConfirmationDialog
## Keep the original modal focus, close and confirmation signals. Only the
## visible controls are replaced by the village's vertical menu.
const STYLE := preload("res://scripts/hd2d/town_style.gd")
const UI := preload("res://scripts/hd2d/regions/entry_folio.gd")
const F := UI.F

func _ready() -> void:
	borderless = true
	transparent_bg = true
	add_theme_stylebox_override("panel",StyleBoxEmpty.new())
	get_ok_button().get_parent().hide()
	var panel := Control.new()
	panel.custom_minimum_size = Vector2(672,400)
	add_child(panel)
	panel.draw.connect(_heading.bind(panel))
	UI.label(panel,Rect2(0,116,672,40),"下次继续时，你会回到药房门口。",18,F.PAPER,true)
	var resume := UI.button(panel,Rect2(229,208,214,51),"继续游戏",20)
	F.action(resume,true,20)
	resume.pressed.connect(get_cancel_button().pressed.emit)
	var settings := UI.button(panel,Rect2(229,278,214,42),"设置",19)
	settings.pressed.connect(func(): custom_action.emit(&"settings"))
	var leave := UI.button(panel,Rect2(229,330,214,42),"返回主菜单",19)
	leave.pressed.connect(get_ok_button().pressed.emit)
	visibility_changed.connect(func():
		if visible:
			resume.grab_focus())

func _heading(panel:Control) -> void:
	STYLE.title(panel,"返回主菜单？",336,72,30)
	F.diamond(panel,Vector2(336,101),2,F.GOLD)

func add_hints(shade:Control) -> void:
	var keys := Control.new()
	keys.mouse_filter = Control.MOUSE_FILTER_IGNORE
	shade.add_child(keys)
	keys.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	keys.draw.connect(_hints.bind(keys))

func _hints(shade:Control) -> void:
	F.keys(shade,["↑↓|选择","Esc|继续游戏"])

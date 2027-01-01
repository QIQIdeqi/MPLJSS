extends Control
## HUD 仍在原 Status 和 Hint 下，随过场、室内、按键重绑一起更新。
const F := preload("res://scripts/hd2d/folio.gd")
const KEYS := preload("res://scripts/settings/controls.gd")
const COIN := preload("res://art/ui/combat/icon_coin.png")
var _field: Node
var _count := ""
var _shade := GradientTexture2D.new()


static func install(field: Node, _sky: Node3D) -> void:
	var status := field.status as Label
	var hint := field.hint as Label
	for label: Label in [status, hint]:
		label.get_node("Background").hide()
		label.add_theme_stylebox_override("normal", StyleBoxEmpty.new())
		label.add_theme_color_override("font_color", Color.TRANSPARENT)
		label.add_theme_color_override("font_shadow_color", Color.TRANSPARENT)
		label.add_theme_constant_override("outline_size", 0)
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var dial := new()
	dial.name = "VillageStatus"
	dial._field = field
	dial.size = Vector2(470, 205)
	dial.position = -status.position
	dial.mouse_filter = Control.MOUSE_FILTER_IGNORE
	status.add_child(dial)
	hint.offset_right = 0
	hint.offset_bottom = 0
	hint.offset_left = -630
	hint.offset_top = -55
	hint.draw.connect(dial._draw_keys.bind(hint))
	if field.talent_button:
		field.talent_button.hide()


func _ready() -> void:
	KEYS.watch(self)
	_shade.fill = GradientTexture2D.FILL_RADIAL
	_shade.fill_to = Vector2(1, 0)
	var gradient := Gradient.new()
	gradient.colors = PackedColorArray([Color("#120f1ae2"), Color("#14101da1"), Color("#16111a00")])
	gradient.offsets = PackedFloat32Array([0, 0.52, 1])
	_shade.gradient = gradient


func _process(_delta: float) -> void:
	var value := str(_field.save.get_value("village", "coins", 0))
	if _count != value:
		_count = value
		queue_redraw()


func _draw() -> void:
	draw_texture_rect(_shade, Rect2(Vector2.ZERO, size), false)
	F.diamond(self, Vector2(42, 39), 7, F.HONEY)
	F.diamond(self, Vector2(42, 39), 5, F.DEEP)
	F.diamond(self, Vector2(42, 39), 2, F.HONEY)
	var font := get_theme_default_font()
	draw_string(font, Vector2(61, 46), "格雷弗德村", HORIZONTAL_ALIGNMENT_LEFT, -1, 21, F.PAPER)
	draw_texture_rect(COIN, Rect2(218, 28, 22, 22), false)
	draw_string(font, Vector2(246, 46), _count, HORIZONTAL_ALIGNMENT_LEFT, -1, 19, F.HONEY)
	draw_line(Vector2(38, 66), Vector2(309, 66), Color(F.BRASS, 0.5))
	for x in [38, 309]:
		F.diamond(self, Vector2(x, 66), 2.5, F.BRASS)


func _refresh_bindings() -> void:
	_field.hint.queue_redraw()


func _draw_keys(hint: Label) -> void:
	F.keys(hint, ["@movement|移动", "@dodge|闪避", "@alchemy|工房", "Esc|菜单"])

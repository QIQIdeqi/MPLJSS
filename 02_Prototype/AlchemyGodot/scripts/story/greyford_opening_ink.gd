extends Node2D
## 《终极秘药》之后的村名、人物气泡与回忆。时间由场内演出的镜头脚本提供。

const GRACE := preload("res://assets/story/portraits/grace.png")
const LILITA := preload("res://assets/story/portraits/lilita.png")
const CANVAS := Vector2(1280, 720)
const START := 2.75
const END := 60.0
const FONT_SIZE := 26
const NAME_SIZE := 19
const IVORY := Color("#fffbec")
const EDGE := Color("#947856")
const GOLD := Color("#d4a661")
const INK := Color("#19151e")
const NAMES := {"l": "莉莉塔", "d": "莉莉塔", "c": "队长", "s": "留守士兵", "g": "格蕾丝"}
const TAG_COLORS := {
	"l": Color("#873e36"), "d": Color("#873e36"), "c": Color("#304153"),
	"s": Color("#484758"), "g": Color("#4f5135"),
}
const HEIGHTS := {"c": 0.826, "s": 0.789, "l": 0.692}
const BIAS := {"l": -65.0, "c": -69.0, "s": 47.0, "g": -140.0, "d": 122.0}

# 起止秒、角色、台词。回忆中的 d 和 g 指向画面两侧的立绘，其余气泡跟随场内角色。
const LINES := [
	[10.97, 13.12, "c", "就是这里了，炼金魔女的住处。"],
	[13.15, 15.85, "s", "似乎是已经收到风声，\n然后离开了。"],
	[16.23, 18.68, "l", "你们是谁？在我家门口干什么？"],
	[19.40, 21.96, "c", "你是炼金魔女格蕾丝什么人？"],
	[22.00, 24.58, "l", "格蕾丝是我的养母。有什么事么？"],
	[24.64, 27.30, "c", "不，没什么。只是有事\n需要找你养母了解一下。"],
	[27.33, 29.14, "c", "你知道她去哪了么？"],
	[29.43, 32.11, "l", "不知道。今早她似乎\n就已经出村子了。"],
	[33.17, 35.35, "g", "奇怪，昨晚还有半罐蜂蜜呢。"],
	[35.43, 38.08, "d", "都放进药里啦。\n小孩子怕苦嘛。"],
	[38.17, 40.75, "g", "那你嘴角这一点，\n也是给病人的？"],
	[40.94, 43.30, "d", "……我得先替他尝尝呀。"],
	[43.36, 45.74, "g", "好啦。明早那一剂，你来配。"],
	[45.82, 47.51, "d", "那你得第一个尝！"],
	[47.59, 49.13, "g", "好，妈妈等着。"],
	[51.36, 53.39, "l", "妈妈，你看！我配出来了！"],
	[54.14, 55.88, "l", "……妈妈？"],
	[56.84, 59.79, "l", "我早上起来她就不在了，\n我也在找她。"],
]

var _time := -1.0
var _camera: Camera3D
var _people: Dictionary
var _bounds := Rect2(Vector2.ZERO, CANVAS)
var _text := SystemFont.new()
var _strong := SystemFont.new()
var _heading := FontVariation.new()
var _veil := GradientTexture2D.new()
var _bubble := StyleBoxFlat.new()
var _tag := StyleBoxFlat.new()
var _tail := PackedVector2Array([Vector2.ZERO, Vector2.ZERO, Vector2.ZERO])
var _outline := PackedVector2Array([Vector2.ZERO, Vector2.ZERO, Vector2.ZERO])

# 按整句测量，逐字出现时气泡和行首保持不动。
var _line_index := -1
var _rows := PackedStringArray()
var _widths := PackedFloat32Array()
var _bubble_size := Vector2.ZERO
var _tag_size := Vector2.ZERO
var _characters_per_second := 0.0


func _ready() -> void:
	for font: SystemFont in [_text, _strong]:
		font.font_names = PackedStringArray(["Microsoft YaHei", "SimHei", "Noto Sans SC"])
		font.fallbacks = [preload("res://ui/fonts/TrialFallback.res")]
		font.antialiasing = TextServer.FONT_ANTIALIASING_GRAY
		font.subpixel_positioning = TextServer.SUBPIXEL_POSITIONING_DISABLED
	_strong.font_weight = 900
	_heading.base_font = _strong
	_heading.variation_embolden = 0.045

	var gradient := Gradient.new()
	gradient.colors = PackedColorArray([Color("#40211700"), Color("#46211513"), Color("#260c00bd")])
	gradient.offsets = PackedFloat32Array([0.0, 0.53, 1.0])
	_veil.gradient = gradient
	_veil.width = 512
	_veil.height = 288
	_veil.fill = GradientTexture2D.FILL_RADIAL
	_veil.fill_from = Vector2(0.5, 0.49)
	_veil.fill_to = Vector2(0.5, 1.18)
	_bubble.set_corner_radius_all(18)
	_bubble.set_border_width_all(2)
	_bubble.shadow_size = 8
	_bubble.shadow_offset = Vector2(1, 4)
	_tag.set_corner_radius_all(10)
	_tag.set_border_width_all(1)
	get_viewport().size_changed.connect(_fit)
	_fit()


func _fit() -> void:
	# 保留原画布比例。宽屏额外的两侧也要覆盖转场和回忆滤镜。
	var area := get_viewport_rect().size
	if area.x <= 0.0 or area.y <= 0.0:
		return
	var ratio := minf(area.x / CANVAS.x, area.y / CANVAS.y)
	scale = Vector2.ONE * ratio
	position = (area - CANVAS * ratio) * 0.5
	_bounds = Rect2(-position / ratio, area / ratio)
	queue_redraw()


func show_frame(seconds: float, camera: Camera3D, people: Dictionary) -> void:
	_time = minf(seconds, END)
	_camera = camera
	_people = people
	queue_redraw()


func _ramp(start: float, finish: float) -> float:
	return smoothstep(start, finish, _time)


func _width(font: Font, line: String, pixels: int) -> float:
	return font.get_string_size(line, HORIZONTAL_ALIGNMENT_LEFT, -1, pixels).x


func _label(font: Font, point: Vector2, line: String, pixels: int, color: Color) -> void:
	draw_string(font, point.round(), line, HORIZONTAL_ALIGNMENT_LEFT, -1, pixels, color)


func _title(line: String, pixels: int, y: float, font: Font, opacity: float) -> void:
	if opacity <= 0.0:
		return
	var point := Vector2((CANVAS.x - _width(font, line, pixels)) * 0.5, y)
	var shadow := point + Vector2(0, 3)
	for thickness: int in [14, 8, 3]:
		draw_string_outline(font, shadow, line, HORIZONTAL_ALIGNMENT_LEFT, -1, pixels,
			thickness, Color(0.12, 0.15, 0.22, 0.067 * opacity))
	_label(font, shadow, line, pixels, Color(0.1, 0.14, 0.24, 0.25 * opacity))
	_label(font, point, line, pixels, Color(Color.WHITE, opacity))


func _village_name() -> void:
	var opacity := _ramp(3.10, 3.55) * (1.0 - _ramp(6.59, 7.27))
	var y := 351.0 + 12.0 * (1.0 - _ramp(3.10, 3.59)) - 9.0 * _ramp(6.59, 7.27)
	draw_rect(_bounds, Color(0.059, 0.079, 0.167, 0.32 * (1.0 - _ramp(6.59, 7.4))))
	_title("格雷弗德村", 96, y, _heading, opacity)
	_title("1.2034717...", 36, y + 58.0, _text, _ramp(3.24, 3.60) * (1.0 - _ramp(6.58, 7.16)))


func _portrait(texture: Texture2D, at: Vector2, wide: float, flip: bool, lit: float) -> void:
	var tint := Color(0.84, 0.77, 0.68).lerp(Color(1.0, 0.99, 0.93), lit)
	var size := texture.get_size() * (wide / texture.get_width())
	if flip:
		at.x += wide
	draw_set_transform(at, 0.0, Vector2(-1, 1) if flip else Vector2.ONE)
	draw_texture_rect(texture, Rect2(Vector2(4, 6), size), false, Color(0.15, 0.057, 0.01, 0.3))
	draw_texture_rect(texture, Rect2(Vector2.ZERO, size), false, tint)
	draw_set_transform(Vector2.ZERO)


func _memory() -> void:
	if _time < 49.52:
		draw_rect(_bounds, Color(0.29, 0.133, 0.01, 0.31))
		var speaking := 0.0
		for cue: Array in LINES:
			if cue[2] == "d":
				var start: float = cue[0]
				var finish: float = cue[1]
				speaking += _ramp(start - 0.13, start + 0.19) * (1.0 - _ramp(finish - 0.02, finish + 0.29))
		var bottom := Vector2(0, -_bounds.position.y)
		_portrait(LILITA, Vector2(31, 179) + bottom, 570, true, speaking)
		_portrait(GRACE, Vector2(696, 119) + bottom, 531, false, 1.0 - speaking)
	else:
		draw_rect(_bounds, Color(0.98, 0.74, 0.16, 0.164))
	draw_rect(_bounds, Color(1.0, 0.68, 0.04, 0.104))
	draw_texture_rect(_veil, _bounds, false, Color(1, 1, 1, 0.74))
	for n in 49:
		var x := fposmod(147.9 * n + 22.0 * sin(7.57 * n + 1.18 * _time) + 6.3 * _time, _bounds.size.x)
		var y := fposmod(n * 354.721 - _time * (8.6 + fmod(n * 3.28, 22.0)), _bounds.size.y)
		var alpha := 0.17 + 0.49 * pow(cos(_time * 1.4 + n * 8.21), 2.0)
		var point := _bounds.position + Vector2(x, y)
		draw_circle(point, 3.9, Color(1.0, 0.89, 0.45, alpha * 0.14))
		draw_rect(Rect2(point - Vector2.ONE, Vector2.ONE * (2 + n % 2)), Color(1.0, 0.98, 0.77, alpha))


func _anchor(who: String) -> Vector2:
	match who:
		"g": return Vector2(913, 172 - _bounds.position.y)
		"d": return Vector2(346, 209 - _bounds.position.y)
	var actor := _people.get(who) as Sprite3D
	if not is_instance_valid(actor) or not is_instance_valid(_camera):
		return Vector2.INF
	var top := actor.global_position + Vector3.UP * float(HEIGHTS[who])
	# world_frame.gd 可能以物理像素渲染，投影须使用该相机的逻辑视口。
	var view := _camera.get_viewport().get_visible_rect().size
	if view.x <= 0.0 or view.y <= 0.0 or _camera.is_position_behind(top):
		return Vector2.INF
	return _bounds.position + _camera.unproject_position(top) * _bounds.size / view - Vector2(0, 4)


func _measure(index: int) -> void:
	_line_index = index
	var cue: Array = LINES[index]
	var words: String = cue[3]
	_rows = words.split("\n")
	_widths.resize(_rows.size())
	_bubble_size = Vector2(148, _rows.size() * 36 + 35)
	for i in _rows.size():
		_widths[i] = _width(_text, _rows[i], FONT_SIZE)
		_bubble_size.x = maxf(_bubble_size.x, _widths[i] + 50.0)
	_tag_size = Vector2(_width(_strong, NAMES[cue[2]], NAME_SIZE) + 36.0, 32)
	var duration: float = cue[1] - cue[0]
	_characters_per_second = maxf(15.0, words.length() / (0.52 * duration))


func _draw_tail(rect: Rect2, origin: Vector2, bias: float) -> void:
	if origin.y <= rect.end.y:
		return
	var neck := clampf(origin.x + bias * 0.18, rect.position.x + 30, rect.end.x - 30)
	_outline[0] = Vector2(neck - 14, rect.end.y - 1.5)
	_outline[1] = Vector2(origin.x, minf(rect.end.y + 24.0, origin.y))
	_outline[2] = Vector2(neck + 14, rect.end.y - 1.5)
	_tail[0] = _outline[0] - Vector2(0, 2)
	_tail[1] = _outline[2] - Vector2(0, 2)
	_tail[2] = _outline[1]
	draw_colored_polygon(_tail, _bubble.bg_color)
	draw_polyline(_outline, _bubble.border_color, 2.0, true)


func _balloon(index: int) -> void:
	var cue: Array = LINES[index]
	var start: float = cue[0]
	var finish: float = cue[1]
	var who: String = cue[2]
	var origin := _anchor(who)
	if not origin.is_finite():
		return
	if _line_index != index:
		_measure(index)
	var opacity := _ramp(start, start + 0.108) * (1.0 - _ramp(finish - 0.099, finish))
	var bias: float = 87.0 if _time >= 49.52 and _time < 56.5 else BIAS[who]
	var x := clampf(origin.x + bias - _bubble_size.x * 0.5, _bounds.position.x + 23, _bounds.end.x - 23 - _bubble_size.x)
	var y := maxf(_bounds.position.y + 41, origin.y - 24.0 - 7.0 * _ramp(start, start + 0.19) - _bubble_size.y)
	var rect := Rect2(Vector2(x, y).round(), _bubble_size)
	_bubble.bg_color = Color(INK, opacity * 0.94)
	_bubble.border_color = Color(EDGE, opacity)
	_bubble.shadow_color = Color(0.088, 0.027, 0.013, opacity * 0.49)
	draw_style_box(_bubble, rect)
	_draw_tail(rect, origin, bias)

	var name_box := Rect2(rect.position + Vector2(18, -21), _tag_size)
	_tag.bg_color = Color(TAG_COLORS[who], opacity)
	_tag.border_color = Color(GOLD, opacity)
	draw_style_box(_tag, name_box)
	_label(_strong, name_box.position + Vector2(18, 23), NAMES[who], NAME_SIZE, Color(IVORY, opacity))
	var count := ceili((_time - start) * _characters_per_second)
	for i in _rows.size():
		if count <= 0:
			break
		var base := rect.position + Vector2((_bubble_size.x - _widths[i]) * 0.5, 48 + i * 36)
		_label(_text, base, _rows[i].left(count), FONT_SIZE, Color(IVORY, opacity))
		count -= _rows[i].length()


func _dissolve(mid: float, duration: float, tint: Color) -> void:
	var distance := absf(_time - mid)
	if distance < duration:
		tint.a = 1.0 - smoothstep(0.0, duration, distance)
		draw_rect(_bounds, tint)


func _draw() -> void:
	if _time < START:
		return
	if _time < 7.46:
		_village_name()
	elif _time >= 32.5 and _time < 56.5:
		_memory()
	for i in LINES.size():
		if _time >= LINES[i][0] and _time < LINES[i][1]:
			_balloon(i)
			break
	_dissolve(START, 0.58, Color("#19120e"))
	_dissolve(32.5, 0.72, Color("#ffedb6"))
	_dissolve(49.52, 0.57, Color("#fff0b7"))
	_dissolve(56.5, 0.81, Color("#fff6d6"))
	_dissolve(END, 0.45, Color("#1e1211"))

extends Control
## 同一场戏只登记一次站位。同侧再次发言只改变遮挡与亮度。

# left 表示原画适合在左席展示。只在站到另一侧时镜像。
const PORTRAITS := {
	"莉莉塔": {"art": "res://assets/story/portraits/lilita.png", "width": 366, "top": 296, "inset": 4, "left": true},
	"格蕾丝": {"art": "res://assets/story/portraits/grace.png", "width": 320, "top": 254, "inset": 58, "left": false},
	"队长": {"art": "res://assets/story/portraits/captain.png", "width": 425, "top": 202, "inset": 58, "left": false},
	"留守士兵": {"art": "res://assets/story/portraits/guard.png", "width": 408, "top": 224, "inset": 28, "left": true},
	"受伤的队长": {"art": "res://assets/story/portraits/captain_wounded.png", "width": 469, "top": 260, "inset": 58, "left": false},
	"检察官": {"art": "res://assets/story/portraits/inspector.png", "width": 341, "top": 210, "inset": 58, "left": true},
	"皇家炼金师": {"art": "res://assets/story/portraits/royal_alchemist.png", "width": 369, "top": 218, "inset": 58, "left": false},
	"村民": {"art": "res://assets/story/portraits/villager.png", "width": 254, "top": 242, "inset": 88, "left": true},
	"等药的村民": {"art": "res://assets/story/portraits/patient_family.png", "width": 278, "top": 250, "inset": 80, "left": false},
	"拉结尔": {"art": "res://assets/story/portraits/raziel.png", "width": 299, "top": 272, "inset": 58, "left": true},
}
const ALIASES := {
	"驻村队长": "队长", "调查官": "检察官", "皇家炼金术士": "皇家炼金师",
	"哨兵": "留守士兵",
	"旧书": "拉结尔", "拉杰尔": "拉结尔", "拉吉尔": "拉结尔",
}
const SHADE := Color(0.24, 0.23, 0.25)
const SLIDE_TIME := 0.3
var _cast: Array[String] = []
var _actors: Dictionary[String, TextureRect] = {}
var _front: Array[String] = ["", ""]
var _lighting: Dictionary[String, Tween] = {}
var _wounded := false


func _identity(who: String) -> String:
	var key: String = ALIASES.get(who, who)
	return "受伤的队长" if key == "队长" and _wounded else key


func prepare(names: PackedStringArray, step_id: String) -> void:
	_wounded = step_id in ["V05", "patrol_rescue"]
	for who in names:
		var key := _identity(who.strip_edges())
		if PORTRAITS.has(key) and not _cast.has(key):
			_cast.append(key)


func focus_speaker(who: String) -> void:
	visible = not who.is_empty()
	var key := _identity(who)
	if not PORTRAITS.has(key):
		return
	if not _cast.has(key):
		_cast.append(key)
	var index := _cast.find(key)
	var side := index % 2
	var previous := _front[side]
	if previous == key:
		return
	if not previous.is_empty():
		_light(previous, SHADE)
	if not _actors.has(key):
		_enter(key, index)
	else:
		var actor := _actors[key]
		actor.move_to_front()
		actor.self_modulate.a = 0.35
		_light(key, Color.WHITE)
	_front[side] = key


func _enter(key: String, index: int) -> void:
	var spec: Dictionary = PORTRAITS[key]
	var actor := TextureRect.new()
	actor.name = spec.art.get_file().get_basename()
	actor.texture = load(spec.art)
	actor.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	actor.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	actor.mouse_filter = Control.MOUSE_FILTER_IGNORE
	actor.size = actor.texture.get_size() * (float(spec.width) / actor.texture.get_width())
	var left := index % 2 == 0
	actor.flip_h = left != spec.left
	var inset: float = spec.inset
	# 每侧第二位稍靠内，露出后排的轮廓。站位以 1280 × 720 画布为基准。
	inset += minf(136.0, floorf(index * 0.5) * 92.0)
	var target := inset if left else size.x - inset - actor.size.x
	actor.position = Vector2(-actor.size.x if left else size.x, spec.top)
	add_child(actor)
	_actors[key] = actor
	actor.create_tween().tween_property(actor, "position:x", target, SLIDE_TIME).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)


func _light(key: String, tint: Color) -> void:
	if _lighting.has(key):
		_lighting[key].kill()
	var actor := _actors[key]
	var transition := actor.create_tween()
	_lighting[key] = transition
	transition.tween_property(actor, "self_modulate", tint, 0.18).set_trans(Tween.TRANS_SINE)


func clear() -> void:
	for actor: TextureRect in _actors.values():
		remove_child(actor)
		actor.queue_free()
	_actors.clear()
	_cast.clear()
	_lighting.clear()
	_front.fill("")

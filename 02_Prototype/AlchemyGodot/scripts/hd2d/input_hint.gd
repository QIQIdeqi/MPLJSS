@tool
extends RefCounted
## The single drawing path for keyboard and pointer hints. @action reads the
## current InputMap via controls.gd. Fixed UI controls use their native name.
const KEYS := preload("res://scripts/settings/controls.gd")
const OUTLINE := Color("#16111a")
const TOP := Color("#ffe0a0")
const LIGHT := Color("#fffae6")
const POINTER := {"左键": 0, "右键": 1, "鼠标": 0, "双键": 2}


static func resolve(token: String) -> String:
	if token == "@movement":
		return KEYS.movement()
	return KEYS.label(token.substr(1)) if token.begins_with("@") else token


static func width(font: Font, token: String, pixels := 15) -> int:
	var s := resolve(token)
	if POINTER.has(s):
		return 24
	return maxi(26, ceili(font.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, pixels).x) + 14) + 4


## Native workshop buttons retain their caption, focus and click behavior.
static func draw_leading_key(button: Button, token: String) -> void:
	var font := button.get_theme_font("font")
	var text_w := font.get_string_size(button.text, HORIZONTAL_ALIGNMENT_LEFT, -1, button.get_theme_font_size("font_size")).x
	var x := (button.size.x - text_w) * 0.5 - width(button.get_theme_default_font(),token,14) - 8
	draw(button, Vector2(x,button.size.y * 0.5),token,14)


## V04 uses a paginated typewriter and plain-text narration. Paint the two
## authored commands in place without rewriting the text or reveal offsets.
static func draw_story_keys(line: Label) -> void:
	if KEYS.STORY_KEY_GAP not in line.text:
		return
	for action in ["interact", "alchemy"]:
		var key := KEYS.label(action)
		var at := line.text.find(KEYS.STORY_KEY_GAP + key + KEYS.STORY_KEY_GAP)
		if at < 0:
			continue
		var first := at + 1
		var last := first + key.length() - 1
		if line.visible_characters >= 0 and line.visible_characters <= last:
			continue
		var span := line.get_character_bounds(first).merge(line.get_character_bounds(last))
		if span.size.y <= 0:
			continue
		var w := maxi(width(line.get_theme_default_font(),key,14), ceili(span.size.x) + 4)
		draw(line,span.get_center() - Vector2(w * 0.5,0),key,14,w)


static func _step(c: CanvasItem, r: Rect2, tone: Color, cut := 4) -> void:
	c.draw_rect(r.grow_individual(0,-cut,0,-cut),tone)
	c.draw_rect(r.grow_individual(-cut,0,-cut,0),tone)
	c.draw_rect(r.grow(-cut * 0.5),tone)


static func _mouse(c: CanvasItem, p: Vector2, side: int) -> void:
	_step(c,Rect2(p,Vector2(24,33)),OUTLINE,6)
	_step(c,Rect2(p+Vector2(2,2),Vector2(20,29)),TOP,6)
	_step(c,Rect2(p+Vector2(4,4),Vector2(16,25)),OUTLINE,4)
	for i in 2:
		var x := p.x + 4 + i * 9
		var ink := Color("#ffca64") if side == i or side == 2 else Color("#695449")
		c.draw_rect(Rect2(x,p.y+8,7,7),ink)
		c.draw_rect(Rect2(x+(2 if i == 0 else 0),p.y+6,5,3),ink)
		c.draw_rect(Rect2(x+(4 if i == 0 else 0),p.y+4,3,3),ink)
	c.draw_rect(Rect2(p.x+4,p.y+16,16,1),TOP)
	c.draw_rect(Rect2(p.x+11,p.y+7,2,5),LIGHT)


## The anchor includes the left stroke and is vertically centered.
static func draw(c: Control, at: Vector2, token: String, pixels := 15, min_width := 0) -> int:
	var font := c.get_theme_default_font()
	var w := maxi(min_width, width(font,token,pixels))
	var s := resolve(token)
	var p := at.round()
	if POINTER.has(s):
		_mouse(c,p-Vector2(0,16),POINTER[s])
		return w
	_step(c,Rect2(p.x,p.y-14,w,29),OUTLINE)
	_step(c,Rect2(p.x+2,p.y-12,w-4,25),Color("#8a5a36"))
	_step(c,Rect2(p.x+2,p.y-12,w-4,22),TOP)
	c.draw_rect(Rect2(p.x+6,p.y-12,w-12,2),LIGHT)
	c.draw_rect(Rect2(p.x+5,p.y+9,w-10,2),Color("#e7af61"))
	var baseline := roundf((font.get_ascent(pixels)-font.get_descent(pixels))*0.5)-1
	c.draw_string(font,p + Vector2(0,baseline),s,HORIZONTAL_ALIGNMENT_CENTER,w,pixels,OUTLINE)
	return w

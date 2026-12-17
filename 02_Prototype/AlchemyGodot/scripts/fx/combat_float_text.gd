extends RefCounted
## Both renderers show the HP actually removed. Only a combat roll may add the critical mark.
const PIXEL_FONT := preload("res://scripts/fx/combat_pixel_font.gd")
enum Tier { NORMAL, HEAVY, BURST, CRITICAL, STATUS }
const IVORY := Color("#fff2ce")
const ORANGE_RED := Color("#ff6937")
const GRASS := Color("#9af07e")
const CORAL := Color("#ff7872")
const GOLD := Color("#ffd578")
const UMBER := Color("#2d201a")
const LIFETIME := [0.42,0.50,0.60,0.60]
const RISE := [17.0,24.0,30.0,32.0]
const MAX_VISIBLE := 24
const RUNE_MERGE_SECONDS := 0.08
# PixelFX sorts its layers through 64. Draw the outline as well as the
# glyph above the brightest contact frame, in both renderers.
const FIRST_LAYER := 80
const DRIFT_LANES := [0, -14, 14, -25, 25, -7, 7]
const NEARBY_LANES := [Vector2.ZERO, Vector2(0,-27), Vector2(-39,0), Vector2(39,0),
		Vector2(-32,-29), Vector2(32,-29), Vector2(0,-54)]

# Only visible, still-live numbers can receive another receipt. Keep the first
# hit's animation and timestamp so a continuous stream cannot extend its window.
static func damage_look(popups: Array, amount: float, basic_hit: float, critical: bool, key: String, now: float) -> Dictionary:
	if key.is_empty() or critical:
		return classify(amount,basic_hit,critical)
	for i in range(popups.size()-1,-1,-1):
		var label = popups[i]
		if not is_instance_valid(label) or label.is_queued_for_deletion() or not label.has_meta(&"rune_receipt"):
			continue
		var hit: Dictionary = label.get_meta(&"rune_receipt")
		if hit.key != key:
			continue
		var elapsed := now - float(hit.time)
		if elapsed < 0.0 or elapsed > RUNE_MERGE_SECONDS + .000001:
			break
		hit.amount += amount
		# Round the total once. Adding individually rounded digits inflates small hits.
		label.text = str(ceili(hit.amount))
		if label is Label3D and label.has_meta(&"popup_extent"):
			var extent: Vector2 = label.get_meta(&"popup_extent")
			extent.x = maxf(extent.x,label.text.length() * (extent.y - 5.0) * .72 + 6.0)
			label.set_meta(&"popup_extent",extent)
		return {}
	var look := classify(amount,basic_hit)
	look.rune_receipt = {"key":key,"time":now,"amount":amount}
	return look

static func classify(amount: float, basic_hit: float, critical := false) -> Dictionary:
	var benchmark := maxf(1.0, basic_hit*3.0)
	var ratio := maxf(amount,0.0) / benchmark
	var tier := Tier.NORMAL
	var size := lerpf(0.84,1.0,sqrt(minf(1.0,ratio)))
	if critical:
		tier = Tier.CRITICAL
		size = lerpf(1.33,1.54,minf(ratio/2.4,1.0))
	elif ratio >= 2.4:
		tier = Tier.BURST
		size = 1.25
	elif ratio > 1.0:
		tier = Tier.HEAVY
		size = lerpf(1.04,1.20,inverse_lerp(1.0,2.4,ratio))
	return {
		"text":"%d%s" % [ceili(amount),"!" if critical else ""],
		"tier":tier, "size":size, "benchmark":benchmark,
		"ink":ORANGE_RED if critical else IVORY,
		"lifetime":LIFETIME[tier],
	}

## Screen offsets from the normal hit anchor. Keep losses clear of the hero's face.
static func player_health(delta: float) -> Dictionary:
	if is_zero_approx(delta):
		return {}
	var amount := absf(delta)
	var digits := String.num(amount,1).trim_suffix(".0") if amount >= 0.05 else "<0.1"
	if delta > 0.0:
		return {"text":"+"+digits, "ink":GRASS, "size":1.05, "lifetime":0.54,
			"offset":Vector2(0,-16), "travel":Vector2(0,-32)}
	return {"text":"-"+digits, "ink":CORAL, "size":1.23, "lifetime":0.54,
		"offset":Vector2(-34-7*digits.length(),21), "travel":Vector2(-8,16), "punch":1.14}

static func player_block() -> Dictionary:
	return {"text":PIXEL_FONT.SHIELD, "ink":GOLD, "size":1.24, "lifetime":0.31,
		"offset":Vector2(-36,28), "travel":Vector2(-3,0), "punch":1.18}

static func pixel_text(message: String) -> bool:
	if message == PIXEL_FONT.SHIELD:
		return true
	if message.is_empty():
		return false
	for character in message:
		if not PIXEL_FONT.MARKS.has(character):
			return false
	return true

## Keep heavy hits readable in AoE. A full screen of equal or stronger
## messages doesn't allocate any more nodes/tweens for this hit.
static func admit(popups: Array, new_tier: int) -> bool:
	for i in range(popups.size()-1,-1,-1):
		if not is_instance_valid(popups[i]) or popups[i].is_queued_for_deletion():
			popups.remove_at(i)
	if popups.size() < MAX_VISIBLE:
		return true
	var lowest := new_tier
	var replace := -1
	for i in popups.size():
		var rank := int(popups[i].get_meta(&"combat_text_tier",Tier.STATUS))
		if rank < lowest:
			lowest = rank
			replace = i
	if replace < 0:
		return false
	popups[replace].hide()
	popups[replace].queue_free()
	popups.remove_at(replace)
	return true

static func drift(serial: int) -> float:
	# Deterministic left/right lanes for fast repeats on the same target.
	return float(DRIFT_LANES[posmod(serial,DRIFT_LANES.size())])

## In local view units, pick the nearest clear position above this victim.
## A crowded screen still keeps its labels close to the attacks they describe.
static func clear_lane(size_px: Vector2, occupied: Array[Rect2]) -> Vector2:
	var best := Vector2.ZERO
	var least_overlap := INF
	for offset: Vector2 in NEARBY_LANES:
		var area := Rect2(offset - size_px * 0.5, size_px)
		var overlap := 0.0
		for other: Rect2 in occupied:
			overlap += area.intersection(other).get_area()
		if overlap == 0.0:
			return offset
		if overlap < least_overlap:
			best = offset
			least_overlap = overlap
	return best

## A 版。接触帧即读数，分步跳到顶点，再落回约三成。只移动文字，不暂停战斗。
static func jump(phase: float) -> float:
	if phase <= 0.42:
		return 1.0 - pow(1.0 - phase / 0.42, 3.0)
	var down := clampf((phase - 0.42) / 0.49, 0.0, 1.0)
	return 1.0 - 0.32 * down * down

static func animate(label: Node, destination: Variant, tier: int, lifetime: float, sideways: Variant, punch := 1.0) -> void:
	var tween := label.create_tween().set_pause_mode(Tween.TWEEN_PAUSE_STOP).set_parallel(true)
	if tier == Tier.STATUS:
		tween.tween_property(label,"position",destination,lifetime).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		if punch > 1.0:
			var scale_at_rest: Variant = label.get("scale")
			label.set("scale",scale_at_rest*punch)
			tween.tween_property(label,"scale",scale_at_rest,0.12).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	else:
		var origin: Variant = label.get("position")
		var base: Variant = label.get("scale")
		var travel: Variant = destination-origin-sideways
		var motion := _step.bind(label,origin,travel,sideways,base,lifetime,RISE[tier])
		motion.call(0.0)
		tween.tween_method(motion,0.0,1.0,lifetime)
	var fade := lifetime * 0.32
	tween.tween_property(label,"modulate:a",0.0,fade).set_delay(lifetime-fade)
	tween.chain().tween_callback(label.queue_free)

static func _step(t: float, label: Node, origin: Variant, vertical: Variant, side: Variant, base: Variant, life: float, height: float) -> void:
	var frame := floori(t * life * 30.0)
	var phase := frame / (life * 30.0)
	var lift := roundf(jump(phase) * height) / height
	label.set("position", origin + vertical*lift + side*phase)
	var sx := 1.12 + height*0.004 if frame == 0 else (0.97 if frame < 3 else 1.0)
	var sy := 0.94 if frame == 0 else (1.12 if frame < 3 else 1.0)
	if base is Vector3:
		label.set("scale", base * Vector3(sx,sy,1.0))
	else:
		label.set("scale", base * Vector2(sx,sy))

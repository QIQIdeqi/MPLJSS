extends RefCounted
## Shared combat feedback policy for the legacy 2D and HD paths. Uses net
## damage, not potential overkill. These values never affect combat maths.

enum Tier { NORMAL, HEAVY, BURST, STATUS }
const MAX_VISIBLE := 24
# PixelFX sorts its layers through 64. Draw the outline as well as the
# glyph above the brightest contact frame, in both renderers.
const FIRST_LAYER := 80
const DRIFT_LANES := [0, -14, 14, -25, 25, -7, 7]
const NEARBY_LANES := [Vector2.ZERO, Vector2(0,-27), Vector2(-39,0), Vector2(39,0),
		Vector2(-32,-29), Vector2(32,-29), Vector2(0,-54)]
const HEAVY_RATIO := 1.0
const BURST_RATIO := 2.4
const JOLT_SECONDS := .12
const JOLT_PIXELS := 3.8
const PARCHMENT := Color("#f1e7cf")
const HONEY := Color("#f4c76d")
const EMBER := Color("#ffab63")
const UMBER := Color("#2d201aff")

static var _heavy_face: FontVariation
static var _burst_face: FontVariation

static func classify(amount: float, basic_hit: float) -> Dictionary:
	var benchmark := maxf(1.0,basic_hit * 3.0)
	var ratio := maxf(0.0,amount) / benchmark
	var tier: Tier = Tier.BURST if ratio >= BURST_RATIO else (Tier.HEAVY if ratio > HEAVY_RATIO else Tier.NORMAL)
	var size := lerpf(.72,1.0,sqrt(minf(1.0,ratio)))
	if tier == Tier.HEAVY:
		size = lerpf(1.0,1.40,inverse_lerp(HEAVY_RATIO,BURST_RATIO,ratio))
	elif tier == Tier.BURST:
		size = lerpf(1.48,1.72,clampf(inverse_lerp(BURST_RATIO,4.8,ratio),0.0,1.0))
	return {
		"text":"−%d%s" % [ceili(amount),"!" if tier == Tier.BURST else ""],
		"tier":tier, "size":size, "benchmark":benchmark,
		"ink":EMBER if tier == Tier.BURST else (HONEY if tier == Tier.HEAVY else PARCHMENT),
		"lifetime":.66 if tier == Tier.BURST else (.51 if tier == Tier.HEAVY else .40),
	}

static func face(tier: int) -> Font:
	if tier == Tier.HEAVY:
		if _heavy_face == null:
			_heavy_face = FontVariation.new()
			_heavy_face.base_font = ThemeDB.fallback_font
			_heavy_face.variation_embolden = .55
		return _heavy_face
	if tier == Tier.BURST:
		if _burst_face == null:
			_burst_face = FontVariation.new()
			_burst_face.base_font = ThemeDB.fallback_font
			_burst_face.variation_embolden = .92
			_burst_face.variation_transform = Transform2D(Vector2.RIGHT,Vector2(-.14,1.0),Vector2.ZERO)
		return _burst_face
	return ThemeDB.fallback_font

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

## Local impact recoil, intentionally independent of global camera shake.
static func recoil_pixels(seconds: float, tier: int) -> float:
	if tier != Tier.BURST or seconds <= 0.0 or seconds >= JOLT_SECONDS:
		return 0.0
	var phase := seconds / JOLT_SECONDS
	return sin(phase * TAU * 1.8) * JOLT_PIXELS * (1.0-phase) ** 2

static func animate(label: Node, destination: Variant, tier: int, lifetime: float, recoil_axis: Variant) -> void:
	var tween := label.create_tween().set_pause_mode(Tween.TWEEN_PAUSE_STOP).set_parallel(true)
	if tier == Tier.BURST:
		var origin: Variant = label.get("position")
		tween.tween_method(_travel.bind(label,origin,destination,recoil_axis,tier,lifetime),0.0,1.0,lifetime)
	else:
		tween.tween_property(label,"position",destination,lifetime).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	var fade_duration := .21 if tier == Tier.BURST else .17
	tween.tween_property(label,"modulate:a",0.0,fade_duration).set_delay(lifetime-fade_duration)
	if tier != Tier.STATUS:
		var base_scale: Variant = label.get("scale")
		var pop_time := .15 if tier == Tier.BURST else (.12 if tier == Tier.HEAVY else .09)
		_punch(0.0,label,base_scale,tier)
		tween.tween_method(_punch.bind(label,base_scale,tier),0.0,1.0,pop_time)
	tween.chain().tween_callback(label.queue_free)

static func _travel(phase: float, label: Node, origin: Variant, destination: Variant,
		recoil_axis: Variant, tier: int, lifetime: float) -> void:
	var rise := 1.0 - (1.0-phase) ** 2
	label.set("position",origin.lerp(destination,rise) + recoil_axis * recoil_pixels(phase*lifetime,tier))

static func _punch(phase: float, label: Node, base_scale: Variant, tier: int) -> void:
	# The full glyph is already present when HP changes. Settle from the
	# impact instead of waiting for a small label to grow into view.
	var peak := 1.18 if tier == Tier.BURST else (1.13 if tier == Tier.HEAVY else 1.09)
	var kick := lerpf(peak,1.0,smoothstep(0.12,1.0,phase))
	label.set("scale",base_scale * kick)

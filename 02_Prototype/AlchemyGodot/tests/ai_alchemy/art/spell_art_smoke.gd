extends SceneTree
## Headless checks for the drawing data and the bounded event clock.
const ART := preload("res://scripts/ai_alchemy/art/spell_art.gd")
const FX := preload("res://scripts/ai_alchemy/art/spell_fx.gd")
const PREVIEW := preload("res://scripts/ai_alchemy/art/spell_preview.gd")
const P := preload("res://scripts/ai_alchemy/protocol.gd")
const SAMPLE := {"family":"tide", "shape":"ring", "motif":"shard", "palette":"pure",
	"trail":"helix", "seed":17, "radius":2.5, "status":"slow", "ticks":3, "duration":1.5}

class Dummy extends Node2D:
	var life_id := 1

class TestCamera extends Node:
	func screen_at(at: Vector2, height: float) -> Vector2:
		return at * Vector2(1.6, 0.8) + Vector2(92, 74 - height * 80)

class Field extends Node2D:
	var hd_view: Node

var _errors := PackedStringArray()
var _checks := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, message: String) -> void:
	_checks += 1
	if not ok and _errors.size() < 15:
		_errors.append(message)


func _run() -> void:
	_icons()
	_events()
	_previews()
	ART.clear_cache()
	if _errors.is_empty():
		print("AI_ART_SMOKE_PASS checks=", _checks)
	else:
		for error in _errors:
			push_error(error)
	quit(int(not _errors.is_empty()))


func _icons() -> void:
	ART.clear_cache()
	_check(ART.SHAPES == P.SHAPES.keys() and ART.FAMILIES == P.FAMILIES.keys(), "protocol drift")
	var sample := ART.Style.new(SAMPLE)
	var fingerprint := ART.raster(sample).get_data()
	var texture := ART.icon(SAMPLE)
	_check(ART.icon(SAMPLE) == texture and texture.get_size() == Vector2.ONE * 48, "cache reuse")
	_check(ART.halo().get_size() == Vector2.ONE * 64, "fixed glow")
	var keys := {}
	var pixels := {}
	var spec := SAMPLE.duplicate()
	var start := Time.get_ticks_usec()
	for family in ART.FAMILIES:
		spec.family = family
		for shape in ART.SHAPES:
			spec.shape = shape
			for motif in ART.MOTIFS:
				spec.motif = motif
				for palette in ART.PALETTES:
					spec.palette = palette
					for trail in ART.TRAILS:
						spec.trail = trail
						var style := ART.Style.new(spec)
						keys[style.key] = true
						var image := ART.raster(style)
						pixels[hash(image.get_data())] = true
						_check(image.get_size() == Vector2i(48, 48), "unexpected badge size")
						_check(ART.emblem(style).get_width() == 24, "unexpected emblem size")
	var count := ART.FAMILIES.size() * ART.SHAPES.size() * ART.MOTIFS.size() * ART.TRAILS.size() * ART.PALETTES.size()
	print("AI_ART_BADGES cases=", count, " keys=", keys.size(), " distinct=", pixels.size(),
			" elapsed_ms=", (Time.get_ticks_usec() - start) / 1000)
	_check(keys.size() == count and pixels.size() == count, "two visual combinations share a badge")
	for i in ART.LIMIT * 2:
		spec.seed = i
		ART.icon(spec)
	_check(ART._icons.size() == ART.LIMIT, "unbounded badge cache")
	_check(ART._emblems.size() == 72 and ART._plates.size() == 12, "unbounded die cache")
	_check(ART.raster(sample).get_data() == fingerprint, "badge changed on redraw")
	_check(ART.icon(SAMPLE) != texture and texture.get_width() == 48, "eviction invalidated a visible badge")
	var bad := {"family":"res://", "shape":[], "motif":{}, "palette":1, "seed":INF, "trail":null}
	_check(ART.Style.new(bad).key == 0, "untrusted resource choices escaped the fixed table")
	_check(ART.Style.new({"seed":1e30}).seed == 65535, "seed not bounded")
	_check(ART.raster(ART.Style.new({"seed":1})).get_data() != ART.raster(ART.Style.new({"seed":2})).get_data(),
			"seed did not affect the badge")
	ART.clear_cache()
	_check(ART._icons.is_empty() and ART._emblems.is_empty() and ART._plates.is_empty() and ART._glow == null,
			"cache clear left resources retained")


func _events() -> void:
	var fx := FX.new()
	root.add_child(fx)
	fx.setup(null)
	var p := Vector2(64, 128)
	var q := Vector2(208, 128)
	for event in FX.EVENTS:
		fx.emit_event(SAMPLE, event, p, q, 0.28, 76.0)
	_check(fx.active_count() == FX.EVENTS.size(), "valid event dropped")
	fx.advance(0.0)
	fx.advance(NAN)
	_check(fx._live[-1].time == 0.0, "pause advanced FX")
	fx.advance(0.29)
	_check(fx.active_count() == 0, "expired marks remained")
	fx.emit_event(SAMPLE, "res://unlisted", p, q, 1.0)
	fx.emit_event(SAMPLE, "zone", Vector2.INF, q, 1.0)
	fx.emit_event(SAMPLE, "zone", p, q, INF)
	fx.emit_event(SAMPLE, "zone", p, q, 1.0, NAN)
	fx.emit_event(SAMPLE, "zone", p, q, -1.0)
	_check(fx.active_count() == 0, "non-finite or invalid visual event accepted")
	fx.emit_event(SAMPLE, "ring", p, q, 1.0, 128.0)
	for i in 3:
		fx.advance(0.25)
		_check(is_equal_approx(fx._live[0].wave_radius(), (i + 1) * 32.0), "ring not advancing linearly")
	fx.clear()
	var travel := {"pos":p, "finished":false, "_pool_generation":1}
	fx.emit_event(SAMPLE, "flight", p, q, 3.0, 0.0, {"state":travel})
	for i in 22:
		travel.pos += Vector2(5, i % 2)
		fx.advance(0.01)
		_check(fx._live[0].target() == travel.pos and fx._live[0].path.size() <= 9, "flight drift")
	travel._pool_generation += 1
	fx.advance(0.1)
	_check(fx.active_count() == 0, "pooled projectile reused a trail")
	fx.emit_event(SAMPLE, "orbit", p, q, 2.0, 100.0, {"state":travel, "count":3})
	travel.pos = q
	_check(fx._live[0].target() == q, "moving orbit not centered on its owner")
	travel.finished = true
	fx.advance(0.1)
	_check(fx.active_count() == 0, "finished cast remained")
	var dummy := Dummy.new()
	root.add_child(dummy)
	fx.emit_event(SAMPLE, "status", p, q, 1.0, 0.0, {"actor":dummy})
	dummy.position = q
	_check(fx._live[0].target() == q, "status stopped following its target")
	dummy.life_id += 1
	fx.advance(0.1)
	_check(fx.active_count() == 0, "pooled enemy inherited a status")
	fx.emit_event(SAMPLE, "status", p, q, 1.0, 0.0, {"actor":dummy})
	dummy.free()
	fx.advance(0.1)
	_check(fx.active_count() == 0, "freed target retained")
	for i in 500:
		fx.emit_event(SAMPLE, "impact", p, q + Vector2(9 * i, 0), 1.0)
	_check(fx.active_count() == FX.MAX_CONTACTS, "impact cap failed")
	for i in 50:
		fx.emit_event(SAMPLE, "status", p, q, 1.0)
	for i in 10:
		fx.emit_event(SAMPLE, "zone", p, q, 1.0)
	_check(fx.active_count() == FX.PER_STEP and fx._live[-1].name == "zone", "contact noise masked geometry")
	for j in 10:
		fx.advance(0.016)
		for i in 500:
			fx.emit_event(SAMPLE, "orbit", p, q, 2e8, 1e8, {"count":1e9, "turns":1e9, "phase":INF})
	_check(fx.active_count() == FX.LIMIT and fx.get_child_count() == 0, "unbounded event list")
	_check(fx._live[-1].radius == FX.MAX_RADIUS and fx._live[-1].count == 6 and fx._live[-1].turns == 4.0,
			"geometry bounds failed")
	fx.advance(FX.MAX_TIME + 0.1)
	_check(fx.active_count() == 0, "burst not recycled")
	var field := Field.new()
	root.add_child(field)
	field.position = Vector2(26, 72)
	fx.setup(field)
	_check(fx.z_index < 0 and fx._project(p) == field.get_global_transform_with_canvas() * p, "2D projection")
	var projection := TestCamera.new()
	field.add_child(projection)
	fx._world = projection
	_check(fx._project(p, 0.25).is_equal_approx(projection.screen_at(p, 0.25)), "camera projection")
	fx._center = p
	_check(fx._on_floor(q).is_equal_approx(projection.screen_at(p + q, 0)), "world outline projection")
	fx.free()
	field.free()


func _previews() -> void:
	var widget := PREVIEW.new()
	root.add_child(widget)
	var spec := SAMPLE.duplicate()
	var peak := 0
	for shape in ART.SHAPES:
		spec.shape = shape
		for effect in P.EFFECTS:
			spec.status = effect
			for finish in P.FINISH:
				spec.finish = finish
				spec.ticks = 6
				spec.heal = 4.0
				spec.duration = 2.4
				widget.size = Vector2(294, 112)
				widget.set_spell(spec)
				_check(widget.is_processing() and widget._fx.active_count() == 1, "missing cast cue")
				for frame in 55:
					widget._advance(0.1)
					peak = maxi(peak, widget._fx.active_count())
				_check(widget._fx.active_count() == 0 and widget._next == widget._cues.size(),
						"preview failed to drain")
				_check(widget.get_child_count() == 1 and widget._fx.get_child_count() == 0, "preview leaked nodes")
	widget.set_spell({"shape":"invalid"})
	_check(not widget.is_processing() and widget._fx.active_count() == 0, "invalid preview remained active")
	print("AI_ART_PREVIEWS cases=", ART.SHAPES.size() * P.EFFECTS.size() * P.FINISH.size(),
			" peak=", peak, " hard_limit=", FX.LIMIT)
	widget.free()

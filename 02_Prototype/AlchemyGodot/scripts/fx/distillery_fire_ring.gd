extends RefCounted
## PixelFX fire-ring, spirit-flame, fireball and beam from motions.png.
## The cast owns the radius, height and clock, including rune-modified casts.

const QUALITY := preload("res://scripts/settings/quality_profile.gd")
const BATCH := &"_fire_ribbon"
const WHEEL := 2
const METEOR := 8
const BREAK := 12
const PRESS := 17
const FUSE := 18


static func compose(p, form: String) -> bool:
	match p.number:
		WHEEL:
			# The initial projectile still has the unscaled spell radius.
			if form == "ball" and p.age == 0.0: return true
			if form != "ring": return false
		METEOR:
			if form != "ball": return false
			if p.age == 0.0: return true
		BREAK, PRESS:
			if form != "ring": return false
		FUSE:
			if form != "fuse_ring" and form != "fuse_blast": return false
		_:
			return false
	if not p.host.has_meta(BATCH):
		p.host.set_meta(BATCH, Ribbon.new(p))
	var ring: Ribbon = p.host.get_meta(BATCH)
	ring.draw(p, form == "fuse_blast")
	if p.number == WHEEL and p.state.has("rebound_at"):
		var spark := clampf((p.age-p.state.rebound_at)/.18,0.,1.)
		if spark<1.0:
			p.stamp(27,p.state.rebound_point,14,24+spark*32,0,1,1.-spark)
			p.stamp(46,p.state.rebound_point,12,44,0,1,1.-spark)
	if p.number == METEOR:
		_meteor(p)
	elif p.number == FUSE:
		preload("res://scripts/fx/distillery_fire.gd").break_flask(p)
	return true


static func _meteor(p) -> void:
	var t: float = p.phase
	var spot: Vector2 = p.position
	p.stamp(46, spot, 1.0, (26.0 + 22.0 * t)*p.body_scale, 0.0, 1.0, 1.0 - t * t)
	# No suspended fireball during the ground cue. At contact the existing
	# distill_hit event takes over, without a second explosion here.
	if p.state.get("dim", false): return
	var fall := clampf(1.0 - float(p.height) / 160.0, 0.0, 1.0)
	var wide := clampf(float(p.radius) * 1.52, 68.0*p.body_scale, 106.0*p.body_scale)
	var stretch := 1.0 + 0.64 * sin(PI * fall)
	var at: Vector3 = p.at(spot, p.height + wide * 0.11)
	p.quad(0, at, p.down * wide * stretch, -p.right * wide)


# One pooled surface for the entire ring. Use local pixels, even on distant
# streamed chunks. The 2D preview projects the same triangles onto its canvas.
class Ribbon:
	const UV_SCALE := Vector2(1.0 / 768.0, 1.0 / 3072.0)
	const STRIP := Rect2(17, 22, 21, 20)
	const TONGUE := Rect2(3, 8, 58, 56)
	const SPARK := Rect2(1, 18, 44, 27)
	var geometry := ImmediateMesh.new()
	var view
	var world: bool
	var feet := PackedVector3Array()
	var normals := PackedVector3Array()
	var vertices := 0

	func _init(p) -> void:
		world = p.world
		if world:
			view = MeshInstance3D.new()
			view.scale = Vector3.ONE * 0.01
			view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			view.material_override = p.HD_ATLAS.sheet(p.SHEET, Vector2i(p.FRAMES, p.ROWS), 0, 2)
		else:
			view = MeshInstance2D.new()
			view.texture = p.SHEET
			view.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
			view.z_index = 2
		view.mesh = geometry
		view.name = "FireRibbon"
		p.host.add_child(view)
		# recycle() hides the paint host. Its next occupant may be a hit or
		# another skill that never calls this composer.
		p.host.visibility_changed.connect(view.hide)
		feet.resize(24)
		normals.resize(24)

	func draw(p, blast: bool) -> void:
		var number: int = p.number
		var t: float = p.phase
		var age: float = p.age
		var r: float = p.radius
		var fade: float = p.alpha
		var rise := 28.0
		var lean := 0.0
		var spin := 0.0
		match number:
			WHEEL:
				# The moving hit band spans 0.65 r to r. Keep the hub clear.
				r *= 0.84*p.body_scale
				spin = age * 5.8
				rise = (22.0 + 4.0 * sin(age * 14.0))*p.body_scale
				fade *= 1.0 - smoothstep(0.84, 0.94, t)
			METEOR:
				r *= 1.23 - 0.34 * smoothstep(0.0, 0.78, t)
				spin = -t * 1.9
				rise = 5.0 + 10.0 * t
				lean = -0.44
			BREAK:
				# The explosion cannot hit inside 27% of the cast extent.
				r = maxf(r, 0.27 * float(p.state.get("extent", r)))
				rise = (18.0 + 17.0 * sin(PI * t)) * smoothstep(0.0, 0.22, t)
				lean = 0.48
				fade *= 1.0 - smoothstep(0.84, 1.0, t)
			PRESS:
				rise = minf(27.0 + 15.0 * t, r * 1.15)
				lean = -0.40
				spin = -age * 2.3
				fade *= 1.0 - smoothstep(0.91, 1.0, t)

		var center: Vector2 = p.position
		var right: Vector3 = p.right
		var near := Vector3(-right.z, 0, right.x)
		var count := 24 if float(QUALITY.current().decorative_density) >= 0.5 else 16
		var elevated: bool = world and p.ground_height.is_valid()
		var half_width := minf(r * 0.39, (7.0 if number == METEOR else 14.0)*p.body_scale)
		var frame: int = p.frame
		if world:
			view.position = Vector3(center.x, 0, center.y) * 0.01
		else:
			view.position = center
		geometry.clear_surfaces()
		vertices = 0
		for i in count:
			var angle := TAU * i / count
			var arm := right * sin(angle) - near * cos(angle)
			normals[i] = arm
			var foot := arm * r
			if elevated:
				foot.y = float(p.ground_height.call(center + Vector2(foot.x, foot.z)))
			feet[i] = foot + Vector3.UP * 1.8

		if number == FUSE:
			_fuse(p, count, blast)
			if vertices > 0: geometry.surface_end()
			view.visible = vertices > 0
			return

		# First a copper contact and a thinner hot lip. Each strip follows
		# the terrain between adjacent roots, never bridging a cliff.
		for i in count:
			var j := (i + 1) % count
			var a := feet[i]
			var b := feet[j]
			if absf(a.y - b.y) > 30.0: continue
			var x := normals[i] * half_width
			var y := normals[j] * half_width
			var heat := 0.5 + 0.5 * cos(TAU * (i + 0.5) / count * 4.0 - spin * 4.0)
			_quad(a-x, b-y, a+x, b+y, 20, frame, STRIP, Color(0.88, 0.13, 0.035, 0.82 * fade))
			var lift := Vector3.UP * (3.5 if number == WHEEL else 0.8)
			var edge := 0.33 + 0.18 * heat
			_quad(a+lift-x*edge, b+lift-y*edge, a+lift+x*edge, b+lift+y*edge,
					20, frame, STRIP, Color(1, 0.73 + 0.26 * heat, 0.34 + 0.46 * heat, fade))

		# Draw far to near. The back crest of PixelFX's original fire-ring
		# is unrolled vertically so its baked perspective isn't applied twice.
		for k in count:
			var i := (k >> 1) if k % 2 == 0 else count - 1 - (k >> 1)
			var j := (i + 1) % count
			var a := feet[i]
			var b := feet[j]
			if absf(a.y - b.y) > 30.0: continue
			var arm := (normals[i] + normals[j]).normalized()
			var tangent := Vector3(-arm.z, 0, arm.x)
			var front := arm.dot(near)
			var angle := TAU * (i + 0.5) / count
			var crest := 0.5 + 0.5 * cos((angle - spin) * (3 if number == WHEEL else 4))
			var flicker := 0.89 + 0.11 * sin(i * 17.0 + age * 23.0)
			var h := rise * (0.63 + 0.50 * crest) * flicker * (1.0 - 0.23 * front)
			var wind := arm * lean + tangent * (0.23 * cos(i * 4 + age * 10.0))
			if number == WHEEL: wind = tangent * (-0.70 + 0.19 * cos(i * 4 + age * 7.0))
			var peak := (Vector3.UP + wind) * h
			var root := (a + b) * 0.5
			var crop := Rect2(19 + (i % 2) * 13, 7, 13, 16)
			var taper := (b - a).limit_length(5.0) * 0.4
			_quad(a+peak+taper, b+peak-taper, a, b, 12, (frame + i * 5) % 8, crop,
					Color(1, 0.84, 0.68, 0.90 * fade))
			# Three running sunspots on the wheel. Four inward sparks
			# distinguish the meteor's focus from a damaging shock wave.
			if (number == METEOR or number == WHEEL) and crest > 0.81:
				var aim := tangent if number == WHEEL else -arm
				var across := (arm if number == WHEEL else tangent) * 6.0
				var hot := root + Vector3.UP * (5.0 if number == WHEEL else 1.0)
				var start := hot - aim * 9.0
				var end := hot + aim * 6.0
				_quad(start-across, end-across, start+across, end+across, 0, frame+i, SPARK,
						Color(1, 1, 0.84, fade * (crest - 0.81) / 0.19))
			if number == METEOR or i % 2 != 0: continue
			var w := right * minf(r * 0.50, 19.0 + 14.0 * crest)
			var tip := root + peak * 1.31
			_quad(tip-w*0.66, tip+w*0.66, root-w, root+w, 25, frame + i * 5, TONGUE,
					Color(1, 0.86 + 0.14 * crest, 0.73, fade))
			if count < 24: continue
			var life := fposmod(age * 2.9 + i * 0.381, 1.0)
			var ember := root + peak * (0.6 + life) + tangent * (5.0 * sin(i + life * PI))
			var tail: Vector3 = (wind - p.down) * (2.0 + 4.0 * life)
			var side := right * (2.6 - life)
			_quad(ember-tail-side, ember+tail-side, ember-tail+side, ember+tail+side,
					0, frame + i, SPARK, Color(1, 0.86, 0.48, fade * sin(life * PI)))
		if vertices > 0: geometry.surface_end()
		view.visible = vertices > 0

	# The whole disk can detonate throughout the countdown. Keep a fixed
	# scorched rim and burn away only the gold cord, clockwise from the back.
	func _fuse(p, count: int, blast: bool) -> void:
		var t: float = p.phase
		var frame: int = p.frame
		var right: Vector3 = p.right
		var down: Vector3 = p.down
		var fade: float = p.alpha * (1.0 - t if blast else smoothstep(0.0, 0.09, p.age))
		if fade <= 0.01: return
		var width := minf(float(p.radius) * 0.21, 14.0*p.body_scale)
		var head := t * count
		for i in count:
			var j := (i + 1) % count
			var a := feet[i]
			var b := feet[j]
			if absf(a.y - b.y) > 30.0: continue
			var x := normals[i] * width
			var y := normals[j] * width
			var arm := (normals[i] + normals[j]).normalized()
			var tangent := Vector3(-arm.z, 0, arm.x)
			var root := (a + b) * 0.5
			var flicker := 0.80 + 0.20 * sin(i * 17.0 + float(p.age) * 25.0)
			if blast:
				# A hit can cut the fuse at any length. Let the remaining
				# rim break into embers while distill_hit owns the explosion.
				var scatter := (arm * 14.0 + Vector3.UP * (10.0 + 14.0 * flicker)) * t
				var span := right * (21.0 - 14.0 * t)
				var foot := root + scatter
				var top := foot + (arm * 0.45 - down) * 34.0 * flicker
				_quad(top-span, top+span, foot-span, foot+span, 25, frame+i, TONGUE,
						Color(1, 0.92, 0.65, fade))
				continue

			_quad(a-x, b-y, a+x, b+y, 20, frame, STRIP, Color(0.40, 0.055, 0.025, fade))
			var burnt := clampf(head - i, 0.0, 1.0)
			if burnt < 1.0:
				# Clip the first live segment at the moving spark. Small
				# diagonal glints pick out the twists in the unburnt cord.
				var start := a.lerp(b, burnt)
				var across := x.lerp(y, burnt) * 0.62
				_quad(start-across, b-y*0.62, start+across, b+y*0.62, 20, frame, STRIP,
						Color(1, 0.68, 0.24, fade))
				if burnt < 0.5:
					var glint := (b - a) * 0.09
					var twist := arm * 4.1 + glint
					_quad(root-twist-glint, root-twist+glint, root+twist-glint, root+twist+glint,
							20, 0, Rect2(31, 31, 2, 2), Color(1, 1, 0.88, fade))
			else:
				var heat := 1.0 - smoothstep(0.0, 0.20, (head - i - 1.0) / count)
				var bend := right * tangent.dot(right) * 0.55
				var tip := root - (down + bend) * (12.0 + 32.0 * heat) * flicker
				var side := right * (14.0 + 12.0 * heat)
				_quad(tip-side, tip+side, root-side, root+side, 25, frame+i*5, TONGUE,
						Color(1, 0.42 + 0.58 * heat, 0.25 + 0.64 * heat, fade))

		if blast: return
		var k := mini(floori(head), count - 1)
		var next := (k + 1) % count
		if absf(feet[k].y - feet[next].y) > 30.0: return
		var spark := feet[k].lerp(feet[next], head - k) + Vector3.UP * 6.0
		var w := right * 31.0
		var h := down * 31.0
		_quad(spark-w-h, spark+w-h, spark-w+h, spark+w+h, 46, frame, Rect2(0, 0, 64, 64),
				Color(1, 1, 0.85, fade))
		var trail := (normals[k] - normals[next]).normalized()
		var plume := spark - down * 42.0 + trail * 17.0
		var base := right * 26.0
		_quad(plume-base, plume+base, spark-base, spark+base, 25, frame, TONGUE,
				Color(1, 0.94, 0.78, fade))
		for i in 5:
			var life := fposmod(float(p.age) * 7.5 + i * 0.39, 1.0)
			var axis := trail * (34.0 + i * 5.0) - down * (56.0 - i * 10.0)
			var at := spark + axis * life
			var tail := axis * 0.16
			var side := right * (4.4 - life * 2.0)
			_quad(at+tail-side, at-tail-side, at+tail+side, at-tail+side, 0, frame+i,
					SPARK, Color(1, 0.96, 0.65, fade * (1.0 - life)))

	func _quad(a: Vector3, b: Vector3, c: Vector3, d: Vector3, row: int, frame: int,
			rect: Rect2, dye: Color) -> void:
		if vertices == 0: geometry.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
		var uv := (Vector2(frame % 12, row) * 64.0 + rect.position) * UV_SCALE
		var span := rect.size * UV_SCALE
		var u := uv + Vector2(span.x, 0)
		var v := uv + Vector2(0, span.y)
		geometry.surface_set_color(dye)
		_vertex(a, uv)
		_vertex(b, u)
		_vertex(c, v)
		_vertex(c, v)
		_vertex(b, u)
		_vertex(d, uv + span)
		vertices += 6

	func _vertex(at: Vector3, uv: Vector2) -> void:
		geometry.surface_set_uv(uv)
		if world:
			geometry.surface_add_vertex(at)
		else:
			geometry.surface_add_vertex_2d(Vector2(at.x, at.z - at.y))

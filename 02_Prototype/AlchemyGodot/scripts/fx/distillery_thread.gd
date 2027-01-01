extends RefCounted
## Projected filament and endpoint sparks. PixelFX art and MIT notices:
## art/vfx/distillery/NOTICE.md. Both views use the same spring and knot phase.
const SPATIAL := preload("res://shaders/distillery_thread.gdshader")
const FLAT := preload("res://shaders/distillery_thread_canvas.gdshader")
const PLANE := preload("res://art/vfx/family/crystal/stone_fault.png")

static func _ribbon(p, start: Vector2, end: Vector2, bow: float, kick: float,
		phase: float, wing: int, style: Vector4, opacity := 1.0) -> void:
	var a: Vector3 = p.at(start,4.0 if p.number==175 else 28.0)
	var b: Vector3 = p.at(end,23.0)
	var x := b-a
	var projected := Vector2(x.dot(p.right),x.dot(p.down) if p.world else x.z-x.y)
	var span := projected.length()
	if span<.25 or opacity<=.01: return
	var normal: Vector3 = (p.down*projected.x-p.right*projected.y)/span
	var slot: int = p.cursor
	p.quad(0,a+x*.5,x*(64.0/PLANE.get_width()),normal*(96.*64./PLANE.get_height()),opacity,0,Color.WHITE,PLANE)
	if slot==p.cursor: return
	var sprite = p.sprites[slot]
	var mat: ShaderMaterial = sprite.get_meta(&"ether_silk") if sprite.has_meta(&"ether_silk") else null
	if not mat:
		mat = ShaderMaterial.new()
		mat.shader = SPATIAL if p.world else FLAT
		sprite.set_meta(&"ether_silk",mat)
	if p.world:
		mat.render_priority = mini(3+slot,31)
		if sprite.material_override!=mat: sprite.material_override = mat
	elif sprite.material!=mat:
		sprite.material = mat
	var heft := clampf(sqrt(float(p.state.get("power",1.0))),1.,1.68)
	if p.number==180 and p.state.get("heavy",false):
		var pulse := clampf(kick/6.5,0.,1.)
		heft += (float(p.state.get("sweep_scale",1.0))-1.)*pulse*10./1.32
	var sag := clampf(projected.x*.09,-16.,16.)*(1.0-style.y)
	if p.number==176: sag*=1.55
	# A detached ribbon reads its own snapshot, including the last beat.
	mat.set_shader_parameter(&"body_scale",float(p.state.get("body_scale",1.0)))
	mat.set_shader_parameter(&"timeline",Vector4(span,heft,p.age,opacity*p.alpha))
	mat.set_shader_parameter(&"motion",Vector4(clampf(sag+bow,-24,24),kick,phase,wing))
	mat.set_shader_parameter(&"style",style)

static func compose(p) -> void:
	var s: Dictionary = p.state
	if not s.has("links") or s.links.is_empty(): return
	var n: int = p.number
	var t: float = p.age
	var pulse := maxf(0,1.-(t-float(s.beat_at))/.18)
	var kick := pulse*(6.5 if s.heavy else 2.4)
	var travel := clampf((t-float(s.beat_at))/.305,0.,1.)
	if n==177: travel = 1.0-absf(1.0-fposmod(s.trip,2.0))
	var style := Vector4(n-171,s.tension,s.trip,-1.)
	var bright := Color("ffb243") if n==176 and s.tension>.76 else Color("ffd0ff")
	var anchor: Vector2 = s.links[0].a
	var scale: float = p.body_scale
	if n==175: p.floor_stamp(19,anchor,19*scale,.86)
	var launch := 1.0-smoothstep(.0,.22,t)
	if launch>0:
		p.stamp(27,anchor,25,(56-t*83)*scale,.5,.47,launch,0,bright)
		p.stamp(46,anchor,25,41*scale,0,1,launch,1-p.frame,bright)
	for link in s.links:
		_ribbon(p,anchor,link.b,link.bend,kick,travel,link.wing,style)
		var glow := (24.0+20.0*pulse+12.0*style.y)*scale
		if n==180 and s.heavy: glow *= lerpf(1.,float(s.get("sweep_scale",1.0)),pulse)
		p.stamp(46,link.b,23,glow,0,1,.64+.36*pulse,1-p.frame,bright)
		if n==176 and style.y>.68:
			p.stamp(27,link.b,23,glow*1.38,.17,.3,smoothstep(.68,.88,style.y),0,bright)

static func impact(p, size: float) -> void:
	var u: float = p.phase
	if p.state.get("thread_snap",false):
		var s: Dictionary = p.state
		var style := Vector4(p.number-171,1.0 if s.charged else .0,0,u)
		var fade := 1.0-smoothstep(.55,1.,u)
		_ribbon(p,s.start,s.end,s.bend,32.0 if s.charged else 17.,.5,s.wing,style,fade)
		if s.charged:
			var split: Vector2 = s.start.lerp(s.end,.50)
			var scale := float(s.get("body_scale",1.0))
			if u<.46: p.stamp(27,split,26,68*scale,.84,.67,1.-u/.46,0,Color("ffa9e5"))
			else:
				p.stamp(11,s.end,23,84*scale,.3,1,fade,3-p.frame)
				p.stamp(27,s.end,23,97*scale,-.25,.34,fade,0,Color("ffa9e5"))
		return
	var at: Vector2 = p.position
	var span := size*(.97+.21*sin(PI*u))
	var tilt := fposmod(at.x*.09+at.y*.03,1.25)-.625
	var fade := 1.0-smoothstep(.38,1.,u)
	p.stamp(7,at,23,span,tilt,.92,fade)
	if u<.54:
		p.stamp(27,at,23,span*1.21,tilt,.29,1.-u/.54,0,Color("ffe2ff"))
		p.stamp(46,at,23,span*.78,-tilt,1,1.-u/.54,1-p.frame)

extends RefCounted
## Rune events share the same PixelFX quads in the HD world and in the canvas arena.
const ID := "quality_rune_fx"
const PATH_SKILLS := preload("res://scripts/skills/quality_skill_catalog.gd")
const FLASH_SETTINGS := preload("res://scripts/settings/graphics.gd")
const MOTIONS := preload("res://art/vfx/distillery/motions.png")
const EMBER := preload("res://art/vfx/distillery/ember.png")
const EMBER_GRID := Vector2i(12,8)
const FAMILY_ROWS := {"star":0,"tide":1,"crystal":2,"aether":3}
const MOTION_GRID := Vector2i(12,48)
const FLOW_RING := preload("res://art/vfx/family_traits/guard_ring.png")

static func render(p, delta: float) -> bool:
	var state: Dictionary = p.state
	if state.get("finished", false):
		return false
	p.time += delta
	var age := float(p.time)
	var duration := float(state.get("duration", 0.4))
	# The slow field's gameplay ticket closes on expiry, removal or replacement.
	if p.event_name != "slowfield" and duration > 0.0 and age >= duration:
		return false
	# A paid transfer finishes at the last visible position if its recipient disappears.
	var transfer: bool = p.event_name in ["link_hit", "overflow"]
	if state.has("source_body"):
		if is_instance_valid(state.source_body) and not state.source_body.is_queued_for_deletion() and state.source_body.visible:
			p.source = state.source_body.position
		elif not transfer:
			return false
	if state.has("target_body"):
		if is_instance_valid(state.target_body) and not state.target_body.is_queued_for_deletion() and state.target_body.visible:
			p.aim = state.target_body.position
		elif not transfer:
			return false
	var from: Vector2 = p.source
	var to: Vector2 = p.aim
	var progress := clampf(age / maxf(duration, 0.001), 0.0, 1.0)
	var fade := 1.0 - smoothstep(0.58, 1.0, progress)
	var shimmer := 0.4 + 0.13 * sin(age * 7.0)
	if String(p.event_name).begins_with("path_"):
		_path_effect(p,from,to,progress,fade,shimmer)
		return true
	match String(p.event_name):
		"fusion_beam", "fusion_chain":
			_fusion_stream(p, from, to, progress)
		"fusion_burst", "fusion_wave":
			_fusion_splash(p, to, progress)
		"fusion_crystal":
			var collapse := smoothstep(0.12,0.74,progress)
			var tint: Color = state.tint.lightened(0.35)
			tint.a = fade
			p.ground("stone_fault",progress,to,1,Vector2(66,0),Vector2(0,36),tint)
			for i in 3:
				var axis := Vector2.from_angle(float(i)*TAU/3.0 + 0.35)
				var at := to + axis * (5.0+12.0*collapse)
				p.billboard("crystal_prism",progress,at,9 + 16*sin(PI*collapse),18,30*(1.0-0.6*collapse),tint,axis.x*collapse)
		"fusion_aether":
			var tint: Color = state.tint.lightened(0.35)
			tint.a = fade
			p.ground("aether_dose",progress,to,1,Vector2(53,0),Vector2(0,31),tint)
			p.billboard("aether_knot",progress,to,14,32,40,tint)
			var point := to.lerp(from,smoothstep(0.12,1.0,progress))
			p.billboard("distill_dew",progress,point,12+sin(PI*progress)*18,14,14,tint)
		"link":
			# Both anchors sit at torso height so moving the camera or the enemies preserves contact.
			_strand(p, "aether_filament", from, to, 17, 10, shimmer, Color(0.42, 0.20, 0.56, 0.88))
			_strand(p, "aether_filament", from, to, 17.2, 5, shimmer, Color(0.98, 0.83, 1.0, 0.93))
			for anchor: Vector2 in [from, to]:
				p.billboard("crystal_prism", shimmer, anchor, 17, 13, 13, Color(1.0, 0.74, 0.99))
		"link_hit":
			_link_pulse(p, from, to, progress)
		"film":
			p.billboard("roller_glass", shimmer, from, 30, 66, 82, Color(0.82, 1.0, 0.96, 0.52))
		"film_hit":
			_membrane_rebound(p, from, state.get("direction", Vector2.ZERO), progress)
		"slowfield":
			_slow_current(p, from, float(state.get("radius", 128.0)), age)
		"overflow":
			_overflow_arc(p, from, to, progress)
		"decoy":
			var rise := smoothstep(0.0, 0.12, age)
			var lift := 9.0 + 10.0 * rise + 2.0 * sin(6.5 * age)
			p.billboard("wax_effigy", shimmer, from, lift, 49 - 7 * rise, 29 + 21 * rise, Color(0.91, 0.78, 1.0, 0.83 * fade))
			if age < 0.20:
				p.ground("wax_seal", 0.36, from, 2, Vector2.RIGHT * 29, Vector2.DOWN * 16,
						Color(0.8, 0.70, 0.97, 1.0 - age / 0.20))
		"rune_crack":
			var pulse := 0.84 + 0.15 * cos(5.2 * age)
			p.billboard("crystal_prism", shimmer, to, 36 + 2 * pulse, 16, 22, Color(0.71, 0.95, 1.0, pulse * fade))
			p.ground("stone_fault", 0.46, to, 1, Vector2.RIGHT * 32, Vector2.DOWN * 17, Color(0.63, 0.95, 1.0, 0.76 * fade))
		"rune_trace":
			var width := 2.0 * float(state.radius)
			var tint := Color("#a7eacf") if PATH_SKILLS.base_id(state.host) == "sk_renewal_flask" else Color("#92d7e5")
			tint.a = (1.0 - progress) * 0.27
			p.ground("wax_seal", 0.4 + 0.28 * progress, from, 1, Vector2.RIGHT * width, Vector2.DOWN * width, tint)
		"shatter", "spread", "retort", "rune_pull":
			var pulling: bool = p.event_name == "rune_pull"
			var crack: bool = p.event_name == "shatter"
			var tint := Color("#b2f2fa")
			if p.event_name == "retort":
				tint = Color("#fbd899") if PATH_SKILLS.base_id(state.host) == "sk_mica_armor" else Color("#b6fac5")
			elif p.event_name == "spread":
				tint = Color("#d2acf3")
			tint.a = fade
			var tip := from.lerp(to, smoothstep(0.0, 0.64, progress))
			var tail := from.lerp(to, smoothstep(0.17, 0.98, progress))
			var height := 3.0 if pulling else 14.0
			_strand(p, "crystal_ray" if crack else "aether_filament", tail, tip, height, 9.0, 0.25 + progress * 0.48, tint)
			if crack:
				p.billboard("crystal_prism", shimmer, tip, height + 10.0 * sin(PI * progress), 13, 19, tint, progress * PI)
			if progress > 0.34 and not pulling:
				p.billboard("star_spark", (progress - 0.34) * 1.5, to, height, 32, 29, tint)
		"pin":
			var drive := 1.0 - smoothstep(0.0, 0.10, age)
			p.ground("stone_fault", 0.48, to, 1.0, Vector2(33, 0), Vector2(0, 21), Color(0.73, 0.85, 1.0, fade))
			p.billboard("crystal_jaws", shimmer, to, 5 + 16 * drive, 32 + 5 * drive, 17 + 12 * drive, Color(0.91, 0.95, 1.0, fade))
			if age < 0.22:
				p.billboard("crystal_settling_grit", age / 0.22, to, 4, 35, 15)
		"store", "store_heal":
			_stored_heal(p, from, progress, p.event_name == "store_heal")
		"trap":
			p.ground("wax_seal", shimmer, from, 2.0, Vector2(38, 5), Vector2(-6, 29), Color(1.0, 0.82, 0.55, 0.94))
			p.billboard("roller_garnet", shimmer, from, 7, 16, 15, Color(1.0, 0.97, 0.78))
		"trap_fire":
			# Pull the seal inward, then throw a few flecks upward to reveal the host's cast.
			var pinch := smoothstep(0.0, 0.49, progress)
			p.ground("wax_seal", 0.30 + progress * 0.46, from, 2.0, Vector2.RIGHT * (38 - 24 * pinch),
					Vector2.DOWN * (29 - 17 * pinch), Color(1.0, 0.82, 0.55, fade))
			p.billboard("star_spark", 0.12 + 0.7 * progress, from, 6 + 15 * pinch, 24 + 9 * pinch, 18 + 10 * pinch,
					Color(1.0, 0.95, 0.75, 1.0 - smoothstep(0.34, 0.82, progress)))
		"reserve_hit":
			var drop := smoothstep(0.0, 0.26, progress)
			if progress < 0.30:
				p.billboard("distill_dew", 0.41, to, 31 - 17 * drop, 16 - 2 * drop, 15 + 7 * drop,
						Color(0.97, 1, 0.76))
			var splash := clampf(inverse_lerp(0.21, 1.0, progress), 0.0, 1.0)
			if splash > 0.0:
				p.billboard("water_crown", 0.11 + 0.71 * splash, to, 13, 39 + 6 * splash, 24, Color(0.87, 1, 0.66, fade))
		_:
			return false
	return true

static func _fusion_stream(p, from: Vector2, to: Vector2, progress: float) -> void:
	var tint: Color = p.state.tint
	var t := progress
	if p.event_name == "fusion_chain":
		# Stagger the flashes so a three-hop discharge reads in travel order.
		var delay := 0.06 * int(p.state.hop)
		if p.time < delay:
			return
		t = clampf((float(p.time) - delay) / 0.38, 0.0, 1.0)
		var tip := from.lerp(to, smoothstep(0.0, 0.34, t))
		var tail := from.lerp(to, smoothstep(0.23, 0.88, t))
		_strand(p, "aether_filament", tail, tip, 16, 13, 0.25 + 0.5 * t, tint.lightened(0.42))
		p.billboard("aether_knot", 0.2 + 0.65 * t, tip, 16, 24, 21, tint.lightened(0.32))
		return
	# The two bands run once along the actual wall-clipped attack corridor.
	var tip := from.lerp(to, smoothstep(0.0, 0.18, t))
	var after := 1.0 - smoothstep(0.22, 1.0, t)
	var width := 2.0 * float(p.state.radius)
	tint.a *= after
	_strand(p, "crystal_ray", from, tip, 13, width * (0.5 + 0.5 * after), 0.22 + 0.53 * t, tint)
	_strand(p, "star_trace", from, tip, 15, width * after * 0.33, 0.42 + 0.25 * t, tint.lightened(0.75))

static func _fusion_splash(p, center: Vector2, t: float) -> void:
	var tint: Color = p.state.tint
	var radius := float(p.state.radius)
	var wave: bool = p.event_name == "fusion_wave"
	var spread := 1.0 - pow(1.0 - t, 3.0)
	tint.a *= 1.0 - smoothstep(0.48, 1.0, t)
	if not wave:
		p.billboard("star_impact", 0.16 + t * 0.74, center, 14 + 13 * spread, 66, 54, tint.lightened(0.42))
	for i in 8:
		var direction := Vector2.from_angle(float(i) * TAU / 8)
		var crest := center + direction * (radius * (0.18 + 0.80 * spread))
		if wave:
			p.ground("water_crown", 0.18 + 0.68 * t, crest, 8, direction.orthogonal() * (radius * 0.62),
					direction * (radius * 0.25), tint.lightened(0.45))
		else:
			p.ground("star_trace", 0.23 + 0.60 * t, crest, 7 + 5 * sin(PI * t), direction * (radius * 0.4),
					direction.orthogonal() * 12.0, tint)


# PixelFX fragments follow the gameplay head. No duplicate tween to drift past a wall.
static func _path_effect(p, a: Vector2, b: Vector2, t: float, fade: float, pulse: float) -> void:
	var s: Dictionary = p.state
	var family := PATH_SKILLS.family(s.host)
	match String(p.event_name):
		"path_flight":
			_shot(p,a)
		"path_impact":
			_shot_contact(p,b,t)
		"path_mark":
			var color: Color = PATH_SKILLS.COLORS.get(family,Color("#d6a3fc"))
			var head := String({"star":"star_spark","tide":"distill_dew","crystal":"crystal_prism"}.get(family,"aether_knot"))
			p.billboard(head,pulse,b,26 + 2.0*sin(t * TAU),16,16,Color(color.lightened(.25),fade))
		"path_burst":
			_blast(p,b,family,t)
		"path_orbit":
			_orbit(p,family)

# Bind the same visual body to follow-up shots, orbit and impact.
static func _shot_sprite(p,attribute: String,key: String,phase: float,at: Vector2,
		height: float,size: Vector2,angle: float,ink: Color) -> void:
	var tex: Texture2D = p.PALETTE.texture_for(p._sheet(key),attribute)
	_shot_frame(p,tex,p._region(tex,phase),at,height,size,angle,ink,Vector2i(p.GRID))

static func _shot_frame(p,tex: Texture2D,region: Rect2,at: Vector2,height: float,
		size: Vector2,angle: float,ink: Color,grid: Vector2i) -> void:
	var right: Vector3 = p._axis()
	var down: Vector3 = p._down()
	var axis := Vector2.from_angle(angle)
	p._textured_quad(tex,region,p._point(at,height),(right*axis.x+down*axis.y)*size.x,
		(down*axis.x-right*axis.y)*size.y,ink,grid)

static func _shot(p,origin: Vector2) -> void:
	var s: Dictionary = p.state
	var at: Vector2 = s.pos
	var dir: Vector2 = s.dir
	if dir.is_zero_approx():
		return
	var rapid: bool = s.rune=="rapid"
	var fan: bool = s.rune=="volley"
	var travelled := at.distance_to(origin)
	var remaining := float(s.get("length_left",at.distance_to(p.aim)))
	var progress := travelled/maxf(travelled+remaining,1.0)
	var index := int(s.get("phase_index",0))
	var phase := fposmod(float(p.time)*2.45+.16*absf(index),1.0)
	# Leaving the hand as one tight fan avoids a white blob when firing six
	# shots at once. A missed fan contracts only at the genuine end of travel.
	var out := smoothstep(0,42,travelled) if rapid or fan else 1.0
	var end := smoothstep(0,48,remaining) if fan and not s.get("targeted",false) else 1.0
	var size := lerpf(.66,1.0,out) * lerpf(.42,1.0,end) * (.83 if fan else 1.0)
	var opacity := lerpf(.13 if fan else .4,1.0,out) * end * (.92 if fan else 1.0)
	var crowded := bool(s.get("crowded",false))
	# Keep every live projectile. In overlapping fans trim the glow and
	# omit optional trails before reducing the contrast of the centre shot.
	var dense_wing := crowded and fan
	if dense_wing:
		size *= .90
		opacity *= .82
	var ink := Color(1,1,1,opacity)
	var tail := Color(1,1,1,opacity*(.54 if crowded else 1.0))
	var tail_width := .68 if crowded else 1.0
	var height := 22.0
	# Alternating rise gives the repeated shots a cadence without letting
	# their projected landing point stray from the moving victim.
	if rapid and s.host != "sk_fireball_v6":
		height += sin(PI*progress)*(12.0 if index%2==1 else 5.0)
	elif s.rune=="bounce":
		height += 11.0*sin(PI*progress)
	var family := PATH_SKILLS.family(s.host)
	var attribute: String = PATH_SKILLS.FAMILY_NAMES.get(family,"以太")
	if not dense_wing:
		var trail: String = TRAIL.get(family,"aether_filament")
		var length := minf(travelled,34.0*size)
		_strand(p,trail,at-dir*length,at,height,7.0*tail_width*size,phase,tail)
	if s.get("finisher",false):
		size *= 1.20
	_path_body(p,at,dir,height,attribute,phase,size,ink)

const TRAIL := {"star":"star_trace","tide":"water_jet","crystal":"crystal_ray"}

static func _motion_region(row: int, phase: float) -> Rect2:
	var column := clampi(floori(phase*MOTION_GRID.x),0,MOTION_GRID.x-1)
	return Rect2(column*64,row*64,64,64)

static func _path_body(p,at: Vector2,dir: Vector2,height: float,attribute: String,phase: float,size: float,ink: Color) -> void:
	var host := String(p.state.host)
	if host == "magic_bolt":
		_shot_sprite(p,attribute,"mana_wisp",phase,at,height,Vector2(53,53)*size,0,ink)
		_shot_sprite(p,attribute,"aether_dose",.32+phase*.35,at,height,Vector2(24,24)*size,0,ink)
		return
	var row: int = FAMILY_ROWS.get(PATH_SKILLS.family(host),3)
	var axis: Vector3 = p._point(at+dir,height)-p._point(at,height)
	var angle := Vector2(axis.dot(p._axis()),axis.dot(p._down())).angle()
	if host=="sk_fireball_v3":
		# Match the star's four rotating arms all the way through a pierce.
		var spin := float(p.state.get("cross_spin",angle)) + float(p.time)*9.0
		_shot_frame(p,MOTIONS,_motion_region(28,0),at,24,Vector2(77,77)*size,spin,ink,MOTION_GRID)
		return
	if host=="sk_fireball_v6":
		var drill := Vector2(58,50)*size
		var tip := at
		if p.state.get("biting",false):
			tip -= dir*14.0*size
			drill.x *= .87+.11*sin(p.time*60.0)
		_shot_frame(p,EMBER,_motion_region(1,phase),tip,24,drill,angle,ink,EMBER_GRID)
		return
	var extent := Vector2(47,47)
	if row > 0:
		angle += PI * .5
	match PATH_SKILLS.base_id(host):
		"sk_soul_needle", "sk_quartz_reed":
			extent = Vector2(26,52)
		"sk_rolling_stone":
			angle = phase * TAU
			extent = Vector2(57,57)
		"sk_bubble", "sk_soul_orb":
			row += 12
			extent = Vector2(36,36)
	_shot_frame(p,MOTIONS,_motion_region(row,phase),at,height,extent*size,angle,ink,MOTION_GRID)

static func _shot_contact(p,at: Vector2,t: float) -> void:
	var family := PATH_SKILLS.family(p.state.host)
	var ink := Color(1,1,1,.9*(1.0-smoothstep(.52,1.0,t)))
	var row: int = FAMILY_ROWS.get(family,3)
	_shot_frame(p,MOTIONS,_motion_region(4+row,t),at,17,Vector2(52,52),0,ink,MOTION_GRID)

static func _blast(p,at: Vector2,family: String,t: float) -> void:
	var s: Dictionary = p.state
	if not s.has("low_flash"):
		var owner: Node = p.world if p.world != null else p.canvas
		s.low_flash = is_instance_valid(owner) and owner.is_inside_tree() and FLASH_SETTINGS.workshop_low_flash(owner.get_node_or_null("/root/GameSettings"))
	var radius := float(s.radius)
	# The first pulse expands into the full hit area. The rank-III aftershock
	# starts at the former edge; it never replays the central explosion.
	var spread := smoothstep(0,.35,t)
	var width := radius * 2.0 * (lerpf(.8,1.0,spread) if s.rim else lerpf(.24,1.0,spread))
	var plate: Texture2D = p.PALETTE.texture_for(p._sheet("contact_burst"),PATH_SKILLS.FAMILY_NAMES.get(family,"以太"))
	var flash := .31 if s.low_flash else .58
	var ink := Color(1,1,1,flash * (1.0-smoothstep(.32,.86,t)))
	p._textured_quad(plate,p._region(plate,.14+.41*t),p._point(at,2),p._ground(Vector2.RIGHT*width*1.8),
		p._ground(Vector2.DOWN*width*1.18),ink)
	if s.rim:
		return
	var row: int = FAMILY_ROWS.get(family,3)
	var extent := radius * lerpf(1.9,2.8,spread)
	var alpha := (1.0 - smoothstep(.62,1.0,t)) * (.69 if s.low_flash else .95)
	_shot_frame(p,MOTIONS,_motion_region(8+row,t),at,14,Vector2(extent,extent*.79),0,Color(1,1,1,alpha),MOTION_GRID)

static func _orbit(p,family: String) -> void:
	var s: Dictionary = p.state
	var height := 22.0 if s.host == "magic_bolt" else 24.0
	var fade := 1.0-smoothstep(float(s.seconds),float(s.duration),float(p.time))
	var width := 13.0
	var ribbon: String = {"star":"star_trace","tide":"water_jet","crystal":"crystal_ray"}.get(family,"aether_filament")
	var attribute: String = PATH_SKILLS.FAMILY_NAMES.get(family,"以太")
	var sheet: Texture2D = p.PALETTE.texture_for(p._sheet(ribbon),attribute)
	var tint: Color = p.PALETTE.main_color(attribute)
	# During the short fade, continue to the actual projectile, never leave
	# the end of the ribbon suspended at the old exit point.
	var tip_height := height
	if s.has("carrier"):
		var carrier: Dictionary = s.carrier
		var tip: Vector2 = carrier.pos
		if Vector2(s.samples[-1]).distance_squared_to(tip)>1.0:
			s.samples.append(tip)
	var span := 158.0
	_ribbon_arc(p,s.samples,sheet,height,Color(tint.lightened(.22),.97*fade),span,width,tip_height)
	if s.phase < 1.0 or s.flight < 1.0:
		var glint: Texture2D = p.PALETTE.texture_for(p._sheet("cast_glint"),attribute)
		var diameter := 39.0
		p._textured_quad(glint,p._region(glint,.05+.14*s.phase),p._point(s.pos,height),
			p._axis()*diameter,p._down()*diameter,Color(1,1,1,.50))
		if not s.body_active:
			_orbit_body(p,s.pos,s.dir,height,fade,attribute)

# Wrap one PixelFX frame over the most recent arc of the actual flight.
# Shared edges keep the strip continuous at high speeds and reduce draw calls.
static func _ribbon_arc(p,samples: Array,sheet: Texture2D,height: float,ink: Color,span:=158.0,
		half_width:=13.0,tip_height:=-1.0) -> void:
	if samples.size()<2:
		return
	var frame: Rect2 = p._region(sheet,fposmod(p.time*1.8,1.0))
	var vertices := PackedVector2Array()
	var uv := PackedVector2Array()
	var indices := PackedInt32Array()
	var heights := PackedFloat32Array()
	var length := 0.0
	var previous: Vector2 = samples[-1]
	for i in range(samples.size()-1,-1,-1):
		var at: Vector2 = samples[i]
		var step := at.distance_to(previous)
		if length+step>span:
			at = previous.move_toward(at,span-length)
		length = minf(span,length+step)
		var strength := 1.0-length/span
		var direction := Vector2(samples[maxi(i-1,0)]).direction_to(previous)
		var edge := direction.orthogonal() * (1.2+half_width*strength)
		var j := vertices.size()
		vertices.append(at-edge)
		vertices.append(at+edge)
		var lift := height if tip_height < 0.0 else lerpf(tip_height,height,smoothstep(0.0,85.0,length))
		heights.append(lift)
		heights.append(lift)
		var u := .04+.76*strength
		uv.append(frame.position+frame.size*Vector2(u,.03))
		uv.append(frame.position+frame.size*Vector2(u,.97))
		if j>0:
			indices.append_array(PackedInt32Array([j-2,j-1,j,j,j-1,j+1]))
		if length>=span:
			break
		previous = at
	p._draw_clipped(sheet,vertices,uv,indices,heights,ink)

static func _orbit_body(p,at: Vector2,dir: Vector2,height: float,opacity: float,attribute: String) -> void:
	var phase := fposmod(float(p.time)*2.6,1.0)
	var ink := Color(1,1,1,opacity)
	_path_body(p,at,dir,height,attribute,phase,1.0,ink)


static func _strand(p, sheet: String, from: Vector2, to: Vector2, lift: float,
		width: float, frame: float, tint: Color) -> void:
	var span := to - from
	if span.length_squared() < 1.0:
		return
	p.ground(sheet, frame, (from + to) * 0.5, lift, span, span.orthogonal().normalized() * width, tint)


static func _link_pulse(p, from: Vector2, to: Vector2, t: float) -> void:
	# The flash travels once along the existing cord. An idle link never pulses as if it paid damage.
	var head := smoothstep(0.0, 0.54, t)
	var tail := smoothstep(0.10, 0.74, t)
	var tip := from.lerp(to, head)
	_strand(p, "aether_filament", from.lerp(to, tail), tip, 17, 12, 0.42, Color(1, 0.91, 1))
	if t < 0.58:
		p.billboard("crystal_prism", 0.42, tip, 17, 20, 18)
	if t >= 0.49:
		var arrival := inverse_lerp(0.49, 1.0, t)
		p.billboard("aether_knot", 0.12 + 0.72 * arrival, to, 17, 42, 33,
				Color(1, 0.90, 1, 1.0 - smoothstep(0.55, 1.0, arrival)))


static func _overflow_arc(p, from: Vector2, to: Vector2, t: float) -> void:
	var flight := smoothstep(0.0, 0.62, t)
	var previous := smoothstep(0.075, 0.71, t)
	var height := minf(29.0, from.distance_to(to) * 0.32)
	var tip: Vector3 = p._point(from.lerp(to, flight), 15 + height * sin(flight * PI))
	var start: Vector3 = p._point(from.lerp(to, previous), 15 + height * sin(previous * PI))
	var axis := tip - start
	var facing: Vector3 = p._axis().cross(p._down())
	if axis.length_squared() > 1.0:
		p.quad("star_trace", 0.44, (tip + start) * 0.5, axis, facing.cross(axis).normalized() * 8.0,
				Color(1, 0.81, 0.46))
	if t < 0.65:
		p.quad("aether_dose", 0.24 + 0.43 * flight, tip, p._axis() * 22.0, p._down() * 20.0,
				Color(1, 0.89, 0.68))
	if t >= 0.60:
		var arrival := inverse_lerp(0.60, 1.0, t)
		p.billboard("star_spark", 0.13 + 0.64 * arrival, to, 15, 39, 28, Color(1, 0.90, 0.67, 1.0 - arrival))


static func _membrane_rebound(p, at: Vector2, toward_source: Vector2, t: float) -> void:
	var spring := sin(PI * sqrt(t)) * (1.0 - t)
	var fade := 1.0 - smoothstep(0.55, 1.0, t)
	var normal := toward_source.normalized()
	var rim := at + normal * (19.0 + 6.0 * spring)
	p.billboard("roller_glass", 0.23 + 0.43 * t, at - normal * (3.0 * spring), 30,
			65 + 7 * spring, 79 - 6 * spring, Color(0.87, 1.0, 1.0, fade * 0.70))
	p.billboard("water_crown", 0.14 + 0.67 * t, rim, 27 + 5 * spring,
			33 + 7 * spring, 28 + 5 * spring, Color(0.79, 1, 1, fade))


static func _slow_current(p, at: Vector2, radius: float, age: float) -> void:
	# The authored strand repeats three times. Offset its two banks by half a repeat
	# so one stays visible where the other thins out. Both keep the true diameter.
	var diameter := radius * 2.0
	var heading := age * 0.62
	var lift := 9.0 # Leave the lower edge in the grass, with the crest just above the blades.
	var bank := Vector2.from_angle(heading + PI / 3.0) * diameter
	p.ground_texture(FLOW_RING, at, lift, bank, bank.orthogonal(), Color(0.27, 0.85, 0.86, 0.92))
	var crest := Vector2.from_angle(heading) * diameter
	p.ground_texture(FLOW_RING, at, lift + 0.2, crest, crest.orthogonal(), Color(0.67, 1.0, 0.94, 0.94))
	var wake := Vector2.from_angle(-age * 0.37) * diameter * 0.935
	p.ground_texture(FLOW_RING, at, lift, wake, wake.orthogonal(), Color(0.32, 0.83, 0.86, 0.46))


static func _stored_heal(p, at: Vector2, t: float, pay: bool) -> void:
	var flask := at + Vector2(22, 0)
	var fade := 1.0 - smoothstep(0.66, 1.0, t)
	var path := smoothstep(0.04, 0.58, t)
	var tip := 0.52 * sin(path * PI)
	p.billboard("water_glass", 0.42, flask, 23, 18, 23, Color(0.79, 1, 0.83, fade), tip if pay else -tip)
	var bead := flask.lerp(at, path) if pay else at.lerp(flask, path)
	p.billboard("distill_dew", 0.42, bead, 21 + 13 * sin(PI * path), 12, 15, Color(0.92, 1, 0.73, fade))
	if pay and t >= 0.48:
		var received := inverse_lerp(0.48, 1.0, t)
		p.billboard("aether_life", 0.13 + 0.67 * received, at, 23 + 9 * received, 31, 29, Color(1, 1, 1, fade))

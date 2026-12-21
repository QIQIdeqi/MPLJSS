extends RefCounted
## Rune events share the same PixelFX quads in the HD world and in the canvas arena.
const ID := "quality_rune_fx"
const PATH_SKILLS := preload("res://scripts/skills/quality_skill_catalog.gd")
const FLASH_SETTINGS := preload("res://scripts/settings/graphics.gd")
# Authored PixelFX sheets. Each row gives the grid, cell scale and ground
# contact line. Align the explosion to the victim's feet in both renderers.
const BLASTS := {
	"star":[preload("res://art/vfx/family/starfire/grenade_blast_24f.png"),6,Vector2(3.65,2.43),.85],
	"tide":[preload("res://art/vfx/family/tide/acid_impact.png"),8,Vector2(2.55,1.79),.64],
	"crystal":[preload("res://art/vfx/family/crystal/frost_nova.png"),8,Vector2(2.48,1.24),.71],
	"aether":[preload("res://art/vfx/simple_family/mana_release.png"),6,Vector2(2.34,2.04),.56],
}
const SKILL_ART := preload("res://scripts/skills/quality_skill_fx.gd")
const V2_ART := preload("res://scripts/v2_skill_fx.gd")
const FLASK := preload("res://scripts/blast_flask_flight.gd")
const V2_GRID := Vector2i(V2_ART.ATLAS_COLUMNS,V2_ART.ATLAS_ROWS)
const FLOW_RING := preload("res://art/vfx/family_traits/guard_ring.png")

static func render(p, delta: float) -> bool:
	var state: Dictionary = p.state
	if state.get("finished", false):
		return false
	# Follow the live cast's clock and victim, including a replacement target.
	if state.has("focus_cast"):
		var cast: Dictionary = state.focus_cast
		if cast.finished:
			return false
		p.time = cast.age
		p.aim = cast.pos
	else:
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
			var tint := Color("#a7eacf") if state.host == "sk_renewal_flask" else Color("#92d7e5")
			tint.a = (1.0 - progress) * 0.27
			p.ground("wax_seal", 0.4 + 0.28 * progress, from, 1, Vector2.RIGHT * width, Vector2.DOWN * width, tint)
		"spread_bubble":
			var rise := smoothstep(0.0, 0.09, age)
			var skin := 37.0 * rise * (1.0 - 0.26 * smoothstep(0.79, 1.0, progress))
			var height := 17.0 + 6.0 * sin(PI * progress)
			var alpha := 1.0 - smoothstep(0.86, 1.0, progress)
			p.billboard("mercury_bead", fposmod(age * 1.23, 1.0), to, height, skin * 2.31, skin * 2.08, Color(0.73, 1, 1, 0.58 * alpha))
			p.billboard("cast_glint", 0.35, to, height, skin * 2.39, skin * 2.39, Color(0.50, 1, 1, 0.73 * alpha))
		"shatter", "spread", "retort", "rune_pull":
			var pulling: bool = p.event_name == "rune_pull"
			var crack: bool = p.event_name == "shatter"
			var tint := Color("#b2f2fa")
			if p.event_name == "retort":
				tint = Color("#fbd899") if state.host == "sk_mica_armor" else Color("#b6fac5")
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
		"focus", "focus_hit":
			_focus(p, from, to, progress, p.event_name == "focus_hit")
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
	# Only imbue carries another skill's payload. All other shots, including
	# the next leg after contact, take their art from the original cast.
	if s.get("rune","") != "imbue":
		if p.event_name == "path_flight":
			_shot(p,a)
			return
		if p.event_name == "path_impact":
			_shot_contact(p,b,t)
			return
	var host := String(s.get("dye",s.host))
	var family := PATH_SKILLS.family(host)
	var color: Color = PATH_SKILLS.COLORS.get(family,Color("#d6a3fc"))
	var tint := Color(color.lightened(.25),fade)
	var hot := Color(color.lightened(.72),fade)
	var head := String({"star":"star_spark","tide":"distill_dew","crystal":"crystal_prism"}.get(family,"aether_knot"))
	var sheet := "star_trace" if family == "star" else "aether_filament"
	match String(p.event_name):
		"path_flight":
			var pos: Vector2 = s.pos
			var dir: Vector2 = s.dir
			var width := float(s.get("width",8.0))
			var tail := pos - dir * minf(width * 4.8,pos.distance_to(a))
			_strand(p,sheet,tail,pos,15,width * 1.65,pulse,tint)
			p.billboard(head,pulse,pos,15,width * 2.6,width * 2.4,hot,dir.angle())
		"path_impact":
			p.billboard("star_impact" if family == "star" else "aether_knot",.08 + .86*t,b,13,42,37,tint)
			p.billboard(head,.18 + .72*t,b,16,22,24,hot)
		"path_mark":
			p.billboard(head,pulse,b,26 + 2.0*sin(t * TAU),16,16,tint)
		"path_jet":
			var tip := a.lerp(b,smoothstep(0,.33,t))
			_strand(p,sheet,a.lerp(b,smoothstep(.25,.94,t)),tip,9,21,.2 + .56*t,tint)
			p.billboard(head,.15 + .7*t,tip,11,28,27,hot)
		"path_heal":
			p.billboard("aether_life",.15 + .72*t,a.lerp(b,t),15 + 27*sin(PI*t),23,29,Color(.64,1,.67,fade))
		"path_burst":
			_blast(p,b,family,t)
		"path_orbit":
			_orbit(p,family)
		"path_ring":
			var axis := Vector2.from_angle(t * .6) * (float(s.radius) * 2.0 * (1.0-t))
			p.ground_texture(FLOW_RING,a,6,axis,axis.orthogonal(),hot)

# The side routes share a projectile silhouette with the cast but never play
# another full cast. Use the palette before sampling so a small gel stays violet.
static func _shot_sprite(p,attribute: String,key: String,phase: float,at: Vector2,
		height: float,size: Vector2,angle: float,ink: Color) -> void:
	var tex: Texture2D = p.PALETTE.texture_for(p._sheet(key),attribute)
	_shot_frame(p,tex,p._region(tex,phase),at,height,size,angle,ink,Vector2i(p.GRID))

# V2 projectiles use an 8 x 3 atlas, unlike the painter's 6 x 4 sheets.
# Reuse the actual texture, frame size and HD sampling grid of the host.
static func _shot_atlas(p,source: Texture2D,phase: float,at: Vector2,height: float,
		scale: Vector2,angle: float,ink: Color,grid := V2_GRID) -> void:
	# The thrown lightning flask uses the original amber vial, a single image.
	var tex: Texture2D = source if grid==Vector2i.ONE else p.PALETTE.texture_for(source,p.state.host)
	var cell := tex.get_size()/Vector2(grid)
	var frame := clampi(floori(phase*grid.x*grid.y),0,grid.x*grid.y-1)
	var region := Rect2(Vector2(frame%grid.x,floori(float(frame)/grid.x))*cell,cell)
	_shot_frame(p,tex,region,at,height,cell*scale,angle,ink,grid)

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
	var attribute: String = "以太" if s.host=="magic_bolt" else s.host
	var phase := fposmod(float(p.time)*2.45+.16*absf(index),1.0)
	var angle := float(p.CRYSTAL.optic_angle(p,dir))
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
	if rapid:
		height += sin(PI*progress)*(12.0 if index%2==1 else 5.0)
	elif s.rune=="bounce":
		height += 11.0*sin(PI*progress)
	var travel_phase := fposmod(float(p.time)*32.0/V2_ART.ATLAS_FRAMES,1.0)
	match String(s.host):
		"sk_cinder_moths":
			var frame := int(p.STAR.WING_BEAT[int(phase*p.STAR.WING_BEAT.size())])
			var cell: Vector2 = p.SHEETS.star_moth.get_size()/p.GRID
			_shot_sprite(p,attribute,"star_spark",.025,at,height,Vector2(42,35)*size,dir.x*.32,Color(1,.63,.23,.46*tail.a))
			_shot_sprite(p,attribute,"star_moth",(frame+.5)/24.0,at,height,cell*.94*size,dir.x*.32,ink)
		"sk_thunder_salt":
			var lift: float = FLASK.flight_height(progress)/FLASK.WORLD_UNITS_PER_PIXEL - p.FLOOR_HEIGHT
			var scale := FLASK.BOTTLE_PIXEL_SIZE/FLASK.WORLD_UNITS_PER_PIXEL
			_shot_atlas(p,FLASK.BOTTLE,0,at,lift,Vector2.ONE*scale*size,-FLASK.flight_roll(progress),ink,Vector2i.ONE)
		"sk_magnesium_ribbon":
			# Reuse the host's folded cloth and hot tip. Sampling just the wake
			# keeps the last joint pinned to the actual hit position.
			var length := minf(travelled,86.0)
			var path := PackedVector2Array()
			for j in 6:
				path.append(at-dir*length*(1.0-j*.20))
			p.STAR._ribbon_span(p,path,length,86.0,0.0,tail.a*.82)
			var center: Vector3 = p._point(at-dir*6*size,10)
			p.quad("star_coal",phase,center,p._ground(dir*46*size),p._ground(dir.orthogonal()*29*size),ink)
			p.billboard("star_spark",.02+.05*phase,at,10,34*size,28*size,Color(1,.85,.58,.72*tail.a),dir.angle())
		"sk_carbon_paper":
			# The fire jet's white core stays at its nozzle and the fringe
			# spreads out to meet the advancing edge of this side lane.
			var span := dir*minf(travelled,146.0)
			var mouth := at-span
			var edge := dir.orthogonal()*minf(25*size,travelled*.32)
			var tip := at-span*.16
			var cone := PackedVector2Array([mouth-edge*.18,tip-edge,at,tip+edge,mouth+edge*.18])
			p.ground_clipped("star_coal",phase,at-span*.5,16,-span,edge*2.0,cone,
					Color(1,.68,.32,.90*tail.a))
			_shot_sprite(p,attribute,"star_coal",phase,at-dir*11*size,16,Vector2(47,26)*size,angle,ink)
		"sk_furnace_lens":
			var start: Vector2 = s.get("fan_muzzle",origin)
			if (at-start).dot(dir) < 0.0:
				return
			p.CRYSTAL.pulse_beam(p,"star_trace",start,at,8.0*size*tail_width,progress*.80,Color("#ec5423"))
			_shot_sprite(p,attribute,"star_spark",.025,at,p.CRYSTAL.OPTIC_HEIGHT,Vector2(32,23)*size,angle,ink)
		"sk_mithril_drop":
			_shot_sprite(p,attribute,"water_jet",.27+.35*phase,at-dir*18*size,height,Vector2(36,11*tail_width)*size,angle+PI,tail)
			_shot_atlas(p,V2_ART.MITHRIL_FLIGHT,travel_phase,at,height,Vector2.ONE*1.7*size,0,ink)
		"sk_condensing_tube":
			var stretch := smoothstep(.55,1.0,progress)
			_shot_sprite(p,attribute,"mercury_bead",.16+.66*progress,at,height,Vector2(34-3*stretch,34+16*stretch)*size,0,ink)
			_shot_sprite(p,attribute,"water_bead",.25+.48*progress,at,height,Vector2(14,17+stretch)*size,0,ink)
		"sk_flow_baffle":
			_shot_sprite(p,attribute,"mercury_bead",phase,at,height,Vector2(61,55)*size,0,Color(.73,1,1,.58*opacity))
			_shot_sprite(p,attribute,"cast_glint",.35,at,height,Vector2(62,62)*size,0,Color(.5,1,1,.73*tail.a))
		"sk_wash_bottle":
			_shot_sprite(p,attribute,"water_jet",phase,at-dir*29,height,Vector2(66,14),angle+PI,tail)
			_shot_sprite(p,attribute,"water_bead",phase,at,height,Vector2(12,10),0,ink)
		"sk_quartz_reed":
			SKILL_ART._quartz(p,at,dir,height,33.0*size,16.0*size,ink)
		"sk_spirit_gel":
			var wobble := sin(float(p.time)*15.0)
			var scale := Vector2(1.0+wobble*.16,1.0-wobble*.14)
			if not dense_wing:
				_shot_sprite(p,attribute,"aether_dose",phase,at-dir*21*size,height-2,Vector2(26+4*wobble,17-3*wobble)*size*tail_width,angle,tail)
			_shot_atlas(p,V2_ART.SPIRIT_GEL_FLIGHT,fposmod(float(p.time)*1.5,1.0),at,height,scale*.82*size,0,ink)
		"sk_shadow_shuttle":
			var lift := 5.0+6.0*sin(PI*progress)
			_shot_sprite(p,attribute,"aether_shuttle",phase,at-dir*11,lift,Vector2(45,21),angle,ink)
			_shot_sprite(p,attribute,"aether_fulcrum",phase,at,lift,Vector2(20,29),angle-PI*.5,ink)
		"sk_vital_scales":
			_shot_sprite(p,attribute,"aether_dose",progress,at,height,Vector2(32,32),0,ink)
			_shot_sprite(p,attribute,"distill_dew",phase,at,height,Vector2(12,12),0,ink)
		"sk_dual_chamber_needle":
			var turn := travelled/19.0
			for sign_value: float in [-1.0,1.0]:
				var chamber := at-dir*13.0*size+dir.orthogonal()*sign_value*cos(turn)*6.0*size
				var tint := Color(.76,.46,1,opacity) if sign_value<0 else Color(1,.91,1,opacity)
				_shot_sprite(p,attribute,"aether_shuttle",.39,chamber,height+sign_value*sin(turn)*6.0*size,
					Vector2(44,19)*size,angle,tint)
		"sk_soul_needle":
			var scale := 1.2 if s.get("finisher",false) else 1.0
			if not dense_wing:
				_shot_sprite(p,attribute,"aether_filament",phase,at-dir*27*size,height,Vector2(40,4*tail_width)*size,
					angle,Color(.87,.76,1,.83*tail.a))
			_shot_atlas(p,V2_ART.NEEDLE_FLIGHT,travel_phase,at,height,Vector2.ONE*scale*size,angle,ink)
		"magic_bolt":
			_shot_sprite(p,attribute,"mana_wisp",phase,at,height,Vector2(59,59)*size*tail_width,0,tail)
			_shot_sprite(p,attribute,"aether_dose",.32+phase*.35,at,height,Vector2(22,23)*size,0,ink)

# One brief receipt at the paid position. A return with a native sweep
# already has its own moving body, so it only needs this contact.
static func _shot_contact(p,at: Vector2,t: float) -> void:
	var host := String(p.state.host)
	var attribute := "以太" if host=="magic_bolt" else host
	var dir: Vector2 = p.state.get("dir",Vector2.RIGHT)
	var angle := float(p.CRYSTAL.optic_angle(p,dir))
	var ink := Color(1,1,1,.9*(1.0-smoothstep(.52,1.0,t)))
	match host:
		"magic_bolt":
			_shot_sprite(p,attribute,"mana_release",.78*t,at,19,Vector2(56,51),0,ink)
		"sk_thunder_salt":
			_shot_sprite(p,attribute,"salt_arc",.045+.23*t,at,51,Vector2(86,118),0,ink)
		"sk_cinder_moths","sk_magnesium_ribbon":
			_shot_sprite(p,attribute,"star_spark",.78*t,at,25 if host=="sk_cinder_moths" else 10,Vector2(55,43),angle,ink)
		"sk_carbon_paper":
			_shot_sprite(p,attribute,"star_wick",.17+.62*t,at,17+12*t,Vector2(41,61),0,ink)
		"sk_furnace_lens":
			_shot_sprite(p,attribute,"star_impact",.07+.79*t,at,p.CRYSTAL.OPTIC_HEIGHT,Vector2(56,39),angle,ink)
		"sk_mithril_drop":
			_shot_atlas(p,V2_ART.MITHRIL_IMPACT,t,at,18,Vector2(-.66 if cos(angle)<0 else .66,.66),0,ink)
		"sk_condensing_tube","sk_mercury_ring","sk_wash_bottle":
			_shot_sprite(p,attribute,"water_crown",.10+.75*t,at,10+5*t,Vector2(52,34),0,ink)
		"sk_flow_baffle":
			_shot_sprite(p,attribute,"water_crown",.05+.9*t,at,22-12*t,Vector2(47+10*t,47),0,ink)
		"sk_quartz_reed":
			_shot_sprite(p,attribute,"crystal_splinter",.57+.41*t,at,13,Vector2(53,31),angle,ink)
		"sk_sandcrystal_die":
			_shot_sprite(p,attribute,"crystal_sand",.25+.43*t,at,7+6*sin(PI*t),Vector2(54,31),0,ink)
		"sk_spirit_gel":
			_shot_atlas(p,V2_ART.SPIRIT_GEL_IMPACT,t,at,18,Vector2.ONE*.62,0,ink)
		"sk_soul_needle":
			_shot_sprite(p,attribute,"aether_knot",.47*t,at,22,Vector2(53,39),angle,ink)
		"sk_dual_chamber_needle","sk_vital_scales","sk_shadow_shuttle":
			_shot_sprite(p,attribute,"aether_knot",t,at,8+11*t if host=="sk_shadow_shuttle" else 18,Vector2(47,37),0,ink)
		"sk_wraith_whale":
			_shot_sprite(p,attribute,"aether_eruption",t,at,17-8*t,Vector2(42,36),0,ink)

static func _blast(p,at: Vector2,family: String,t: float) -> void:
	var s: Dictionary = p.state
	if not s.has("low_flash"):
		var owner: Node = p.world if p.world != null else p.canvas
		s.low_flash = is_instance_valid(owner) and owner.is_inside_tree() and FLASH_SETTINGS.workshop_low_flash(owner.get_node_or_null("/root/GameSettings"))
	var radius := float(s.radius)
	var data: Array = BLASTS.get(family,BLASTS.aether)
	var tex: Texture2D = data[0]
	var cols := int(data[1])
	var grid := Vector2i(cols,24/cols)
	var cell := tex.get_size()/Vector2(grid)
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
	var frame := mini(23,floori(24.0*t))
	var region := Rect2(Vector2(frame%cols,floori(float(frame)/cols))*cell,cell)
	var extent: Vector2 = data[2] * radius * lerpf(.72,1.0,spread)
	var center: Vector3 = p._point(at,4.0) - p._down()*extent.y*(float(data[3])-.5)
	var alpha := (1.0 - smoothstep(.62,1.0,t)) * (.69 if s.low_flash else .95)
	p._textured_quad(tex,region,center,p._axis()*extent.x,p._down()*extent.y,Color(1,1,1,alpha),grid)

static func _orbit(p,family: String) -> void:
	var s: Dictionary = p.state
	var height := 22.0 if s.host == "magic_bolt" else 24.0
	var fade := 1.0-smoothstep(float(s.seconds),float(s.duration),float(p.time))
	var level := int(s.focus_level)
	var width := float([13,21,26,32][level])
	var ribbon: String = {"star":"star_trace","tide":"water_jet","crystal":"crystal_ray"}.get(family,"aether_filament")
	var attribute: String = PATH_SKILLS.FAMILY_NAMES.get(family,"以太")
	var sheet: Texture2D = p.PALETTE.texture_for(p._sheet(ribbon),attribute)
	var tint: Color = p.PALETTE.main_color(attribute)
	# During the short fade, continue to the actual projectile, never leave
	# the end of the ribbon suspended at the old exit point.
	var tip_height := height
	if s.has("carrier"):
		var carrier: Dictionary = s.carrier
		var tip: Vector2
		match String(s.host):
			"sk_cinder_moths":
				tip = carrier.moths[0]
			"sk_condensing_tube":
				var fall := clampf(float(carrier.age)/carrier.impact_at,0.0,1.0)
				tip = SKILL_ART.orbit_point(carrier,carrier.target,minf(fall/.8,1.0))
				tip_height = SKILL_ART.orbit_drop_height(fall)
			"sk_quartz_reed":
				var plant := clampf(float(carrier.age)/carrier.impact_at/SKILL_ART.QUARTZ_PLANT,0.0,1.0)
				tip = SKILL_ART.orbit_point(carrier,carrier.pos,plant)
				var drop := smoothstep(0.0,1.0,plant)
				tip_height = lerpf(SKILL_ART.QUARTZ_HEIGHT,16.0-12.0*drop,drop)
			_:
				tip = carrier.pos
		if Vector2(s.samples[-1]).distance_squared_to(tip)>1.0:
			s.samples.append(tip)
	var span := 158.0 + 12.0 * level
	_ribbon_arc(p,s.samples,sheet,height,Color(tint.lightened(.22),.97*fade),span,width,tip_height)
	if level > 0:
		# The bright core shares both edges' centre line. It never launches a second shot.
		_ribbon_arc(p,s.samples,sheet,height+.2,Color(tint.lightened(.83),.87*fade),span*.82,width*.42)
	if s.get("gather_radius",0.0)>0 and s.flight<1.0:
		_gather(p,s.goal,s.dir,s.gather_radius,s.host,s.flight)
	if s.phase < 1.0 or s.flight < 1.0:
		var glint: Texture2D = p.PALETTE.texture_for(p._sheet("cast_glint"),attribute)
		var diameter := 39.0 + 7.0 * level
		p._textured_quad(glint,p._region(glint,.05+.14*s.phase),p._point(s.pos,height),
			p._axis()*diameter,p._down()*diameter,Color(1,1,1,.50))
		if not s.body_active:
			_orbit_body(p,s.pos,s.dir,height,fade,attribute,level)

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

static func _orbit_body(p,at: Vector2,dir: Vector2,height: float,opacity: float,attribute: String,level: int) -> void:
	var phase := fposmod(float(p.time)*2.6,1.0)
	var ink := Color(1,1,1,opacity)
	var scale := 1.0 + .15*level
	var angle := float(p.CRYSTAL.optic_angle(p,dir))
	match String(p.state.host):
		"sk_cinder_moths":
			var cell: Vector2 = p.SHEETS.star_moth.get_size()/p.GRID
			var count := 1 if level>0 or p.state.returning else 3
			for i in range(count-1,-1,-1):
				var point := at-dir*float(p.STAR.COMBAT.MOTH_TRAIL[i])
				var size := float(p.STAR.MOTH_ORBIT_SCALE[i])*scale
				var wing := fposmod(phase+i*.31,1.0)
				var frame := int(p.STAR.WING_BEAT[int(wing*p.STAR.WING_BEAT.size())])
				p.billboard("star_spark",.025,point,height,60*size,50*size,Color(1,.63,.23,.50*opacity),dir.x*.32)
				p.billboard("star_moth",(frame+.5)/24.0,point,height,cell.x*size,cell.y*size,ink,dir.x*.32)
		"sk_quartz_reed":
			SKILL_ART._quartz(p,at,dir,height,33.0*scale,16.0*scale,ink)
		"sk_condensing_tube","sk_mithril_drop":
			_shot_sprite(p,attribute,"mercury_bead",.16+.66*phase,at,height,Vector2(34,34),0,ink)
			_shot_sprite(p,attribute,"water_bead",.25+.48*phase,at,height,Vector2(14,17),0,ink)
		"sk_soul_needle":
			_shot_sprite(p,attribute,"aether_shuttle",.38,at,height,Vector2(42,16)*scale,angle+PI,ink)
		"sk_spirit_gel":
			var stretch := 1.0+.10*sin(phase*TAU)
			_shot_sprite(p,attribute,"aether_dose",phase,at,height,Vector2(34*stretch,31/stretch)*scale,angle,ink)
		_:
			p.billboard("mana_wisp",phase,at,height,59*scale,59*scale,ink)
			p.billboard("aether_dose",.32+phase*.35,at,height,22*scale,23*scale,ink)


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


static func _gather(p,at: Vector2,axis: Vector2,radius: float,host: String,t: float) -> void:
	var fold := smoothstep(.04,.98,t)
	var opacity := smoothstep(0,.19,t)*(1.0-smoothstep(.84,1.0,t))
	if opacity<=.005:
		return
	var family := PATH_SKILLS.family(host)
	var attribute: String = PATH_SKILLS.FAMILY_NAMES.get(family,"以太")
	var key: String = {"star":"star_trace","crystal":"crystal_ray","tide":"water_jet"}.get(family,"aether_filament")
	var sheet: Texture2D = p.PALETTE.texture_for(p._sheet(key),attribute)
	var tint: Color = p.PALETTE.main_color(attribute)
	for sign_value: float in [-1.0,1.0]:
		var arc := []
		for i in 10:
			var u := i/9.0
			var travel := lerpf(maxf(0.0,fold-.37),minf(1.0,fold+.13),u)
			var offset := axis.orthogonal()*sign_value*radius*(1.0-travel)
			arc.append(at+offset-axis*(radius*.32*sin(PI*travel)))
		_ribbon_arc(p,arc,sheet,15.0,Color(tint.lightened(.60),.86*opacity),radius*.55,8.0)

static func _focus(p, from: Vector2, to: Vector2, t: float, hit: bool) -> void:
	var dir: Vector2 = p.forward if hit else from.direction_to(to)
	if dir.is_zero_approx():
		dir = Vector2.RIGHT
	var side := dir.orthogonal()
	var host := String(p.state.get("host", ""))
	if not hit and float(p.state.get("gather_radius",0))>0:
		_gather(p,to,dir,p.state.gather_radius,host,t)
	var fade := 1.0 - smoothstep(0.50, 1.0, t)
	var phase := 0.25 + 0.42 * t
	if host == SKILL_ART.SPARK:
		if hit:
			SKILL_ART.spark_hit(p, to, t, true)
		else:
			SKILL_ART.draw_spark(p, from, to, t, 0, true)
		return
	if host == "sk_carbon_paper":
		_focused_jet(p, from, to, dir, t, hit)
		return
	if host == "sk_furnace_lens":
		_focused_lens(p,from,to,dir,t,hit)
		return
	if host == "sk_iceland_prism":
		p.CRYSTAL.focused_prism(p, from, to, t, hit)
		return
	if host == "sk_wash_bottle":
		if not hit:
			p.water_lash(from, dir, from.distance_to(to), 12.0, t)
			return
		if t < 0.42:
			p.water_lash(from, from.direction_to(to), from.distance_to(to), 12.0, 1.0,
					0.0, t * 1.6, maxf(0.0, p.time - 0.05))
	var family := PATH_SKILLS.family(host)
	var attribute: String = PATH_SKILLS.FAMILY_NAMES.get(family,"以太")
	var ray: String = {"star":"star_trace","tide":"water_jet","crystal":"crystal_ray"}.get(family,"aether_filament")
	var marker: String = {"star":"star_spark","tide":"water_bead","crystal":"crystal_prism"}.get(family,"aether_dose")
	var spark: String = {"star":"star_impact","tide":"water_crown","crystal":"crystal_splinter"}.get(family,"aether_knot")
	var width := 8.0
	if hit:
		var shock := sin(PI * smoothstep(0.0, 0.68, t))
		if host=="sk_thunder_salt":
			_shot_sprite(p,attribute,"salt_arc",t,to,51,Vector2(93,121),0,Color(1,1,1,fade))
		_shot_sprite(p,attribute,spark,.14+.66*t,to,13,Vector2(43+12*shock,39+8*shock),0,Color(1,1,1,fade))
		var chip: String = {"star":"star_burn","tide":"water_bead","crystal":"crystal_splinter"}.get(family,"aether_shuttle")
		for sign_value: float in [-1.0, 1.0]:
			var splash := dir.rotated(sign_value * 0.58)
			var ejected := to + splash * (5.0 + 17.0 * ease(t, 0.6))
			p.ground(chip, 0.22 + t * 0.44, ejected, 13.0 + 5.0 * sin(PI * t), splash * 15, splash.orthogonal() * 9,
					Color(1, 1, 1, fade))
		return
	# Range extends the flight, never the distance between hand and muzzle.
	var mouth := focus_muzzle(from,to)
	var reach := mouth.distance_to(to)
	var neck := mouth + dir * minf(44.0,reach * .42)
	var aperture := (1.0 - smoothstep(0.25, 0.60, t)) * minf(22.0, reach * 0.36)
	var launch := 1.0-smoothstep(.33,.68,t)
	_shot_sprite(p,attribute,marker,.4,mouth,20,Vector2(25+4*sin(PI*t),25),0,Color(1,1,1,launch))
	for i: float in [-1.0, 0.0, 1.0]:
		var start := mouth + side * i * aperture
		var front := start.lerp(neck, 0.12 + 0.88 * smoothstep(0.0, 0.32, t))
		_strand(p, ray, start, front, 20, width * 0.63, phase, Color(1, 1, 1, 0.73*launch))
	if t > 0.30:
		var flight := clampf((t-.30)/.70,0.0,1.0)
		var tip := neck.lerp(to, flight)
		var tail := tip.move_toward(neck,minf(128.0,reach*.45+32.0))
		_strand(p, ray, tail, tip, 18, width * (0.85 + 0.35 * sin(PI * flight)), phase, Color.WHITE)
		var angle := float(p.CRYSTAL.optic_angle(p,dir))
		match host:
			"sk_cinder_moths":
				var frame := int(p.STAR.WING_BEAT[mini(p.STAR.WING_BEAT.size()-1,int(t*p.STAR.WING_BEAT.size()))])
				var cell: Vector2 = p.SHEETS.star_moth.get_size()/p.GRID
				_shot_sprite(p,attribute,"star_moth",(frame+.5)/24.0,tip,19,cell*1.18,dir.x*.4,Color.WHITE)
			"sk_thunder_salt":
				_shot_sprite(p,attribute,"salt_charge",.12+.14*flight,tip,17,Vector2(72,52),angle,Color.WHITE)
			"sk_soul_needle":
				_shot_sprite(p,attribute,"aether_shuttle",.4,tip-dir*11,16,Vector2(48,21),angle+PI,Color.WHITE)
			"sk_spirit_gel":
				_shot_sprite(p,attribute,"aether_dose",flight,tip,16,Vector2(46,39),angle,Color.WHITE)
			_:
				_shot_sprite(p,attribute,marker,.35+.22*flight,tip,14,Vector2(23,23),0,Color.WHITE)

static func focus_muzzle(from: Vector2,to: Vector2) -> Vector2:
	return from.move_toward(to,minf(17.0,from.distance_to(to)*.32))

static func _focused_lens(p,source: Vector2,at: Vector2,dir: Vector2,t: float,hit: bool) -> void:
	var height: float = p.CRYSTAL.OPTIC_HEIGHT
	if hit:
		var ink := Color(1,.91,.75,1.0-smoothstep(.42,1.0,t))
		p.billboard("star_impact",.07+.79*t,at,height,67,49,ink)
		return
	var axis := float(p.CRYSTAL.optic_angle(p,dir))
	var along: Vector3 = p._axis()*cos(axis)+p._down()*sin(axis)
	var across: Vector3 = p._down()*cos(axis)-p._axis()*sin(axis)
	var start := source+dir*minf(42.0,source.distance_to(at)*.5)
	var hub: Vector3 = p._point(start,height)
	var open := smoothstep(0,.42,t)
	var spin := -1.12*(1.0-open)
	var diameter := 32.0+20.0*open-12.0*smoothstep(.58,1.0,t)
	var x := along*diameter*.79
	var y := across*diameter
	p._fire_seal(hub,x*cos(spin)+y*sin(spin),y*cos(spin)-x*sin(spin),open)
	if t>.26:
		var tip := start.lerp(at,smoothstep(.26,.98,t))
		p.CRYSTAL.pulse_beam(p,"star_trace",start,tip,14.0,.12*t,Color("#ec5423"))
		p.billboard("star_spark",.02+.11*t,tip,height,47,37)


static func _focused_jet(p, from: Vector2, at: Vector2, dir: Vector2, t: float, hit: bool) -> void:
	var side := dir.orthogonal()
	if hit:
		var fading := 1.0 - smoothstep(0.36, 1.0, t)
		p.billboard("star_wick",0.17+0.62*t,at,17+12*t,41,61,Color(1,0.87,0.62,fading))
		p.billboard("star_spark",0.12+0.6*t,at,17,55,43,Color(1,0.93,0.75,fading),dir.angle())
		return
	var nozzle := from + dir * minf(16.0,from.distance_to(at)*0.42)
	var tip := nozzle.lerp(at,0.08 + 0.92*smoothstep(0.0,1.0,t))
	var flare := 1.0-smoothstep(0.1,0.77,t)
	p.billboard("cast_glint",0.08+0.26*t,nozzle,17,31,31,Color(1,0.73,0.4,flare))
	for sign_value: float in [-1.0, 1.0]:
		var start := nozzle + side*sign_value*(2.0+9.0*flare)
		_strand(p,"fire_fan",start,tip,17,17+11*flare,0.12+0.55*t,Color(1,0.80,0.56,0.8))
	p.ground("star_coal",t,tip,17,dir*(19+23*t),side*25,Color.WHITE)

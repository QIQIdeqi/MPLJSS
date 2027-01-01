extends "res://scripts/fx/distillery_paint.gd"
## Additional rune shots have a new path, never a new skill. Paint the same
## distillery body into the existing PixelFX player without replaying a cast.
const SKILLS := preload("res://scripts/skills/quality_skill_catalog.gd")
const UNIT := preload("res://data/skills/skill_data.gd").UNIT
const GLASS := preload("res://scripts/fx/distillery_crystal.gd")

var _sink
var _scale: float
var _pivot: Vector3
var _offset: float

func _init() -> void:
	state = {"circling":true, "points":[], "power":1.0, "radial":false}

func render_body(p, point: Vector2, axis: Vector2, lift: float, launch: Vector2, travel: float,
		factor: float, opacity: float) -> void:
	var id := String(p.state.host)
	number = SKILLS.number(id)
	if number == 0: return
	_sink = p
	sprites = p.sprites
	cursor = p.cursor
	world = p.world != null
	right = p._axis()
	down = p._down()
	age = p.time
	frame = floori(age*FPS) % FRAMES
	phase = clampf(travel,0,1)
	alpha = opacity
	body_scale = float(p.state.get("body_scale",1.0))
	state.body_scale = body_scale
	family = floori((number-1)/50.0)
	direction = axis.normalized()
	position = point
	height = 0.0
	radius = float(p.state.get("extent",0.0))
	if radius<=0: radius = float(SKILLS.TUNING[id].radius_units)*UNIT
	state.extent = radius
	state.origin = launch if launch.is_finite() else point
	state.straight_shot = launch.is_finite()
	state.axis = direction
	state.cross_spin = float(p.state.get("cross_spin",direction.angle()))
	state.roll = (launch.distance_to(point) if launch.is_finite() else phase*TAU*96.0)/maxf(radius,.1)
	var ground := number in [72,74,75] or (number>=111 and number<=120)
	_scale = factor
	_offset = 0.0 if ground else lift-22.0
	_pivot = at(point,-4.0 if ground else 24.0)
	if (number>=41 and number<=50) or (number>=131 and number<=140):
		_beam(state.origin)
	elif number == 7:
		var tip := at(point,24)
		var facing := screen_axis(direction)
		var span := 59.0*body_scale
		if p.state.get("biting",false):
			tip -= facing*14.0*body_scale
			span *= .87+.11*sin(age*60.0)
		quad(1,tip,facing*span*1.16,normal_axis(facing)*59*body_scale,1,0,Color.WHITE,EMBER)
	else:
		compose("ball",state.points)
	_sink = null

func _beam(start: Vector2) -> void:
	if start.distance_squared_to(position)<.25: return
	# A returning ray follows its collision path. Scale only its width.
	var wing := _scale
	var breadth := radius*.72*wing
	_scale = 1.0
	_offset = 0.0
	if number<=50:
		if number==42: breadth*=2.9
		if number==43: breadth*=.28
		if number==44:
			# Return along the original two rails, even when the caster
			# has moved and the return direction has turned slightly.
			var side: Vector2 = _sink.state.get("rail_offset",-direction.orthogonal()*2.*radius)
			paint_ray(start,position,0,breadth*.55)
			paint_ray(start+side,position+side,1,breadth*.55)
		elif number==47:
			var first := at(start,0)-down*(80.+10.*smoothstep(0,.14,age))
			var end := at(position,24)
			var shaft := end-first
			var projected := Vector2(shaft.dot(right),shaft.dot(down)) if world else flat(shaft)
			var side := (down*projected.x - right*projected.y).normalized()
			quad(20,(first+end)*.5,shaft,side*breadth*4.0,.93)
		else:
			paint_ray(start,position,0,breadth)
		return
	start = start.move_toward(position,minf(22.,start.distance_to(position)*.21))
	var x := at(position,26)-at(start,26)
	var axis := screen_axis(direction)
	var thickness := clampf(breadth*1.46,13*body_scale,44*body_scale)
	if number==132: thickness = 25.*wing*body_scale
	if number==140: thickness *= 1.28
	GLASS._draw(self,GLASS.Surface.RAY,at(start,26)+x*.5,x,normal_axis(axis)*thickness,phase,1.0)
	GLASS._prism(self,start,axis,(48.0 if number in [134,140] else 65.0)*body_scale,phase,1.0)
	if number in [135,136]: GLASS._prism(self,position,axis,57.0*body_scale,phase,1.0)
	else: stamp(46,position,26,26*body_scale)

func at(point: Vector2, lift: float) -> Vector3:
	return _sink._point(point,lift+_offset-1.0)

# The distillery uses 64 px cells even for whole textures. Convert once to
# the rune player's region coordinates, preserving authored shader UVs.
func quad(row: int, center: Vector3, across: Vector3, along: Vector3,
		opacity := 1.0, offset := 0, dye := Color.WHITE, texture: Texture2D = SHEET) -> void:
	if opacity*alpha<=.005: return
	var grid := Vector2i.ONE
	var region := Rect2(Vector2.ZERO,texture.get_size())
	if texture == SHEET or texture == EMBER:
		grid = Vector2i(FRAMES,8 if texture==EMBER else ROWS)
		region = Rect2(posmod(frame+offset,FRAMES)*CELL,row*CELL,CELL,CELL)
	else:
		across *= region.size.x/CELL
		along *= region.size.y/CELL
	_sink._textured_quad(texture,region,_pivot+(center-_pivot)*_scale,
			across*_scale,along*_scale,Color(dye,opacity*alpha),grid)
	cursor = _sink.cursor

extends RefCounted
## Reversible scenery only. Origins come from the assembled meshes, not map coordinates.
const CRAFT := preload("res://scripts/hd2d/village/high_gate_carpentry.gd")
enum { BELL, FROG, FORGE }
const PROJECTION := preload("res://scripts/hd2d/village/high_gate_projection.gd")
var _projection: PROJECTION
var sites: Dictionary[int, Dictionary] = {}


func setup(rig: Node3D) -> void:
	sites.clear()
	_projection = rig.scenery.projected_scenery
	for piece: Node3D in rig.scenery.riverside.pieces:
		match piece.get_meta(&"design"):
			"bell_tower":
				_site(BELL, rig, piece, Vector3(0,.83,.45), 72.0)
			"falls_sign":
				_site(FROG, rig, piece, Vector3(0,.72,.02), 68.0)
	var smithy: Node3D = rig.scenery.voxel_village.landmarks.get("Smithy")
	if smithy:
		var shop := smithy.get_node_or_null("smithy") as Node3D
		if shop:
			_site(FORGE, rig, shop, Vector3(-.47,.62,.70), 84.0)


func _site(id: int, rig: Node3D, host: Node3D, local: Vector3, reach: float) -> void:
	var anchor := host.to_global(local)
	sites[id] = {"host":host, "anchor":anchor, "position":rig.mapping.to_pixel(anchor),
		"reach":reach, "busy":false}


func nearest(feet: Vector2) -> Dictionary:
	var best := INF
	var choice := -1
	for id: int in sites:
		var site := sites[id]
		if site.busy:
			continue
		var gap := feet.distance_to(site.position)
		if gap <= site.reach and gap < best:
			best = gap
			choice = id
	if choice < 0:
		return {}
	var target := sites[choice]
	return {"kind":"surprise", "id":choice, "distance":best, "position":target.position,
		"prompt":"", "anchor":target.anchor}


func play(id: int) -> void:
	if not sites.has(id) or sites[id].busy:
		return
	var site := sites[id]
	site.busy = true
	# Parent to the actual prop so the stage follows the authored yaw and scale.
	# Do not edit its collision, sight mesh or shared material.
	var stage := Node3D.new()
	stage.name = "FleetingVisitor"
	site.host.add_child(stage)
	var animation := stage.create_tween()
	match id:
		BELL: _ring(stage, animation)
		FROG: _hop(stage, animation)
		FORGE:
			_strike(stage, animation)
			_projection.interaction_focus.append(stage.to_global(Vector3(0,.09,.12)))
	animation.chain().tween_callback(func():
		if id == FORGE:
			_projection.interaction_focus.clear()
		site.busy = false
		stage.queue_free()
	)


# Small articulated pieces use the village's block palette and timber/metal shader.
static func _piece(parent: Node3D, shape: SurfaceTool) -> MeshInstance3D:
	var part := MeshInstance3D.new()
	part.mesh = shape.commit()
	part.material_override = CRAFT.VOX.material()
	parent.add_child(part)
	return part


# A resonant single bell stroke: five decaying, inharmonic partials. Cached,
# no loop or music bus, independent of the in-game clock and weather.
static var _toll: AudioStreamWAV
static func _bell_sound() -> AudioStreamWAV:
	if not _toll:
		_toll = AudioStreamWAV.new()
		_toll.format = AudioStreamWAV.FORMAT_16_BITS
		_toll.mix_rate = 16000
		var samples := PackedByteArray()
		samples.resize(2 * 25600)
		for i in 25600:
			var t := i / 16000.0
			var a := TAU * t
			var wave := (sin(289*a) + .49*sin(581*a) + .22*sin(587*a))*exp(-2.6*t)
			wave += (.55*sin(772*a) + .36*sin(1215*a))*exp(-6.7*t)
			samples.encode_s16(i*2, roundi(11000*wave*smoothstep(0,.004,t)*(1-smoothstep(1.43,1.6,t))))
		_toll.data = samples
	return _toll


static func _sound(stage: Node3D, clip: AudioStream, db: float) -> void:
	var voice := AudioStreamPlayer.new()
	voice.stream = clip
	voice.volume_db = db
	voice.bus = &"SFX"
	stage.add_child(voice)
	voice.play()


static func _ring(stage: Node3D, animation: Tween) -> void:
	# Three doves scatter out of the bell's open louvres in staggered flight.
	stage.position = Vector3(0, 2.22, .51) * float(stage.get_parent().get_meta("model_scale"))
	_sound(stage, _bell_sound(), -8)
	var plumage := CRAFT._surface()
	CRAFT.box(plumage,Vector3.ZERO,Vector3(.14,.12,.26), Color("ffedd2"))
	CRAFT.box(plumage,Vector3(0,.055,.105),Vector3(.12,.13,.11), Color("fff8ef"))
	CRAFT.box(plumage,Vector3(0,.055,.19),Vector3(.065,.051,.067), Color("ff9624"))
	CRAFT.box(plumage,Vector3(0,.03,-.168),Vector3(.12,.05,.14), Color("bacbe5"),.0)
	for side in [-1,1]:
		CRAFT.box(plumage,Vector3(side*.059,.08,.125),Vector3(.022,.024,.024),Color("1b2227"))
	var feather := CRAFT._surface()
	CRAFT.box(feather,Vector3(.124,.0,.0),Vector3(.245,.045,.15), Color("fff9ef"))
	CRAFT.box(feather,Vector3(.26,.012,-.048),Vector3(.108,.038,.13),Color("dfefff"))
	CRAFT.box(feather,Vector3(.34,.025,-.09),Vector3(.074,.035,.09),Color("a9c3d4"))
	var bird := _piece(stage, plumage)
	var wing := _piece(bird, feather)
	var other := wing.duplicate() as Node3D
	other.rotation.y = PI
	bird.add_child(other)
	for i in 2:
		stage.add_child(bird.duplicate())
	animation.tween_method(_scatter.bind(stage), 0.0, 1.85, 1.85)


static func _scatter(t: float, stage: Node3D) -> void:
	# Child zero is the ringing bell sound.
	for i in 3:
		var bird := stage.get_child(i+1) as Node3D
		var p := clampf((t-.08-i*.15) / 1.42,0.,1.)
		var side := -1.0 if i==1 else 1.0
		var flap := sin(p * 31.0)
		bird.scale = Vector3.ONE * maxf(.001, smoothstep(0,.09,p)*(1-smoothstep(.68,1.,p)))
		bird.position = Vector3(side*p*(4.5-i*.85), (1.12-i*.3)*p+.07*flap-.27*sin(p*PI), p*2.55)
		bird.rotation.y = side*.88
		for wing: Node3D in bird.get_children():
			wing.rotation.z = .15 + flap*.96


static func _hop(stage: Node3D, animation: Tween) -> void:
	var skin := CRAFT._surface()
	CRAFT.box(skin,Vector3(0,.126,0),Vector3(.34,.19,.26),Color("47ba59"))
	CRAFT.box(skin,Vector3(0,.167,.07),Vector3(.396,.11,.19),Color("a8e949"))
	CRAFT.box(skin,Vector3(0,.1,.158),Vector3(.31,.044,.034),Color("fff4a3"))
	CRAFT.box(skin,Vector3(0,.136,.169),Vector3(.19,.017,.015),Color("442336"))
	for side in [-1,1]:
		var x: float = .122*side
		CRAFT.box(skin,Vector3(x,.228,.103),Vector3(.13,.146,.12),Color("77d431"))
		CRAFT.box(skin,Vector3(x,.246,.15),Vector3(.106,.103,.077),Color("fffde1"))
		CRAFT.box(skin,Vector3(x,.249,.192),Vector3(.061,.077,.028),Color("1f1d28"))
		CRAFT.box(skin,Vector3(x+.013,.265,.211),Vector3(.022,.022,.014),Color("ffffff"))
		CRAFT.box(skin,Vector3(x*1.6,.066,-.046),Vector3(.096,.12,.208),Color("32963f"))
		CRAFT.box(skin,Vector3(x,.018,.107),Vector3(.12,.041,.164),Color("ffc033"))
	var frog := _piece(stage, skin)
	animation.tween_method(_leap.bind(frog, float(stage.get_parent().get_meta("model_scale"))), 0.0, 1.95, 1.95)


static func _leap(t: float, frog: Node3D, top: float) -> void:
	# From behind the carved waves, perch, glance both ways, leap into the flowers.
	var rise := clampf(t/.48,0.,1.)
	var dive := clampf((t-1.37)/.58,0.,1.)
	var arch := sin(rise*PI) + sin(dive*PI)
	frog.position = Vector3(-.45*(1-rise)+1.03*dive,(top-.043)*(rise-dive)+.69*arch,.016+.46*dive)
	frog.rotation.y = .48-.96*smoothstep(.64,.8,t)+1.3*smoothstep(1.07,1.34,t)
	var size := maxf(.001,smoothstep(0,.12,t)*(1.0-smoothstep(1.77,1.95,t)))
	var squat := sin(PI*clampf((t-.48)/.23,0.,1.))+sin(PI*clampf((t-1.15)/.22,0.,1.))
	frog.scale = Vector3(1+.18*squat,1-.38*squat+.13*arch,1.)*size


static func _strike(stage: Node3D, animation: Tween) -> void:
	# Contact with the red billet authored in village_shops.forge, not the door.
	stage.position = Vector3(-.60,.51,.59)
	var hammer := CRAFT._surface()
	CRAFT.box(hammer,Vector3(-.21,0,0),Vector3(.6,.054,.071),Color("ce7342"))
	CRAFT.box(hammer,Vector3(-.46,0,0),Vector3(.17,.25,.17),Color("66788e"))
	CRAFT.box(hammer,Vector3(-.46,-.106,0),Vector3(.202,.054,.185),Color("cedcec"))
	CRAFT.box(hammer,Vector3(-.46,.097,0),Vector3(.202,.059,.185),Color("c9defe"))
	CRAFT.box(hammer,Vector3(-.46,0,.08),Vector3(.096,.08,.024),Color("f8bb57"))
	var mallet := _piece(stage, hammer)
	mallet.position = Vector3(.46,.133,0)
	var ember := BoxMesh.new()
	ember.size = Vector3(.044,.082,.047)
	var glow := StandardMaterial3D.new()
	glow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	glow.albedo_color = Color("ffcf5b")*1.42
	ember.material = glow
	for i in 18:
		var spark := MeshInstance3D.new()
		spark.mesh = ember
		spark.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		spark.hide()
		stage.add_child(spark)
	animation.tween_method(_hammer.bind(stage),0.,1.39,1.39)
	animation.parallel().tween_callback(_sound.bind(stage,preload("res://audio/manor_intro/tap.ogg"),-9.)).set_delay(.39)


static func _hammer(t: float, stage: Node3D) -> void:
	var mallet := stage.get_child(0) as Node3D
	var recoil := clampf((t-.5)/.36,0.,1.)
	mallet.rotation.z = -1.12*smoothstep(.0,.32,t)*(1-smoothstep(.34,.5,t))-.39*sin(PI*recoil)
	mallet.scale = Vector3.ONE*maxf(.001,smoothstep(0,.14,t)*(1-smoothstep(.84,1.12,t)))
	for i in 18:
		var spark := stage.get_child(i+1) as Node3D
		var p := clampf((t-.5)/(.42+.047*(i%9)),0.,1.)
		spark.visible = p>0.0 and p<1.0
		if spark.visible:
			var x := cos(i*2.4)*.97
			spark.position = Vector3(x*p, (1.7+i%4*.48)*p-3.62*p*p, .17+p*(.38+.24*sin(i*2.4)))
			spark.rotation.z = -atan2(x,1.7+i%4*.48-7.24*p)
			spark.scale = Vector3.ONE*(1.-p)

extends SceneTree
## Check the actual atlas regions, authored textures and procedural shaders,
## including a second frame and a change of host in the same painter.
const PAINTER := preload("res://scripts/simple_family_painter.gd")
const CHART := preload("res://scripts/skills/quality_skill_catalog.gd")
const RUNES := preload("res://scripts/skills/quality_rune_catalog.gd")
const NATIVE := preload("res://scripts/fx/distillery_paint.gd")
const MOTION := preload("res://scripts/skills/distillery_motion.gd")
const NEEDLE := preload("res://scripts/fx/distillery_needle.gd")
const QUARTZ := preload("res://scripts/fx/distillery_quartz.gd")
const ICONS := preload("res://scripts/hd2d/rune_icons.gd")
const LOG := preload("res://tests/base_rune_matrix.gd").RuntimeErrors
var checks := 0
var failures := 0
var cases := 0
var scaled_hosts := 0

func _initialize() -> void:
	_run.call_deferred()

func _check(ok: bool, detail: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("RUNE_BODY_FAIL ",detail)

func _matches(n: int, sprite, hd: bool) -> bool:
	var mat = sprite.material_override if hd else sprite.material
	var row := -1
	if sprite.texture == NATIVE.SHEET:
		row = int(sprite.region_rect.position.y/64) if sprite.region_enabled else int(sprite.frame/12.0)
		if mat and mat is ShaderMaterial and mat.shader!=PAINTER.HD_ATLAS.INK: return false
	if n==0: return sprite.texture == PAINTER.SHEETS.get("mana_wisp") or sprite.texture.resource_path.ends_with("/mana_wisp.png")
	if n==4: return row==28
	if n==5: return sprite.texture==NATIVE.EMBER
	if n==6: return row==46
	if n==7: return sprite.texture==NATIVE.EMBER and (sprite.region_rect.position.y==64 if sprite.region_enabled else int(sprite.frame/12.0)==1)
	if n==9: return row==45
	if n<=10: return row==0 or (n==2 and row==12)
	if n<=20: return sprite.texture==NATIVE.VIAL
	if n>=81 and n<=100: return sprite.texture==NATIVE.TIDE_VIAL
	if n>=41 and n<=50: return row==20
	if n>=71 and n<=80:
		if n in [72,74]: return mat!=null and sprite.has_meta(&"bubble_film") and mat==sprite.get_meta(&"bubble_film")
		return row==1
	if n>=111 and n<=120:
		return mat!=null and sprite.has_meta(&"stone") and mat==sprite.get_meta(&"stone") and mat.get_shader_parameter("kind")==n
	if n>=121 and n<=130: return sprite.texture is ImageTexture and sprite.texture in QUARTZ._facets
	if n>=131 and n<=140: return mat!=null and sprite.has_meta(&"crystal_surface") and mat==sprite.get_meta(&"crystal_surface") and mat.get_shader_parameter("shape")==1
	if n>=151 and n<=160: return sprite.texture==NEEDLE.blade if n==154 else sprite.texture is ImageTexture and sprite.texture in NEEDLE.pins
	if n>=161 and n<=170: return mat!=null and sprite.has_meta(&"ether_glass") and mat==sprite.get_meta(&"ether_glass")
	return false

func _verify(art, n: int, hd: bool, tag: String) -> void:
	var count := 0
	for slot in art.cursor:
		if _matches(n,art.sprites[slot],hd):
			count += 1
	var needed: int = {3:2,44:2,73:3,114:3,124:2,127:2,157:2,163:3}.get(n,1)
	_check(count>=needed,tag+" emitted %s matching parts, expected at least %s" % [count,needed])
	if n==44 and count==2 and art.state.has("rail_offset"):
		var centers := PackedVector2Array()
		for slot in art.cursor:
			var part = art.sprites[slot]
			if not _matches(n,part,hd): continue
			centers.append(Vector2(part.position.x,part.position.z)*100.0 if hd else part.position)
		_check((centers[1]-centers[0]).is_equal_approx(art.state.rail_offset),tag+" follows the cast's two rails")

func _span(art, n: int, hd: bool) -> float:
	var length := 0.0
	for i in art.cursor:
		var part = art.sprites[i]
		if not _matches(n,part,hd): continue
		if n>=161 and n<=170:
			var shape: int = int(part.get_meta(&"ether_glass").get_shader_parameter("ink").x)
			if shape==7: continue # The wake covers the travelled distance.
		var axis: float = part.transform.basis.x.length() if hd else part.transform.x.length()
		if (n>=41 and n<=50) or (n>=131 and n<=140):
			axis = part.transform.basis.y.length() if hd else part.transform.y.length()
		length = maxf(length,axis)
	return length

# Representative active poses for shapes whose game-space extents are
# settled by the motion controller, not by the projectile painter.
func _area_span(parent, n: int, hd: bool, scale: float, s: Dictionary) -> float:
	var a: Vector2 = s.origin
	var b: Vector2 = s.pos
	s.radius *= scale
	s.extent *= scale
	s.width = 28.*scale
	s.left = .75
	s.dim = false
	s.wake = .14
	s.points = [a,b]
	match floori((n-1)/10.0):
		0:
			s.points.clear()
		1: s.form = "spill"
		2: s.form = "wall"
		3:
			s.form = "hammer"
			s.height = 48.
		4:
			s.form = "ray"
			s.flash = .27
			s.height = 78.
		5:
			s.form = "drop"
			s.height = 55.
			s.age = .09
			s.points.clear()
		6:
			s.form = "line"
			s.points = [a,a+(b-a)*scale]
		7:
			s.inflate = 1.
		10:
			s.form = "spike"
			s.age = .115
			s.sites = [b]
			s.crest = [a,b]
			s.wake = .0
			s.dim = n==109
			if n==102: s.points = [a,b,a,b,a,b]
		13:
			s.form = "ray"
			if n==140: s.age = .43
		17:
			s.beat_at = .18
			s.heavy = false
			s.trip = .38
			s.tension = .4
			s.links = [{"a":a,"b":b,"wing":0,"bend":.5}]
	NATIVE._start(parent,{"event":"distill","state":s},hd)
	var art = parent.get_child(-1).paint
	var span := 0.
	for i in art.cursor:
		var sprite = art.sprites[i]
		if n>=171:
			if not sprite.has_meta(&"ether_silk"): continue
			var ribbon: ShaderMaterial = sprite.get_meta(&"ether_silk")
			span = ribbon.get_shader_parameter(&"body_scale")
			break
		if n==8 and not _matches(n,sprite,hd): continue
		if n>=41 and n<=50 and not _matches(n,sprite,hd): continue
		if n>=131 and n<=140 and n!=133 and not _matches(n,sprite,hd): continue
		if n>=101 and n<=110 and n!=109:
			var crystal: ShaderMaterial = sprite.get_meta(&"crystal_surface",null) if sprite.has_meta(&"crystal_surface") else null
			if not crystal or crystal.get_shader_parameter(&"shape") not in [0,6]: continue
		if n>=31 and n<=40 and (sprite.texture!=NATIVE.SHEET or int(sprite.frame/12.0)!=30): continue
		var thickness := (n>=21 and n<=30) or (n>=41 and n<=50) or (n>=61 and n<=70) or (n>=131 and n<=140 and n!=133)
		if thickness: span = sprite.transform.basis.y.length() if hd else sprite.transform.y.length()
		else: span = sprite.transform.basis.x.length() if hd else sprite.transform.x.length()
		break
	art.host.free()
	return span

func _native_span(parent, p, n: int, hd: bool, scale: float, spray := false) -> float:
	var a := Vector2(35,30)
	var b := Vector2(139,30)
	if n==0:
		p.setup({"skill_id":"quality_contact_fx","event":"bolt_flight","from":a,"target":b,
			"state":{"body_scale":scale,"direction":Vector2.RIGHT,"visual_branch":0,"pos":b,"origin":a,
			"attribute":"以太","finished":false}})
		p.time = 0
		p.render(.18)
		return _span(p,n,hd)
	var s := {"number":n,"origin":a,"goal":b+Vector2.RIGHT*32,"pos":b,"dir":Vector2.RIGHT,"axis":Vector2.RIGHT,
		"elapsed":.18,"age":.18,"extent":38.0,"radius":27.0,"progress":.4,"body_scale":scale,
		"points":[],"power":1.0,"roll":1.7,"form":"ball","phase":0,"radial":false,"charge":1.0}
	if MOTION.scales_extent(n,floori((n-1)/10.0)):
		if (n>=11 and n<=19) or (n>=81 and n<=90):
			s.radius *= scale
			s.extent *= scale
		else:
			return _area_span(parent,n,hd,scale,s)
	if n==2: s.form = "ring"
	if n==4:
		for i in 4: s.points.append(b+Vector2.from_angle(PI*i*.5)*32*scale)
	if n==6:
		s.form = "fuse"
		s.points = [a,b+Vector2.RIGHT*30]
	if n in [3,72,73,114,124,153,157]:
		var offset := Vector2.DOWN*26*(scale if n in [3,72] else 1.)
		s.points = [b-offset,b+offset]
		if n in [73,114,153]: s.points.append(b)
	if (n>=11 and n<=20) or (n>=81 and n<=100):
		s.travel = .48
		s.form = "bottle"
	if spray:
		s.spray = .13
		s.points = [b-Vector2(14,32),b-Vector2(36,0),b-Vector2(14,-32)]
	NATIVE._start(parent,{"event":"distill","state":s},hd)
	var art = parent.get_child(-1).paint
	var length := _span(art,n,hd)
	if n==2:
		var ring = art.host.get_meta(&"_fire_ribbon")
		length = absf(ring.feet[0].z)
	art.host.free()
	return length

func _ratios(p, n: int, hd: bool, tag: String) -> void:
	var base := _span(p,n,hd)
	for k in [1.55,.60]:
		p.state.body_scale = k
		if MOTION.scales_extent(n,floori((n-1)/10.0)): p.state.extent = 38.*k
		p.render(0.)
		var value := _span(p,n,hd)
		_check(base>0. and is_equal_approx(value,base*k),"%s: scaled %s × %s into %s" % [tag,base,k,value])
	p.state.body_scale = 1.
	p.state.extent = 38.

# The impact receives the scaled body or core once. The contact span is
# already settled, while the membrane's height retains its cast multiplier.
func _contacts(parent, hd: bool) -> void:
	# A 34px twin stamp shrinks below the normal 30px flash threshold.
	# Even then it must play the stamp landing, with the same duration.
	for k in [1.,1.55,.60]:
		var hit := {"number":34,"form":"impact","body_scale":k}
		NATIVE._start(parent,{"event":"distill_hit","state":hit,"radius":34.*k},hd)
		var art = parent.get_child(-1).paint
		_check(art.cursor>=2 and is_equal_approx(art.end_time,.35),"twin stamp keeps impact")
		art.host.free()
	for n in [72,75,79,119,120]:
		var baseline := 0.0
		for k in [1.,1.55,.60]:
			var s := {"number":n,"dir":Vector2.RIGHT,"body_scale":k,"core":22*k,"roll":.8,"age":.4,
				"extent":38*k,"phase":0,"contact":Vector2.ZERO,"points":[Vector2.DOWN*36*k,Vector2.UP*36*k]}
			if n<100: s.bubble_pop = true
			else: s.stone_crack = true
			NATIVE._start(parent,{"event":"distill_hit","state":s,"radius":22*k if n<100 else 84.},hd)
			var art = parent.get_child(-1).paint
			var span := _span(art,n,hd)
			if n==72:
				var film: Vector4 = art.sprites[0].get_meta(&"bubble_film").get_shader_parameter(&"film")
				_check(is_equal_approx(film.x,36*k) and is_equal_approx(film.y,16.5*k),"water membrane dimensions at impact")
			if k==1.: baseline = span
			_check(span>0 and is_equal_approx(span,baseline*k),"impact body %d × %.2f" % [n,k])
			art.host.free()

func _thread(parent, hd: bool) -> void:
	var state := {"number":180,"age":.4,"beat_at":.4,"heavy":true,"trip":.3,"tension":.4,"power":1.,
		"links":[{"a":Vector2(20,10),"b":Vector2(150,50),"wing":0,"bend":1.}]}
	NATIVE._start(parent,{"skill_id":CHART.from_number(180),"event":"distill","state":state},hd)
	var art = parent.get_child(-1).paint
	var thread: ShaderMaterial = art.sprites[0].get_meta(&"ether_silk")
	var base: float = thread.get_shader_parameter("timeline").y
	state.sweep_scale = 1.40
	art.sample(.01)
	_check(thread.get_shader_parameter("timeline").y>base,"third beat widens with area_up")
	state.heavy = false
	art.sample(.01)
	_check(is_equal_approx(thread.get_shader_parameter("timeline").y,base),"light beat stays narrow")
	art.host.free()
	for k in [1.55,.60]:
		var snap := {"number":178,"thread_snap":true,"start":Vector2.ZERO,"end":Vector2(100,0),
			"bend":.5,"charged":true,"wing":0,"body_scale":k,"velocity_scale":2.-k}
		NATIVE._start(parent,{"event":"distill_hit","state":snap},hd)
		var tail = parent.get_child(-1).paint
		var mat: ShaderMaterial = tail.sprites[0].get_meta(&"ether_silk")
		_check(is_equal_approx(mat.get_shader_parameter(&"body_scale"),k),"thread snap keeps size")
		_check(is_equal_approx(tail.end_time,.22/(2.-k)),"thread snap keeps pace")
		tail.host.free()

func _projection(hd: bool) -> void:
	var p := PAINTER.new()
	var parent: Node = Node3D.new() if hd else Node2D.new()
	root.add_child(parent)
	if hd: p.world = parent
	else: p.canvas = parent
	for host: String in CHART.ids()+["magic_bolt"]:
		var n := CHART.number(host)
		var scalable := RUNES.supports(host,"enlarge")
		_check(scalable==(n<=180 and not (n>=91 and n<=100) and not (n>=141 and n<=150)),host+" size eligibility")
		_check(scalable==RUNES.supports(host,"shrink"),host+" shape rune compatibility")
		if scalable:
			if not hd: scaled_hosts+=1
			var size := _native_span(parent,p,n,hd,1.)
			for k in [1.55,.60]:
				var value := _native_span(parent,p,n,hd,k)
				_check(size>0. and is_equal_approx(value,size*k),"%s native %s × %s into %s" % [host,size,k,value])
			if n==166:
				var drop := _native_span(parent,p,n,hd,1.,true)
				for k in [1.55,.60]:
					_check(drop>0. and is_equal_approx(_native_span(parent,p,n,hd,k,true),drop*k),"orb backwash keeps size")
		for rune in ["volley","rapid","pierce","bounce","reversal","orbit"]:
			if not RUNES.supports(host,rune): continue
			cases += 1
			var orbit: bool = rune=="orbit"
			var at := Vector2(148,104)
			var source := Vector2(12,78)
			var state := {"host":host,"rune":rune,"dir":source.direction_to(at),"pos":at,"duration":1.2,
				"length_left":120.0,"phase":.45,"flight":1.0,"seconds":.8,"body_active":false,
				"samples":[source,at],"extent":38.0}
			if n==44: state.rail_offset = Vector2(0,76)
			var tag := "%s %s %s" % [host,rune,"3D" if hd else "2D"]
			p.setup({"skill_id":"quality_rune_fx","event":"path_orbit" if orbit else "path_flight",
				"from":source,"target":Vector2(300,132),"state":state})
			p.time = 0
			for i in 2:
				state.crowded = i>0
				p.render(.08)
				_verify(p,n,hd,tag)
				if scalable: _ratios(p,n,hd,tag)
			state.finished = true
			_check(not p.render(.01),tag+" retires when its route finishes")
			if orbit and n>0:
				var carrier := {"number":n,"origin":source,"pos":at,"dir":state.dir,"axis":state.dir,
					"extent":38.0,"radius":38.0,"circling":true,"orbit_progress":.45,"points":[],"power":1.0}
				var info := {"skill_id":host,"event":"distill","state":carrier}
				NATIVE._start(parent,info,hd)
				var paint = parent.get_child(-1).paint
				paint.sample(.08)
				_verify(paint,n,hd,tag+" native")
				paint.host.free()
	_contacts(parent,hd)
	_thread(parent,hd)
	parent.free()

func _run() -> void:
	var logger := LOG.new()
	OS.add_logger(logger)
	_check(ICONS.ORDER==RUNES.ALL_RUNES,"icon order follows the draft table")
	_check(ICONS.CUTS.size()==RUNES.ALL_RUNES.size(),"no stale artwork")
	for key in RUNES.ALL_RUNES:
		var mark := ICONS.raster(key)
		_check(mark!=null and mark.get_used_rect().has_area(),key+" missing artwork")
	_check(ICONS.CUTS.enlarge!=ICONS.CUTS.shrink,"distinct shape marks")
	_projection(false)
	_projection(true)
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--body-dir="):
			await _capture(arg.trim_prefix("--body-dir="))
	await process_frame
	OS.remove_logger(logger)
	print("RUNE_PROJECTILE_ART cases=%d scaled_hosts=%d checks=%d failures=%d engine_errors=%d" % [cases,scaled_hosts,checks,failures,logger.errors])
	quit(int(failures+logger.errors>0))

# Optional screenshots at a fixed frame after release. The leading object
# should travel a different distance, but keep the skill's original artwork.
func _capture(folder: String) -> void:
	if DisplayServer.get_name()=="headless" or not folder.is_absolute_path() or DirAccess.make_dir_recursive_absolute(folder)!=OK:
		_check(false,"capture needs a graphical backend and a writable absolute directory")
		return
	var stage = load("res://scenes/skill_test_stage.tscn").instantiate()
	var combat: bool = stage.combat
	stage.set_script(load("res://tests/rune_matrix_stage_fixture.gd"))
	stage.combat = combat
	root.add_child(stage)
	stage.set_physics_process(false)
	stage.player.set_physics_process(false)
	stage._build_panel.hide()
	stage.crit_chance = 0.
	for n in [1,2,4,7,8,11,20,21,31,41,51,61,71,74,75,80,81,101,111,113,121,131,151,161,168,171,180,0]:
		var host: String = "magic_bolt" if n==0 else CHART.from_number(n)
		var sample_frame: int = {8:9,21:12,61:10,74:12,101:10,168:15}.get(n,5)
		for rune in ["base","enlarge","shrink"]:
			var bindings := [] if rune=="base" else [{"rune":rune,"level":3,"host":host,"slot":0}]
			if not stage.configure_rune_trial(host,bindings,false,"group",false,false):
				_check(false,"cannot equip "+host+" "+rune)
				continue
			stage.trace.clear()
			stage.until_attack = 0.
			var offsets := [Vector2(208,0),Vector2(222,100),Vector2(232,-104),Vector2(140,200),Vector2(140,-200)]
			if n==0: offsets[0] = Vector2(132,0)
			if n in [20,31]: offsets[0] = Vector2(121,0)
			if n==168: offsets[0] = Vector2(68,0)
			for i in stage.enemies.size():
				stage.enemies[i].body.position = stage.player.position+offsets[i]
				stage.enemies[i].hp = 2000.
				stage.enemies[i].max_hp = 2000.
			var first := -1
			var landed := -1
			for i in 150:
				stage._physics_process(1./60.)
				await RenderingServer.frame_post_draw
				if first<0 and stage.build_casts.has(host):
					first = i
					if n in [11,81]:
						for shot in stage.test_skills().active:
							if shot.get("number",0)==n:
								landed = first+ceili(float(shot.travel)*60)+4
								break
				if first>=0 and i-first==sample_frame:
					var path := folder.path_join("%s-%03d.png"%[rune,n])
					_check(root.get_texture().get_image().save_png(path)==OK,path)
					if landed<0: break
				if landed>=0 and i==landed:
					var path := folder.path_join("%s-%03d-landed.png"%[rune,n])
					_check(root.get_texture().get_image().save_png(path)==OK,path)
					break
			if n in [11,81]: _check(landed>0 and landed<150,"bottle landing "+host+" "+rune)
			_check(first>=0,"no release "+host+" "+rune)
	stage.free()

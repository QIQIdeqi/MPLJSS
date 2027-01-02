extends SceneTree
## Godot resource/texture pixel parity, not a GUI or player acceptance.
## Run from the integrated project with a fresh isolated user-data directory:
## godot --headless --path . --script res://tests/status_badge_layers_smoke.gd -- --migration-test
## Optional absolute STATUS_BADGE_EVIDENCE produces actual rendered texture contact sheets.
const BADGE := preload("res://ui/combat/status_badge.gd")
const MASK := [preload("res://art/ui/combat/status_badges/background_masks/down.png"), preload("res://art/ui/combat/status_badges/background_masks/up.png")]
const FRAME := [preload("res://art/ui/combat/status_badges/frames/down.png"), preload("res://art/ui/combat/status_badges/frames/up.png")]
const NAMES := ["spark","reserve","armor","film","damage","haste","ice","burn","fracture","slow","bind"]
const ART := [
	preload("res://art/ui/combat/status_badges/glyphs/spark.png"),
	preload("res://art/ui/combat/status_badges/glyphs/reserve.png"),
	preload("res://art/ui/combat/status_badges/glyphs/armor.png"),
	preload("res://art/ui/combat/status_badges/glyphs/film.png"),
	preload("res://art/ui/combat/status_badges/glyphs/damage.png"),
	preload("res://art/ui/combat/status_badges/glyphs/haste.png"),
	preload("res://art/ui/combat/status_badges/glyphs/ice.png"),
	preload("res://art/ui/combat/status_badges/glyphs/burn.png"),
	preload("res://art/ui/combat/status_badges/glyphs/fracture.png"),
	preload("res://art/ui/combat/status_badges/glyphs/slow.png"),
	preload("res://art/ui/combat/status_badges/glyphs/bind.png")]
# Approved art contract, independent of the production dictionaries.
const TINTS := ["302727","19352f","1e3041","342944","3b3028","1d3836","182f45","40252b","37243f","293444","3c293d"]
var checks := 0
var failures := 0
var nearest_modes := [true,true]

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, note: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(note)

func rgba(texture: Texture2D) -> Image:
	var img := texture.get_image()
	if img.is_compressed():
		check(img.decompress() == OK,"source texture decompresses")
	img.convert(Image.FORMAT_RGBA8)
	return img

func valid_layer(img: Image, label: String) -> void:
	var opaque := 0
	var transparent := 0
	var fractional := 0
	check(img.get_size() == Vector2i(32,32),label + " native dimensions")
	for y in img.get_height():
		for x in img.get_width():
			var a := img.get_pixel(x,y).a
			if a == 1.0:
				opaque += 1
			elif a == 0.0:
				transparent += 1
			else:
				fractional += 1
	check(opaque > 0 and transparent > 0 and fractional == 0,label + " nonempty binary alpha")

func reference(mask: Image, frame: Image, glyph: Image, tint: Color, source_up: bool, up: bool, note: String) -> Image:
	var target := Image.create(32,32,false,Image.FORMAT_RGBA8)
	var shifted := 0
	var original := 0
	var covered := 0
	var outside := 0
	var delta := 4*(int(up)-int(source_up))
	# Check the authored opaque foreground reaches the actual interior without
	# clipping; do not silently accept pixels covered by a frame.
	for y in 32:
		for x in 32:
			if glyph.get_pixel(x,y).a == 0.0:
				continue
			original += 1
			var yy := y + delta
			if yy < 0 or yy >= 32:
				continue
			shifted += 1
			if frame.get_pixel(x,yy).a != 0.0:
				covered += 1
			if mask.get_pixel(x,yy).a != 1.0:
				outside += 1
	check(shifted == original and covered == 0 and outside == 0,note + " full foreground inside the real plate")
	# Independent precedence: sample the highest visible layer first.
	for y in 32:
		for x in 32:
			var c := frame.get_pixel(x,y)
			if c.a == 0.0:
				var gy := y-delta
				if gy >= 0 and gy < 32:
					c = glyph.get_pixel(x,gy)
				if c.a == 0.0:
					c = Color(tint.r,tint.g,tint.b,mask.get_pixel(x,y).a)
			target.set_pixel(x,y,c)
	return target

func nearest(native: Image, large: Image) -> void:
	# Validate one consistent nearest-neighbor mapping across every pixel and
	# every texture, without invoking production resize or accepting arbitrary
	# source colors. Godot versions may use corner or pixel-center sampling.
	for y in 48:
		for x in 48:
			var c := large.get_pixel(x,y)
			if nearest_modes[0] and c != native.get_pixel(floori(x*32.0/48.0),floori(y*32.0/48.0)):
				nearest_modes[0] = false
			if nearest_modes[1] and c != native.get_pixel(floori((x+0.5)*32.0/48.0),floori((y+0.5)*32.0/48.0)):
				nearest_modes[1] = false

func gray(img: Image) -> Image:
	var result := img.duplicate() as Image
	for y in img.get_height():
		for x in img.get_width():
			var c := img.get_pixel(x,y)
			var l := c.r*0.2126+c.g*0.7152+c.b*0.0722
			result.set_pixel(x,y,Color(l,l,l,c.a))
	return result

func silhouette_difference(a: Image, b: Image) -> int:
	var different := 0
	for y in 32:
		for x in 32:
			if a.get_pixel(x,y).a != b.get_pixel(x,y).a:
				different += 1
	return different

func run() -> void:
	if not OS.get_cmdline_user_args().has("--migration-test"):
		quit(2)
		return
	var masks: Array[Image] = []
	var frames: Array[Image] = []
	for mode in 2:
		masks.append(rgba(MASK[mode]))
		frames.append(rgba(FRAME[mode]))
		valid_layer(masks[mode],"mask %d" % mode)
		valid_layer(frames[mode],"frame %d" % mode)
	check(masks[0].get_data() != masks[1].get_data() and frames[0].get_data() != frames[1].get_data(),
		"positive and negative use different authored plates and frames")
	var native_sheet := Image.create(32*NAMES.size(),64,false,Image.FORMAT_RGBA8)
	var large_sheet := Image.create(48*NAMES.size(),96,false,Image.FORMAT_RGBA8)
	var gray_sheet := Image.create(96,96,false,Image.FORMAT_RGBA8)
	var actual: Array[Texture2D] = []
	for i in NAMES.size():
		var kind: String = NAMES[i]
		var glyph := rgba(ART[i])
		valid_layer(glyph,kind)
		for mode in 2:
			var up := bool(mode)
			var note := "%s polarity=%s" % [kind,str(up)]
			var ref := reference(masks[mode],frames[mode],glyph,Color(TINTS[i]),i<6,up,note)
			var small := BADGE.texture(kind,up,true)
			var large := BADGE.texture(kind,up,false)
			check(small != large and small == BADGE.texture(kind,up,true) and large == BADGE.texture(kind,up,false),note + " cache identity per key")
			check(not actual.has(small) and not actual.has(large), note + " independent glyph/polarity/size keys")
			actual.append(small)
			actual.append(large)
			var si := rgba(small)
			var li := rgba(large)
			var geometry := si.get_size()==Vector2i(32,32) and li.get_size()==Vector2i(48,48)
			check(geometry,note + " actual native/large texture sizes")
			if not geometry:
				continue
			check(si.get_data()==ref.get_data(),note + " exact all 1024 independently composed RGBA pixels")
			nearest(si,li)
			var center := Vector2(150,100)
			check(BADGE.icon_rect(center,{"kind":kind,"up":up},true)==Rect2(134,84,32,32)
				and BADGE.icon_rect(center,{"kind":kind,"up":up},false)==Rect2(126,76,48,48), note + " icon hit bounds match painted textures")
			native_sheet.blit_rect(si,Rect2i(0,0,32,32),Vector2i(i*32,mode*32))
			large_sheet.blit_rect(li,Rect2i(0,0,48,48),Vector2i(i*48,mode*48))
			if kind in ["damage","burn"]:
				var gx := 0 if kind == "damage" else 48
				gray_sheet.blit_rect(gray(li),Rect2i(0,0,48,48),Vector2i(gx,mode*48))
	check(nearest_modes.has(true),"48px uses one exact nearest-neighbor mapping for every icon/pixel")
	# Remove the normal positive/negative vertical offset before comparing
	# the actual foreground shape. This avoids confusing frame color with
	# a genuinely different sword/fire silhouette.
	var damage := rgba(ART[4])
	var burn := rgba(ART[7])
	var burn_aligned := Image.create(32,32,false,Image.FORMAT_RGBA8)
	burn_aligned.blit_rect(burn,Rect2i(0,0,32,28),Vector2i(0,4))
	check(silhouette_difference(damage,burn_aligned)>0,"damage and burn have distinct aligned source alpha silhouettes")
	for up in [false,true]:
		check(gray(rgba(BADGE.texture("damage",up,false))).get_data()!=gray(rgba(BADGE.texture("burn",up,false))).get_data(),
			"sword and flame remain distinguishable in actual same-polarity grayscale texture")
		for small in [false,true]:
			check(BADGE.texture("no-such-glyph",up,small) == BADGE.texture("spark",up,small),
				"unknown visual kind shares spark cache, never creates an extra texture")
	var directory := OS.get_environment("STATUS_BADGE_EVIDENCE")
	if not directory.is_empty():
		if not directory.is_absolute_path() or DirAccess.make_dir_recursive_absolute(directory) != OK:
			push_error("STATUS_BADGE_EVIDENCE must be an explicitly isolated absolute output directory")
			quit(2)
			return
		check(native_sheet.save_png(directory.path_join("actual-native-32.png")) == OK,"save actual native texture contact sheet")
		check(large_sheet.save_png(directory.path_join("actual-nearest-48.png")) == OK,"save actual 48px contact sheet")
		check(gray_sheet.save_png(directory.path_join("actual-damage-burn-gray-48.png")) == OK,"save actual grayscale texture evidence")
	print("STATUS_BADGE_LAYERS checks=%d failures=%d nearest_modes=%s" % [checks,failures,str(nearest_modes)])
	quit(int(failures > 0))

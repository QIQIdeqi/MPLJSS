extends RefCounted
## The host owns every dependency. A model or save cannot supply a file name.
const ICONS := preload("res://scripts/hd2d/spell_icons.gd")
const PAINT := preload("res://scripts/fx/distillery_paint.gd")
const PALETTE := preload("res://scripts/fx/skill_family_palette.gd")
const EXTRA := preload("res://scripts/simple_family_sheets.gd").SHEETS
const BASIC := preload("res://scripts/eleven_pixelfx_sheets.gd").SHEETS
const HIT := preload("res://audio/S_EnemyHit.wav")
const PLAN := preload("res://scripts/ai/prayer/plan.gd")
const CATALOG := preload("res://scripts/skills/quality_skill_catalog.gd")
const FRAMES := [Vector2i(768,3072),Vector2i(1536,896),Vector2i(768,512)]
const ACCENTS := {"star":"star_spark","tide":"water_crown","crystal":"crystal_splinter","aether":"aether_knot"}
const VERSION := 1

static func verify_native() -> bool:
	var sources := [PAINT.SHEET,PAINT.BURSTS,PAINT.EMBER]
	for i in sources.size():
		var atlas: Texture2D = sources[i]
		if not is_instance_valid(atlas) or Vector2i(atlas.get_size()) != FRAMES[i]:
			return false
	if not _resources_valid([ICONS.GLYPHS,PAINT.HD_ATLAS.INK]):
		return false
	var size := Vector2i(ICONS.GLYPHS.get_size())
	if size.x%ICONS.COLUMNS!=0 or size.x*ICONS.FAMILIES.size()!=size.y*ICONS.COLUMNS:
		return false
	return is_instance_valid(ICONS.FLASKS) and ICONS.FLASKS.get_width() >= ICONS.VIAL*ICONS.COLUMNS \
		and ICONS.FLASKS.get_height() >= ICONS.VIAL*ICONS.FAMILIES.size()

static func _pixels(image: Image) -> String:
	var hash := HashingContext.new()
	hash.start(HashingContext.HASH_SHA256)
	hash.update(image.get_data())
	return hash.finish().hex_encode()

static func _dependencies(n: int) -> Array:
	# Mirror the extra sheet / material owners used by DistilleryPaint.
	const RING := preload("res://scripts/fx/distillery_seal.gd").RING
	if n==40:
		return [RING]
	if n>=151 and n<=160 and n!=157:
		return []
	match floori((n-1)/10.0):
		1: return [PAINT.VIAL]
		7:
			const B := preload("res://scripts/fx/distillery_bubble.gd")
			return [B.FILM,B.HD,B.FLAT]
		8:
			const A := preload("res://scripts/fx/distillery_acid.gd")
			return [A.VIAL,A.ACID,A.SPRAY,A.CROWN,A.HD,A.FLAT]
		9:
			const M := preload("res://scripts/fx/distillery_pool_ink.gd")
			return [PAINT.TIDE_VIAL,M.MIST,M.CLOUD,M.HD,M.CANVAS]
		11:
			const S := preload("res://scripts/fx/distillery_stone.gd")
			return [S.PLANE,S.HD,S.FLAT]
		10,12,13,14:
			const C := preload("res://scripts/fx/distillery_crystal.gd")
			return [C.PLANE,C.HD,C.FLAT,RING] if n==133 else [C.PLANE,C.HD,C.FLAT]
		16:
			const O := preload("res://scripts/fx/distillery_orb.gd")
			return [O.PLANE,O.HD,O.FLAT]
		15,17:
			const T := preload("res://scripts/fx/distillery_thread.gd")
			return [T.PLANE,T.SPATIAL,T.FLAT]
	return []

static func _resources_valid(items: Array) -> bool:
	for item in items:
		if item is Texture2D and item.get_width()>0 and item.get_height()>0:
			continue
		if item is Shader and not item.code.is_empty():
			continue
		return false
	return true

# These textures are constructed by the original painters at runtime.
# Verify the live frames, including every phase, before publishing a reference.
static func _frame_set(frames: Array, count: int, size: Vector2i) -> bool:
	if frames.size()!=count:
		return false
	for frame in frames:
		if not frame is Texture2D or Vector2i(frame.get_size())!=size:
			return false
		var img: Image = frame.get_image()
		if img==null or not img.get_used_rect().has_area():
			return false
	return true

static func _baked(n: int, sizes: Dictionary) -> bool:
	if n>=121 and n<=130:
		const Q := preload("res://scripts/fx/distillery_quartz.gd")
		Q._prepare()
		if not _frame_set(Q._facets,8,Vector2i(32,12)) or not _frame_set([Q._edge],1,Vector2i(96,32)) \
				or not _frame_set([Q._sweep],1,Vector2i(40,40)):
			return false
		sizes.quartz = [8,32,12]
		sizes.edge = [96,32]
		sizes.sweep = [40,40]
	if n>=141 and n<=150:
		const G := preload("res://scripts/fx/distillery_guard.gd")
		G._prepare()
		var size := Vector2i(32*G.Cut.COUNT,64*G.Hue.COUNT)
		if not _frame_set([G._sheet],1,size):
			return false
		sizes.guard = [size.x,size.y]
	if n>=151 and n<=160:
		const N := preload("res://scripts/fx/distillery_needle.gd")
		N._bake()
		if not _frame_set(N.pins,8,Vector2i(76,18)) or not _frame_set([N.blade],1,Vector2i(36,58)):
			return false
		sizes.needle = [8,76,18]
		sizes.blade = [36,58]
	if n>=181 and n<=200:
		const S := preload("res://scripts/fx/distillery_support.gd")
		S._prepare()
		if not _frame_set([S._sheet],1,Vector2i(32*S.Cut.COUNT,32)):
			return false
		sizes.support = [32*S.Cut.COUNT,32]
		if n==186:
			S.prepare_pond()
			if not _frame_set([S._water],1,Vector2i(96,96)):
				return false
			sizes.pond = [96,96]
	return true

static func requirements(base: Dictionary, design: Dictionary) -> Dictionary:
	var effects := ["cast_glint"]
	var damage: bool = base.primary in ["damage","shield"]
	if damage:
		effects.append_array(["contact_spark","contact_burst",ACCENTS[base.family]])
	if base.primary=="heal" or design.contact.contains("heal"):
		effects.append("aether_life")
	if base.primary=="control":
		effects.append("water_vapour")
	if design.contact.contains("push") or design.contact.contains("pull"):
		effects.append("stone_fault" if base.family=="crystal" else "water_jet")
	return {"contact":effects, "audio":"enemy_hit" if damage else "none",
		"windup":design.charge!="instant","motion":int(base.number),"remote_assets":0,"scripts":0}

static func _verified_layers(base: Dictionary, design: Dictionary) -> Dictionary:
	var needs := requirements(base,design)
	if needs.audio=="enemy_hit" and (HIT==null or HIT.get_length()<=0.0):
		return {}
	var materials := _dependencies(needs.motion)
	if not _resources_valid(materials):
		return {}
	var sizes := {}
	if not _baked(needs.motion,sizes):
		return {}
	for key in needs.contact:
		var src: Texture2D = EXTRA.get(key,BASIC.get(key))
		if not is_instance_valid(src):
			return {}
		var tex := PALETTE.texture_for(src,base.attribute)
		if not is_instance_valid(tex) or tex.get_size()!=src.get_size() or tex.get_width()%6!=0 or tex.get_height()%4!=0:
			return {}
		sizes[key] = [tex.get_width(),tex.get_height()]
	needs.sizes = sizes
	needs.dependencies = materials.map(func(res): return res.resource_path.get_file())
	return needs

# Catch missing *known* dependencies before any request. Choices that
# depend on the returned design are checked again as one immutable bundle.
static func ready_for(actions: Array) -> bool:
	if not verify_native() or actions.is_empty() or actions.size()>3:
		return false
	for action in actions:
		if not action is String or not CATALOG.SKILLS.has(action):
			return false
		var base := CATALOG.definition(action)
		if _verified_layers(base,{"contact":"native","charge":"instant"}).is_empty():
			return false
		if ICONS.glyph(action)==null or ICONS.flask(action)==null:
			return false
	return true

static func manifest(action: String, d: Dictionary) -> Dictionary:
	if not CATALOG.SKILLS.has(action) or not verify_native() or not PLAN.TONES.has(d.get("tone")) \
			or not PLAN.RECIPE.CONTACTS.has(d.get("contact")) or not PLAN.RECIPE.HOLD_MS.has(d.get("charge")):
		return {}
	var base := CATALOG.definition(action)
	var layers := _verified_layers(base,d)
	if layers.is_empty():
		return {}
	var icon := ICONS.marked(action,PLAN.TONES[d.tone],d.contact)
	if icon==null or Vector2i(icon.get_size())!=Vector2i(48,48):
		return {}
	var image := icon.get_image()
	if image==null or image.get_size()!=Vector2i(48,48) or image.get_used_rect().size.x<12 or image.get_used_rect().size.y<12:
		return {}
	var signature := _pixels(image)
	var bottle := ICONS.compose_flask(action,icon)
	if bottle==null or Vector2i(bottle.get_size())!=Vector2i(160,160):
		return {}
	var after := icon.get_image()
	if after==null or after.get_size()!=Vector2i(48,48) or _pixels(after)!=signature:
		return {}
	var vial := bottle.get_image()
	if vial==null or vial.get_used_rect().size.x<44 or vial.get_used_rect().size.y<44:
		return {}
	return {"v":VERSION,"icon":"apothecary","vial":"workshop","motion":"distillery","contact":"native",
		"glyph_sha":signature,"vial_sha":_pixels(vial),"layers":layers,
		"number":CATALOG.number(action),"tone":d.tone,"action_hash":PLAN.digest(base)}

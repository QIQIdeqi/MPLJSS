extends SceneTree
const CATALOG := preload("res://scripts/skills/quality_skill_catalog.gd")
const PLAN := preload("res://scripts/ai/prayer/plan.gd")
const RESOURCES := preload("res://scripts/ai/prayer/resources.gd")
const R := PLAN.RECIPE
const PROVIDER := preload("res://scripts/ai/responses.gd")
const RECORDS := preload("res://scripts/ai/records.gd")
var failed := []
var checks := 0

func check(ok: bool, why: String) -> void:
	checks += 1
	if not ok:
		failed.append(why)

func _initialize() -> void:
	call_deferred("_run")

func _trades(src: String, row: Dictionary, task: Dictionary, d: Dictionary) -> void:
	var ask: Dictionary = JSON.parse_string(task.input)
	var opts: Dictionary = ask.bottles.b0.options
	var schema: Dictionary = task.schema.properties
	check(task.name=="prayer_v2" and not ask.has("trade_table") and not "balance" in schema.gap.enum,"no provider pricing "+src)
	check(not opts.has("degree") and not opts.has("hold_ms") and opts==PLAN._choices(src),"intent only "+src)
	for attr in schema.b0.anyOf[0].properties.values():
		check(attr.type=="string","no numeric declarations "+src)
	for focus: String in opts.focus:
		for contact: String in opts.contact:
			var design := d.duplicate()
			design.focus = focus
			design.contact = contact
			var spec := design.duplicate()
			spec.erase("name")
			spec.erase("tone")
			var q := R.BALANCE.quote(row,spec)
			var actual := PLAN.compile_row(src,design,row)
			check(not actual.is_empty() and not q.is_empty(),"legal "+src)
			if actual.is_empty() or q.is_empty():
				continue
			check(q.spent<=q.allowance and q.allowance>0,"finite pricing "+src)
			check(actual.hold_ms==q.hold_ms and actual.cooldowns==q.values.cooldowns,"clock "+src)
			for field in q.values:
				check(actual[field]==q.values[field],"compiler uses allocated "+field+" "+src)
			if contact!="native":
				check(actual.move_px==q.contact.pixels and actual.slow_seconds==q.contact.slow_ms*0.001,"contact "+src)

func _connection() -> void:
	# Format probes only. No environment reads, headers, dispatch or credential logs.
	var chars := "x".repeat(12)
	check(PROVIDER.HOST=="api.openai.com" and PROVIDER.REQUEST_PATH=="/v1/responses","fixed official route")
	check(PROVIDER._header_safe("sk-"+chars+"_-09"),"direct format")
	check(PROVIDER._header_safe("["+chars+":./+=]"),"opaque format")
	check(PROVIDER._header_safe(chars) and PROVIDER._header_safe("x".repeat(1024)),"length limits")
	for bad in ["",chars.left(11),"x".repeat(1025)," "+chars,chars+" ",chars+"\n",chars+"\r\nX:1",
			chars+"\t"+chars,chars+char(1),char(127)+chars,chars+char(0x85),chars+char(0x200b)]:
		check(not PROVIDER._header_safe(bad),"unsafe header value")

func _run() -> void:
	_connection()
	check(CATALOG.ids().size() == 200, "ordinary catalog")
	check(RESOURCES.verify_native(),"native atlases+sound")
	var value := {"pressure":2,"counter":77}
	check(RECORDS.put(RECORDS.ROOT+"/test/"+PLAN.digest(value)+".json",value),"durable JSON")
	check(PLAN.digest(value)==PLAN.digest(JSON.parse_string(JSON.stringify(value))),"stable digest")
	var info := {}
	for source: String in CATALOG.ids():
		var row := CATALOG.definition(source)
		var opts := PLAN._choices(source)
		info.get_or_add(row.primary,0)
		info[row.primary] += 1
		var task := PLAN.task("停下时才出手",{"main":"fire_powder","aux":"dew","potion":""},[source])
		check(task.schema.required == ["possible","gap","b0"], "closed fields " + source)
		var d := {"name":"凝霞","tone":"dawn","when":"still","aim":"native","focus":"heavy","charge":"instant","contact":"native"}
		_trades(source,row,task,d)
		var parsed: Variant = JSON.parse_string(JSON.stringify({"possible":true,"gap":"none","b0":d}))
		var accepted := PLAN.accept([source],parsed)
		check(accepted.has(source), "parse " + source)
		var manifest := RESOURCES.manifest(source,d)
		check(not manifest.is_empty(), "assets " + source)
		if not manifest.is_empty():
			check(manifest.layers.motion==row.number and manifest.layers.remote_assets==0 and manifest.layers.scripts==0,"native package "+source)
			check("cast_glint" in manifest.layers.contact,"real motion "+source)
			var n: int = row.number
			var frames: Dictionary = manifest.layers.sizes
			check(frames.has("quartz")==(n>=121 and n<=130) and frames.has("guard")==(n>=141 and n<=150)
				and frames.has("needle")==(n>=151 and n<=160) and frames.has("support")==(n>=181)
				and frames.has("pond")== (n==186),"live painters "+source)
			check(("guard_ring.png" in manifest.layers.dependencies)==(n in [40,133]),"seal material "+source)
			if "push_slow" in opts.contact:
				var pushed := d.duplicate()
				pushed.contact="push_slow"
				var kinetic := RESOURCES.manifest(source,pushed)
				check(not kinetic.is_empty() and kinetic.glyph_sha!=manifest.glyph_sha and kinetic.vial_sha!=manifest.vial_sha,"meaningful glyph "+source)
		for focus in opts.focus:
			d.focus = focus
			var plan := PLAN.validate(source,d)
			check(not plan.is_empty(),"validate " + source)
			var compiled := PLAN.compile_row(source,plan,row)
			check(int(compiled.number)==CATALOG.number(source) and compiled.family==CATALOG.family(source),"inherit " + source)
			check(is_equal_approx(compiled.cooldowns,row.cooldowns)==(focus=="native") and compiled.cast_when=="still","cost " + source)
			check(CATALOG.definition(source) == row,"immutable " + source)
		for bad in [{"name":"res://injection"},{"degree":1},{"base_damage":1},{"heal_hp":5},{"contact_heal":5},{"contact":"heal_heal"},{"charge":600},{"charge":"infinite"},{"slow_fraction":0.8},{"hits":2},{"level":2},{"degree":true},{"degree":1.5},{"hold_ms":-1},{"hold_ms":181},{"hold_ms":true},{"contact":"slow_slow"},{"contact":["push"]},{"when":"give_gold"},{"focus":"script"},{"aim":"../../"},{"tone":null},{"url":"https://invalid.invalid"}]:
			var tampered := d.duplicate()
			tampered.merge(bad,true)
			check(PLAN.validate(source,tampered).is_empty(),"guard " + source)
	var meaning := {}
	var mark := {"name":"云烬","tone":"dawn","when":"ready","aim":"native","focus":"heavy","charge":"instant"}
	for order in R.CONTACTS:
		mark.contact=order
		var icon := RESOURCES.manifest("sk_fireball",mark)
		check(not icon.is_empty() and not meaning.has(icon.get("glyph_sha")),"legible order "+order)
		if not icon.is_empty():
			meaning[icon.glyph_sha]=order
			check(("aether_life" in icon.layers.contact)==order.contains("heal"),"recovery art "+order)
			var stamp := RESOURCES.ICONS.marked("sk_fireball",PLAN.TONES[mark.tone],order)
			var initial := stamp.get_image()
			var signature := RESOURCES._pixels(initial)
			for epoch in 2:
				var bottle := RESOURCES.ICONS.compose_flask("sk_fireball",stamp)
				check(bottle!=null and RESOURCES._pixels(bottle.get_image())==icon.vial_sha,"vial copy "+order+str(epoch))
				var live := stamp.get_image()
				check(live.get_size()==Vector2i(48,48) and initial.get_size()==live.get_size() \
					and RESOURCES._pixels(live)==signature and signature==icon.glyph_sha,"stable original stamp "+order+str(epoch))
	var task_three := PLAN.task("火".repeat(240),{"main":"fire_powder","aux":"dew","potion":"shape"},[CATALOG.ids()[0],CATALOG.ids()[1],CATALOG.ids()[2]])
	var body := PROVIDER.new()._body(task_three)
	var form: Dictionary = JSON.parse_string(body.get_string_from_utf8())
	check(body.size()>0 and body.size()<16384 and not form.store and not form.stream and not form.has("tools") and form.max_output_tokens==1024,"bounded request for three")
	check(not RESOURCES._resources_valid([null]) and not RESOURCES._resources_valid([ImageTexture.new()]),"no missing or empty art")
	check(not RESOURCES._resources_valid([Shader.new()]),"empty shader")
	var blank := ImageTexture.create_from_image(Image.create(32,32,false,Image.FORMAT_RGBA8))
	check(not RESOURCES._frame_set([blank],1,Vector2i(32,32)),"transparent procedural frame")
	const NEEDLE := preload("res://scripts/fx/distillery_needle.gd")
	var last: Texture2D = NEEDLE.pins.pop_back()
	var needle := CATALOG.from_number(151)
	check(RESOURCES.manifest(needle,mark).is_empty(),"a missing needle phase blocks publication")
	NEEDLE.pins.append(last)
	check(not RESOURCES.manifest(needle,mark).is_empty(),"restored phase validates")
	check(PLAN.safe_wish("凝霞") and not PLAN.safe_wish("x".repeat(241)) and not PLAN.safe_wish("Bearer xxx"),"wish")
	check(not RECORDS.hash_ok("a".repeat(63)+"/"), "path guards")
	print("PRAYER CONTRACT checks=", checks, " categories=",info," failed=",failed.size(), " ",failed.slice(0,5))
	quit(0 if failed.is_empty() else 1)

extends SceneTree

const SHOP := preload("res://scripts/alchemy/quality_workshop.gd")
const CAT := preload("res://scripts/skills/quality_skill_catalog.gd")
var materials: Array[String] = []
var failures := 0

func _init() -> void:
	var ids := CAT.base_ids()
	var forward := 0
	var reverse := 0
	for id: String in ids:
		var pair := SHOP.recipe(id)
		for key: String in [pair.main, pair.aux]:
			if not materials.has(key):
				materials.append(key)
		if SHOP.match_materials(pair.main, pair.aux) == id:
			forward += 1
		if SHOP.match_materials(pair.aux, pair.main) == id:
			reverse += 1
	var wrong := 0
	for a in materials:
		for b in materials:
			if SHOP.match_materials(a, b) != _scan(a, b):
				wrong += 1
	var invalid := 0
	for key in materials:
		for bad: String in [key, "", "unknown", " ", key+" ", key+":"+key, key+"|"+key, key.to_upper()]:
			if SHOP.match_materials(key,bad) != "" or SHOP.match_materials(bad,key) != "":
				invalid += 1
	if ids.size() != 20 or materials.size() != 16 or wrong or invalid or forward != ids.size() or reverse != ids.size():
		failures += 1
	print("LOOKUP ",JSON.stringify({"forward":forward, "reverse":reverse, "invalid":invalid, "wrong":wrong, "pairs":materials.size()*materials.size(), "failures":failures}))
	if OS.get_cmdline_user_args().has("--lookup-benchmark"):
		_benchmark()
	quit(failures)

func _benchmark() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 885
	var pairs: Array = []
	for i in 20000:
		var a: String = materials[rng.randi_range(0, materials.size()-1)]
		var b: String = materials[rng.randi_range(0, materials.size()-1)]
		pairs.append([a,b])
	var direct: Array[int] = []
	var indexed: Array[int] = []
	var balance := 0
	for trial in 3:
		var start := Time.get_ticks_usec()
		for pair: Array in pairs:
			if not _scan(pair[0], pair[1]).is_empty():
				balance += 1
		direct.append(Time.get_ticks_usec()-start)
		start = Time.get_ticks_usec()
		for pair: Array in pairs:
			if not SHOP.match_materials(pair[0], pair[1]).is_empty():
				balance -= 1
		indexed.append(Time.get_ticks_usec()-start)
	if balance != 0:
		failures += 1
	print("LOOKUP_US ",JSON.stringify({"seed":885, "queries":pairs.size(), "scan":direct, "index":indexed, "hit_delta":balance}))

func _scan(a: String, b: String) -> String:
	if a.is_empty() or b.is_empty() or a == b:
		return ""
	for id: String in CAT.base_ids():
		var pair := SHOP.recipe(id)
		if (pair.main == a and pair.aux == b) or (pair.main == b and pair.aux == a):
			return id
	return ""

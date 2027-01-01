extends RefCounted
## A profile stores references and counts only. Published resource bundles are
## immutable, content-addressed data. Never treat a save as a path or a script.
const SECTION := "prayer_skills"
const VERSION := 1 # Existing profile section and stock namespace.
const LEGACY := preload("res://scripts/ai/prayer/archive_v1.gd")
const PLAN := preload("res://scripts/ai/prayer/plan.gd")
const RESOURCES := preload("res://scripts/ai/prayer/resources.gd")
const RECORDS := preload("res://scripts/ai/records.gd")
const CATALOG := preload("res://scripts/skills/quality_skill_catalog.gd")

# Instance IDs may repeat across launches. Scratch profiles never inherit
# another process's receipts even if the seed and instance counter repeat.
static var _memory_session := Crypto.new().generate_random_bytes(16).hex_encode()

static func scope(profile) -> String:
	var slot: String = profile.save_path.simplify_path() if not profile.save_path.is_empty() else "memory/%s/%d/%d" % [_memory_session,profile.get_instance_id(),profile.save.get_instance_id()]
	return PLAN.digest(["workshop",slot,str(profile.workshop.seed)])

static func asset_path(owner: String, sha: String) -> String:
	if not RECORDS.hash_ok(owner) or not RECORDS.hash_ok(sha):
		return ""
	return RECORDS.ROOT + "/" + owner + "/assets/" + sha + ".json"

static func _id(sha: String) -> String:
	return "pr1_" + sha.left(32)

static func _record(owner: String, action: String, design: Dictionary, art: Dictionary, row: Dictionary, revision := PLAN.VERSION) -> Dictionary:
	var record := {"v":revision,"owner":owner,"action":action,"design":design,"resources":art,"compiled":PLAN.digest(row)}
	if revision==PLAN.VERSION:
		record.balance = PLAN.RECIPE.MODULES.receipt(action,design)
	return record

static func _reference(id: String, ref: Variant) -> bool:
	return ref is Dictionary and ref.size()==4 and ref.get("v") in [1,PLAN.VERSION] \
		and RECORDS.hash_ok(ref.get("sha")) and id==_id(ref.sha) \
		and RECORDS.hash_ok(ref.get("operation")) and RECORDS.hash_ok(ref.get("response"))

# Some earlier headless runs hashed the 64px print after resizing the
# cached glyph in place. Recover only that one reproducible representation.
# Every other field, including the vial pixels and quote, stays authoritative.
static func _prior_print(record: Dictionary) -> Dictionary:
	var design: Dictionary = record.design
	var icon := RESOURCES.ICONS.marked(record.action,PLAN.TONES[design.tone],design.contact)
	var mark := RESOURCES.ICONS.vial_stamp(icon)
	if mark==null:
		return {}
	var old := record.duplicate(true)
	old.resources.glyph_sha = RESOURCES._pixels(mark)
	return old

static func _rebuild(owner: String, action: String, design: Variant, revision: int, expected := "") -> Dictionary:
	if not design is Dictionary or not CATALOG.SKILLS.has(action):
		return {}
	var legacy := revision==1
	var d := LEGACY.translate(action,design) if legacy else PLAN.validate(action,design)
	if d.is_empty() or (not legacy and revision!=PLAN.VERSION):
		return {}
	var base := CATALOG.definition(action)
	var row := LEGACY.projection(base,design) if legacy else PLAN.compile_row(action,d,base)
	var art := RESOURCES.manifest(action,d)
	if row.is_empty() or art.is_empty():
		return {}
	var record := _record(owner,action,design,art,row,revision)
	if not expected.is_empty() and PLAN.digest(record)!=expected:
		record = _prior_print(record)
		if record.is_empty() or PLAN.digest(record)!=expected:
			return {}
	if legacy:
		LEGACY.upgrade_runtime(row)
	return {"row":row,"record":record}

static func _read_one(owner: String, id: String, ref: Variant) -> Dictionary:
	if not _reference(id,ref):
		return {}
	var data := RECORDS.read(asset_path(owner,ref.sha))
	if not data.get("action") is String or data.get("v")!=ref.v or PLAN.digest(data)!=ref.sha:
		return {}
	var pair := _rebuild(owner,data.action,data.get("design"),int(ref.v),ref.sha)
	if pair.is_empty() or data!=pair.record:
		return {}
	pair.row.id = id
	return pair.row

static func valid_section(profile) -> bool:
	var save: ConfigFile = profile.save
	return not save.has_section(SECTION) or (save.get_value(SECTION,"v",0) == VERSION \
		and save.get_value(SECTION,"owner","") == scope(profile) and save.get_value(SECTION,"records",null) is Dictionary \
		and save.get_value(SECTION,"stock",null) is Dictionary and save.get_value(SECTION,"retired",{}) is Dictionary)

static func refresh(profile) -> PackedStringArray:
	var rows := {}
	var missing := PackedStringArray()
	if valid_section(profile):
		var owner := scope(profile)
		var refs: Dictionary = profile.save.get_value(SECTION,"records",{})
		var retired: Dictionary = profile.save.get_value(SECTION,"retired",{})
		for id in refs:
			if not id is String or retired.has(id):
				continue
			var row := _read_one(owner,id,refs[id])
			if row.is_empty():
				missing.append(id)
			else:
				rows[id] = row
	else:
		missing.append(SECTION)
	CATALOG.bind_rows(profile,rows)
	return missing

# The menu may lend the exercise room a validated set of learned recipes.
# Retain only the archive section. There is no player store, save or entry
# transaction in the room, even when the last copy has already been spent.
class PracticeSource extends RefCounted:
	var save := ConfigFile.new()
	var save_path: String
	var workshop := {}
	var ids := []

static func for_practice(path: String) -> PracticeSource:
	if path.is_empty() or not FileAccess.file_exists(path):
		return null
	var data := ConfigFile.new()
	# A trial must never repair a .bak, advance a revision or migrate the slot.
	if data.load(path)!=OK or not data.has_section(SECTION):
		return null
	var state: Variant = data.get_value("workshop","state",{})
	if not state is Dictionary:
		return null
	var seed: Variant = state.get("seed",data.get_value("profile","workshop_seed",null))
	if not seed is int:
		return null
	var owner := PracticeSource.new()
	owner.save_path = path
	owner.workshop.seed = seed
	for key in ["v","owner","records","stock","retired"]:
		if data.has_section_key(SECTION,key):
			owner.save.set_value(SECTION,key,data.get_value(SECTION,key))
	if not valid_section(owner):
		return null
	refresh(owner)
	for id in owner.save.get_value(SECTION,"records",{}):
		if id is String and id.begins_with("pr1_") and CATALOG.available(id,owner):
			owner.ids.append(id)
	return owner if not owner.ids.is_empty() else null

static func merge_stock(profile, stock: Dictionary) -> void:
	if not valid_section(profile):
		return
	var extra: Variant = profile.save.get_value(SECTION,"stock",{})
	if extra is Dictionary:
		for id in extra:
			if id is String and id.begins_with("pr1_") and CATALOG.available(id,profile) and extra[id] is int and extra[id] > 0:
				stock[id] = extra[id]

static func write_stock(profile, stock: Dictionary) -> void:
	# Never silently erase quarantined entries when an unrelated bottle is used.
	var ordinary := {}
	for id in stock:
		if CATALOG.SKILLS.has(id):
			ordinary[id] = stock[id]
	profile.save.set_value("quality_skills","stock",ordinary)
	if not profile.save.has_section(SECTION) or not valid_section(profile):
		return
	var extra: Dictionary = profile.save.get_value(SECTION,"stock",{}).duplicate()
	for id in profile.save.get_value(SECTION,"records",{}):
		if not id is String or not id.begins_with("pr1_") or not CATALOG.available(id,profile):
			continue
		if stock.get(id,0) is int and stock.get(id,0) > 0:
			extra[id] = stock[id]
		else:
			extra.erase(id)
	profile.save.set_value(SECTION,"stock",extra)

# This worker receives copies of plain data only. Textures, files, Nodes and
# publication stay on the main thread. At most one worker per accepted batch.
static func _compile(jobs: Array, rows: Dictionary) -> void:
	for j: Dictionary in jobs:
		rows[j.action] = PLAN.compile_row(j.action,j.design,j.base)

static func prepare(owner: String, designs: Dictionary, provenance: Dictionary) -> Dictionary:
	if not RECORDS.hash_ok(owner) or designs.is_empty() or designs.size() > 3 \
			or not RECORDS.hash_ok(provenance.get("operation")) or not RECORDS.hash_ok(provenance.get("response")):
		return {}
	var jobs := []
	for action in designs:
		if not action is String:
			return {}
		var d := PLAN.validate(action,designs[action])
		if d.is_empty():
			return {}
		jobs.append({"action":action,"design":d,"base":CATALOG.definition(action)})
	var rows := {}
	var work := WorkerThreadPool.add_task(_compile.bind(jobs.duplicate(true),rows),true,"Alchemy definitions")
	var art := {}
	for j: Dictionary in jobs:
		art[j.action] = RESOURCES.manifest(j.action,j.design)
	if WorkerThreadPool.wait_for_task_completion(work) != OK:
		return {}
	var refs := {}
	var aliases := {}
	var entries := {}
	var projection := _projection_path(owner,provenance.operation)
	var prior: Variant = RECORDS.read(projection).get("entries",{}) if FileAccess.file_exists(projection) else {}
	if not prior is Dictionary:
		return {}
	for j: Dictionary in jobs:
		var action: String = j.action
		if not rows.has(action) or rows[action].is_empty() or rows[action].number != j.base.number or rows[action].cooldowns <= 0.0 or art[action].is_empty():
			return {}
		var data := _record(owner,action,j.design,art[action],rows[action])
		var sha := PLAN.digest(data)
		var id := _id(sha)
		if not prior.is_empty() and not prior.has(id):
			# A confirmed previous return may have staged a 64px receipt.
			# The complete projection must still match byte for byte below.
			data = _prior_print(data)
			if data.is_empty():
				return {}
			sha = PLAN.digest(data)
			id = _id(sha)
			if not prior.has(id):
				return {}
		var path := asset_path(owner,sha)
		if refs.has(id) or not RECORDS.put(path,data):
			return {}
		aliases[action] = id
		entries[id] = {"action":action,"design":j.design}
		refs[id] = {"v":PLAN.VERSION,"sha":sha,"operation":provenance.operation,"response":provenance.response}
	# Minimal reconstruction data lives with the operation. Never store the
	# wish, compiled code, copied art or a vendor payload in this manifest.
	var receipt := {"v":PLAN.VERSION,"owner":owner,"operation":provenance.operation,"response":provenance.response,"entries":entries}
	if not RECORDS.put(projection,receipt):
		return {}
	return {"owner":owner,"refs":refs,"aliases":aliases}

static func _projection_path(owner: String, operation: String) -> String:
	if not RECORDS.hash_ok(owner) or not RECORDS.hash_ok(operation):
		return ""
	return RECORDS.ROOT+"/"+owner+"/operations/"+operation+"/projection.json"

# Explicit offline repair only. The save must already point at this exact
# content. Rebuild from the recorded choices and current native assets, and
# refuse even a valid new design when its complete digest would differ.
static func repair(profile, id: String) -> bool:
	if profile.prayer_revision().is_empty() or not valid_section(profile) or profile.save.get_value(SECTION,"retired",{}).has(id):
		return false
	var ref: Variant = profile.save.get_value(SECTION,"records",{}).get(id)
	if not _reference(id,ref):
		return false
	var owner := scope(profile)
	if not _read_one(owner,id,ref).is_empty():
		profile.refresh_prayers()
		return CATALOG.available(id,profile)
	var receipt := RECORDS.read(_projection_path(owner,ref.operation))
	if receipt.size()!=5 or receipt.get("v")!=ref.v or receipt.get("owner")!=owner \
			or receipt.get("operation")!=ref.operation or receipt.get("response")!=ref.response \
			or not receipt.get("entries") is Dictionary or receipt.entries.size()>3:
		return false
	var entry: Variant = receipt.entries.get(id)
	if not entry is Dictionary or entry.size()!=2 or not entry.get("action") is String:
		return false
	var rebuilt := _rebuild(owner,entry.action,entry.get("design"),int(ref.v),ref.sha)
	if rebuilt.is_empty():
		return false
	var data: Dictionary = rebuilt.record
	if PLAN.digest(data)!=ref.sha:
		return false
	var path := asset_path(owner,ref.sha)
	var absolute := ProjectSettings.globalize_path(path)
	var quarantine := ""
	if FileAccess.file_exists(path):
		quarantine = absolute+".damaged-"+Crypto.new().generate_random_bytes(12).hex_encode()
		if DirAccess.rename_absolute(absolute,quarantine)!=OK:
			return false
	if not RECORDS.put(path,data):
		if not quarantine.is_empty() and not FileAccess.file_exists(path):
			DirAccess.rename_absolute(quarantine,absolute)
		return false
	profile.refresh_prayers()
	return CATALOG.available(id,profile)

# Called inside the existing, synchronous furnace transaction. A staged
# file alone cannot change the collection. save_profile owns the sole commit.
static func install(profile, bundle: Dictionary, actions: Array) -> bool:
	if profile.prayer_revision().is_empty() or not valid_section(profile) or bundle.get("owner") != scope(profile):
		return false
	if not bundle.get("aliases") is Dictionary or not bundle.get("refs") is Dictionary \
			or bundle.aliases.size() != actions.size() or bundle.refs.size() != actions.size() or actions.is_empty():
		return false
	var save: ConfigFile = profile.save
	var refs: Dictionary = save.get_value(SECTION,"records",{}).duplicate()
	var retired: Dictionary = save.get_value(SECTION,"retired",{}).duplicate()
	for action in actions:
		var id: Variant = bundle.aliases.get(action)
		if not id is String or not _reference(id,bundle.refs.get(id)) or bundle.refs[id].v!=PLAN.VERSION:
			return false
		var row := _read_one(bundle.owner,id,bundle.refs[id])
		if row.get("origin_action") != action:
			return false
		if refs.has(id) and (not refs[id] is Dictionary or refs[id].get("sha") != bundle.refs[id].sha):
			return false
		refs[id] = bundle.refs[id]
		retired.erase(id)
	save.set_value(SECTION,"v",VERSION)
	save.set_value(SECTION,"owner",bundle.owner)
	save.set_value(SECTION,"records",refs)
	save.set_value(SECTION,"retired",retired)
	save.set_value(SECTION,"stock",save.get_value(SECTION,"stock",{}))
	var missing := refresh(profile)
	for id in bundle.refs:
		if id in missing or not CATALOG.available(id,profile):
			return false
	return true

static func dependencies(profile, id: String) -> PackedStringArray:
	var save: ConfigFile = profile.save
	var blockers := PackedStringArray()
	if not valid_section(profile) or not save.get_value(SECTION,"records",{}).has(id):
		return PackedStringArray(["unknown"])
	if save.get_value(SECTION,"stock",{}).get(id,0) != 0:
		blockers.append("stock")
	if id in save.get_value("quality_skills","loadout",[]):
		blockers.append("loadout")
	var active: Dictionary = save.get_value("quality_run","active",{})
	if not active.is_empty() and (id in save.get_value("entry","skill_copies",[]) or save_refers(active,id)):
		blockers.append("battle")
	var ledger: Dictionary = save.get_value("star_workshop","state",{}).duplicate(true)
	for group in ["personal","samples","gifted"]:
		if ledger.get(group,{}).get(id,0) == 0:
			ledger.get(group,{}).erase(id)
	if save_refers(ledger,id) or save_refers(save.get_value("star_workshop","draft",{}),id):
		blockers.append("talent")
	return blockers

static func save_refers(value: Variant, id: String) -> bool:
	if value is Dictionary:
		return value.has(id) or save_refers(value.values(),id)
	if value is Array or value is PackedStringArray:
		for item in value:
			if save_refers(item,id):
				return true
		return false
	return (value is String or value is StringName) and value == id

# Soft retirement preserves resources required by .bak or a restored save.
static func set_retired(profile, id: String, retired := true) -> bool:
	if profile.prayer_revision().is_empty() or not dependencies(profile,id).is_empty():
		return false
	var backup: Dictionary = profile.snapshot()
	var hidden: Dictionary = profile.save.get_value(SECTION,"retired",{}).duplicate()
	if retired:
		hidden[id] = true
	else:
		hidden.erase(id)
	profile.save.set_value(SECTION,"retired",hidden)
	var missing := refresh(profile)
	if (retired or id not in missing) and profile.save_profile():
		return true
	profile.restore(backup)
	return false

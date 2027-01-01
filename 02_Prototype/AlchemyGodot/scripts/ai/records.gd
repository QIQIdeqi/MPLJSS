extends RefCounted
## Local Host records. Callers supply only paths composed of constants and verified hashes.
const ROOT := "user://prayer_v1"
const LIMIT := 32768

# Godot decodes JSON numbers as floats. Canonicalise the safe integer range
# before comparing receipts so 2 and 2.0 are the same on a cold read.
static func canonical(v: Variant) -> Variant:
	if v is float and is_finite(v) and absf(v) <= 9007199254740991.0 and floorf(v) == v:
		return int(v)
	if v is Dictionary:
		var object := {}
		for key in v:
			object[key] = canonical(v[key])
		return object
	if v is Array:
		return v.map(canonical)
	return v

static func encode(v: Variant) -> String:
	return JSON.stringify(canonical(v), "", true, true)

static func hash_ok(value: Variant) -> bool:
	return value is String and value.length() == 64 and value[0] not in ["-","+"] and value.is_valid_hex_number(false) and value == value.to_lower()

static func read(path: String) -> Dictionary:
	var f := FileAccess.open(path,FileAccess.READ)
	if f == null or f.get_length() < 2 or f.get_length() > LIMIT:
		return {}
	var data := f.get_as_text()
	f.close()
	var json := JSON.new()
	if json.parse(data) != OK or not json.data is Dictionary or encode(json.data) != data:
		return {}
	return canonical(json.data)

static func make_folder(path: String) -> bool:
	return DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(path)) == OK

static func put(path: String, record: Dictionary) -> bool:
	var content := encode(record)
	if content.to_utf8_buffer().size() > LIMIT or not make_folder(path.get_base_dir()):
		return false
	if FileAccess.file_exists(path):
		return encode(read(path)) == content
	var tmp := path + "." + Crypto.new().generate_random_bytes(12).hex_encode() + ".tmp"
	var f := FileAccess.open(tmp,FileAccess.WRITE)
	if f == null:
		return false
	f.store_string(content)
	f.flush()
	var ok := f.get_error() == OK
	f.close()
	if not ok or encode(read(tmp)) != content:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(tmp))
		return false
	var err := DirAccess.rename_absolute(ProjectSettings.globalize_path(tmp),ProjectSettings.globalize_path(path))
	if err != OK:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(tmp))
	return encode(read(path)) == content

# A fresh directory is the exclusive claim. Neither malformed contents nor an
# unreadable existing claim is permission to send another paid request.
static func claim(path: String) -> bool:
	return make_folder(path.get_base_dir()) and DirAccess.make_dir_absolute(ProjectSettings.globalize_path(path)) == OK

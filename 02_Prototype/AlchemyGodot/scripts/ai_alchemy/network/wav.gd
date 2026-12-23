extends RefCounted
## 只接受短 PCM 录音。重新封装音频帧，防止把文件名、路径、注释或设备标签发出去。

const MAX_SECONDS := 12
const MAX_BYTES := MAX_SECONDS * 48000 * 4 + 65536
const INVALID := "请选择 0.25–12 秒的 16 位 PCM WAV 文件（单声道或双声道，8–48 kHz）。"

static func read_file(path: String) -> Dictionary:
	# Only invoked by the player's file picker. Never load a model-supplied resource.
	var local := path.replace("\\", "/")
	if not local.is_absolute_path() or "://" in local or local.begins_with("//") \
			or local.get_extension().to_lower() != "wav":
		return _error("请选择本机的 WAV 文件。")
	var file := FileAccess.open(local, FileAccess.READ)
	if file == null:
		return _error("无法读取录音，请检查文件权限或改用文字。")
	var size := file.get_length()
	if size < 44 or size > MAX_BYTES:
		return _error(INVALID)
	return sanitize(file.get_buffer(size))

static func _error(message: String) -> Dictionary:
	return {"ok":false, "error":message, "wav":PackedByteArray()}

static func sanitize(bytes: PackedByteArray) -> Dictionary:
	if bytes.size() < 44 or bytes.size() > MAX_BYTES or bytes.slice(0,4) != "RIFF".to_ascii_buffer() \
			or bytes.slice(8,12) != "WAVE".to_ascii_buffer() or bytes.decode_u32(4) + 8 != bytes.size():
		return _error(INVALID)
	var cursor := 12
	var rate := 0
	var channels := 0
	var pcm_start := -1
	var pcm_size := 0
	var chunks := 0
	while cursor + 8 <= bytes.size():
		chunks += 1
		var tag := bytes.slice(cursor, cursor + 4)
		var size := bytes.decode_u32(cursor + 4)
		cursor += 8
		if chunks > 64 or cursor + size > bytes.size():
			return _error(INVALID)
		if tag == "fmt ".to_ascii_buffer():
			if rate != 0 or size < 16 or bytes.decode_u16(cursor) != 1 or bytes.decode_u16(cursor + 14) != 16:
				return _error(INVALID)
			channels = bytes.decode_u16(cursor + 2)
			rate = bytes.decode_u32(cursor + 4)
			if channels not in [1,2] or rate < 8000 or rate > 48000 \
					or bytes.decode_u16(cursor + 12) != 2 * channels \
					or bytes.decode_u32(cursor + 8) != rate * channels * 2:
				return _error(INVALID)
		elif tag == "data".to_ascii_buffer():
			if pcm_start != -1:
				return _error(INVALID)
			pcm_start = cursor
			pcm_size = size
		cursor += size + (size % 2) # RIFF word alignment
	if cursor != bytes.size() or pcm_start < 0 or rate == 0 or pcm_size % (2 * channels) != 0 \
			or pcm_size > rate * channels * 2 * MAX_SECONDS or pcm_size < rate * channels * 0.5:
		return _error(INVALID)
	# Prevent a silent import from producing a billable, invented transcript.
	var audible := false
	for pos in range(pcm_start, pcm_start + pcm_size, 2):
		if absi(bytes.decode_s16(pos)) >= 64:
			audible = true
			break
	if not audible:
		return _error("录音里没有清晰的声音，请换一段录音或改用文字。")
	var wav := pack(bytes.slice(pcm_start, pcm_start + pcm_size), rate, channels)
	return {"ok":true, "error":"", "wav":wav}

static func pack(pcm: PackedByteArray, rate: int, channels: int) -> PackedByteArray:
	var wav := "RIFF".to_ascii_buffer()
	wav.resize(8)
	wav.encode_u32(4, pcm.size() + 36)
	wav.append_array("WAVEfmt ".to_ascii_buffer())
	wav.resize(36)
	wav.encode_u32(16, 16)
	wav.encode_u16(20, 1)
	wav.encode_u16(22, channels)
	wav.encode_u32(24, rate)
	wav.encode_u32(28, rate * channels * 2)
	wav.encode_u16(32, channels * 2)
	wav.encode_u16(34, 16)
	wav.append_array("data".to_ascii_buffer())
	wav.resize(44)
	wav.encode_u32(40, pcm.size())
	wav.append_array(pcm)
	return wav

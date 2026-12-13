extends RefCounted
## One immutable, cached visual budget for every presentation consumer.
## No gameplay quantities, collision, simulation or random stream belong here.
const OPTIONS := {
	"render": ["场景渲染比例", ["70%", "85%", "100%"]],
	"shadow": ["日光阴影", ["关闭", "近景", "标准"]],
	"focus": ["景深", ["关闭", "轻微", "标准"]],
	"fog": ["环境雾", ["关闭", "开启"]],
	"weather": ["雨雪粒子", ["少量", "适中", "标准"]],
	"reflection": ["雨后积水倒影", ["关闭", "低", "中", "高"]],
	"ambient": ["草丛密度", ["稀疏", "适中", "完整"]],
	"light": ["村庄氛围灯", ["少量", "适中", "完整"]],
	"loot": ["奖励喷射尾迹", ["精简", "适中", "完整"]],
	"decorative": ["环境与战斗装饰特效", ["精简", "适中", "完整"]],
}
const PRESETS := {
	"流畅": {"render":0, "shadow":0, "focus":0, "fog":0, "weather":0, "reflection":0,
		"ambient":0, "light":0, "loot":0, "decorative":0},
	"均衡": {"render":1, "shadow":1, "focus":1, "fog":1, "weather":1, "reflection":2,
		"ambient":1, "light":1, "loot":1, "decorative":1},
	"标准（原画质）": {"render":2, "shadow":2, "focus":2, "fog":1, "weather":2, "reflection":3,
		"ambient":2, "light":2, "loot":2, "decorative":2},
}
const LEGACY_KEYS := ["render","shadow","focus","fog","weather","reflection"]
const FORMAT := 2
static var _current: Dictionary = {}

static func encode(q: Dictionary) -> Dictionary:
	var result := q.duplicate()
	result["format"] = FORMAT
	return result

static func decode(saved: Variant) -> Dictionary:
	var q: Dictionary = PRESETS.values().back().duplicate()
	if not saved is Dictionary:
		return q
	# A complete old preset inherits new preset costs; preserve custom low mirrors.
	var legacy: bool = not saved.has("format") and not saved.has("ambient")
	if legacy and saved.size() == LEGACY_KEYS.size():
		for candidate in PRESETS.values():
			var same := true
			for k in LEGACY_KEYS:
				var old: int = maxi(0, candidate[k] - 1) if k == "reflection" else candidate[k]
				if not saved.get(k) is int or saved[k] != old:
					same = false
					break
			if same:
				return candidate.duplicate()
	for k in q:
		var v: Variant = saved.get(k)
		if not v is int or v < 0:
			continue
		if legacy and k == "reflection":
			if v <= 2:
				q[k] = v + 1
		elif v < OPTIONS[k][1].size():
			q[k] = v
	return q

static func capabilities(method: String) -> Dictionary:
	return {"focus": method != "gl_compatibility", "renderer":method}

static func preset_index(q: Dictionary, method: String) -> int:
	var candidates := PRESETS.values()
	var caps := capabilities(method)
	for i in candidates.size():
		var matched := true
		for k in OPTIONS:
			if caps.get(k, true) and candidates[i][k] != q[k]:
				matched = false
				break
		if matched:
			return i
	return candidates.size()

static func resolve(q: Dictionary, method: String) -> Dictionary:
	var result := {
		"tier":preset_index(q, method),
		"renderer":method,
		"render_scale":[0.70,0.85,1.0][q.render],
		"shadow_distance":[0.0,14.0,25.0][q.shadow],
		"fog_enabled":q.fog > 0,
		"focus_strength":q.focus * 0.5 if capabilities(method).focus else 0.0,
		"weather_density":[0.30,0.60,1.0][q.weather],
		"puddle_scale":[0.0,0.5,0.75,1.0][q.reflection],
		"ambient_density":[0.30,0.65,1.0][q.ambient],
		"light_density":[0.35,0.65,1.0][q.light],
		"loot_density":[0.35,0.65,1.0][q.loot],
		"decorative_density":[0.30,0.65,1.0][q.decorative],
	}
	result.make_read_only()
	return result

static func set_profile(q: Dictionary) -> void:
	_current = resolve(q, RenderingServer.get_current_rendering_method())

static func current() -> Dictionary:
	if _current.is_empty():
		set_profile(decode({}))
	return _current

static func keep(stable_id: int, density: float) -> bool:
	if density >= 1.0:
		return true
	if density <= 0.0:
		return false
	return (hash(stable_id) & 0xFFFFFF) < density * 16777216.0

extends RefCounted
## Read once per scene set. The menu may switch sets when no world is live.
## A command-line override never changes the saved presentation preference.

static var _active := not OS.get_cmdline_user_args().has("--classic-art")


static func forced() -> bool:
	var args := OS.get_cmdline_user_args()
	return "--classic-art" in args or "--hd2d-art" in args


static func configure(preference: Variant) -> void:
	if not forced():
		_active = preference if preference is bool else true


static func enabled() -> bool:
	return _active

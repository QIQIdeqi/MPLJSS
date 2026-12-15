extends SceneTree
## Read from the original --main-pack. The wrapper checks the two indexes
## and every content digest before exposing the final file.

func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() != 3 or args[0] != "--migration-test" or DisplayServer.get_name() != "headless":
		quit(2)
		return
	var manifest: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(args[1]))
	var pack := PCKPacker.new()
	if not args[2].is_absolute_path() or FileAccess.file_exists(args[2]) or pack.pck_start(args[2]) != OK:
		quit(3)
		return
	for target: String in manifest:
		if pack.add_file(target, manifest[target]) != OK:
			push_error("Failed to add " + target)
			quit(4)
			return
	if pack.flush() != OK:
		quit(5)
		return
	print("PACKED_ENTRIES ", manifest.size())
	quit()

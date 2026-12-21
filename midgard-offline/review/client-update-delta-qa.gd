extends SceneTree
## Real engine check of the delta rebuild against a local HTTP range server.

var failures := 0

func check(label: String, passed: bool) -> void:
	print("DELTA_QA ", "PASS " if passed else "FAIL ", label)
	if not passed:
		failures += 1

func _initialize() -> void:
	_run.call_deferred()

func _json(path: String) -> Variant:
	return JSON.parse_string(FileAccess.get_file_as_string(path))

func _run() -> void:
	# Every updater script must compile inside the engine.
	for name in ["client_updates", "client_update_manifest", "client_update_android", "client_update_delta"]:
		var script: Variant = load("res://addons/svv_offline/%s.gd" % name)
		check("compiles " + name, script != null and script.can_instantiate())
	var Delta: GDScript = load("res://addons/svv_offline/client_update_delta.gd")
	var args := OS.get_cmdline_user_args()
	var work: String = args[0]
	var url: String = args[1]
	var old: Variant = _json(work.path_join("old-index.json"))
	var new: Variant = _json(work.path_join("new-index.json"))
	check("indexes accepted", Delta.valid_index(old, "windows", 1) and Delta.valid_index(new, "windows", 2))
	check("wrong sequence rejected", not Delta.valid_index(old, "windows", 2))
	check("previous index address", Delta.index_url("https://h/o/releases/download/native-client-2/x.zip", "windows", 1) == "https://h/o/releases/download/native-client-1/delta-windows.json")
	var sources := {"Game.exe": work.path_join("installed/Game.exe"), "Game.pck": work.path_join("installed/Game.pck")}
	var expected := FileAccess.get_sha256(work.path_join("new.zip"))
	var delta: Node = Delta.new()
	root.add_child(delta)
	var output := work.path_join("rebuilt.zip")
	var reason: String = await delta.rebuild(url, Delta.plan(old, new, sources), output)
	check("rebuild (" + reason + ")", reason.is_empty() and FileAccess.get_sha256(output) == expected)
	var size := FileAccess.open(output, FileAccess.READ).get_length()
	print("DELTA_QA downloaded %d of %d bytes" % [delta.fetched, size])
	check("most bytes reused", delta.fetched < size * 0.4)
	var part := output + ".part"
	var ops: Array = Delta.plan(old, new, sources)
	var prefix := int(ops[0].size)
	var good := FileAccess.open(output, FileAccess.READ)
	var torn := FileAccess.open(part, FileAccess.WRITE)
	torn.store_buffer(good.get_buffer(prefix))
	torn.store_32(0x12345678)
	torn.close()
	good.close()
	reason = await delta.rebuild(url, ops, part)
	check("torn prefix resumed", reason.is_empty() and FileAccess.get_sha256(part) == expected)
	reason = await delta.rebuild(url + ".missing", ops, part)
	check("completed part verified offline", reason.is_empty() and delta.fetched == 0 and FileAccess.get_sha256(part) == expected)
	var broken := FileAccess.open(part, FileAccess.READ_WRITE)
	broken.store_32(0)
	broken.close()
	reason = await delta.rebuild(url, ops, part)
	check("damaged prefix discarded", reason.is_empty() and FileAccess.get_sha256(part) == expected)
	# A damaged local file only costs extra download, never a wrong package.
	var damaged := FileAccess.open(sources["Game.pck"], FileAccess.READ_WRITE)
	damaged.seek(100)
	damaged.store_32(12345)
	damaged.close()
	var before: int = delta.fetched
	reason = await delta.rebuild(url, Delta.plan(old, new, sources), output)
	check("damaged source refetched", reason.is_empty() and FileAccess.get_sha256(output) == expected and delta.fetched > before)
	reason = await delta.rebuild(url + ".missing", Delta.plan(old, new, sources), output)
	check("server failure reported", not reason.is_empty() and not FileAccess.file_exists(output))
	quit(1 if failures else 0)

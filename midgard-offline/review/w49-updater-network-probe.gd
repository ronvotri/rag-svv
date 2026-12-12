extends SceneTree
## Real updater check/request/response/download/hash path; no platform installer.
const Fixture = preload("res://qa_updater.gd")

func _initialize() -> void:
	_run.call_deferred()

func _wait_state(updater: Node, busy: String, timeout: int) -> bool:
	var deadline := Time.get_ticks_msec() + timeout * 1000
	while updater.state == busy and Time.get_ticks_msec() < deadline:
		await create_timer(0.05).timeout
	return updater.state != busy

func _run() -> void:
	var cfg: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://qa-feed.json"))
	var cert := X509Certificate.new()
	if not cfg is Dictionary or cert.load("res://qa-ca.pem") != OK:
		quit(2)
		return
	for kind in ["windows","android"]:
		var updater := Fixture.new()
		root.add_child(updater)
		updater.platform = kind
		updater.qa_folder = str(cfg["download_root"]).path_join(kind)
		updater.config = {"sequence":243012,"manifests":{kind:cfg[kind]}}
		updater.request = HTTPRequest.new()
		updater.request.set_tls_options(TLSOptions.client(cert))
		updater.add_child(updater.request)
		updater.request.request_completed.connect(updater._response)
		updater.check(false)
		var found: bool = await _wait_state(updater,"checking",60)
		if not found or updater.state != "available" or int(updater.release.get("sequence",0)) != 243013:
			print("W49_FEED FAIL ",kind," manifest ",updater.note)
			quit(1)
			return
		updater._action()
		var finished: bool = await _wait_state(updater,"downloading",1800)
		if not finished or updater.state != "downloaded" or not updater._valid_download():
			print("W49_FEED FAIL ",kind," download ",updater.note)
			quit(1)
			return
		var original: String = updater.downloaded
		var bad := original + ".partial"
		var file := FileAccess.open(bad,FileAccess.WRITE)
		file.store_string("incomplete package")
		file.close()
		updater.downloaded = bad
		var rejected: bool = not updater._valid_download()
		updater.downloaded = original
		updater.state = "available"
		updater._action()
		if not rejected or updater.state != "downloaded" or not updater._valid_download():
			print("W49_FEED FAIL ",kind," partial/reuse")
			quit(1)
			return
		print("W49_FEED PASS ",kind," sha256=",FileAccess.get_sha256(original))
		updater.queue_free()
		await process_frame
	print("W49_FEED COMPLETE errors=0")
	quit(0)

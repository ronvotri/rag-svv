extends SceneTree
const Rules = preload("res://client_update_manifest.gd")
const AndroidBridge = preload("res://client_update_android.gd")
const Updater = preload("res://client_updates.gd")

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	var folder := OS.get_environment("SVV_MANIFEST_QA")
	var raw := FileAccess.get_file_as_bytes(folder.path_join("1.json"))
	var key := folder.path_join("public.pem")
	var valid := Rules.verify(raw, "windows", key)
	var oversized := PackedByteArray()
	oversized.resize(Rules.MAX_ENVELOPE + 1)
	var checks := {"signed_envelope": not valid.is_empty(),
		"cross_platform_rejected": Rules.verify(raw, "android", key).is_empty(),
		"tamper_rejected": Rules.verify(FileAccess.get_file_as_bytes(folder.path_join("tampered.json")), "windows", key).is_empty(),
		"empty_envelope_rejected": Rules.verify(PackedByteArray(), "windows", key).is_empty(),
		"oversize_rejected": Rules.verify(oversized, "windows", key).is_empty(),
		"android_bridge_compiles_on_pc": AndroidBridge.activity() == null}
	var updater := Updater.new()
	root.add_child(updater)
	checks["native_update_node_ready"] = updater.platform == "windows" and updater.request != null
	updater.config.sequence = 0
	updater.state = "checking"
	updater._response(HTTPRequest.RESULT_SUCCESS, 200, [], raw)
	checks["signed_response_offers_update"] = updater.state == "available" and not updater.release.is_empty()
	updater.downloaded = folder.path_join("1.zip")
	updater.state = "downloading"
	updater._response(HTTPRequest.RESULT_SUCCESS, 200, [], PackedByteArray())
	checks["verified_download_ready"] = updater.state == "downloaded"
	updater.downloaded = folder.path_join("truncated.zip")
	updater.state = "downloading"
	updater._response(HTTPRequest.RESULT_SUCCESS, 200, [], PackedByteArray())
	checks["incomplete_download_retry"] = updater.state == "available"
	updater.state = "checking"
	updater._response(HTTPRequest.RESULT_CANT_CONNECT, 0, [], PackedByteArray())
	checks["offline_returns_to_playable_idle"] = updater.state == "idle"
	checks["install_requires_safe_world"] = not updater._safe()
	var ok := checks.values().all(func(value): return value == true)
	print("CLIENT_UPDATE_MANIFEST_QA ", JSON.stringify(checks))
	quit(0 if ok else 1)

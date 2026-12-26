extends RefCounted
## Built-in Godot AndroidRuntime/JavaClassWrapper; no external plugin/service.

static func activity() -> JavaObject:
	if not OS.has_feature("android") or not Engine.has_singleton("AndroidRuntime"):
		return null
	return Engine.get_singleton("AndroidRuntime").getActivity()

static func directory() -> String:
	var app = activity()
	if app == null:
		return ""
	return str(app.getFilesDir().getAbsolutePath()).path_join("svv-updates")

static func installed_apk() -> String:
	var app = activity()
	if app == null:
		return ""
	var path := str(app.getPackageCodePath())
	return path if JavaClassWrapper.get_exception() == null and FileAccess.file_exists(path) else ""

static func _version(info: JavaObject) -> int:
	if OS.get_version().get_slice(".", 0).to_int() >= 28:
		return int(info.getLongVersionCode())
	return int(info.getClass().getField("versionCode").getInt(info))

static func install(path: String, signed_package: String, signed_version: int) -> String:
	var app = activity()
	if app == null or not path.begins_with(directory() + "/") or not FileAccess.file_exists(path):
		return "Không mở được bộ cài Android."
	var manager = app.getPackageManager()
	var archive = manager.getPackageArchiveInfo(path, 0)
	var current = manager.getPackageInfo(app.getPackageName(), 0)
	if archive == null or current == null or JavaClassWrapper.get_exception() != null:
		return "Không đọc được gói APK. Bản đang cài và save được giữ nguyên."
	# 4.7.2 release exports return null for direct PackageInfo field reads.
	# The signed manifest already binds the package ID and SHA of these bytes.
	# Reject unfamiliar PackageInfo formats instead of guessing the package.
	if signed_package != str(app.getPackageName()) or not str(archive.toString()).ends_with(" " + signed_package + "}"):
		return "Không xác nhận được tên ứng dụng. Hãy tải APK từ trang phát hành và cài đè, không gỡ game."
	var next_code := _version(archive)
	var current_code := _version(current)
	if JavaClassWrapper.get_exception() != null or current_code <= 0 or next_code != signed_version or next_code <= current_code:
		return "APK sai ứng dụng hoặc không mới hơn bản đang cài."
	var Intent = JavaClassWrapper.wrap("android.content.Intent")
	var Uri = JavaClassWrapper.wrap("android.net.Uri")
	if OS.get_version().get_slice(".", 0).to_int() >= 26 and not bool(manager.canRequestPackageInstalls()):
		var settings = Intent.Intent()
		settings.setAction("android.settings.MANAGE_UNKNOWN_APP_SOURCES")
		settings.setData(Uri.parse("package:" + str(app.getPackageName())))
		app.startActivity(settings)
		return "Android cần bạn cho phép cập nhật từ game. Sau đó quay lại và bấm Cài bản mới."
	var File = JavaClassWrapper.wrap("java.io.File")
	var Provider = JavaClassWrapper.wrap("androidx.core.content.FileProvider")
	var uri = Provider.getUriForFile(app, str(app.getPackageName()) + ".fileprovider", File.File(path))
	if uri == null or JavaClassWrapper.get_exception() != null:
		return "Không chia sẻ được APK với bộ cài. Save chưa thay đổi."
	var intent = Intent.Intent()
	intent.setAction("android.intent.action.VIEW")
	intent.setDataAndType(uri, "application/vnd.android.package-archive")
	intent.addFlags(1) # FLAG_GRANT_READ_URI_PERMISSION, only this APK.
	app.startActivity(intent)
	if JavaClassWrapper.get_exception() != null:
		return "Android chưa mở được bộ cài. Bạn có thể thử lại."
	return "Xác nhận Cập nhật trên màn hình Android. Không cần gỡ bản đang cài."

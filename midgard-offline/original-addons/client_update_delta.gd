extends Node
## Rebuild a release package from installed files plus HTTP range requests.
## The caller still checks the signed size/SHA-256; any failure means "download it all".

const MAX_INDEX := 8 * 1024 * 1024
const MAX_CHUNK := 1048576
const MAX_RANGE := 4 * 1024 * 1024
const COPY_PER_FRAME := 8 * 1024 * 1024

var progress := 0
var fetched := 0

static func index_url(package_url: String, platform: String, sequence: int) -> String:
	var marker := "/releases/download/native-client-"
	var at := package_url.find(marker)
	if at < 0:
		return ""
	return package_url.substr(0, at) + marker + str(sequence) + "/delta-" + platform + ".json"

static func valid_index(data: Variant, platform: String, sequence: int) -> bool:
	if not data is Dictionary or data.get("schema") != 1 or data.get("platform") != platform or int(data.get("sequence", 0)) != sequence:
		return false
	if not data.get("package") is Array or not data.get("installed") is Dictionary:
		return false
	var lists: Array = data.installed.values()
	lists.append(data.package)
	for rows in lists:
		if not rows is Array:
			return false
		for row in rows:
			if not row is Array or row.size() != 2 or not row[0] is String or int(row[1]) < 1 or int(row[1]) > MAX_CHUNK:
				return false
	return true

## Ordered list of {"path", "offset", "size", "sha"} (path empty = download).
static func plan(old_index: Dictionary, new_index: Dictionary, sources: Dictionary) -> Array:
	var have := {}
	for name in old_index.installed:
		if not sources.has(name):
			continue
		var offset := 0
		for row in old_index.installed[name]:
			have[row[0]] = [sources[name], offset]
			offset += int(row[1])
	var ops: Array = []
	var target := 0
	for row in new_index.package:
		var size := int(row[1])
		var hit: Array = have.get(row[0], ["", target])
		ops.append({"path": hit[0], "offset": hit[1], "target": target, "size": size, "sha": row[0]})
		target += size
	return ops

static func _sha(bytes: PackedByteArray) -> String:
	var context := HashingContext.new()
	context.start(HashingContext.HASH_SHA256)
	context.update(bytes)
	return context.finish().hex_encode()

## Returns "" on success, otherwise the reason for falling back.
func rebuild(url: String, ops: Array, output: String) -> String:
	progress = 0
	fetched = 0
	var out := FileAccess.open(output, FileAccess.WRITE)
	if out == null:
		return "output"
	var http := HTTPRequest.new()
	http.timeout = 120.0
	http.body_size_limit = MAX_RANGE
	add_child(http)
	var reason := await _write(http, url, ops, out)
	out.close()
	http.queue_free()
	if not reason.is_empty():
		DirAccess.remove_absolute(output)
	return reason

func _write(http: HTTPRequest, url: String, ops: Array, out: FileAccess) -> String:
	var files := {}
	var copied := 0
	var index := 0
	while index < ops.size():
		var op: Dictionary = ops[index]
		if not str(op.path).is_empty():
			if not files.has(op.path):
				files[op.path] = FileAccess.open(op.path, FileAccess.READ)
			var source: FileAccess = files[op.path]
			if source != null:
				source.seek(int(op.offset))
				var local := source.get_buffer(int(op.size))
				if local.size() == int(op.size) and _sha(local) == op.sha:
					out.store_buffer(local)
					progress += local.size()
					copied += local.size()
					index += 1
					if copied >= COPY_PER_FRAME:
						copied = 0
						await get_tree().process_frame
					continue
			# Changed or unreadable local file: fetch this chunk instead.
			op = op.duplicate()
			op.path = ""
			ops[index] = op
		var last := index
		var length := int(op.size)
		while last + 1 < ops.size() and str(ops[last + 1].path).is_empty() and length + int(ops[last + 1].size) <= MAX_RANGE:
			last += 1
			length += int(ops[last].size)
		var start := int(op.target)
		if http.request(url, PackedStringArray(["Range: bytes=%d-%d" % [start, start + length - 1]])) != OK:
			return "request"
		var reply: Array = await http.request_completed
		var body: PackedByteArray = reply[3]
		if reply[0] != HTTPRequest.RESULT_SUCCESS or reply[1] != 206 or body.size() != length:
			return "range %d/%d" % [reply[0], reply[1]]
		var at := 0
		for part in range(index, last + 1):
			var size := int(ops[part].size)
			if _sha(body.slice(at, at + size)) != ops[part].sha:
				return "chunk"
			at += size
		out.store_buffer(body)
		progress += length
		fetched += length
		index = last + 1
	return "" if out.get_error() == OK else "write"

extends RefCounted
## Checks OpenStreetMap JSON before the game builds from it or caches it.
## Preloaded where used (main.gd), so it works without the editor's class cache.

## Returns "" if text is usable Overpass/OSM JSON, otherwise a short reason.
static func problem(text: String) -> String:
	if text.strip_edges().is_empty():
		return "empty response"
	var json := JSON.new()  # parse() reports failure quietly, unlike JSON.parse_string()
	if json.parse(text) != OK:
		return "not JSON"
	var data = json.data
	if typeof(data) != TYPE_DICTIONARY:
		return "not JSON"
	if not data.has("elements") or typeof(data.elements) != TYPE_ARRAY:
		return "no elements"
	# Overpass reports timeouts and memory limits in "remark" with HTTP 200 and partial data.
	if String(data.get("remark", "")).to_lower().contains("error"):
		return "server error: %s" % String(data.remark).left(120)
	if data.elements.is_empty():
		return "no map features"
	return ""

## Writes text to path via a temporary file, so a crash never leaves half a file.
static func save_atomic(path: String, text: String) -> bool:
	var tmp := path + ".tmp"
	var f := FileAccess.open(tmp, FileAccess.WRITE)
	if f == null:
		return false
	f.store_string(text)
	f.close()
	if FileAccess.file_exists(path):
		DirAccess.remove_absolute(path)
	return DirAccess.rename_absolute(tmp, path) == OK

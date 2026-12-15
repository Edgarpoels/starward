extends RefCounted
## Loads the JSON tables in res://src/data. No SceneTree use.

static func load_json(path: String) -> Variant:
	var txt := FileAccess.get_file_as_string(path)
	if txt == "":
		push_error("Data: cannot read " + path)
		return null
	return JSON.parse_string(txt)

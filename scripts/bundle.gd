class_name Bundle
## Files the game reads from the repository next to it (trained models under res://../Hardware).
## Run from the project they are read in place; an exported build (the browser game) reads the copies
## that tools/export_web.ps1 puts in res://bundled/. A checkout of the game on its own (the public
## ishallsurvive repository, no Hardware/ next to it) also reads the bundled copies.

static func resolve(path: String) -> String:
	if not path.begins_with("res://../"):
		return path
	var copy := "res://bundled/" + path.trim_prefix("res://../")
	if OS.has_feature("template") or (not FileAccess.file_exists(path) and FileAccess.file_exists(copy)):
		return copy
	return path


## True in the browser build, where local Python services and 127.0.0.1 devices cannot be reached.
static func in_browser() -> bool:
	return OS.has_feature("web")

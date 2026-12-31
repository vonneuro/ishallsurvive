extends Node
## One owned Python simulator per role. No shell, SDK or physical device.
signal startup_finished
var child_pid := -1
var endpoint := ""
var error := ""
var starting := false
var retry_after_msec := 0
var ready_file := ""
var defense_worker: Node

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS

func ensure_ready(role: String = "pursuit") -> Dictionary:
	if OS.has_feature("web"):
		error = "The local VOLT simulator runs only in the desktop game."
		return result()
	# Separate processes keep defense workload and failures off pursuit's queue.
	if role == "defense":
		if not is_instance_valid(defense_worker):
			defense_worker = get_script().new()
			defense_worker.name = "DefenseEmulator"
			add_child(defense_worker)
		return await defense_worker.ensure_ready()
	if starting:
		await startup_finished
		return result()
	if child_pid > 0 and OS.is_process_running(child_pid) and not endpoint.is_empty():
		return result()
	if Time.get_ticks_msec() < retry_after_msec:
		return result()
	stop_owned_process()
	starting = true
	error = ""
	await launch()
	starting = false
	if endpoint.is_empty():
		retry_after_msec = Time.get_ticks_msec() + 5000
	startup_finished.emit()
	return result()

func result() -> Dictionary:
	return {"ok": not endpoint.is_empty(), "endpoint": endpoint, "error": error}

func launch() -> void:
	# The lab checkout keeps the emulators in ../Hardware; the public repository ships them in emulators/.
	var script := ProjectSettings.globalize_path("res://../Hardware/game_emulator.py")
	if not FileAccess.file_exists(script):
		script = ProjectSettings.globalize_path("res://emulators/game_emulator.py")
	if not FileAccess.file_exists(script):
		error = "The vonNeuro emulators (emulators/game_emulator.py) are missing. Play this mode at hub.vonneuro.com/play, or pick another enemy AI."
		return
	var candidates: Array[String] = []
	var configured := OS.get_environment("VOLT_PYTHON")
	if not configured.is_empty():
		candidates.append(configured)
	else:
		# Windows user installations are often absent from Godot's PATH.
		if OS.get_name() == "Windows":
			var install_root := OS.get_environment("LOCALAPPDATA").path_join("Programs/Python")
			var directory := DirAccess.open(install_root)
			if directory != null:
				var versions := directory.get_directories()
				versions.sort()
				versions.reverse()
				for version in versions:
					var executable := install_root.path_join(version).path_join("python.exe")
					if version.begins_with("Python") and FileAccess.file_exists(executable):
						candidates.append(executable)
		# Prefer installed interpreters over macOS's developer-tools shim.
		for path in ["/opt/anaconda3/bin/python", "/opt/homebrew/bin/python3", "/usr/local/bin/python3"]:
			if FileAccess.file_exists(path):
				candidates.append(path)
		candidates.append("python3")
		candidates.append("python")
	for python in candidates:
		ready_file = ProjectSettings.globalize_path("user://volt-ready-%d-%d.json" % [OS.get_process_id(), Time.get_ticks_usec()])
		child_pid = OS.create_process(python, PackedStringArray(["-B", script, "--ready-file", ready_file, "--parent-pid", str(OS.get_process_id())]))
		if child_pid <= 0:
			continue
		var deadline := Time.get_ticks_msec() + 6000
		while OS.is_process_running(child_pid) and Time.get_ticks_msec() < deadline:
			if FileAccess.file_exists(ready_file):
				var data = JSON.parse_string(FileAccess.get_file_as_string(ready_file))
				if data is Dictionary and data.get("pid") == child_pid:
					var port = data.get("port")
					if (port is int or port is float) and port >= 1 and port <= 65535 and port == int(port):
						endpoint = "http://127.0.0.1:%d/process" % int(port)
						return
			await get_tree().create_timer(0.05, true).timeout
		stop_owned_process()
	error = "Cannot start the local simulator. Set VOLT_PYTHON to a Python 3.10+ executable; see Godot Output."

func stop_owned_process() -> void:
	if child_pid > 0 and OS.is_process_running(child_pid):
		OS.kill(child_pid)
	child_pid = -1
	endpoint = ""
	if not ready_file.is_empty():
		DirAccess.remove_absolute(ready_file)
		DirAccess.remove_absolute(ready_file.get_basename() + ".tmp")
	ready_file = ""

func _exit_tree() -> void:
	stop_owned_process()

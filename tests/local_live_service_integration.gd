extends SceneTree
## Explicit hardware check: opens the Studio but never claims or drives W1.
var failures := 0

func check(ok: bool, message: String) -> void:
	print("PASS: " if ok else "FAIL: ", message)
	if not ok:
		failures += 1

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	var manager := root.get_node("LocalLiveService")
	var started: Dictionary = await manager.ensure_ready()
	check(started.ok, "Godot launches or connects to the real LED-RC service")
	if not started.ok:
		print(started.error)
		quit(1)
		return
	var initial_pid: int = manager.child_pid
	check(manager.status_matches(manager.last_status), "Connected Studio identity, profile and peak voltage match")
	check(not manager.last_status.occupied, "Startup acquires the instrument without claiming a drive session")
	var reused: Dictionary = await manager.ensure_ready()
	check(reused.ok and manager.child_pid == initial_pid, "Repeated readiness checks reuse the same service")
	print("Service remains running after this test; PID started here: ", manager.child_pid)
	quit(1 if failures else 0)

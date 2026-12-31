extends SceneTree
## Rescue drone on the trained two-axis RC model: it reaches Francis, drops a kit, and the kit heals.
## godot --headless --path . --script res://tests/rescue_drone.gd
const RCFactory = preload("res://scripts/rc_factory_readout.gd")
var failures := 0

func _initialize() -> void:
	call_deferred("run")

func check(ok: bool, description: String) -> void:
	print("PASS: " if ok else "FAIL: ", description)
	if not ok:
		failures += 1

func fly(start: Vector2, francis: Vector2) -> Dictionary:
	var world := Node2D.new()
	root.add_child(world)
	var player = preload("res://scripts/player.gd").new()
	player.position = francis
	player.health = 2
	player.set_physics_process(false)
	world.add_child(player)
	var drone = preload("res://scripts/rescue_drone.gd").new()
	drone.player = player
	drone.position = start
	world.add_child(drone)
	var frames := 0
	var closest := INF
	while drone.state == "inbound" and frames < 60 * 16:
		drone._physics_process(1.0 / 60)
		closest = minf(closest, drone.position.distance_to(francis + drone.HOVER))
		frames += 1
	var result := {"controller": drone.controller, "seconds": frames / 60.0, "dropped": drone.state == "leaving",
		"closest": closest, "kits": 0}
	for child in world.get_children():
		if child.get("kind") == "health":
			result.kits += 1
			result.kit = child
	result.player = player
	result.world = world
	return result

func run() -> void:
	var model := RCFactory.drone_model()
	check(not model.is_empty() and model.get("axes") is Dictionary, "The trained drone model loads with two axes")
	for start in [Vector2(-600, -380), Vector2(620, -420)]:
		var flight := fly(start, Vector2(0, 0))
		check(flight.controller.begins_with("RC"), "The drone flies on the RC coprocessors (%s)" % flight.controller)
		check(flight.dropped and flight.seconds < 10.0, "From %s it reaches Francis and drops in %.1f s" % [start, flight.seconds])
		check(flight.kits == 1, "Exactly one health kit is released")
		if flight.kits == 1:
			check(flight.player.collect_pickup("health") and flight.player.health == 4, "The kit restores 2 health")
			check(not (flight.player.collect_pickup("health") and flight.player.health > 5), "Health never exceeds the maximum")
		flight.world.queue_free()
	RCFactory.use_drone_model(null)
	var fallback := fly(Vector2(-500, -300), Vector2.ZERO)
	check(fallback.controller == "SOFTWARE" and fallback.dropped, "Without a drone model it still delivers on the software controller")
	fallback.world.queue_free()
	print("FAILURES: %d" % failures)
	quit(1 if failures else 0)

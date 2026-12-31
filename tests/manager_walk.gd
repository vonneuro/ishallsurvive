extends SceneTree
var failures := 0
func _initialize() -> void:
 ProjectSettings.set_setting("hardware/live/auto_start", false)
 call_deferred("run")
func check(ok: bool, description: String) -> void:
 print("PASS: " if ok else "FAIL: ", description)
 if not ok: failures += 1
func frames(count: int) -> void:
 for i in range(count): await physics_frame
func run() -> void:
 change_scene_to_file("res://main.tscn")
 for i in range(6): await process_frame
 var game = current_scene
 game.player.set_physics_process(false)
 game.player.invulnerable = 1000
 for other in get_nodes_in_group("enemies"): other.set_physics_process(false)
 var manager = get_nodes_in_group("enemies")[0]
 manager.set_ai_mode(1)
 manager.behavior.detection_range = 1000
 manager.behavior.stopping_distance = 5
 manager.set_physics_process(true)
 for direction in [1, -1]:
  manager.position = Vector2(550, 524)
  manager.velocity = Vector2.ZERO
  game.player.position = Vector2(850 if direction > 0 else 200, 529)
  var seen := {}
  var planted := true
  await frames(3)
  var start: float = manager.position.x
  for i in range(90):
   await physics_frame
   seen[manager.sprite.frame] = true
   var anchor: Vector2 = manager.sprite_frame_anchors[manager.sprite.frame]
   var sole: float = manager.global_position.y + manager.sprite.position.y + (anchor.y - 313.5) * manager.sprite.scale.y
   planted = planted and absf(sole - 550) < .1
  check((manager.position.x - start) * direction > 80 and seen.size() == 4, "Ordinary manager travels through all four poses facing %s" % ("right" if direction > 0 else "left"))
  check(manager.sprite.flip_h == (direction < 0) and planted, "Facing and planted foot height remain correct throughout the stride")
 manager.behavior.speed = 0
 await frames(2)
 var pose: int = manager.sprite.frame
 var phase: float = manager.walk_distance
 await frames(12)
 check(manager.sprite.frame == pose and manager.walk_distance == phase, "Stopping holds the pose without stepping or snapping")
 manager.position = Vector2(550, 200)
 manager.velocity = Vector2.ZERO
 manager.behavior.speed = 80
 await frames(2)
 phase = manager.walk_distance
 await frames(4)
 check(not manager.is_on_floor() and manager.walk_distance == phase, "Airborne managers hold the ground walking phase")
 print("Manager walking checks: %d failures" % failures)
 quit(1 if failures else 0)

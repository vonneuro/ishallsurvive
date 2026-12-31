extends Node
var game: Node2D

func _input(event: InputEvent) -> void:
	var messenger := get_node("/root/MessengerConnection")
	if is_instance_valid(messenger.dialog) and messenger.dialog.visible:
		return
	if event.is_echo():
		return
	if event.is_action_pressed("restart"):
		game.restart()
	elif event.is_action_pressed("menu"):
		game.return_to_menu()
	elif event.is_action_pressed("pause"):
		game.toggle_pause()
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("inspect_emulation"):
		game.toggle_emulation_inspector()

func _unhandled_input(event: InputEvent) -> void:
	# Open dropdowns receive B first; otherwise it backs out of the pause menu.
	if event is InputEventJoypadButton and event.is_action_pressed("ui_cancel") and get_tree().paused:
		game.toggle_pause()
		get_viewport().set_input_as_handled()

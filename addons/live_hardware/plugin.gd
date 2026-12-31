@tool
extends EditorPlugin
var service: Node

func _enter_tree() -> void:
	service = preload("res://scripts/local_live_service.gd").new()
	service.name = "EditorLiveHardware"
	add_child(service)

func _exit_tree() -> void:
	if is_instance_valid(service):
		service.queue_free()

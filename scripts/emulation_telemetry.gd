extends RefCounted
## Read-only diagnostics copied from accepted responses. Never feeds the controller.
const LIMIT := 96
var history: Array[Dictionary] = []
var serial := 0

func record(reply: Dictionary, drive: float, game_time: float) -> void:
	serial += 1
	history.append({"serial": serial, "time": game_time, "drive": drive,
		"profile": reply.get("profile", ""), "drive_voltage_v": reply.get("drive_voltage_v"),
		"execution": reply.get("execution", ""),
		"capture": reply.get("capture", {}).duplicate(true),
		"state": reply.get("next_state", {}).duplicate(true),
		"observation": reply.get("observation", {}).duplicate(true),
		"result": reply.get("result", {}).duplicate(true)})
	if history.size() > LIMIT:
		history.pop_front()

func clear() -> void:
	history.clear()
	serial = 0

func latest() -> Dictionary:
	return history[-1] if not history.is_empty() else {}

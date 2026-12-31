extends RefCounted
## Transport-neutral driver boundary. Disconnected until an actual driver attaches.
## Handle request_sent without blocking; return decoded commands on the main thread.
signal request_sent(request_id: int, inputs: Dictionary)
signal result_received(request_id: int, command: float)
var connected := false

func request(request_id: int, inputs: Dictionary) -> void:
	if connected:
		request_sent.emit(request_id, inputs)

func deliver_result(request_id: int, command: float) -> void:
	if connected and is_finite(command) and absf(command) <= 1.0:
		result_received.emit(request_id, command)

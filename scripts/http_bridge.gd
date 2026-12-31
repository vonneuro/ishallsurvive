extends Node
## Connects your own hardware to the "Hardware (coprocessor)" enemy AI over local HTTP (desktop game).
## Set the bridge URL with the environment variable ISHALLSURVIVE_BRIDGE (or the project setting
## hardware/bridge/url), e.g. http://127.0.0.1:8795/decide, and run a server such as
## tools/bridge_server.py. For every enemy in that mode the game POSTs
##   {"enemy": id, "request_id": n, "position": [x, y], "player_offset": [dx, dy],
##    "bounds": [left, right], "normalized_offset": [dx / range, dy / range]}
## and expects {"command": c} with c in [-1, 1] (-1 full speed left, +1 full speed right).
## A reply that is late (Hardware Timeout), malformed or out of range is ignored and the enemy tracks Francis.
## See docs/CONNECT.md.
const ENV := "ISHALLSURVIVE_BRIDGE"
const SETTING := "hardware/bridge/url"
var url := ""
var wired := {}        # adapter instance id -> true once connected to the bridge
var in_flight := {}    # enemy instance id -> true while its HTTP request is open

func _ready() -> void:
	url = OS.get_environment(ENV)
	if url.is_empty():
		url = str(ProjectSettings.get_setting(SETTING, ""))
	if url.is_empty() or OS.has_feature("web"):
		set_process(false)

func _process(_delta: float) -> void:
	for enemy in get_tree().get_nodes_in_group("enemies"):
		var decisions = enemy.get("decisions")
		if decisions == null or decisions.get("adapter") == null:
			continue
		var adapter = decisions.adapter
		if wired.has(adapter.get_instance_id()):
			continue
		wired[adapter.get_instance_id()] = true
		adapter.connected = true
		adapter.request_sent.connect(func(request_id: int, inputs: Dictionary): send(enemy, adapter, request_id, inputs))

func send(enemy: Node, adapter: RefCounted, request_id: int, inputs: Dictionary) -> void:
	var id := enemy.get_instance_id()
	if in_flight.get(id, false):
		return
	in_flight[id] = true
	var body := {"enemy": enemy.get("debug_id"), "request_id": request_id}
	for key in inputs:
		var value = inputs[key]
		body[key] = [value.x, value.y] if value is Vector2 else value
	var http := HTTPRequest.new()
	http.timeout = 2.0
	add_child(http)
	http.request_completed.connect(func(result: int, code: int, _headers, data: PackedByteArray):
		http.queue_free()
		in_flight.erase(id)
		if result != HTTPRequest.RESULT_SUCCESS or code != 200:
			return
		var reply = JSON.parse_string(data.get_string_from_utf8())
		if reply is Dictionary and (reply.get("command") is float or reply.get("command") is int):
			adapter.deliver_result(request_id, float(reply.command)))
	if http.request(url, ["Content-Type: application/json"], HTTPClient.METHOD_POST, JSON.stringify(body)) != OK:
		http.queue_free()
		in_flight.erase(id)

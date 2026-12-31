extends Control
var rc_history: Array[float] = []
var mem_v: Array[float] = []
var mem_i: Array[float] = []
var nodes: Array[float] = []
var motor_history: Array[float] = []
var target_history: Array[float] = []
var rc_active := true
var rc_reservoir := false
var shared_rc_trace: Array[float] = []

func clear_records(is_rc: bool = false) -> void:
	rc_history.clear()
	shared_rc_trace.clear()
	mem_v.clear()
	mem_i.clear()
	nodes.clear()
	motor_history.clear()
	target_history.clear()
	rc_reservoir = is_rc
	rc_active = false
	queue_redraw()

func record(reply: Dictionary) -> void:
	rc_reservoir = false
	rc_history.append(float(reply.rc.scope_mean_v))
	if rc_history.size() > 120:
		rc_history.pop_front()
	mem_v.assign(reply.memristor.mean_device_v)
	mem_i.assign(reply.memristor.mean_estimated_current_a)
	rc_active = reply.rc.get("enabled", true)
	nodes.assign(reply.memristor.get("reservoir_features_v", []))
	if reply.has("readout"):
		motor_history.append(float(reply.readout.motor))
		target_history.append(float(reply.control_inputs.mem_feature))
		if motor_history.size() > 120:
			motor_history.pop_front()
			target_history.pop_front()
	queue_redraw()

func record_dual(reply: Dictionary) -> void:
	record(reply)
	shared_rc_trace.assign(reply.capture.channels_v.get("1", []))
	rc_history.clear()
	queue_redraw()

func record_stream_rc(reply: Dictionary) -> void:
	rc_active = true
	rc_reservoir = false
	shared_rc_trace.assign(reply.capture.channels_v.get("1", []))
	queue_redraw()

func record_stream_mem(reply: Dictionary, motor: float) -> void:
	mem_v.assign(reply.memristor.mean_device_v)
	mem_i.assign(reply.memristor.mean_estimated_current_a)
	motor_history.append(motor)
	target_history.append(float(reply.control_inputs.mem_feature))
	if motor_history.size() > 120:
		motor_history.pop_front()
		target_history.pop_front()
	queue_redraw()

func record_rc(reply: Dictionary, motor, target: float) -> void:
	rc_reservoir = true
	rc_active = false
	nodes.assign(reply.features_v)
	mem_v.clear()
	mem_i.clear()
	var capture: Dictionary = reply.get("capture",{})
	mem_v.assign(capture.get("channels_v",{}).get("1",[]))
	if motor != null:
		motor_history.append(float(motor))
		target_history.append(target)
		if motor_history.size()>120:
			motor_history.pop_front()
			target_history.pop_front()
	queue_redraw()

func _draw() -> void:
	var rc_box := Rect2(0, 20, size.x * .30, size.y - 35)
	var mem_box := Rect2(size.x * .34, 20, size.x * .30, size.y - 35)
	var motor_box := Rect2(size.x * .68, 20, size.x * .32, size.y - 35)
	for box in [rc_box, mem_box, motor_box]:
		draw_rect(box, Color("112127"))
		draw_rect(box, Color("40555a"), false)
	draw_string(ThemeDB.fallback_font, Vector2(5, 15), "RC · CH1 shared capture (V)" if not shared_rc_trace.is_empty() else "CH1 · 24 measured RC voltage nodes" if rc_reservoir else "RC · CH1 mean (V)" if rc_active else "CH2 · 24 measured voltage nodes", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color("8de0bc"))
	draw_string(ThemeDB.fallback_font, Vector2(mem_box.position.x + 5, 15), "RC · latest CH1 voltage response (V)" if rc_reservoir else "Memristor · CH2 I–V (current estimated)", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color("efc77c"))
	draw_string(ThemeDB.fallback_font, Vector2(motor_box.position.x + 5, 15), "Motor · Francis target / learned output", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color("9ecaff"))
	if shared_rc_trace.size() > 1:
		var points := PackedVector2Array()
		for index in range(0, shared_rc_trace.size(), 8):
			points.append(Vector2(rc_box.position.x + rc_box.size.x * index / (shared_rc_trace.size()-1.0), rc_box.end.y - rc_box.size.y * clampf(shared_rc_trace[index] / 5.0, 0, 1)))
		draw_polyline(points, Color("8de0bc"), 2, true)
	elif rc_active and rc_history.size() > 1:
		var points := PackedVector2Array()
		for index in range(rc_history.size()):
			points.append(Vector2(rc_box.position.x + rc_box.size.x * index / 119.0,
				rc_box.end.y - rc_box.size.y * clampf(rc_history[index] / 5.0, 0, 1)))
		draw_polyline(points, Color("8de0bc"), 2, true)
	elif not nodes.is_empty():
		var limit := .1
		for value in nodes: limit = maxf(limit, absf(value))
		for index in range(nodes.size()):
			var x := rc_box.position.x + (index + .5) * rc_box.size.x / nodes.size()
			draw_line(Vector2(x, rc_box.get_center().y), Vector2(x, rc_box.get_center().y - nodes[index]/limit * rc_box.size.y*.45), Color("8de0bc"), 5)
	if motor_history.size() > 1:
		for series in [target_history, motor_history]:
			var points := PackedVector2Array()
			for index in range(series.size()):
				points.append(Vector2(motor_box.position.x + motor_box.size.x*index/119.0, motor_box.get_center().y - clampf(series[index], -1, 1)*motor_box.size.y*.45))
			draw_polyline(points, Color("9ecaff") if series == target_history else Color("ffcf81"), 1.5, true)
	if mem_v.size() > 1 and mem_v.size() == mem_i.size():
		var vmax := .1
		var imax := .00001
		for i in range(mem_v.size()):
			vmax = maxf(vmax, absf(mem_v[i]))
			imax = maxf(imax, absf(mem_i[i]))
		draw_line(Vector2(mem_box.position.x, mem_box.get_center().y), Vector2(mem_box.end.x, mem_box.get_center().y), Color("40555a"))
		draw_line(Vector2(mem_box.get_center().x, mem_box.position.y), Vector2(mem_box.get_center().x, mem_box.end.y), Color("40555a"))
		var points := PackedVector2Array()
		for i in range(mem_v.size()):
			points.append(mem_box.get_center() + Vector2(mem_v[i] / vmax * mem_box.size.x * .45, -mem_i[i] / imax * mem_box.size.y * .43))
		draw_polyline(points, Color("efc77c"), 1.5, true)
		draw_string(ThemeDB.fallback_font, Vector2(mem_box.position.x + 4, mem_box.end.y - 5), "±%.2f V / ±%.0f µA" % [vmax, imax * 1000000], HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color("efc77c"))
	elif rc_reservoir and mem_v.size()>1:
		var points := PackedVector2Array()
		for index in range(mem_v.size()):
			points.append(Vector2(mem_box.position.x+mem_box.size.x*index/(mem_v.size()-1),mem_box.end.y-mem_v[index]/4*mem_box.size.y))
		draw_polyline(points,Color("efc77c"),1.5,true)

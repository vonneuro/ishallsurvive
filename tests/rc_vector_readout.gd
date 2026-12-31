extends SceneTree
func _initialize() -> void:
	var model := preload("res://scripts/rc_vector_readout.gd").new()
	if not model.ready:
		push_error("Qualified physical RC model did not load")
		quit(1)
		return
	var data = JSON.parse_string(FileAccess.get_file_as_string("res://../Hardware/rc/led_parallel_rc/2026-10-13/results.json"))
	var correct := 0
	var count := 0
	for record in data.records:
		if record.phase != "validation": continue
		var reply := {"execution":"hardware","profile":"rc_reservoir","readout_channel":1,"w2_enabled":false,
			"window_s":1,"peak_v":4,"feature_kind":"scope1_window_mean24_v1","input_encoding":"signed_duty_v1","features_v":record.features_v}
		if not model.accept(reply):
			quit(1)
			return
		if absf(record.target_motor)>.1:
			count+=1
			if model.motor*record.target_motor>0: correct+=1
	print("Physical RC model replay: ",correct,"/",count," held-out non-neutral directions")
	if model.accept({"execution":"emulated"}) or model.motor!=0:
		quit(1)
		return
	quit(0 if count==39 and correct==39 else 1)

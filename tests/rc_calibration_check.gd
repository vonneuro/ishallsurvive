extends SceneTree
## Read-only check of the real game calibration; never requests hardware output.
func _initialize() -> void:
	var readout := preload("res://scripts/rc_readout.gd").new()
	if not readout.ready or readout.healthy:
		push_error("Saved physical RC calibration is missing or incorrectly fresh")
		quit(1)
		return
	print("Saved physical RC calibration loads: weight=%.8f bias=%.8f L=%d/16 R=%d/16" % [readout.weight, readout.bias, readout.correct_sides[0], readout.correct_sides[1]])
	quit(0)

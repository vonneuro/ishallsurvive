// Input vector must contain estimated current in AMPERES, not scope volts.
// RMS gives magnitude; Godot owns movement direction and behavior.
process device23_current_level(samples: vector, baseline_rms_a: real, scale_a: real) {
  if (scale_a <= 0) { return 0; }
  return clamp((rms(samples) - max(0, baseline_rms_a)) / scale_a, 0, 1);
}

// Convert acquired voltages into a calibrated scalar feature.
// Godot decides what the feature means for enemy behavior.
process decode_scope(samples: vector, baseline_v: real, scale_v: real) {
  if (scale_v <= 0) { return 0; }
  return clamp((mean(samples) - baseline_v) / scale_v, -1, 1);
}

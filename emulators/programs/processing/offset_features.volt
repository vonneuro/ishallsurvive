// Preprocess a sensor/game input. Godot still decides whether and how to pursue.
process offset_features(player_offset: real, detection_range: real) {
  return clamp(player_offset / max(detection_range, 1), -1, 1);
}

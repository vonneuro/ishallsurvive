// Minimize E = h*s. s=+1 favors right; s=-1 favors left.
// Positive player offset gives a negative field, favoring s=+1.
process ising_direction(player_offset: real, detection_range: real) {
  let target: real = clamp(player_offset / max(detection_range, 1), -1, 1);
  return ising(field(0, -target));
}

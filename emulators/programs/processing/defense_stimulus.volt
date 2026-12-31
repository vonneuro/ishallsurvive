// Godot encodes threat in [-1, 1]: positive = defend, negative = continue.
// Invert to use the existing reservoir readout convention (target = -drive).
// Emulator command units only; a real fixture needs calibrated stimulus mapping.
process defense_stimulus(threat: real, duration_s: real) {
  return pulse(-clamp(threat, -1, 1), duration_s);
}

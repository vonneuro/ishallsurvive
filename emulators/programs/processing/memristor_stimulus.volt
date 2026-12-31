// Command volts for an ideal 100 uA/V current-source fixture, not DUT volts.
// Godot supplies +1 for Francis on the left and -1 for Francis on the right.
process memristor_stimulus(input_sign: real, duration_s: real) {
  return pulse(clamp(input_sign, -1, 1), duration_s);
}

// Normalized emulator drive: positive = Francis left, negative = right.
// This envelope represents neural stimulation, not calibrated DUT voltage.
process spiking_stimulus(input_sign: real, duration_s: real) {
  return pulse(clamp(input_sign, -1, 1), duration_s);
}

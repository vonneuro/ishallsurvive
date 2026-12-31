// Build a pulse description only. This process never opens or drives hardware.
process encode_pulses(feature: real) {
  let voltage: real = 0.2 * clamp(feature, -1, 1);
  return pulses(pulse(0, 0.001), pulse(voltage, 0.002), pulse(0, 0.001));
}

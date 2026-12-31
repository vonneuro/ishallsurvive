// Positive bench pulse with zero-voltage gaps. Instrument limits are separate.
process bench_pulse(voltage_v: real, width_s: real, gap_s: real) {
  return pulses(pulse(0, gap_s), pulse(voltage_v, width_s), pulse(0, gap_s));
}

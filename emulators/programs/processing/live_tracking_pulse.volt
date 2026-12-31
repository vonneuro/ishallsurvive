// Encode a tracking feature as positive-only pulse duty, within one 80 ms window.
process live_tracking_pulse(feature: real, peak_v: real) {
  let width: real = 0.04 + 0.02 * clamp(feature, -1, 1);
  return pulses(pulse(0, 0.005), pulse(peak_v, width), pulse(0, 0.075 - width));
}

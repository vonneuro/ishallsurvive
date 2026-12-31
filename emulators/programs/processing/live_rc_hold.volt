// Direction label -1 is left (high); +1 is right (zero).
process live_rc_hold(feature: real, peak_v: real, hold_s: real) {
  let voltage: real = 0;
  if (feature < 0) { voltage = peak_v; }
  return pulse(voltage, hold_s);
}

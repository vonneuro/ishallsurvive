// Software-only source setpoint for device 22. This does not drive an instrument.
// Gain scales source voltage, not a calibrated memory response.
process device22_sine_voltage(control: real, amplitude_peak_v: real, frequency_hz: real, time_s: real, voltage_limit_v: real) {
  if (frequency_hz <= 0 || voltage_limit_v <= 0) { return 0; }
  return clamp(control, -1, 1) * clamp(amplitude_peak_v, 0, voltage_limit_v) * sin(6.283185307179586 * frequency_hz * time_s);
}

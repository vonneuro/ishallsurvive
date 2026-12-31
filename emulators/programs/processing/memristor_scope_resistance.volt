// Future fixture: simultaneous DUT voltage and current-sense resistor voltage.
// Correct probe polarity is required. Zero signals invalid/insufficient current.
process memristor_scope_resistance(dut_v: vector, sense_v: vector, sense_ohm: real, minimum_current_a: real) {
  if (sense_ohm <= 0 || minimum_current_a <= 0) { return 0; }
  let current: real = last(sense_v) / sense_ohm;
  if (abs(current) < minimum_current_a) { return 0; }
  return last(dut_v) / current;
}

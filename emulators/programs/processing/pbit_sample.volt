// One Ising spin s = +/-1: E(s) = -h*s, P(s) = exp(beta*h*s)/(2*cosh(beta*h)).
// The independent_bits emulator uses tanh(5 * drive_v). Encode beta*h in volts.
// beta is inverse temperature in reduced units; zero gives a fair bit.
process pbit_sample(h: real, beta: real) {
  return pulse(max(0, beta) * h / 5, 0.001);
}

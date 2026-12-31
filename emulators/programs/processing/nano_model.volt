// Dense Nano Hamiltonian H=-sum(i<j)Jij*si*sj-sum(i)hi*si.
// J is row-major N*N; this pure transform opens no serial port.
process nano_model(J: vector, h: vector, temperature: real) {
  return nano_ising(J, h, temperature);
}

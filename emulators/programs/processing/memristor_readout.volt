// This backend supplies resistance samples in ohms. No movement decision here.
process memristor_readout(samples: vector) {
  return last(samples);
}
